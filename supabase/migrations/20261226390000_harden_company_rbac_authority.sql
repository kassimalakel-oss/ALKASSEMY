-- Harden RBAC boundaries without changing production data.
-- The single platform account is pinned by immutable auth user id.
BEGIN;

CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA private TO authenticated;

CREATE TABLE IF NOT EXISTS private.platform_admins (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON TABLE private.platform_admins FROM PUBLIC, anon, authenticated;

INSERT INTO private.platform_admins(user_id)
VALUES ('88372e89-63ab-4ff9-9e27-f52b119725d7'::uuid)
ON CONFLICT (user_id) DO NOTHING;

CREATE OR REPLACE FUNCTION private.is_platform_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT (SELECT auth.uid()) IS NOT NULL
     AND EXISTS (
       SELECT 1 FROM private.platform_admins pa
       WHERE pa.user_id = (SELECT auth.uid())
     );
$$;
REVOKE ALL ON FUNCTION private.is_platform_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_platform_admin() TO authenticated;

CREATE OR REPLACE FUNCTION private.is_company_admin(p_company_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.is_platform_admin()
     OR EXISTS (
       SELECT 1
       FROM public.user_profiles up
       JOIN public.companies c ON c.id = up.company_id
       JOIN public.roles r ON r.id = up.role_id
         AND r.company_id = up.company_id
       WHERE up.id = (SELECT auth.uid())
         AND up.company_id = p_company_id
         AND c.owner_id = up.id
         AND lower(COALESCE(up.role, '')) = 'admin'
         AND lower(COALESCE(up.user_type, '')) = 'admin'
         AND lower(COALESCE(r.name, '')) = 'admin'
         AND COALESCE(r.is_system, false)
         AND COALESCE(r.is_active, false)
         AND COALESCE(up.is_active, false)
     );
$$;
REVOKE ALL ON FUNCTION private.is_company_admin(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_company_admin(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION private.has_company_permission(
  p_company_id uuid, p_module text, p_action text
) RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $rbac$
  SELECT private.is_platform_admin()
    OR private.is_company_admin(p_company_id)
    OR EXISTS (
      SELECT 1
      FROM public.user_profiles up
      JOIN public.roles r ON r.id=up.role_id AND r.company_id=up.company_id
      JOIN public.role_permissions rp ON rp.role_id=r.id
      JOIN public.permissions p ON p.id=rp.permission_id
      WHERE up.id=(SELECT auth.uid())
        AND up.company_id=p_company_id
        AND COALESCE(up.is_active,false)
        AND COALESCE(r.is_active,false)
        AND COALESCE(p.is_active,false)
        AND p.name <> 'system.owner'
        AND p.module=p_module
        AND p.action=p_action
    );
$rbac$;
REVOKE ALL ON FUNCTION private.has_company_permission(uuid,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.has_company_permission(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION private.can_access_branch(
  p_company_id uuid, p_branch_id uuid
) RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $rbac$
  SELECT private.is_platform_admin()
    OR private.is_company_admin(p_company_id)
    OR EXISTS (
      SELECT 1 FROM public.user_branches ub
      JOIN public.company_branches b
        ON b.id=ub.branch_id AND b.company_id=ub.company_id
      WHERE ub.user_id=(SELECT auth.uid())
        AND ub.company_id=p_company_id
        AND ub.branch_id=p_branch_id
        AND COALESCE(b.is_active,false)
    );
$rbac$;
REVOKE ALL ON FUNCTION private.can_access_branch(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.can_access_branch(uuid,uuid) TO authenticated;


-- Protect the platform identity and profile authorization fields.
CREATE OR REPLACE FUNCTION private.guard_user_profile_authority()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_role_company uuid;
  v_role_name text;
  v_trusted boolean;
  v_admin boolean;
BEGIN
  v_trusted :=
    current_user IN ('postgres', 'supabase_admin')
    OR current_setting('request.jwt.claim.role', true) = 'service_role'
    OR private.is_platform_admin();

  IF v_trusted THEN
    RETURN NEW;
  END IF;

  IF NEW.company_id IS DISTINCT FROM OLD.company_id
     OR NEW.user_type IS DISTINCT FROM OLD.user_type
     OR NEW.is_verified IS DISTINCT FROM OLD.is_verified THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'لا يمكن تغيير هوية المستخدم أو شركته أو حالة التحقق من هذا المسار';
  END IF;

  IF NEW.email IS DISTINCT FROM OLD.email
     AND NEW.email IS DISTINCT FROM ((SELECT auth.jwt()) ->> 'email') THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'تغيير البريد يجب أن يتم عبر نظام المصادقة المعتمد';
  END IF;

  IF NEW.current_branch_id IS DISTINCT FROM OLD.current_branch_id
     AND NEW.current_branch_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       JOIN public.company_branches b
         ON b.id=ub.branch_id AND b.company_id=ub.company_id
       WHERE ub.user_id=OLD.id
         AND ub.company_id=OLD.company_id
         AND ub.branch_id=NEW.current_branch_id
         AND b.is_active
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE = 'الفرع الحالي يجب أن يكون ضمن الفروع المسندة للمستخدم في شركته';
  END IF;

  v_admin := private.is_company_admin(OLD.company_id)
    OR private.has_company_permission(OLD.company_id,'settings','manage_users')
    OR private.has_company_permission(OLD.company_id,'users','update');

  IF OLD.id = (SELECT auth.uid())
     AND (NEW.role_id IS DISTINCT FROM OLD.role_id
       OR NEW.role IS DISTINCT FROM OLD.role
       OR NEW.is_active IS DISTINCT FROM OLD.is_active) THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'لا يمكن للمستخدم تغيير دوره أو حالة تفعيله بنفسه';
  END IF;

  IF NEW.role_id IS DISTINCT FROM OLD.role_id THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'إسناد الأدوار يجب أن يتم عبر مسار الإسناد الذري المعتمد';
  END IF;

  IF NEW.is_active IS DISTINCT FROM OLD.is_active
     AND NOT private.is_company_admin(OLD.company_id)
     AND EXISTS (
       SELECT 1 FROM public.companies c
       WHERE c.id=OLD.company_id AND c.owner_id=OLD.id
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='Only the company principal or platform administrator can deactivate the company principal';
  END IF;

  IF (NEW.role_id IS DISTINCT FROM OLD.role_id
      OR NEW.role IS DISTINCT FROM OLD.role
      OR NEW.is_active IS DISTINCT FROM OLD.is_active)
     AND NOT v_admin THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'تغيير الدور أو حالة المستخدم يتطلب صلاحية إدارة الشركة';
  END IF;

  IF NEW.role IS DISTINCT FROM OLD.role
     AND NEW.role_id IS NOT DISTINCT FROM OLD.role_id THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'اسم الدور في ملف المستخدم مشتق من الدور المسند ولا يمكن تغييره مباشرة';
  END IF;

  IF NEW.role_id IS DISTINCT FROM OLD.role_id THEN
    IF NEW.role_id IS NULL THEN
      NEW.role := 'user';
    ELSE
      SELECT r.company_id, r.name
        INTO v_role_company, v_role_name
      FROM public.roles r
      WHERE r.id = NEW.role_id AND COALESCE(r.is_active, true);

      IF NOT FOUND OR v_role_company IS DISTINCT FROM OLD.company_id THEN
        RAISE EXCEPTION USING ERRCODE = '42501',
          MESSAGE = 'الدور المحدد غير تابع لشركة المستخدم أو غير نشط';
      END IF;
      NEW.role := v_role_name;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_user_profile_authority ON public.user_profiles;
CREATE TRIGGER trg_guard_user_profile_authority
BEFORE UPDATE ON public.user_profiles
FOR EACH ROW EXECUTE FUNCTION private.guard_user_profile_authority();


-- A client may create only a bare personal profile. Company/admin identity is
-- provisioned by the authenticated company-creation RPC, never by self-insert.
CREATE OR REPLACE FUNCTION private.guard_user_profile_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $rbac$
BEGIN
  IF current_user IN ('postgres', 'supabase_admin')
     OR current_setting('request.jwt.claim.role', true) = 'service_role'
     OR private.is_platform_admin() THEN
    RETURN NEW;
  END IF;

  IF (SELECT auth.uid()) IS NULL
     OR NEW.id IS DISTINCT FROM (SELECT auth.uid())
     OR NEW.company_id IS NOT NULL
     OR NEW.role_id IS NOT NULL
     OR lower(COALESCE(NEW.role, '')) <> 'user'
     OR lower(COALESCE(NEW.user_type, '')) <> 'user'
     OR COALESCE(NEW.is_active, true) = false
     OR COALESCE(NEW.is_verified, false) = true
     OR NEW.email IS DISTINCT FROM ((SELECT auth.jwt()) ->> 'email') THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'إنشاء ملف الشركة أو المدير يجب أن يتم عبر مسار تسجيل الشركة المعتمد';
  END IF;
  RETURN NEW;
END;
$rbac$;

DROP TRIGGER IF EXISTS trg_guard_user_profile_insert ON public.user_profiles;
CREATE TRIGGER trg_guard_user_profile_insert
BEFORE INSERT ON public.user_profiles
FOR EACH ROW EXECUTE FUNCTION private.guard_user_profile_insert();

-- Prevent a custom role from impersonating a protected company-admin role.
CREATE OR REPLACE FUNCTION private.guard_company_role()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $rbac$
BEGIN
  IF current_user IN ('postgres', 'supabase_admin')
     OR current_setting('request.jwt.claim.role', true) = 'service_role'
     OR private.is_platform_admin() THEN
    RETURN NEW;
  END IF;

  IF NEW.company_id IS NULL
     OR COALESCE(NEW.is_system, false)
     OR COALESCE(NEW.is_super_admin, false)
     OR lower(btrim(NEW.name)) IN ('admin', 'super_admin') THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'لا يمكن إنشاء أو تعديل دور محمي أو انتحال دور إدارة الشركة';
  END IF;

  IF TG_OP = 'UPDATE'
     AND (NEW.company_id IS DISTINCT FROM OLD.company_id
       OR NEW.is_system IS DISTINCT FROM OLD.is_system
       OR NEW.is_super_admin IS DISTINCT FROM OLD.is_super_admin) THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'خصائص الدور المحمي لا يمكن تغييرها من حساب الشركة';
  END IF;
  RETURN NEW;
END;
$rbac$;

DROP TRIGGER IF EXISTS trg_guard_company_role ON public.roles;
CREATE TRIGGER trg_guard_company_role
BEFORE INSERT OR UPDATE ON public.roles
FOR EACH ROW EXECUTE FUNCTION private.guard_company_role();

-- Company roles are readable by company members, but only the company admin
-- (or the platform account) can create, edit, or delete them.
DROP POLICY IF EXISTS "Users can delete company roles" ON public.roles;
DROP POLICY IF EXISTS "Users can insert company roles" ON public.roles;
DROP POLICY IF EXISTS "Users can update company roles" ON public.roles;
DROP POLICY IF EXISTS "Users can view company roles" ON public.roles;
CREATE POLICY "rbac_company_members_read_roles"
ON public.roles FOR SELECT TO authenticated
USING (
  private.is_platform_admin()
  OR EXISTS (
    SELECT 1 FROM public.user_profiles up
    WHERE up.id = (SELECT auth.uid())
      AND up.company_id = roles.company_id
      AND COALESCE(up.is_active, false)
  )
);
CREATE POLICY "rbac_company_admin_insert_roles"
ON public.roles FOR INSERT TO authenticated
WITH CHECK (
  company_id IS NOT NULL
  AND private.is_company_admin(company_id)
  AND COALESCE(is_system, false) = false
  AND COALESCE(is_super_admin, false) = false
);
CREATE POLICY "rbac_company_admin_update_roles"
ON public.roles FOR UPDATE TO authenticated
USING (
  company_id IS NOT NULL AND private.is_company_admin(company_id)
  AND COALESCE(is_system, false) = false
  AND COALESCE(is_super_admin, false) = false
)
WITH CHECK (
  company_id IS NOT NULL AND private.is_company_admin(company_id)
  AND COALESCE(is_system, false) = false
  AND COALESCE(is_super_admin, false) = false
);
CREATE POLICY "rbac_company_admin_delete_roles"
ON public.roles FOR DELETE TO authenticated
USING (
  company_id IS NOT NULL AND private.is_company_admin(company_id)
  AND COALESCE(is_system, false) = false
  AND COALESCE(is_super_admin, false) = false
);

-- A company admin may only assign permissions to roles in their own company.
DROP POLICY IF EXISTS "Users can delete company role permissions" ON public.role_permissions;
DROP POLICY IF EXISTS "Users can insert company role permissions" ON public.role_permissions;
DROP POLICY IF EXISTS "Users can view company role permissions" ON public.role_permissions;
CREATE POLICY "rbac_company_members_read_role_permissions"
ON public.role_permissions FOR SELECT TO authenticated
USING (
  private.is_platform_admin()
  OR EXISTS (
    SELECT 1 FROM public.roles r
    JOIN public.user_profiles up ON up.company_id = r.company_id
    WHERE r.id = role_permissions.role_id
      AND up.id = (SELECT auth.uid())
      AND COALESCE(up.is_active, false)
  )
);
CREATE POLICY "rbac_company_admin_insert_role_permissions"
ON public.role_permissions FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.roles r
    WHERE r.id = role_permissions.role_id
      AND private.is_company_admin(r.company_id)
      AND r.company_id IS NOT NULL
      AND COALESCE(r.is_system, false) = false
      AND COALESCE(r.is_super_admin, false) = false
  )
  AND EXISTS (
    SELECT 1 FROM public.permissions p
    WHERE p.id = role_permissions.permission_id
      AND COALESCE(p.is_active, false)
      AND p.name <> 'system.owner'
  )
);
CREATE POLICY "rbac_company_admin_delete_role_permissions"
ON public.role_permissions FOR DELETE TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.roles r
    WHERE r.id = role_permissions.role_id
      AND private.is_company_admin(r.company_id)
      AND r.company_id IS NOT NULL
      AND COALESCE(r.is_system, false) = false
      AND COALESCE(r.is_super_admin, false) = false
  )
);

-- Permission definitions are system metadata, never tenant-created data.
DROP POLICY IF EXISTS "Enable insert for authenticated users only" ON public.permissions;
REVOKE INSERT, UPDATE, DELETE ON public.permissions FROM anon, authenticated;

-- Company members can read their own profiles; admins can read their company.
DROP POLICY IF EXISTS "Users can update own profile" ON public.user_profiles;
DROP POLICY IF EXISTS "Users can update own profile - authenticated non-null" ON public.user_profiles;
DROP POLICY IF EXISTS "Users can view own profile - authenticated non-null" ON public.user_profiles;
DROP POLICY IF EXISTS "Users can view their own profile" ON public.user_profiles;
CREATE POLICY "rbac_read_own_or_company_profiles"
ON public.user_profiles FOR SELECT TO authenticated
USING (
  id = (SELECT auth.uid())
  OR private.is_platform_admin()
  OR private.has_company_permission(company_id,'settings','manage_users')
  OR private.has_company_permission(company_id,'users','view')
);
CREATE POLICY "rbac_update_own_or_company_profiles"
ON public.user_profiles FOR UPDATE TO authenticated
USING (
  id = (SELECT auth.uid())
  OR private.is_platform_admin()
  OR private.has_company_permission(company_id,'settings','manage_users')
  OR private.has_company_permission(company_id,'users','update')
)
WITH CHECK (
  id = (SELECT auth.uid())
  OR private.is_platform_admin()
  OR private.has_company_permission(company_id,'settings','manage_users')
  OR private.has_company_permission(company_id,'users','update')
);


-- Close legacy SECURITY DEFINER RPCs that accepted arbitrary target identities.
REVOKE ALL ON FUNCTION public.create_company_for_user(uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.ensure_company_admin_role(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_default_roles(uuid) FROM PUBLIC, anon, authenticated;

-- Company creation is available only to a signed-in account creating its own
-- company. The function resolves the target user from auth.uid(), never email.
REVOKE ALL ON FUNCTION public.create_company_with_owner(text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_company_with_owner(text,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_user_permissions(p_user_id uuid)
RETURNS TABLE(permission_name text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_company_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'Authentication required';
  END IF;

  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id = p_user_id AND COALESCE(up.is_active, false);

  IF NOT FOUND THEN
    RETURN;
  END IF;

  IF p_user_id IS DISTINCT FROM (SELECT auth.uid())
     AND NOT private.is_platform_admin()
     AND NOT private.is_company_admin(v_company_id)
     AND NOT private.has_company_permission(v_company_id,'settings','manage_users')
     AND NOT private.has_company_permission(v_company_id,'users','view') THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'Not allowed to inspect another user permissions';
  END IF;

  RETURN QUERY
  SELECT DISTINCT p.name
  FROM public.user_profiles up
  JOIN public.roles r ON r.id = up.role_id
  JOIN public.role_permissions rp ON rp.role_id = r.id
  JOIN public.permissions p ON p.id = rp.permission_id
  WHERE up.id = p_user_id
    AND COALESCE(up.is_active, false)
    AND COALESCE(r.is_active, false)
    AND COALESCE(p.is_active, false);
END;
$rbac$;
REVOKE ALL ON FUNCTION public.get_user_permissions(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_user_permissions(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.check_user_permission(
  p_user_id uuid, p_module text, p_action text
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_company_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'Authentication required';
  END IF;

  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id = p_user_id AND COALESCE(up.is_active, false);

  IF NOT FOUND THEN RETURN false; END IF;

  IF p_user_id IS DISTINCT FROM (SELECT auth.uid())
     AND NOT private.is_platform_admin()
     AND NOT private.is_company_admin(v_company_id)
     AND NOT private.has_company_permission(v_company_id,'settings','manage_users')
     AND NOT private.has_company_permission(v_company_id,'users','view') THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'Not allowed to inspect another user permissions';
  END IF;

  RETURN EXISTS (
    SELECT 1
    FROM public.user_profiles up
    JOIN public.roles r ON r.id = up.role_id
    JOIN public.role_permissions rp ON rp.role_id = r.id
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE up.id = p_user_id
      AND COALESCE(up.is_active, false)
      AND COALESCE(r.is_active, false)
      AND COALESCE(p.is_active, false)
      AND p.module = p_module
      AND p.action = p_action
  );
END;
$rbac$;
REVOKE ALL ON FUNCTION public.check_user_permission(uuid,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_user_permission(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_user_branches(p_user_id uuid)
RETURNS TABLE(
  branch_id uuid, branch_code text, branch_name text, branch_name_ar text,
  access_level character varying, is_default boolean, is_headquarters boolean,
  currency_code character varying
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_company_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'Authentication required';
  END IF;

  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id = p_user_id AND COALESCE(up.is_active, false);

  IF NOT FOUND THEN RETURN; END IF;

  IF p_user_id IS DISTINCT FROM (SELECT auth.uid())
     AND NOT private.is_platform_admin()
     AND NOT private.is_company_admin(v_company_id)
     AND NOT private.has_company_permission(v_company_id,'settings','manage_users')
     AND NOT private.has_company_permission(v_company_id,'users','view') THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'Not allowed to inspect another user branches';
  END IF;

  RETURN QUERY
  SELECT b.id, b.code, b.name, b.name_ar, ub.access_level,
         ub.is_default, b.is_headquarters, b.currency_code
  FROM public.user_branches ub
  JOIN public.company_branches b ON b.id = ub.branch_id
  WHERE ub.user_id = p_user_id
    AND ub.company_id = v_company_id
    AND b.company_id = v_company_id
    AND COALESCE(b.is_active, false)
  ORDER BY ub.is_default DESC, b.is_headquarters DESC, b.name;
END;
$rbac$;
REVOKE ALL ON FUNCTION public.get_user_branches(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_user_branches(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.switch_user_branch(p_user_id uuid, p_branch_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_company_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL
     OR (p_user_id IS DISTINCT FROM (SELECT auth.uid())
         AND NOT private.is_platform_admin()) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'Cannot switch another user branch';
  END IF;

  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id = p_user_id AND COALESCE(up.is_active, false);

  IF NOT FOUND OR NOT EXISTS (
    SELECT 1
    FROM public.user_branches ub
    JOIN public.company_branches b
      ON b.id = ub.branch_id AND b.company_id = ub.company_id
    WHERE ub.user_id = p_user_id
      AND ub.company_id = v_company_id
      AND ub.branch_id = p_branch_id
      AND b.is_active
  ) THEN
    RETURN false;
  END IF;

  UPDATE public.user_profiles
  SET current_branch_id = p_branch_id, updated_at = now()
  WHERE id = p_user_id AND company_id = v_company_id;
  RETURN FOUND;
END;
$rbac$;
REVOKE ALL ON FUNCTION public.switch_user_branch(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.switch_user_branch(uuid,uuid) TO authenticated;



CREATE OR REPLACE FUNCTION public.save_company_role_v1(
  p_role_id uuid,
  p_name text,
  p_name_ar text,
  p_description text,
  p_permission_ids uuid[]
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_company_id uuid;
  v_role_id uuid;
  v_permission_count integer;
  v_requested_count integer;
  v_old_data jsonb;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Authentication required';
  END IF;

  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id=(SELECT auth.uid()) AND COALESCE(up.is_active,false);
  IF NOT FOUND OR NOT (
    private.has_company_permission(v_company_id,'settings','manage_roles')
    OR private.has_company_permission(v_company_id,'roles',CASE WHEN p_role_id IS NULL THEN 'create' ELSE 'update' END)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Role management permission required';
  END IF;

  IF NULLIF(btrim(COALESCE(p_name,'')),'') IS NULL
     OR NULLIF(btrim(COALESCE(p_name_ar,'')),'') IS NULL
     OR lower(btrim(p_name)) IN ('admin','super_admin') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Role name is invalid or reserved';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.roles r
    WHERE r.company_id=v_company_id
      AND lower(btrim(r.name))=lower(btrim(p_name))
      AND (p_role_id IS NULL OR r.id<>p_role_id)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='Role name already exists in this company';
  END IF;

  SELECT count(DISTINCT x) INTO v_requested_count
  FROM unnest(COALESCE(p_permission_ids, ARRAY[]::uuid[])) AS x;
  SELECT count(*) INTO v_permission_count
  FROM public.permissions p
  WHERE p.id = ANY(COALESCE(p_permission_ids, ARRAY[]::uuid[]))
    AND COALESCE(p.is_active,false)
    AND p.name <> 'system.owner';
  IF v_permission_count <> v_requested_count THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='One or more permissions are missing or inactive';
  END IF;

  IF NOT private.is_company_admin(v_company_id) AND EXISTS (
    SELECT 1 FROM public.permissions p
    WHERE p.id=ANY(COALESCE(p_permission_ids,ARRAY[]::uuid[]))
      AND NOT private.has_company_permission(v_company_id,p.module,p.action)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='A role manager cannot delegate permissions they do not possess';
  END IF;

  IF p_role_id IS NOT NULL THEN
    SELECT jsonb_build_object(
      'role', to_jsonb(r),
      'permission_ids', COALESCE((
        SELECT jsonb_agg(rp.permission_id ORDER BY rp.permission_id)
        FROM public.role_permissions rp WHERE rp.role_id=r.id
      ), '[]'::jsonb)
    ) INTO v_old_data
    FROM public.roles r
    WHERE r.id=p_role_id AND r.company_id=v_company_id;
  END IF;

  IF p_role_id IS NULL THEN
    INSERT INTO public.roles(company_id,name,name_ar,description,is_system,is_super_admin,is_active,created_at,updated_at)
    VALUES(v_company_id,btrim(p_name),btrim(p_name_ar),p_description,false,false,true,now(),now())
    RETURNING id INTO v_role_id;
  ELSE
    UPDATE public.roles
    SET name=btrim(p_name),name_ar=btrim(p_name_ar),description=p_description,updated_at=now()
    WHERE id=p_role_id AND company_id=v_company_id
      AND NOT COALESCE(is_system,false) AND NOT COALESCE(is_super_admin,false)
    RETURNING id INTO v_role_id;
    IF v_role_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Role does not exist or is protected';
    END IF;
  END IF;

  DELETE FROM public.role_permissions WHERE role_id=v_role_id;
  INSERT INTO public.role_permissions(role_id,permission_id)
  SELECT v_role_id, x
  FROM unnest(COALESCE(p_permission_ids, ARRAY[]::uuid[])) AS x
  ON CONFLICT(role_id,permission_id) DO NOTHING;

  INSERT INTO public.audit_logs(
    company_id,table_name,record_id,action,old_data,new_data,changed_by,changed_at,data
  ) VALUES (
    v_company_id,'roles',v_role_id::text,
    CASE WHEN p_role_id IS NULL THEN 'INSERT' ELSE 'UPDATE' END,
    v_old_data,
    jsonb_build_object(
      'role', (SELECT to_jsonb(r) FROM public.roles r WHERE r.id=v_role_id),
      'permission_ids', COALESCE((
        SELECT jsonb_agg(rp.permission_id ORDER BY rp.permission_id)
        FROM public.role_permissions rp WHERE rp.role_id=v_role_id
      ), '[]'::jsonb)
    ),
    (SELECT auth.uid()),now(),jsonb_build_object('source','save_company_role_v1')
  );

  RETURN v_role_id;
END;
$rbac$;
REVOKE ALL ON FUNCTION public.save_company_role_v1(uuid,text,text,text,uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_company_role_v1(uuid,text,text,text,uuid[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.delete_company_role_v1(p_role_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_company_id uuid;
  v_old_data jsonb;
BEGIN
  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id=(SELECT auth.uid()) AND COALESCE(up.is_active,false);
  IF NOT FOUND OR NOT (
    private.has_company_permission(v_company_id,'settings','manage_roles')
    OR private.has_company_permission(v_company_id,'roles','delete')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Role management permission required';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.roles r
    WHERE r.id=p_role_id AND r.company_id=v_company_id
      AND NOT COALESCE(r.is_system,false)
      AND NOT COALESCE(r.is_super_admin,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Role does not exist or is protected';
  END IF;

  SELECT jsonb_build_object(
    'role', to_jsonb(r),
    'permission_ids', COALESCE((
      SELECT jsonb_agg(rp.permission_id ORDER BY rp.permission_id)
      FROM public.role_permissions rp WHERE rp.role_id=r.id
    ), '[]'::jsonb)
  ) INTO v_old_data
  FROM public.roles r WHERE r.id=p_role_id AND r.company_id=v_company_id;

  IF EXISTS (SELECT 1 FROM public.user_profiles up WHERE up.role_id=p_role_id) THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='Role is assigned to users; reassign those users before deleting it';
  END IF;

  DELETE FROM public.role_permissions WHERE role_id=p_role_id;
  DELETE FROM public.roles WHERE id=p_role_id AND company_id=v_company_id;

  INSERT INTO public.audit_logs(
    company_id,table_name,record_id,action,old_data,new_data,changed_by,changed_at,data
  ) VALUES (
    v_company_id,'roles',p_role_id::text,'DELETE',v_old_data,NULL,
    (SELECT auth.uid()),now(),jsonb_build_object('source','delete_company_role_v1')
  );
  RETURN FOUND;
END;
$rbac$;
REVOKE ALL ON FUNCTION public.delete_company_role_v1(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_company_role_v1(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.assign_company_user_role_v1(
  p_user_id uuid, p_role_id uuid
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_company_id uuid;
  v_role_name text;
  v_old_data jsonb;
BEGIN
  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id=(SELECT auth.uid()) AND COALESCE(up.is_active,false);
  IF NOT FOUND OR NOT (
    private.has_company_permission(v_company_id,'settings','manage_users')
    OR private.has_company_permission(v_company_id,'users','update')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='User management permission required';
  END IF;

  IF p_user_id=(SELECT auth.uid()) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Administrators cannot change their own role';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=p_user_id AND up.company_id=v_company_id AND COALESCE(up.is_active,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Target user is not active in this company';
  END IF;

  SELECT r.name INTO v_role_name
  FROM public.roles r
  WHERE r.id=p_role_id AND r.company_id=v_company_id
    AND COALESCE(r.is_active,false)
    AND NOT COALESCE(r.is_super_admin,false)
    AND lower(btrim(r.name))<>'admin';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Role is unavailable for assignment';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.user_profiles target
    JOIN public.companies c ON c.id=target.company_id
    WHERE target.id=p_user_id
      AND (c.owner_id=target.id OR lower(COALESCE(target.user_type,''))='admin')
  ) AND NOT private.is_company_admin(v_company_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='Delegated managers cannot change the company principal role';
  END IF;

  IF NOT private.is_company_admin(v_company_id) AND EXISTS (
    SELECT 1 FROM public.role_permissions rp
    JOIN public.permissions p ON p.id=rp.permission_id
    WHERE rp.role_id=p_role_id
      AND NOT private.has_company_permission(v_company_id,p.module,p.action)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='A user manager cannot assign a role with permissions they do not possess';
  END IF;

  SELECT to_jsonb(up) INTO v_old_data
  FROM public.user_profiles up WHERE up.id=p_user_id;

  UPDATE public.user_profiles
  SET role_id=p_role_id, role=v_role_name, updated_at=now()
  WHERE id=p_user_id AND company_id=v_company_id;

  IF FOUND THEN
    INSERT INTO public.audit_logs(
      company_id,table_name,record_id,action,old_data,new_data,changed_by,changed_at,data
    ) VALUES (
      v_company_id,'user_profiles',p_user_id::text,'UPDATE',v_old_data,
      (SELECT to_jsonb(up) FROM public.user_profiles up WHERE up.id=p_user_id),
      (SELECT auth.uid()),now(),
      jsonb_build_object('source','assign_company_user_role_v1','assigned_role_id',p_role_id)
    );
    RETURN true;
  END IF;
  RETURN false;
END;
$rbac$;
REVOKE ALL ON FUNCTION public.assign_company_user_role_v1(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assign_company_user_role_v1(uuid,uuid) TO authenticated;



-- Branch membership is a separate scope boundary from module permissions.
DROP POLICY IF EXISTS "Company admins can manage branches" ON public.company_branches;
DROP POLICY IF EXISTS "Company users can view branches" ON public.company_branches;
DROP POLICY IF EXISTS "Users can delete company branches" ON public.company_branches;
DROP POLICY IF EXISTS "Users can insert company branches" ON public.company_branches;
DROP POLICY IF EXISTS "Users can update company branches" ON public.company_branches;
DROP POLICY IF EXISTS "Users can view company branches" ON public.company_branches;
DROP POLICY IF EXISTS "company_branches_authenticated_select" ON public.company_branches;
DROP POLICY IF EXISTS "company_branches_authenticated_write" ON public.company_branches;

CREATE POLICY "rbac_company_members_read_branches"
ON public.company_branches FOR SELECT TO authenticated
USING (
  private.is_platform_admin()
  OR EXISTS (
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=(SELECT auth.uid())
      AND up.company_id=company_branches.company_id
      AND COALESCE(up.is_active,false)
  )
);
CREATE POLICY "rbac_company_admin_insert_branches"
ON public.company_branches FOR INSERT TO authenticated
WITH CHECK (
  private.is_company_admin(company_id)
  OR private.has_company_permission(company_id,'settings','manage_company')
  OR private.has_company_permission(company_id,'branches','create')
);
CREATE POLICY "rbac_company_admin_update_branches"
ON public.company_branches FOR UPDATE TO authenticated
USING (
  private.is_company_admin(company_id)
  OR private.has_company_permission(company_id,'settings','manage_company')
  OR private.has_company_permission(company_id,'branches','update')
)
WITH CHECK (
  private.is_company_admin(company_id)
  OR private.has_company_permission(company_id,'settings','manage_company')
  OR private.has_company_permission(company_id,'branches','update')
);
CREATE POLICY "rbac_company_admin_delete_branches"
ON public.company_branches FOR DELETE TO authenticated
USING (
  private.is_company_admin(company_id)
  OR private.has_company_permission(company_id,'settings','manage_company')
  OR private.has_company_permission(company_id,'branches','delete')
);

DROP POLICY IF EXISTS "Company owners can manage branches" ON public.user_branches;
DROP POLICY IF EXISTS "Users can view their branches" ON public.user_branches;
CREATE POLICY "rbac_users_read_assigned_branches"
ON public.user_branches FOR SELECT TO authenticated
USING (
  user_id=(SELECT auth.uid())
  OR private.is_platform_admin()
  OR private.has_company_permission(company_id,'settings','manage_users')
  OR private.has_company_permission(company_id,'users','view')
);
CREATE POLICY "rbac_company_admin_insert_user_branches"
ON public.user_branches FOR INSERT TO authenticated
WITH CHECK (
  private.is_company_admin(company_id)
  OR private.has_company_permission(company_id,'settings','manage_users')
  OR private.has_company_permission(company_id,'users','create')
);
CREATE POLICY "rbac_company_admin_update_user_branches"
ON public.user_branches FOR UPDATE TO authenticated
USING (
  private.is_company_admin(company_id)
  OR private.has_company_permission(company_id,'settings','manage_users')
  OR private.has_company_permission(company_id,'users','update')
)
WITH CHECK (
  private.is_company_admin(company_id)
  OR private.has_company_permission(company_id,'settings','manage_users')
  OR private.has_company_permission(company_id,'users','update')
);
CREATE POLICY "rbac_company_admin_delete_user_branches"
ON public.user_branches FOR DELETE TO authenticated
USING (
  private.is_company_admin(company_id)
  OR private.has_company_permission(company_id,'settings','manage_users')
  OR private.has_company_permission(company_id,'users','update')
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_user_branches_single_default
ON public.user_branches(user_id) WHERE is_default = true;

CREATE OR REPLACE FUNCTION private.guard_user_branch_assignment()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $rbac$
DECLARE
  v_profile_company uuid;
  v_branch_company uuid;
BEGIN
  IF current_user IN ('postgres','supabase_admin')
     OR current_setting('request.jwt.claim.role',true)='service_role'
     OR private.is_platform_admin() THEN
    RETURN NEW;
  END IF;

  SELECT up.company_id INTO v_profile_company
  FROM public.user_profiles up
  WHERE up.id=NEW.user_id AND COALESCE(up.is_active,false);

  SELECT b.company_id INTO v_branch_company
  FROM public.company_branches b
  WHERE b.id=NEW.branch_id AND COALESCE(b.is_active,false);

  IF NOT FOUND OR v_profile_company IS NULL
     OR v_branch_company IS DISTINCT FROM v_profile_company
     OR NEW.company_id IS DISTINCT FROM v_profile_company THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='ربط الفرع مرفوض: المستخدم والفرع يجب أن ينتميا إلى الشركة نفسها وأن يكونا نشطين';
  END IF;

  IF lower(COALESCE(NEW.access_level,'')) NOT IN ('read','write','admin') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Branch access level is invalid';
  END IF;

  IF lower(NEW.access_level)='admin'
     AND NOT private.is_company_admin(NEW.company_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='Branch administrator access can only be granted by the company principal';
  END IF;

  NEW.assigned_by := (SELECT auth.uid());
  NEW.updated_at := now();

  IF COALESCE(NEW.is_default,false) THEN
    UPDATE public.user_branches
    SET is_default=false,updated_at=now()
    WHERE user_id=NEW.user_id
      AND branch_id IS DISTINCT FROM NEW.branch_id
      AND is_default=true;
  END IF;
  RETURN NEW;
END;
$rbac$;

DROP TRIGGER IF EXISTS trg_guard_user_branch_assignment ON public.user_branches;
CREATE TRIGGER trg_guard_user_branch_assignment
BEFORE INSERT OR UPDATE ON public.user_branches
FOR EACH ROW EXECUTE FUNCTION private.guard_user_branch_assignment();



CREATE OR REPLACE FUNCTION public.add_company_user(
  p_email text,
  p_full_name text DEFAULT NULL,
  p_role_id uuid DEFAULT NULL,
  p_role_name text DEFAULT NULL,
  p_branch_ids uuid[] DEFAULT NULL,
  p_send_invitation boolean DEFAULT true
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','auth'
AS $rbac$
DECLARE
  v_user_id uuid;
  v_company_id uuid;
  v_user_role_id uuid;
  v_user_role_name text;
  v_name text;
  v_email text := lower(btrim(COALESCE(p_email,'')));
  v_branch_count integer;
  v_valid_branch_count integer;
BEGIN
  IF (SELECT auth.uid()) IS NULL OR v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='A valid email and authenticated session are required';
  END IF;

  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id=(SELECT auth.uid()) AND COALESCE(up.is_active,false);
  IF NOT FOUND OR NOT (
    private.has_company_permission(v_company_id,'settings','manage_users')
    OR private.has_company_permission(v_company_id,'users','create')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='User management permission required';
  END IF;

  IF EXISTS (SELECT 1 FROM auth.users u WHERE lower(u.email)=v_email) THEN
    RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='البريد الإلكتروني مستخدم بالفعل';
  END IF;

  IF p_role_id IS NOT NULL THEN
    SELECT r.id,r.name INTO v_user_role_id,v_user_role_name
    FROM public.roles r
    WHERE r.id=p_role_id AND r.company_id=v_company_id
      AND COALESCE(r.is_active,false)
      AND NOT COALESCE(r.is_super_admin,false)
      AND lower(btrim(r.name))<>'admin';
    IF NOT FOUND THEN
      RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='الدور غير صالح أو محمي أو لا يخص هذه الشركة';
    END IF;
  ELSIF NULLIF(btrim(COALESCE(p_role_name,'')),'') IS NOT NULL THEN
    SELECT r.id,r.name INTO v_user_role_id,v_user_role_name
    FROM public.roles r
    WHERE r.company_id=v_company_id
      AND lower(btrim(r.name))=lower(btrim(p_role_name))
      AND COALESCE(r.is_active,false)
      AND lower(btrim(r.name))<>'admin'
    LIMIT 1;
    IF NOT FOUND THEN
      RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب اختيار دور موجود ومعتمد للشركة';
    END IF;
  ELSE
    SELECT r.id,r.name INTO v_user_role_id,v_user_role_name
    FROM public.roles r
    WHERE r.company_id=v_company_id
      AND lower(btrim(r.name))='viewer'
      AND COALESCE(r.is_active,false)
    ORDER BY r.is_system DESC
    LIMIT 1;
    IF NOT FOUND THEN
      RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='دور المشاهدة الافتراضي غير موجود';
    END IF;
  END IF;

  IF NOT private.is_company_admin(v_company_id) AND EXISTS (
    SELECT 1 FROM public.role_permissions rp
    JOIN public.permissions p ON p.id=rp.permission_id
    WHERE rp.role_id=v_user_role_id
      AND NOT private.has_company_permission(v_company_id,p.module,p.action)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='A user manager cannot assign a role with permissions they do not possess';
  END IF;

  IF p_branch_ids IS NOT NULL AND cardinality(p_branch_ids)>0 THEN
    SELECT count(DISTINCT x) INTO v_branch_count
    FROM unnest(p_branch_ids) AS x;
    SELECT count(*) INTO v_valid_branch_count
    FROM public.company_branches b
    WHERE b.id=ANY(p_branch_ids)
      AND b.company_id=v_company_id
      AND COALESCE(b.is_active,false);
    IF v_branch_count<>cardinality(p_branch_ids)
       OR v_valid_branch_count<>v_branch_count THEN
      RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='الفروع المحددة مكررة أو لا تتبع الشركة';
    END IF;
  END IF;

  v_name := COALESCE(NULLIF(btrim(p_full_name),''),split_part(v_email,'@',1));

  INSERT INTO auth.users(email,raw_user_meta_data,email_confirmed_at,confirmed_at)
  VALUES(v_email,jsonb_build_object('full_name',v_name,'role',v_user_role_name),NULL,NULL)
  RETURNING id INTO v_user_id;

  INSERT INTO public.user_profiles(
    id,company_id,email,full_name,role,role_id,user_type,is_active,is_verified
  ) VALUES (
    v_user_id,v_company_id,v_email,v_name,v_user_role_name,
    v_user_role_id,'user',true,false
  )
  ON CONFLICT (id) DO UPDATE SET
    company_id=EXCLUDED.company_id,
    email=EXCLUDED.email,
    full_name=EXCLUDED.full_name,
    role=EXCLUDED.role,
    role_id=EXCLUDED.role_id,
    user_type='user',
    is_active=true,
    is_verified=false,
    updated_at=now();

  IF p_branch_ids IS NOT NULL AND cardinality(p_branch_ids)>0 THEN
    INSERT INTO public.user_branches(user_id,branch_id,company_id,is_default,access_level,assigned_by)
    SELECT v_user_id,x,v_company_id,(ord=1),'write',(SELECT auth.uid())
    FROM unnest(p_branch_ids) WITH ORDINALITY AS b(x,ord);
  ELSE
    INSERT INTO public.user_branches(user_id,branch_id,company_id,is_default,access_level,assigned_by)
    SELECT v_user_id,b.id,v_company_id,true,'write',(SELECT auth.uid())
    FROM public.company_branches b
    WHERE b.company_id=v_company_id AND b.is_headquarters=true AND b.is_active=true
    LIMIT 1;
  END IF;

  INSERT INTO public.audit_logs(
    company_id,table_name,record_id,action,old_data,new_data,changed_by,changed_at,data
  ) VALUES (
    v_company_id,'user_profiles',v_user_id::text,'INSERT',NULL,
    jsonb_build_object('email',v_email,'full_name',v_name,'role_id',v_user_role_id,
      'branch_ids',COALESCE(to_jsonb(p_branch_ids),'[]'::jsonb),'invitation_requested',p_send_invitation),
    (SELECT auth.uid()),now(),jsonb_build_object('source','add_company_user')
  );

  RETURN v_user_id;
END;
$rbac$;
REVOKE ALL ON FUNCTION public.add_company_user(text,text,uuid,text,uuid[],boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.add_company_user(text,text,uuid,text,uuid[],boolean) TO authenticated;
-- Employee invitations are handled by the authenticated Edge Function, never by direct Auth table writes.
REVOKE ALL ON FUNCTION public.add_company_user(text,text,uuid,text,uuid[],boolean) FROM PUBLIC, anon, authenticated;



CREATE OR REPLACE FUNCTION public.get_cash_differences_stats(
  p_company_id uuid, p_start_date date DEFAULT NULL, p_end_date date DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_positive numeric:=0;
  v_negative numeric:=0;
  v_count integer:=0;
BEGIN
  IF (SELECT auth.uid()) IS NULL
     OR NOT (
       private.has_company_permission(p_company_id,'pos','reports')
       OR private.has_company_permission(p_company_id,'reports','view')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='POS/report viewing permission required';
  END IF;

  SELECT COALESCE(sum(CASE WHEN ps.cash_difference>0 THEN ps.cash_difference ELSE 0 END),0),
         COALESCE(sum(CASE WHEN ps.cash_difference<0 THEN abs(ps.cash_difference) ELSE 0 END),0),
         count(*)
  INTO v_positive,v_negative,v_count
  FROM public.pos_sessions ps
  WHERE ps.company_id=p_company_id
    AND (p_start_date IS NULL OR ps.created_at::date>=p_start_date)
    AND (p_end_date IS NULL OR ps.created_at::date<=p_end_date);

  RETURN jsonb_build_object(
    'total_count',v_count,'total_positive',v_positive,
    'total_negative',v_negative,'net_difference',v_positive-v_negative,
    'start_date',COALESCE(p_start_date::text,'all'),
    'end_date',COALESCE(p_end_date::text,'all')
  );
END;
$rbac$;
REVOKE ALL ON FUNCTION public.get_cash_differences_stats(uuid,date,date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_cash_differences_stats(uuid,date,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_period_summary(p_company_id uuid,p_period_id uuid)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_revenue numeric:=0;
  v_expenses numeric:=0;
  v_entries integer:=0;
  v_invoices integer:=0;
BEGIN
  IF (SELECT auth.uid()) IS NULL
     OR NOT private.has_company_permission(p_company_id,'reports','view') THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Report viewing permission required';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.fiscal_periods fp
    WHERE fp.id=p_period_id AND fp.company_id=p_company_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Fiscal period does not belong to this company';
  END IF;

  SELECT COALESCE(sum(jd.credit),0) INTO v_revenue
  FROM public.journal_entries je
  JOIN public.journal_details jd ON jd.entry_id=je.id
  JOIN public.chart_of_accounts ca ON ca.id=jd.account_id
  WHERE je.company_id=p_company_id AND je.period_id=p_period_id
    AND je.is_posted AND NOT COALESCE(je.is_deleted,false) AND ca.type='revenue';

  SELECT COALESCE(sum(jd.debit),0) INTO v_expenses
  FROM public.journal_entries je
  JOIN public.journal_details jd ON jd.entry_id=je.id
  JOIN public.chart_of_accounts ca ON ca.id=jd.account_id
  WHERE je.company_id=p_company_id AND je.period_id=p_period_id
    AND je.is_posted AND NOT COALESCE(je.is_deleted,false) AND ca.type='expense';

  SELECT count(*) INTO v_entries
  FROM public.journal_entries je
  WHERE je.company_id=p_company_id AND je.period_id=p_period_id
    AND je.is_posted AND NOT COALESCE(je.is_deleted,false);

  SELECT count(*) INTO v_invoices
  FROM public.journal_entries je
  WHERE je.company_id=p_company_id AND je.period_id=p_period_id
    AND je.is_posted AND NOT COALESCE(je.is_deleted,false)
    AND je.entry_type IN ('SALES','PURCHASE');

  RETURN json_build_object(
    'totalRevenue',v_revenue,'totalExpenses',v_expenses,
    'netIncome',v_revenue-v_expenses,
    'entriesCount',v_entries,'invoicesCount',v_invoices
  );
END;
$rbac$;
REVOKE ALL ON FUNCTION public.get_period_summary(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_period_summary(uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_product_branch_stock(p_product_id uuid,p_branch_id uuid)
RETURNS numeric
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_company_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Authentication required';
  END IF;
  SELECT p.company_id INTO v_company_id
  FROM public.products p
  WHERE p.id=p_product_id;
  IF NOT FOUND OR NOT EXISTS (
    SELECT 1 FROM public.company_branches b
    WHERE b.id=p_branch_id AND b.company_id=v_company_id AND b.is_active
  ) OR NOT private.can_access_branch(v_company_id,p_branch_id)
    OR NOT (
      private.has_company_permission(v_company_id,'inventory','view')
      OR private.has_company_permission(v_company_id,'products','view')
    ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Product or branch is outside the permitted scope';
  END IF;

  RETURN COALESCE((
    SELECT bi.quantity FROM public.branch_inventory bi
    WHERE bi.product_id=p_product_id AND bi.branch_id=p_branch_id
  ),0);
END;
$rbac$;
REVOKE ALL ON FUNCTION public.get_product_branch_stock(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_product_branch_stock(uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_current_company_settings()
RETURNS TABLE(
  id uuid,company_name text,tax_number text,vat_number text,address text,phone text,
  email text,website text,base_currency_code text,base_currency_name text,
  base_currency_symbol text,fiscal_year_start date,language text,timezone text,
  country text,vat_rate numeric,invoice_prefix text,quote_prefix text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_company_id uuid;
BEGIN
  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id=(SELECT auth.uid()) AND COALESCE(up.is_active,false);
  IF NOT FOUND OR NOT private.has_company_permission(v_company_id,'settings','view') THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Company settings view permission required';
  END IF;

  RETURN QUERY
  SELECT cs.id,cs.company_name,cs.tax_number,cs.vat_number,cs.address,cs.phone,
    cs.email,cs.website,c.code,c.name_ar,c.symbol,NULLIF(cs.fiscal_year_start,'')::date,
    cs.language,cs.timezone,cs.country,cs.vat_rate,cs.invoice_prefix,cs.quote_prefix
  FROM public.company_settings cs
  LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
  WHERE cs.company_id=v_company_id;
END;
$rbac$;
REVOKE ALL ON FUNCTION public.get_current_company_settings() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_current_company_settings() TO authenticated;

CREATE OR REPLACE FUNCTION public.update_company_settings(
  p_company_name text,p_tax_number text,p_vat_number text,p_address text,
  p_phone text,p_email text,p_website text,p_base_currency_code text,
  p_language text,p_country text,p_vat_rate numeric
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_company_id uuid;
  v_currency_id uuid;
BEGIN
  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id=(SELECT auth.uid()) AND COALESCE(up.is_active,false);
  IF NOT FOUND OR NOT (
    private.has_company_permission(v_company_id,'settings','update')
    OR private.has_company_permission(v_company_id,'settings','manage_company')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Company settings update permission required';
  END IF;

  SELECT c.id INTO v_currency_id
  FROM public.currencies c
  WHERE c.code=p_base_currency_code AND COALESCE(c.is_active,true);
  IF v_currency_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Base currency is invalid';
  END IF;

  INSERT INTO public.company_settings(
    company_id,company_name,tax_number,vat_number,address,phone,email,website,
    base_currency_id,language,country,vat_rate,updated_at,created_at
  ) VALUES (
    v_company_id,p_company_name,p_tax_number,p_vat_number,p_address,p_phone,
    p_email,p_website,v_currency_id,p_language,p_country,p_vat_rate,now(),now()
  )
  ON CONFLICT(company_id) DO UPDATE SET
    company_name=EXCLUDED.company_name,tax_number=EXCLUDED.tax_number,
    vat_number=EXCLUDED.vat_number,address=EXCLUDED.address,phone=EXCLUDED.phone,
    email=EXCLUDED.email,website=EXCLUDED.website,base_currency_id=EXCLUDED.base_currency_id,
    language=EXCLUDED.language,country=EXCLUDED.country,vat_rate=EXCLUDED.vat_rate,
    updated_at=now();
  RETURN true;
END;
$rbac$;
REVOKE ALL ON FUNCTION public.update_company_settings(text,text,text,text,text,text,text,text,text,text,numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_company_settings(text,text,text,text,text,text,text,text,text,text,numeric) TO authenticated;

-- Restrict SECURITY DEFINER stock mutation and trigger helpers from anonymous/direct API use.
REVOKE ALL ON FUNCTION public.add_product_opening_stock_atomic_v1(uuid,uuid,uuid,numeric,numeric,uuid,uuid,uuid,text,date,date,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.add_product_opening_stock_atomic_v1(uuid,uuid,uuid,numeric,numeric,uuid,uuid,uuid,text,date,date,text) TO authenticated;
REVOKE ALL ON FUNCTION public.apply_stock_adjustment_delta_atomic_v1(uuid,uuid,uuid,numeric,uuid,uuid,text,numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.apply_stock_adjustment_delta_atomic_v1(uuid,uuid,uuid,numeric,uuid,uuid,text,numeric) TO authenticated;
REVOKE ALL ON FUNCTION public.create_stock_adjustment_atomic_v1(uuid,uuid,uuid,numeric,uuid,uuid,text,numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_stock_adjustment_atomic_v1(uuid,uuid,uuid,numeric,uuid,uuid,text,numeric) TO authenticated;

-- Trigger-only SECURITY DEFINER functions are never public RPC endpoints.
REVOKE ALL ON FUNCTION public.assign_purchase_stock_batch_v1() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.audit_trigger_function() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.capture_financial_document_revision() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.geoip_country_from_ip(inet) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.log_audit_event() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.provision_user_defaults_trg() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.rls_auto_enable() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_company_owner_profile_role() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_account_balance(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_auth_user_to_profile() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_cash_box_balance(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_cash_box_balance_v2(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_new_auth_user() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_stock_movement_apply() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.update_account_ledger() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.validate_user_profile() FROM PUBLIC, anon, authenticated;

-- Disable legacy SECURITY DEFINER entry points with no caller/tenant checks.
REVOKE ALL ON FUNCTION public.convert_company_balances(uuid,numeric) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_pos_transaction_full(uuid,uuid,uuid,uuid,jsonb,text,numeric,numeric,uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.transfer_stock_between_branches(uuid,uuid,uuid,numeric,uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.post_journal_entry_v2(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.next_journal_entry_number(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_user_by_email(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_user_full_name(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_company_owner_direct(uuid,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.run_login_anomaly_scan(integer,integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.run_login_anomaly_scan(integer,integer,integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.check_expiring_products_and_notify() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_chart_of_accounts(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_default_chart_of_accounts(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_default_company_entities(uuid,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.assert_company_branch_write_access(uuid,uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assert_company_branch_write_access(uuid,uuid,uuid) TO authenticated;



CREATE OR REPLACE FUNCTION public.auto_assign_admin_permissions()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $rbac$
BEGIN
  IF lower(btrim(NEW.name))='admin' AND COALESCE(NEW.is_active,true) THEN
    INSERT INTO public.role_permissions(role_id,permission_id)
    SELECT NEW.id,p.id
    FROM public.permissions p
    WHERE COALESCE(p.is_active,true)
      AND p.name <> 'system.owner'
    ON CONFLICT(role_id,permission_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$rbac$;
REVOKE ALL ON FUNCTION public.auto_assign_admin_permissions() FROM PUBLIC, anon, authenticated;

-- Remove the platform-only capability from all company roles, including
-- existing admin roles created before the platform/company split.
DELETE FROM public.role_permissions rp
USING public.roles r, public.permissions p
WHERE rp.role_id=r.id
  AND rp.permission_id=p.id
  AND r.company_id IS NOT NULL
  AND p.name='system.owner';



CREATE OR REPLACE FUNCTION public.ensure_company_admin_role(p_company_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public'
SET row_security TO 'off'
AS $rbac$
DECLARE
  v_role_id uuid;
  v_expected integer;
  v_actual integer;
BEGIN
  IF p_company_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.companies c WHERE c.id=p_company_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Company does not exist';
  END IF;

  SELECT r.id INTO v_role_id
  FROM public.roles r
  WHERE r.company_id=p_company_id
    AND lower(btrim(r.name))='admin'
    AND COALESCE(r.is_system,false)
    AND COALESCE(r.is_active,false)
    AND NOT COALESCE(r.is_super_admin,false)
  ORDER BY r.priority DESC,r.created_at ASC
  LIMIT 1;

  IF v_role_id IS NULL THEN
    INSERT INTO public.roles(
      company_id,name,name_ar,description,is_system,is_super_admin,is_active,priority
    ) VALUES (
      p_company_id,'admin','مدير الشركة',
      'مدير الشركة بصلاحيات الشركة فقط',true,false,true,100
    ) RETURNING id INTO v_role_id;
  END IF;

  INSERT INTO public.role_permissions(role_id,permission_id)
  SELECT v_role_id,p.id
  FROM public.permissions p
  WHERE COALESCE(p.is_active,true)
    AND p.name <> 'system.owner'
  ON CONFLICT(role_id,permission_id) DO NOTHING;

  SELECT count(*) INTO v_expected
  FROM public.permissions p
  WHERE COALESCE(p.is_active,true) AND p.name <> 'system.owner';
  SELECT count(*) INTO v_actual
  FROM public.role_permissions rp
  JOIN public.permissions p ON p.id=rp.permission_id
  WHERE rp.role_id=v_role_id
    AND COALESCE(p.is_active,true)
    AND p.name <> 'system.owner';

  IF v_actual<>v_expected THEN
    RAISE EXCEPTION 'Company admin role % has % permissions, expected %',
      v_role_id,v_actual,v_expected;
  END IF;

  RETURN v_role_id;
END;
$rbac$;
REVOKE ALL ON FUNCTION public.ensure_company_admin_role(uuid) FROM PUBLIC, anon, authenticated;



-- Pin trusted SECURITY DEFINER search paths; never inherit caller-controlled schemas.
ALTER FUNCTION public.create_company_with_owner(text,text,text)
  SET search_path TO pg_catalog,public,auth;
ALTER FUNCTION public.add_company_user(text,text,uuid,text,uuid[],boolean)
  SET search_path TO pg_catalog,public,auth;
ALTER FUNCTION public.create_default_company_entities(uuid,uuid)
  SET search_path TO pg_catalog,public;
ALTER FUNCTION public.auto_assign_admin_permissions()
  SET search_path TO pg_catalog,public;


CREATE OR REPLACE FUNCTION public.sync_company_owner_roles()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO pg_catalog,public,auth
SET row_security TO off
AS $rbac$
DECLARE
  v_email text;
  v_full_name text;
  v_email_verified boolean;
  v_admin_role_id uuid;
BEGIN
  IF NEW.owner_id IS NULL THEN
    RETURN NEW;
  END IF;

  IF EXISTS (
    SELECT 1 FROM private.platform_admins pa
    WHERE pa.user_id=NEW.owner_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='The platform identity cannot be assigned as a company administrator';
  END IF;

  SELECT u.email,u.raw_user_meta_data->>'full_name',u.email_confirmed_at IS NOT NULL
  INTO v_email,v_full_name,v_email_verified
  FROM auth.users u
  WHERE u.id=NEW.owner_id;

  IF v_email IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='Company principal must be an existing authenticated user';
  END IF;

  SELECT r.id INTO v_admin_role_id
  FROM public.roles r
  WHERE r.company_id=NEW.id
    AND lower(btrim(r.name))='admin'
    AND COALESCE(r.is_system,false)
    AND NOT COALESCE(r.is_super_admin,false)
    AND COALESCE(r.is_active,false)
  ORDER BY r.priority DESC,r.created_at ASC
  LIMIT 1;

  IF v_admin_role_id IS NULL THEN
    INSERT INTO public.roles(
      company_id,name,name_ar,description,is_system,is_super_admin,is_active,priority
    ) VALUES (
      NEW.id,'admin','مدير الشركة',
      'مدير الشركة بصلاحيات شركته فقط',true,false,true,100
    ) RETURNING id INTO v_admin_role_id;
  END IF;

  INSERT INTO public.user_profiles(
    id,company_id,email,full_name,role,role_id,user_type,is_active,is_verified
  ) VALUES (
    NEW.owner_id,NEW.id,v_email,
    COALESCE(NULLIF(v_full_name,''),split_part(v_email,'@',1)),
    'admin',v_admin_role_id,'admin',true,COALESCE(v_email_verified,false)
  )
  ON CONFLICT(id) DO UPDATE SET
    company_id=EXCLUDED.company_id,
    email=EXCLUDED.email,
    full_name=EXCLUDED.full_name,
    role='admin',
    role_id=EXCLUDED.role_id,
    user_type='admin',
    is_active=true,
    is_verified=EXCLUDED.is_verified,
    updated_at=now();

  RETURN NEW;
END;
$rbac$;

REVOKE ALL ON FUNCTION public.sync_company_owner_roles() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_company_owner_profile_role() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_user_profile_authority() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_user_profile_insert() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_company_role() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.guard_user_branch_assignment() FROM PUBLIC, anon, authenticated;

DO $rbac$
DECLARE
  v_function record;
BEGIN
  FOR v_function IN
    SELECT p.oid::regprocedure AS signature
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public'
      AND p.prorettype IN ('trigger'::regtype,'event_trigger'::regtype)
  LOOP
    EXECUTE format(
      'REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated',
      v_function.signature
    );
  END LOOP;
END;
$rbac$;


CREATE OR REPLACE FUNCTION public.create_company_with_owner(p_company_name text, p_owner_email text DEFAULT NULL::text, p_owner_full_name text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog','public','auth'
 SET row_security TO 'off'
AS $function$
DECLARE
    v_caller_id uuid;
    v_user_id uuid;
    v_owner_email_resolved text;
    v_owner_full_name_resolved text;
    v_email_verified boolean;

    v_company_id uuid;
    v_admin_role_id uuid;
    v_permission_count integer;

    v_viewer_role_id uuid;
    v_view_audit_permission_id uuid;

    v_active_permissions integer;
BEGIN
    -- =========================================================
    -- 0) Identify caller & Platform Owner
    -- =========================================================
    v_caller_id := auth.uid();
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Authenticated company registration is required';
    END IF;
    IF private.is_platform_admin() THEN
        RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='The platform account cannot register as a company owner';
    END IF;

    -- =========================================================
    -- 1) Resolve target user
    -- =========================================================
    v_user_id := v_caller_id;

    SELECT email, raw_user_meta_data->>'full_name', email_confirmed_at IS NOT NULL
    INTO v_owner_email_resolved, v_owner_full_name_resolved, v_email_verified
    FROM auth.users
    WHERE id = v_user_id;

    IF NOT FOUND OR v_owner_email_resolved IS NULL OR NOT COALESCE(v_email_verified,false) THEN
        RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='A verified authenticated email is required to register a company';
    END IF;

    IF p_owner_email IS NOT NULL
       AND lower(btrim(p_owner_email)) <> lower(v_owner_email_resolved) THEN
        RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Owner email must match the authenticated account';
    END IF;

    IF p_owner_full_name IS NOT NULL THEN
        v_owner_full_name_resolved := p_owner_full_name;
    END IF;

    -- =========================================================
    -- 2) Company ownership constraint
    -- =========================================================
    IF EXISTS (
        SELECT 1 FROM public.user_profiles up
        WHERE up.id=v_user_id AND up.company_id IS NOT NULL
    ) THEN
        RAISE EXCEPTION USING ERRCODE='23505',
          MESSAGE='This account already belongs to a company';
    END IF;

    IF EXISTS (SELECT 1 FROM public.companies c WHERE c.owner_id = v_user_id) THEN
        RAISE EXCEPTION 'المستخدم مالك لشركة بالفعل';
    END IF;

    -- =========================================================
    -- 3) Insert company first (so defaults can read company_id)
    -- =========================================================
    INSERT INTO public.companies (
        name,
        owner_id,
        is_active
    )
    VALUES (
        TRIM(p_company_name),
        v_user_id,
        true
    )
    RETURNING id INTO v_company_id;

    -- =========================================================
    -- 4) Create default entities (HQ/WH/Period/CASH/CC)
    --    MUST happen before inserting/updating user_profiles so
    --    the user_profiles trigger can resolve official codes (B).
    -- =========================================================
    PERFORM public.create_default_company_entities(v_company_id, v_user_id);

    -- =========================================================
    -- 5) Ensure Admin role + permissions
    -- =========================================================
    v_admin_role_id := public.ensure_company_admin_role(v_company_id);

    SELECT COUNT(*)
    INTO v_permission_count
    FROM public.role_permissions rp
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE rp.role_id = v_admin_role_id
      AND COALESCE(p.is_active, true) = true;

    SELECT COUNT(*)
    INTO v_active_permissions
    FROM public.permissions
    WHERE COALESCE(is_active, true) = true
      AND name <> 'system.owner';

    IF v_permission_count = 0 OR v_permission_count <> v_active_permissions THEN
        RAISE EXCEPTION 'Admin role created without permissions for company %, role_id %, got %, expected %',
            v_company_id, v_admin_role_id, v_permission_count, v_active_permissions;
    END IF;

    -- =========================================================
    -- 6) Link user profile as admin
    --    Use UPSERT so we don't create duplicate profiles.
    -- =========================================================
    INSERT INTO public.user_profiles (
        id,
        company_id,
        role,
        user_type,
        role_id,
        is_active,
        updated_at
    )
    VALUES (
        v_user_id,
        v_company_id,
        'admin',
        'admin',
        v_admin_role_id,
        true,
        now()
    )
    ON CONFLICT (id)
    DO UPDATE SET
        company_id = EXCLUDED.company_id,
        role = EXCLUDED.role,
        user_type = EXCLUDED.user_type,
        role_id = EXCLUDED.role_id,
        is_active = EXCLUDED.is_active,
        updated_at = now();

    -- =========================================================
    -- 7) Viewer role + Audit permission
    -- =========================================================
    INSERT INTO public.roles (
        company_id,
        name,
        name_ar,
        description,
        is_system,
        is_active,
        priority
    )
    VALUES (
        v_company_id,
        'Viewer',
        'مشاهد',
        'صلاحيات القراءة فقط',
        true,
        true,
        10
    )
    ON CONFLICT (company_id, name)
    DO NOTHING;

    SELECT id
    INTO v_viewer_role_id
    FROM public.roles
    WHERE company_id = v_company_id
      AND name = 'Viewer'
    LIMIT 1;

    SELECT id
    INTO v_view_audit_permission_id
    FROM public.permissions
    WHERE module = 'settings'
      AND action = 'view_audit_logs'
    LIMIT 1;

    IF v_viewer_role_id IS NULL THEN
        RAISE EXCEPTION 'Viewer role could not be created for company %', v_company_id;
    END IF;

    IF v_view_audit_permission_id IS NULL THEN
        RAISE EXCEPTION 'Audit permission not found (settings.view_audit_logs)';
    END IF;

    INSERT INTO public.role_permissions (role_id, permission_id)
    VALUES (v_viewer_role_id, v_view_audit_permission_id)
    ON CONFLICT (role_id, permission_id)
    DO NOTHING;

    -- =========================================================
    -- 8) Audit log (best effort)
    -- =========================================================
    BEGIN
        INSERT INTO public.audit_logs (
            company_id,table_name,record_id,action,old_data,new_data,
            changed_by,changed_at,data
        ) VALUES (
            v_company_id,'companies',v_company_id::text,'INSERT',NULL,
            jsonb_build_object(
                'company_name',p_company_name,
                'owner_email',v_owner_email_resolved,
                'owner_full_name',v_owner_full_name_resolved,
                'admin_role_id',v_admin_role_id,
                'viewer_role_id',v_viewer_role_id
            ),
            v_user_id,now(),
            jsonb_build_object('source','create_company_with_owner')
        );
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    RETURN jsonb_build_object(
        'company_id', v_company_id,
        'owner_id', v_user_id,
        'admin_user_id', v_user_id,
        'admin_role_id', v_admin_role_id,
        'user_type', 'admin',
        'role', 'admin',
        'permissions_count', v_permission_count,
        'viewer_role_id', v_viewer_role_id
    );
END;
$function$
;

REVOKE ALL ON FUNCTION public.create_company_with_owner(text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_company_with_owner(text,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_pos_transaction_full_v2(p_session_id uuid, p_company_id uuid, p_branch_id uuid, p_warehouse_id uuid, p_user_id uuid, p_transaction_number text, p_items jsonb, p_payment_method text, p_discount_percent numeric, p_tax_rate numeric, p_customer_id uuid, p_customer_name text, p_period_id uuid, p_currency text, p_exchange_rate numeric, p_cash_box_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog','public'
AS $function$
DECLARE
  v_result jsonb;
  v_txn_id uuid;
  v_txn public.pos_transactions%rowtype;
  v_session public.pos_sessions%rowtype;
  v_base_currency text;
  v_receivable_account uuid;
  v_sales_account uuid;
  v_discount_account uuid;
  v_tax_account uuid;
  v_inventory_account uuid;
  v_cogs_account uuid;
  v_payment_account uuid;
  v_cash_box_account uuid;
  v_effective_cash_box uuid;
  v_base_total numeric;
  v_base_tax numeric;
  v_base_discount numeric;
  v_base_cost numeric;
  v_base_net_sales numeric;
  v_details jsonb := '[]'::jsonb;
  v_journal_result jsonb;
  v_journal_id uuid;
  v_actor uuid := auth.uid();
  v_profile record;
  v_warehouse record;
  v_customer_party_id uuid;
BEGIN
  IF v_actor IS NULL OR p_user_id IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='معرف المستخدم يجب أن يطابق جلسة المصادقة الحالية';
  END IF;

  SELECT up.company_id,up.is_active
    INTO v_profile
  FROM public.user_profiles up
  WHERE up.id=v_actor;
  IF NOT FOUND OR NOT COALESCE(v_profile.is_active,false)
     OR v_profile.company_id IS DISTINCT FROM p_company_id
     OR NOT private.has_company_permission(p_company_id,'pos','create')
     OR NOT private.can_access_branch(p_company_id,p_branch_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='لا تملك صلاحية إنشاء مبيعات POS في الشركة أو الفرع المحدد';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.company_branches b
    WHERE b.id=p_branch_id AND b.company_id=p_company_id AND b.is_active
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='فرع نقاط البيع غير صالح';
  END IF;

  SELECT w.company_id,w.branch_id,w.is_active
    INTO v_warehouse
  FROM public.warehouses w
  WHERE w.id=p_warehouse_id;
  IF NOT FOUND OR v_warehouse.company_id IS DISTINCT FROM p_company_id
     OR v_warehouse.branch_id IS DISTINCT FROM p_branch_id
     OR NOT COALESCE(v_warehouse.is_active,false) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='المخزن لا يتبع الشركة والفرع المحددين أو أنه غير نشط';
  END IF;

  SELECT * INTO v_session
  FROM public.pos_sessions ps
  WHERE ps.id=p_session_id AND ps.company_id=p_company_id
  FOR UPDATE;
  IF NOT FOUND OR v_session.cashier_id IS DISTINCT FROM v_actor
     OR v_session.branch_id IS DISTINCT FROM p_branch_id
     OR v_session.warehouse_id IS DISTINCT FROM p_warehouse_id
     OR v_session.status IS DISTINCT FROM 'open' THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='جلسة POS يجب أن تكون مفتوحة ومملوكة للمستخدم وفي الفرع والمخزن نفسيهما';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.fiscal_periods fp
    WHERE fp.id=p_period_id AND fp.company_id=p_company_id
      AND COALESCE(fp.is_active,true) AND NOT COALESCE(fp.is_closed,false)
      AND NOT (current_date < fp.start_date OR current_date > fp.end_date)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='الفترة المالية غير صالحة أو مغلقة أو لا تخص الشركة';
  END IF;

  IF p_customer_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.customers p
      WHERE p.id=p_customer_id AND p.company_id=p_company_id
        AND COALESCE(p.is_active,false)
    ) THEN
      RAISE EXCEPTION USING ERRCODE='42501',
        MESSAGE='العميل المحدد لا يتبع الشركة أو غير نشط';
    END IF;
    SELECT p.id INTO v_customer_party_id
    FROM public.parties p
    WHERE p.customer_id=p_customer_id AND p.company_id=p_company_id
    LIMIT 1;
    IF v_customer_party_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='23503',
        MESSAGE='ملف الطرف المحاسبي للعميل غير موجود في الشركة';
    END IF;
  END IF;

  IF p_cash_box_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cash_boxes cb
    WHERE cb.id=p_cash_box_id AND cb.company_id=p_company_id
      AND COALESCE(cb.is_active,false)
      AND NOT COALESCE(cb.is_closed,false)
      AND NOT COALESCE(cb.is_deleted,false)
      AND (cb.branch_id IS NULL OR cb.branch_id=p_branch_id)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='صندوق POS لا يتبع الشركة أو الفرع المحدد';
  END IF;

  -- Sale rows, item rows, stock movements and session totals are created by the
  -- original validated core. Any later exception here rolls all of them back.
  v_result := public.create_pos_transaction_full_v2_core(
    p_session_id,p_company_id,p_branch_id,p_warehouse_id,p_user_id,
    p_transaction_number,p_items,p_payment_method,p_discount_percent,p_tax_rate,
    p_customer_id,p_customer_name,p_period_id,p_currency,p_exchange_rate,p_cash_box_id
  );

  IF COALESCE((v_result->>'success')::boolean,false)=false
     OR NULLIF(v_result->>'transaction_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='تعذر إنشاء معاملة نقاط البيع داخل المسار الموحد';
  END IF;
  v_txn_id := (v_result->>'transaction_id')::uuid;

  SELECT * INTO v_txn
  FROM public.pos_transactions
  WHERE id=v_txn_id AND company_id=p_company_id
  FOR UPDATE;
  IF NOT FOUND OR v_txn.status IS DISTINCT FROM 'completed'
     OR COALESCE(v_txn.is_voided,false)
     OR v_txn.session_id IS DISTINCT FROM p_session_id
     OR v_txn.branch_id IS DISTINCT FROM p_branch_id
     OR v_txn.warehouse_id IS DISTINCT FROM p_warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='معاملة نقاط البيع غير موجودة أو غير مكتملة أو ملغاة';
  END IF;
  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=v_txn.session_id AND company_id=p_company_id FOR UPDATE;
  IF NOT FOUND
     OR (v_session.status IS DISTINCT FROM 'open' AND COALESCE(v_txn.is_posted,false)=false)
     OR v_session.branch_id IS DISTINCT FROM p_branch_id
     OR v_session.warehouse_id IS DISTINCT FROM p_warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='جلسة نقاط البيع لا تطابق الشركة أو الفرع أو المخزن أو أنها مغلقة';
  END IF;

  -- Never auto-post an old transaction unless every sale line has exactly
  -- one matching stock issue. This prevents the new wrapper becoming a
  -- bypass around historical inventory reconciliation.
  IF EXISTS (
    SELECT 1 FROM public.pos_transaction_items i
    WHERE i.transaction_id=v_txn.id
      AND NOT EXISTS (
        SELECT 1 FROM public.stock_movements sm
        WHERE sm.company_id=p_company_id
          AND sm.reference_type='pos_transaction'
          AND sm.reference_id=v_txn.id
          AND sm.reference_line_id=i.id
          AND sm.product_id=i.product_id
          AND sm.type='sale_out'
          AND abs(sm.quantity-i.quantity)<=0.000001
      )
  ) OR (
    SELECT count(*) FROM public.stock_movements sm
    WHERE sm.company_id=p_company_id AND sm.reference_type='pos_transaction'
      AND sm.reference_id=v_txn.id AND sm.type='sale_out'
  ) <> (
    SELECT count(*) FROM public.pos_transaction_items i
    WHERE i.transaction_id=v_txn.id
  ) OR EXISTS (
    SELECT 1 FROM public.stock_movements sm
    WHERE sm.company_id=p_company_id AND sm.reference_type='pos_transaction'
      AND sm.reference_id=v_txn.id AND sm.type='sale_out'
      AND abs(COALESCE((
        SELECT sum(a.quantity) FROM public.stock_movement_batch_allocations a
        WHERE a.stock_movement_id=sm.id AND a.direction='out'
      ),0)-sm.quantity)>0.000001
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن ترحيل POS قبل مطابقة كل سطر بيع وحركة تخصيص دفعاته بالكامل';
  END IF;

  -- A previously posted duplicate is returned without creating another journal.
  IF COALESCE(v_txn.is_posted,false) THEN
    IF v_txn.journal_entry_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.journal_entries je
      WHERE je.id=v_txn.journal_entry_id AND je.company_id=p_company_id
        AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
        AND je.idempotency_key='pos:'||v_txn.id::text
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='معاملة POS مرتبطة بقيد مفقود أو غير مرحّل؛ يلزم إصلاح مرجعي قبل المتابعة';
    END IF;
    RETURN v_result || jsonb_build_object(
      'is_posted',true,'journal_entry_id',v_txn.journal_entry_id,'duplicate',true,
      'subtotal',v_txn.subtotal,'discount_amount',v_txn.discount_amount,
      'tax_amount',v_txn.tax_amount,'total_amount',v_txn.total_amount
    );
  END IF;

  IF v_txn.journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='يوجد رابط قيد على معاملة غير معلّمة كمرحّلة؛ أوقف الترحيل للمراجعة';
  END IF;

  IF v_txn.payment_method='cash'
     AND v_session.cash_box_id IS NOT NULL
     AND p_cash_box_id IS NOT NULL
     AND p_cash_box_id IS DISTINCT FROM v_session.cash_box_id THEN
    RAISE EXCEPTION USING ERRCODE='22023',
      MESSAGE='صندوق عملية البيع يجب أن يطابق صندوق جلسة الكاشير';
  END IF;
  v_effective_cash_box := CASE WHEN v_txn.payment_method='cash'
    THEN COALESCE(v_session.cash_box_id,p_cash_box_id,v_txn.cash_box_id) ELSE NULL END;
  IF v_txn.payment_method='cash' AND v_effective_cash_box IS NULL THEN
    SELECT cb.id INTO v_effective_cash_box
    FROM public.cash_boxes cb
    WHERE cb.company_id=p_company_id
      AND COALESCE(cb.is_default,false) AND COALESCE(cb.is_active,false)
      AND NOT COALESCE(cb.is_closed,false) AND NOT COALESCE(cb.is_deleted,false)
      AND (cb.branch_id IS NULL OR cb.branch_id=p_branch_id)
    ORDER BY cb.created_at,cb.id LIMIT 1;
  END IF;
  IF v_effective_cash_box IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cash_boxes cb
    WHERE cb.id=v_effective_cash_box AND cb.company_id=p_company_id
      AND COALESCE(cb.is_active,false) AND NOT COALESCE(cb.is_closed,false)
      AND NOT COALESCE(cb.is_deleted,false)
      AND (cb.branch_id IS NULL OR cb.branch_id=p_branch_id)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='الصندوق المحدد غير صالح لمعاملة نقاط البيع';
  END IF;
  IF v_txn.payment_method='cash' AND v_effective_cash_box IS NOT NULL
     AND v_session.cash_box_id IS NULL THEN
    UPDATE public.pos_sessions SET cash_box_id=v_effective_cash_box
    WHERE id=v_session.id AND status='open';
    v_session.cash_box_id:=v_effective_cash_box;
  END IF;
  IF v_txn.payment_method='cash'
     AND COALESCE(v_txn.is_posted,false)=false
     AND v_txn.cash_box_id IS DISTINCT FROM v_effective_cash_box THEN
    UPDATE public.pos_transactions
    SET cash_box_id=v_effective_cash_box
    WHERE id=v_txn.id AND company_id=p_company_id
      AND COALESCE(is_posted,false)=false;
    v_txn.cash_box_id:=v_effective_cash_box;
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=p_company_id
  LIMIT 1;
  v_base_currency := COALESCE(v_base_currency,'YER');

  v_base_total := COALESCE(v_txn.base_currency_total_amount,
                           round(COALESCE(v_txn.total_amount,0)/p_exchange_rate,2));
  v_base_tax := COALESCE(v_txn.base_currency_tax_amount,
                         round(COALESCE(v_txn.tax_amount,0)/p_exchange_rate,2));
  v_base_discount := COALESCE(v_txn.base_currency_discount_amount,
                              round(COALESCE(v_txn.discount_amount,0)/p_exchange_rate,2));
  v_base_cost := COALESCE(v_txn.base_currency_total_cost,v_txn.total_cost,0);
  IF v_base_total<=0 OR v_base_tax<0 OR v_base_discount<0 OR v_base_cost<0
     OR p_exchange_rate IS NULL OR p_exchange_rate<=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='القيم الأساسية المحفوظة لمعاملة POS غير صالحة للترحيل';
  END IF;

  SELECT id INTO v_receivable_account FROM public.chart_of_accounts
  WHERE company_id=p_company_id AND code='1300'
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  SELECT id INTO v_sales_account FROM public.chart_of_accounts
  WHERE company_id=p_company_id AND code='4000'
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  IF v_receivable_account IS NULL OR v_sales_account IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='حساب العملاء 1300 أو المبيعات 4000 غير مهيأ';
  END IF;

  v_base_net_sales := v_base_total-v_base_tax+v_base_discount;
  IF v_base_net_sales<0 THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='صافي المبيعات الأساسي غير صالح';
  END IF;

  v_details := jsonb_build_array(
    jsonb_build_object(
      'account_id',v_receivable_account,'debit',v_base_total,'credit',0,
      'party_id',v_customer_party_id,'party_type',CASE WHEN p_customer_id IS NOT NULL THEN 'customer' ELSE NULL END,
      'description','إثبات ذمة معاملة نقاط البيع '||v_txn.transaction_number
    ),
    jsonb_build_object(
      'account_id',v_sales_account,'debit',0,'credit',v_base_net_sales,
      'description','إيراد نقاط البيع '||v_txn.transaction_number
    )
  );

  IF v_base_discount>0 THEN
    SELECT id INTO v_discount_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='4020'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_discount_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب خصومات المبيعات 4020 غير مهيأ';
    END IF;
    v_details := v_details || jsonb_build_array(jsonb_build_object(
      'account_id',v_discount_account,'debit',v_base_discount,'credit',0,
      'description','خصم معاملة نقاط البيع '||v_txn.transaction_number
    ));
  END IF;

  IF v_base_tax>0 THEN
    SELECT id INTO v_tax_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='2140'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_tax_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب ضريبة المبيعات 2140 غير مهيأ';
    END IF;
    v_details := v_details || jsonb_build_array(jsonb_build_object(
      'account_id',v_tax_account,'debit',0,'credit',v_base_tax,
      'description','ضريبة معاملة نقاط البيع '||v_txn.transaction_number
    ));
  END IF;

  IF v_base_cost>0 THEN
    SELECT id INTO v_cogs_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='5000'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    SELECT id INTO v_inventory_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='1200'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_cogs_account IS NULL OR v_inventory_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',
        MESSAGE='حساب تكلفة المبيعات 5000 أو المخزون 1200 غير مهيأ';
    END IF;
    v_details := v_details || jsonb_build_array(
      jsonb_build_object(
        'account_id',v_cogs_account,'debit',v_base_cost,'credit',0,
        'description','تكلفة بضاعة نقاط البيع '||v_txn.transaction_number
      ),
      jsonb_build_object(
        'account_id',v_inventory_account,'debit',0,'credit',v_base_cost,
        'description','تخفيض المخزون لنقاط البيع '||v_txn.transaction_number
      )
    );
  END IF;

  -- Match the existing application policy: cash and bank are settled immediately;
  -- card, transfer and wallet remain in the customer control account.
  IF v_txn.payment_method IN ('cash','bank') THEN
    IF v_txn.payment_method='cash' AND v_effective_cash_box IS NOT NULL THEN
      SELECT account_id INTO v_cash_box_account
      FROM public.cash_boxes
      WHERE id=v_effective_cash_box AND company_id=p_company_id;
    END IF;
    IF v_txn.payment_method='cash' THEN
      v_payment_account := COALESCE(v_cash_box_account,(
        SELECT id FROM public.chart_of_accounts
        WHERE company_id=p_company_id AND code='1100'
          AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1
      ));
    ELSE
      SELECT id INTO v_payment_account FROM public.chart_of_accounts
      WHERE company_id=p_company_id AND code='1110'
        AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    END IF;
    IF v_payment_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',
        MESSAGE='حساب الصندوق أو البنك غير مهيأ لطريقة الدفع';
    END IF;
    v_details := v_details || jsonb_build_array(
      jsonb_build_object(
        'account_id',v_receivable_account,'debit',0,'credit',v_base_total,
        'party_id',p_customer_id,'party_type',CASE WHEN p_customer_id IS NOT NULL THEN 'customer' ELSE NULL END,
        'description','تسوية ذمة نقاط البيع '||v_txn.transaction_number
      ),
      jsonb_build_object(
        'account_id',v_payment_account,'debit',v_base_total,'credit',0,
        'cash_box_id',CASE WHEN v_txn.payment_method='cash' THEN v_effective_cash_box::text ELSE NULL END,
        'description','تحصيل نقاط البيع '||v_txn.transaction_number
      )
    );
  END IF;

  v_journal_result := public.post_journal_entry_v3(
    p_company_id,p_period_id,COALESCE(v_txn.created_at::date,current_date),
    'ترحيل نقاط البيع '||v_txn.transaction_number,
    v_txn.transaction_number,p_user_id,'MANUAL',v_details,
    v_base_currency,1,v_effective_cash_box,NULL,p_branch_id,v_customer_party_id,
    'pos:'||v_txn.id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='فشل ترحيل القيد المحاسبي لمعاملة نقاط البيع؛ تم إلغاء البيع وحركات المخزون بالكامل';
  END IF;
  v_journal_id := (v_journal_result->>'entry_id')::uuid;

  UPDATE public.pos_transactions
  SET is_posted=true,journal_entry_id=v_journal_id,posted_at=now(),posting_error=NULL
  WHERE id=v_txn.id AND company_id=p_company_id
    AND COALESCE(is_posted,false)=false AND journal_entry_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE='تعارض أثناء تثبيت رابط القيد لمعاملة نقاط البيع';
  END IF;

  RETURN v_result || jsonb_build_object(
    'is_posted',true,'journal_entry_id',v_journal_id,
    'duplicate',COALESCE((v_result->>'duplicate')::boolean,false),
    'subtotal',v_txn.subtotal,'discount_amount',v_txn.discount_amount,
    'tax_amount',v_txn.tax_amount,'total_amount',v_txn.total_amount
  );
END;
$function$
;

REVOKE ALL ON FUNCTION public.create_pos_transaction_full_v2(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_pos_transaction_full_v2(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid) TO authenticated;


-- Secure and pin the search path for the active POS, voucher, and journal RPCs.
ALTER FUNCTION public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)
  SET search_path TO pg_catalog,public;
ALTER FUNCTION public.post_voucher_v1(text,uuid,uuid,uuid,uuid)
  SET search_path TO pg_catalog,public;
ALTER FUNCTION public.close_pos_session_v1(uuid,numeric,uuid,text)
  SET search_path TO pg_catalog,public;
ALTER FUNCTION public.cancel_pos_transaction_v1(uuid,text)
  SET search_path TO pg_catalog,public;
ALTER FUNCTION public.cancel_pos_return_v1(uuid,text)
  SET search_path TO pg_catalog,public;
ALTER FUNCTION public.create_pos_return_full_v1(uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric,uuid)
  SET search_path TO pg_catalog,public;
ALTER FUNCTION public.create_pos_return_full_v1_core(uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric)
  SET search_path TO pg_catalog,public;
ALTER FUNCTION public.create_pos_transaction_full_v2_core(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid)
  SET search_path TO pg_catalog,public;
ALTER FUNCTION public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid)
  SET search_path TO pg_catalog,public;

REVOKE ALL ON FUNCTION public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.post_voucher_v1(text,uuid,uuid,uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.post_voucher_v1(text,uuid,uuid,uuid,uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.close_pos_session_v1(uuid,numeric,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.close_pos_session_v1(uuid,numeric,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.cancel_pos_transaction_v1(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_pos_transaction_v1(uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.cancel_pos_return_v1(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_pos_return_v1(uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.create_pos_return_full_v1(uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_pos_return_full_v1(uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric,uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.create_pos_return_full_v1_core(uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_pos_transaction_full_v2_core(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid) FROM PUBLIC, anon, authenticated;



CREATE OR REPLACE FUNCTION public.post_manual_journal_entry_v1(
  p_company_id uuid,p_period_id uuid,p_date date,p_description text,p_reference text,
  p_created_by uuid,p_entry_type text,p_details jsonb,p_currency_code text DEFAULT 'YER',
  p_exchange_rate numeric DEFAULT 1.0,p_cash_box_id uuid DEFAULT NULL,
  p_cost_center_id uuid DEFAULT NULL,p_branch_id uuid DEFAULT NULL,
  p_party_id uuid DEFAULT NULL,p_idempotency_key text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $rbac$
DECLARE
  v_actor uuid := (SELECT auth.uid());
  v_company_id uuid;
BEGIN
  IF v_actor IS NULL OR p_created_by IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='Manual journal creator must match the authenticated account';
  END IF;

  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id=v_actor AND COALESCE(up.is_active,false);
  IF NOT FOUND OR v_company_id IS DISTINCT FROM p_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='Manual journal company does not match the authenticated account';
  END IF;

  IF NOT private.has_company_permission(p_company_id,'journals','create')
     OR NOT private.has_company_permission(p_company_id,'journals','approve') THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='Manual journal creation and posting permissions are required';
  END IF;

  IF p_branch_id IS NOT NULL
     AND NOT private.can_access_branch(p_company_id,p_branch_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='Manual journal branch is outside the assigned branch scope';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.fiscal_periods fp
    WHERE fp.id=p_period_id AND fp.company_id=p_company_id
      AND COALESCE(fp.is_active,true) AND NOT COALESCE(fp.is_closed,false)
      AND p_date BETWEEN fp.start_date AND fp.end_date
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='Manual journal date or fiscal period is invalid';
  END IF;

  RETURN public.post_journal_entry_v3(
    p_company_id,p_period_id,p_date,p_description,p_reference,p_created_by,
    p_entry_type,p_details,p_currency_code,p_exchange_rate,p_cash_box_id,
    p_cost_center_id,p_branch_id,p_party_id,p_idempotency_key
  );
END;
$rbac$;
REVOKE ALL ON FUNCTION public.post_manual_journal_entry_v1(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.post_manual_journal_entry_v1(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text) TO authenticated;

REVOKE ALL ON FUNCTION public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text) FROM PUBLIC, anon, authenticated;


CREATE OR REPLACE FUNCTION public.cancel_pos_return_v1(p_return_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid:=auth.uid();
  v_return public.pos_returns%rowtype;
  v_session public.pos_sessions%rowtype;
  v_sale public.pos_transactions%rowtype;
  v_refund_amount numeric;
  v_profile record;
  v_original record;
  v_period_id uuid;
  v_base_currency text;
  v_details jsonb;
  v_detail_count integer;
  v_debit numeric;
  v_credit numeric;
  v_journal_result jsonb;
  v_reversal_journal_id uuid;
  v_movement record;
  v_direction text;
  v_reversal_type text;
  v_reason text;
  v_operation_id uuid;
BEGIN
  IF v_actor IS NULL OR p_return_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='يجب تسجيل الدخول وتحديد مرتجع POS لإلغائه';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('pos-return-cancel:'||p_return_id::text,0));

  SELECT * INTO v_return FROM public.pos_returns
  WHERE id=p_return_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='مرتجع نقاط البيع غير موجود';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_return.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإلغاء مرتجع هذه الشركة';
  END IF;
  IF NOT private.has_company_permission(v_return.company_id,'pos','cancel') THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='POS return cancellation permission required';
  END IF;
  IF v_return.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_return.company_id
         AND ub.branch_id=v_return.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية إلغاء مرتجع POS في هذا الفرع';
  END IF;

  IF COALESCE(v_return.status,'completed')='cancelled'
     AND v_return.cancellation_journal_entry_id IS NOT NULL
     AND v_return.cancellation_operation_id IS NOT NULL THEN
    RETURN jsonb_build_object('success',true,'duplicate',true,
      'return_id',v_return.id,'cancellation_journal_entry_id',v_return.cancellation_journal_entry_id);
  END IF;
  IF COALESCE(v_return.status,'completed') IN ('cancelled','canceled','voided')
     OR v_return.cancellation_journal_entry_id IS NOT NULL
     OR v_return.cancellation_operation_id IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='حالة المرتجع لا تسمح بإلغاء آمن قابل للتكرار';
  END IF;
  IF COALESCE(v_return.is_posted,false)=false OR v_return.journal_entry_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا يمكن إلغاء مرتجع غير مرتبط بقيد محاسبي معتمد';
  END IF;

  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=v_return.session_id FOR UPDATE;
  IF NOT FOUND OR v_session.status IS DISTINCT FROM 'open'
     OR v_session.company_id IS DISTINCT FROM v_return.company_id
     OR v_session.branch_id IS DISTINCT FROM v_return.branch_id
     OR v_session.warehouse_id IS DISTINCT FROM v_return.warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='جلسة المرتجع غير متطابقة أو مغلقة؛ يلزم إجراء تسوية عكسية مستقلة';
  END IF;
  SELECT * INTO v_sale FROM public.pos_transactions
  WHERE id=v_return.original_transaction_id AND company_id=v_return.company_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='البيع الأصلي المرتبط بالمرتجع غير موجود';
  END IF;
  v_refund_amount:=GREATEST(COALESCE(v_return.total_amount,0)-COALESCE(v_return.discount_amount,0),0);

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_return.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإلغاء مرتجع هذه الشركة';
  END IF;
  IF v_return.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_return.company_id
         AND ub.branch_id=v_return.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية إلغاء المرتجعات في هذا الفرع';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.pos_return_items ri
    WHERE ri.return_id=v_return.id
      AND NOT EXISTS (
        SELECT 1 FROM public.stock_movements sm
        WHERE sm.company_id=v_return.company_id
          AND sm.reference_type='pos_return' AND sm.reference_id=v_return.id
          AND sm.reference_line_id=ri.id AND sm.product_id=ri.product_id
          AND sm.type='return_in' AND abs(sm.quantity-ri.quantity)<=0.000001
          AND abs(COALESCE((
            SELECT sum(a.quantity) FROM public.stock_movement_batch_allocations a
            WHERE a.stock_movement_id=sm.id AND a.direction='in'
          ),0)-sm.quantity)<=0.000001
      )
  ) OR (
    SELECT count(*) FROM public.stock_movements sm
    WHERE sm.company_id=v_return.company_id
      AND sm.reference_type='pos_return' AND sm.reference_id=v_return.id
      AND sm.type='return_in'
  ) <> (
    SELECT count(*) FROM public.pos_return_items ri WHERE ri.return_id=v_return.id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء مرتجع POS قبل مطابقة كل سطر وحركة وتخصيص دفعاته';
  END IF;

  SELECT je.id,je.company_id,je.branch_id,je.period_id,je.cost_center_id,
         je.party_id,je.cash_box_id,je.is_posted,je.is_deleted
    INTO v_original FROM public.journal_entries je
  WHERE je.id=v_return.journal_entry_id FOR UPDATE;
  IF NOT FOUND OR v_original.company_id IS DISTINCT FROM v_return.company_id
     OR COALESCE(v_original.is_posted,false)=false
     OR COALESCE(v_original.is_deleted,false)=true
     OR NOT EXISTS (SELECT 1 FROM public.journal_entries je
       WHERE je.id=v_original.id AND je.idempotency_key='sales-return:'||v_return.id::text) THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='قيد مرتجع POS الأصلي غير صالح أو غير مرحّل';
  END IF;

  SELECT count(*),
    COALESCE(sum(COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))),0),
    COALESCE(sum(COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))),0)
  INTO v_detail_count,v_debit,v_credit
  FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
  IF v_detail_count=0 OR abs(v_debit-v_credit)>0.01 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='قيد مرتجع POS فارغ أو غير متوازن';
  END IF;

  SELECT jsonb_agg(jsonb_build_object(
    'account_id',jd.account_id,
    'debit',COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1)),
    'credit',COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1)),
    'description','عكس مرتجع نقاط البيع: '||COALESCE(jd.description,''),
    'party_id',jd.party_id,'party_type',jd.party_type,
    'cash_box_id',jd.cash_box_id,'currency_code',COALESCE(jd.currency_code,'YER'),
    'exchange_rate',1
  ) ORDER BY jd.id)
  INTO v_details FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
  IF v_details IS NULL OR jsonb_array_length(v_details)=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا توجد تفاصيل لقيد مرتجع POS';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=v_return.company_id LIMIT 1;
  v_base_currency:=COALESCE(v_base_currency,'YER');

  SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
  WHERE fp.company_id=v_return.company_id AND COALESCE(fp.is_active,false)
    AND NOT COALESCE(fp.is_closed,false)
    AND current_date BETWEEN fp.start_date AND fp.end_date
  ORDER BY fp.start_date DESC,fp.period_number DESC LIMIT 1 FOR UPDATE;
  IF v_period_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='لا توجد فترة مالية مفتوحة تشمل تاريخ إلغاء المرتجع';
  END IF;

  v_reason:=COALESCE(NULLIF(left(btrim(COALESCE(p_reason,'')),500),''),
    'إلغاء مرتجع نقاط البيع '||COALESCE(v_return.return_number,v_return.id::text));
  v_operation_id:=(
    substr(md5('pos-return-cancel:'||v_return.id::text),1,8)||'-'||
    substr(md5('pos-return-cancel:'||v_return.id::text),9,4)||'-'||
    substr(md5('pos-return-cancel:'||v_return.id::text),13,4)||'-'||
    substr(md5('pos-return-cancel:'||v_return.id::text),17,4)||'-'||
    substr(md5('pos-return-cancel:'||v_return.id::text),21,12)
  )::uuid;

  v_journal_result:=public.post_journal_entry_v3(
    v_return.company_id,v_period_id,current_date,
    'إلغاء مرتجع نقاط البيع '||COALESCE(v_return.return_number,''),
    'CANCEL-POS-RETURN-'||replace(v_return.id::text,'-',''),
    v_actor,'REVERSAL',v_details,v_base_currency,1,
    v_original.cash_box_id,v_original.cost_center_id,v_original.branch_id,
    v_original.party_id,'pos-return-cancel:'||v_return.id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='فشل القيد العكسي؛ لم يتم إلغاء المرتجع أو المخزون';
  END IF;
  v_reversal_journal_id:=(v_journal_result->>'entry_id')::uuid;

  FOR v_movement IN
    SELECT sm.* FROM public.stock_movements sm
    WHERE sm.company_id=v_return.company_id
      AND sm.reference_id=v_return.id AND sm.reference_type='pos_return'
    ORDER BY sm.product_id,sm.warehouse_id,sm.id
    FOR UPDATE
  LOOP
    SELECT direction INTO v_direction
    FROM public.movement_type_direction WHERE type=v_movement.type;
    IF v_direction IS DISTINCT FROM 'in' THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='حركة مرتجع POS ليست حركة إدخال متوقعة؛ تم إلغاء العملية بالكامل';
    END IF;
    v_reversal_type:='reversal_out';
    IF NOT EXISTS (
      SELECT 1 FROM public.movement_type_direction
      WHERE type=v_reversal_type AND direction='out'
    ) THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='نوع حركة عكس مرتجع POS غير مهيأ';
    END IF;
    IF EXISTS (SELECT 1 FROM public.stock_movements x WHERE x.reverses_movement_id=v_movement.id) THEN
      RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='توجد حركة عكسية سابقة لأحد أسطر مرتجع POS';
    END IF;
    INSERT INTO public.stock_movements(
      company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,unit_price,
      reference_type,reference_id,reference_line_id,movement_number,notes,
      created_by,period_id,batch_id,reverses_movement_id,created_at
    ) VALUES (
      v_movement.company_id,v_movement.product_id,v_movement.warehouse_id,v_movement.branch_id,
      v_reversal_type,v_movement.quantity,v_movement.unit_cost,v_movement.unit_price,
      'pos_return_cancellation',v_return.id,v_movement.reference_line_id,
      'REV-POS-RET-'||replace(v_movement.id::text,'-',''),
      'عكس حركة مرتجع نقاط البيع '||COALESCE(v_return.return_number,''),
      v_actor,v_period_id,v_movement.batch_id,v_movement.id,now()
    );
  END LOOP;

  UPDATE public.pos_sessions
  SET total_sales=COALESCE(total_sales,0)+v_refund_amount,
      total_cash=CASE WHEN v_sale.payment_method='cash'
        THEN COALESCE(total_cash,0)+v_refund_amount ELSE total_cash END,
      total_card=CASE WHEN v_sale.payment_method='card'
        THEN COALESCE(total_card,0)+v_refund_amount ELSE total_card END,
      total_transfer=CASE WHEN v_sale.payment_method IN ('bank','transfer')
        THEN COALESCE(total_transfer,0)+v_refund_amount ELSE total_transfer END,
      total_wallet=CASE WHEN v_sale.payment_method='wallet'
        THEN COALESCE(total_wallet,0)+v_refund_amount ELSE total_wallet END
  WHERE id=v_session.id AND status='open';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت جلسة POS أثناء عكس المرتجع';
  END IF;

  UPDATE public.pos_returns
  SET status='cancelled',cancellation_journal_entry_id=v_reversal_journal_id,
      cancellation_operation_id=v_operation_id,cancellation_reason=v_reason,
      cancelled_at=now(),cancelled_by=v_actor
  WHERE id=v_return.id AND company_id=v_return.company_id
    AND cancellation_operation_id IS NULL AND cancellation_journal_entry_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت حالة مرتجع POS أثناء الإلغاء';
  END IF;

  RETURN jsonb_build_object('success',true,'duplicate',false,'return_id',v_return.id,
    'cancellation_journal_entry_id',v_reversal_journal_id,
    'cancellation_operation_id',v_operation_id);
END;
$function$
;


CREATE OR REPLACE FUNCTION public.cancel_pos_transaction_v1(p_transaction_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_txn public.pos_transactions%rowtype;
  v_session public.pos_sessions%rowtype;
  v_profile record;
  v_original record;
  v_period_id uuid;
  v_base_currency text;
  v_details jsonb;
  v_detail_count integer;
  v_debit numeric;
  v_credit numeric;
  v_journal_result jsonb;
  v_reversal_journal_id uuid;
  v_movement record;
  v_direction text;
  v_reversal_type text;
  v_reason text;
  v_operation_id uuid;
  v_stock_count integer;
  v_item_count integer;
BEGIN
  IF v_actor IS NULL OR p_transaction_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='يجب تسجيل الدخول وتحديد معاملة POS لإلغائها';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('pos-cancel:'||p_transaction_id::text,0)
  );

  SELECT * INTO v_txn FROM public.pos_transactions
  WHERE id=p_transaction_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='معاملة نقاط البيع غير موجودة';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_txn.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإلغاء معاملة هذه الشركة';
  END IF;
  IF NOT private.has_company_permission(v_txn.company_id,'pos','cancel') THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='POS cancellation permission required';
  END IF;
  IF v_txn.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_txn.company_id
         AND ub.branch_id=v_txn.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية الإلغاء في هذا الفرع';
  END IF;

  IF COALESCE(v_txn.is_voided,false) THEN
    IF v_txn.cancellation_journal_entry_id IS NOT NULL
       AND v_txn.cancellation_operation_id IS NOT NULL THEN
      RETURN jsonb_build_object(
        'success',true,'duplicate',true,'transaction_id',v_txn.id,
        'cancellation_journal_entry_id',v_txn.cancellation_journal_entry_id
      );
    END IF;
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='المعاملة معلّمة كملغاة دون سجل إلغاء محاسبي مكتمل؛ يلزم تدقيق يدوي';
  END IF;

  IF v_txn.status IS DISTINCT FROM 'completed'
     OR COALESCE(v_txn.is_posted,false)=false
     OR v_txn.journal_entry_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء معاملة غير مكتملة أو غير مرتبطة بقيد محاسبي معتمد';
  END IF;

  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=v_txn.session_id FOR UPDATE;
  IF NOT FOUND OR v_session.status IS DISTINCT FROM 'open'
     OR v_session.company_id IS DISTINCT FROM v_txn.company_id
     OR v_session.branch_id IS DISTINCT FROM v_txn.branch_id
     OR v_session.warehouse_id IS DISTINCT FROM v_txn.warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='جلسة البيع غير متطابقة أو مغلقة؛ استخدم مستنداً عكسياً في فترة مفتوحة';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.pos_returns r
    WHERE r.original_transaction_id=v_txn.id
      AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء البيع قبل إلغاء مرتجعاته المرتبطة أولاً';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_txn.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإلغاء معاملة هذه الشركة';
  END IF;
  IF v_txn.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_txn.company_id
         AND ub.branch_id=v_txn.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية الإلغاء في هذا الفرع';
  END IF;

  SELECT count(*) INTO v_item_count
  FROM public.pos_transaction_items WHERE transaction_id=v_txn.id;
  SELECT count(*) INTO v_stock_count
  FROM public.stock_movements
  WHERE company_id=v_txn.company_id
    AND reference_type='pos_transaction' AND reference_id=v_txn.id
    AND type='sale_out' AND reference_line_id IS NOT NULL;
  IF v_item_count=0 OR v_stock_count<>v_item_count OR EXISTS (
    SELECT 1 FROM public.pos_transaction_items i
    WHERE i.transaction_id=v_txn.id AND NOT EXISTS (
      SELECT 1 FROM public.stock_movements sm
      WHERE sm.company_id=v_txn.company_id
        AND sm.reference_type='pos_transaction'
        AND sm.reference_id=v_txn.id
        AND sm.reference_line_id=i.id
        AND sm.product_id=i.product_id
        AND sm.type='sale_out'
        AND abs(sm.quantity-i.quantity)<=0.000001
    )
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن الإلغاء: حركات المخزون لا تطابق جميع أسطر البيع تطابقاً كاملاً';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.stock_movements sm
    JOIN public.pos_transaction_items i ON i.id=sm.reference_line_id
    WHERE i.transaction_id=v_txn.id
      AND EXISTS(SELECT 1 FROM public.stock_movements rev WHERE rev.reverses_movement_id=sm.id)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE='توجد حركة مخزون عكسية سابقة؛ يلزم تدقيق حالة الإلغاء';
  END IF;

  SELECT je.id,je.company_id,je.branch_id,je.period_id,je.cost_center_id,
         je.party_id,je.cash_box_id,je.is_posted,je.is_deleted
    INTO v_original FROM public.journal_entries je
  WHERE je.id=v_txn.journal_entry_id FOR UPDATE;
  IF NOT FOUND OR v_original.company_id IS DISTINCT FROM v_txn.company_id
     OR COALESCE(v_original.is_posted,false)=false
     OR COALESCE(v_original.is_deleted,false)=true
     OR NOT EXISTS (SELECT 1 FROM public.journal_entries je
       WHERE je.id=v_original.id AND je.idempotency_key='pos:'||v_txn.id::text) THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='القيد الأصلي غير صالح أو غير مرحّل';
  END IF;

  SELECT count(*),
    COALESCE(sum(COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))),0),
    COALESCE(sum(COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))),0)
  INTO v_detail_count,v_debit,v_credit
  FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
  IF v_detail_count=0 OR abs(v_debit-v_credit)>0.01 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='القيد الأصلي فارغ أو غير متوازن';
  END IF;

  SELECT jsonb_agg(jsonb_build_object(
    'account_id',jd.account_id,
    'debit',COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1)),
    'credit',COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1)),
    'description','عكس بيع نقاط البيع: '||COALESCE(jd.description,''),
    'party_id',jd.party_id,'party_type',jd.party_type,
    'cash_box_id',jd.cash_box_id,'currency_code',COALESCE(jd.currency_code,'YER'),
    'exchange_rate',1
  ) ORDER BY jd.id)
  INTO v_details FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
  IF v_details IS NULL OR jsonb_array_length(v_details)=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا توجد تفاصيل للقيد الأصلي';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=v_txn.company_id LIMIT 1;
  v_base_currency:=COALESCE(v_base_currency,'YER');

  SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
  WHERE fp.company_id=v_txn.company_id AND COALESCE(fp.is_active,false)
    AND NOT COALESCE(fp.is_closed,false)
    AND current_date BETWEEN fp.start_date AND fp.end_date
  ORDER BY fp.start_date DESC,fp.period_number DESC LIMIT 1 FOR UPDATE;
  IF v_period_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='لا توجد فترة مالية مفتوحة تشمل تاريخ الإلغاء';
  END IF;

  v_reason:=COALESCE(NULLIF(left(btrim(COALESCE(p_reason,'')),500),''),
    'إلغاء معاملة نقاط البيع '||COALESCE(v_txn.transaction_number,v_txn.id::text));
  v_operation_id:=(
    substr(md5('pos-cancel:'||v_txn.id::text),1,8)||'-'||
    substr(md5('pos-cancel:'||v_txn.id::text),9,4)||'-'||
    substr(md5('pos-cancel:'||v_txn.id::text),13,4)||'-'||
    substr(md5('pos-cancel:'||v_txn.id::text),17,4)||'-'||
    substr(md5('pos-cancel:'||v_txn.id::text),21,12)
  )::uuid;

  v_journal_result:=public.post_journal_entry_v3(
    v_txn.company_id,v_period_id,current_date,
    'إلغاء معاملة نقاط البيع '||COALESCE(v_txn.transaction_number,''),
    'CANCEL-POS-'||replace(v_txn.id::text,'-',''),
    v_actor,'REVERSAL',v_details,v_base_currency,1,
    v_original.cash_box_id,v_original.cost_center_id,v_original.branch_id,
    v_original.party_id,'pos-cancel:'||v_txn.id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='فشل إنشاء القيد العكسي؛ لم يتم إلغاء البيع أو المخزون';
  END IF;
  v_reversal_journal_id:=(v_journal_result->>'entry_id')::uuid;

  FOR v_movement IN
    SELECT sm.* FROM public.stock_movements sm
    WHERE sm.company_id=v_txn.company_id
      AND sm.reference_type='pos_transaction'
      AND sm.reference_id=v_txn.id
      AND sm.type='sale_out'
    ORDER BY sm.product_id,sm.warehouse_id,sm.id
    FOR UPDATE
  LOOP
    SELECT direction INTO v_direction
    FROM public.movement_type_direction WHERE type=v_movement.type;
    IF v_direction IS DISTINCT FROM 'out' OR NOT EXISTS (
      SELECT 1 FROM public.movement_type_direction
      WHERE type='reversal_in' AND direction='in'
    ) THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='نوع الحركة العكسية للمخزون غير مهيأ';
    END IF;
    INSERT INTO public.stock_movements(
      company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,unit_price,
      reference_type,reference_id,reference_line_id,movement_number,notes,
      created_by,period_id,batch_id,reverses_movement_id,created_at
    ) VALUES (
      v_movement.company_id,v_movement.product_id,v_movement.warehouse_id,v_movement.branch_id,
      'reversal_in',v_movement.quantity,v_movement.unit_cost,v_movement.unit_price,
      'pos_transaction_cancellation',v_txn.id,v_movement.reference_line_id,
      'REV-POS-'||replace(v_movement.id::text,'-',''),
      'عكس حركة بيع نقاط البيع '||COALESCE(v_txn.transaction_number,''),
      v_actor,v_period_id,v_movement.batch_id,v_movement.id,now()
    );
  END LOOP;

  IF COALESCE(v_session.total_sales,0)+0.01<COALESCE(v_txn.total_amount,0)
     OR COALESCE(v_session.total_transactions,0)<1
     OR (v_txn.payment_method='cash' AND COALESCE(v_session.total_cash,0)+0.01<COALESCE(v_txn.total_amount,0))
     OR (v_txn.payment_method='card' AND COALESCE(v_session.total_card,0)+0.01<COALESCE(v_txn.total_amount,0))
     OR (v_txn.payment_method IN ('bank','transfer') AND COALESCE(v_session.total_transfer,0)+0.01<COALESCE(v_txn.total_amount,0))
     OR (v_txn.payment_method='wallet' AND COALESCE(v_session.total_wallet,0)+0.01<COALESCE(v_txn.total_amount,0)) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='إجماليات جلسة POS لا تطابق مبلغ البيع؛ تم إيقاف الإلغاء للمراجعة';
  END IF;

  UPDATE public.pos_sessions
  SET total_sales=GREATEST(COALESCE(total_sales,0)-COALESCE(v_txn.total_amount,0),0),
      total_transactions=GREATEST(COALESCE(total_transactions,0)-1,0),
      total_cash=CASE WHEN v_txn.payment_method='cash'
        THEN GREATEST(COALESCE(total_cash,0)-COALESCE(v_txn.total_amount,0),0) ELSE total_cash END,
      total_card=CASE WHEN v_txn.payment_method='card'
        THEN GREATEST(COALESCE(total_card,0)-COALESCE(v_txn.total_amount,0),0) ELSE total_card END,
      total_transfer=CASE WHEN v_txn.payment_method IN ('bank','transfer')
        THEN GREATEST(COALESCE(total_transfer,0)-COALESCE(v_txn.total_amount,0),0) ELSE total_transfer END,
      total_wallet=CASE WHEN v_txn.payment_method='wallet'
        THEN GREATEST(COALESCE(total_wallet,0)-COALESCE(v_txn.total_amount,0),0) ELSE total_wallet END
  WHERE id=v_session.id AND status='open';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت جلسة POS أثناء تحديث إجماليات الإلغاء';
  END IF;

  UPDATE public.pos_transactions
  SET is_voided=true,void_reason=v_reason,voided_by=v_actor,voided_at=now(),
      cancellation_journal_entry_id=v_reversal_journal_id,
      cancellation_operation_id=v_operation_id,cancellation_reason=v_reason
  WHERE id=v_txn.id AND company_id=v_txn.company_id
    AND COALESCE(is_voided,false)=false;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت حالة معاملة POS أثناء الإلغاء';
  END IF;

  RETURN jsonb_build_object(
    'success',true,'duplicate',false,'transaction_id',v_txn.id,
    'cancellation_journal_entry_id',v_reversal_journal_id,
    'cancellation_operation_id',v_operation_id
  );
END;
$function$
;


CREATE OR REPLACE FUNCTION public.close_pos_session_v1(p_session_id uuid, p_actual_cash numeric, p_user_id uuid, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid:=auth.uid();
  v_session public.pos_sessions%rowtype;
  v_profile record;
  v_period_id uuid;
  v_base_currency text;
  v_cash_currency text;
  v_rate numeric:=1;
  v_expected numeric;
  v_difference numeric;
  v_base_difference numeric;
  v_cash_account uuid;
  v_difference_account uuid;
  v_cash_box uuid;
  v_journal_details jsonb;
  v_journal_result jsonb;
  v_journal_id uuid;
  v_operation_id uuid;
  v_result jsonb;
BEGIN
  IF v_actor IS NULL OR p_session_id IS NULL OR p_actual_cash IS NULL
     OR p_actual_cash<0 OR p_user_id IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='بيانات إغلاق جلسة POS أو هوية المستخدم غير صالحة';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('pos-session-close:'||p_session_id::text,0));

  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=p_session_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='جلسة نقاط البيع غير موجودة';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_session.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإغلاق جلسة هذه الشركة';
  END IF;
  IF NOT private.has_company_permission(v_session.company_id,'pos','close_session') THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='POS session closing permission required';
  END IF;
  IF v_session.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_session.company_id
         AND ub.branch_id=v_session.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية إغلاق جلسة POS في هذا الفرع';
  END IF;

  IF v_session.status='closed' THEN
    IF v_session.closing_operation_id IS NOT NULL THEN
      RETURN jsonb_build_object('success',true,'duplicate',true,
        'session_id',v_session.id,'session',to_jsonb(v_session),
        'closing_journal_entry_id',v_session.closing_journal_entry_id,
        'actual_cash',v_session.actual_cash,'expected_cash',v_session.expected_cash,
        'cash_difference',v_session.cash_difference);
    END IF;
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='الجلسة مغلقة بمسار قديم دون معرّف إغلاق ذري؛ لا يمكن إعادة إغلاقها آلياً';
  END IF;
  IF v_session.status IS DISTINCT FROM 'open' THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='حالة جلسة POS لا تسمح بالإغلاق';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_session.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإغلاق جلسة هذه الشركة';
  END IF;
  IF v_session.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_session.company_id
         AND ub.branch_id=v_session.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية إغلاق جلسة POS في هذا الفرع';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.pos_transactions t
    WHERE t.session_id=v_session.id AND t.status='completed'
      AND (COALESCE(t.is_posted,false)=false OR t.journal_entry_id IS NULL
        OR NOT EXISTS (
          SELECT 1 FROM public.journal_entries je
          WHERE je.id=t.journal_entry_id AND je.company_id=v_session.company_id
            AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
            AND je.idempotency_key='pos:'||t.id::text
        ))
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إغلاق الجلسة قبل ترحيل جميع مبيعاتها ذرياً';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.pos_returns r
    WHERE r.session_id=v_session.id
      AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided')
      AND (COALESCE(r.is_posted,false)=false OR r.journal_entry_id IS NULL
        OR NOT EXISTS (
          SELECT 1 FROM public.journal_entries je
          WHERE je.id=r.journal_entry_id AND je.company_id=v_session.company_id
            AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
            AND je.idempotency_key='sales-return:'||r.id::text
        ))
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إغلاق الجلسة قبل ترحيل جميع مرتجعاتها ذرياً';
  END IF;

  -- The session cash box is fixed by its first cash sale (or at session open).
  -- Do not silently switch to a newly-created default box at close.
  v_cash_box:=v_session.cash_box_id;
  IF v_cash_box IS NOT NULL THEN
    SELECT cb.currency_code,COALESCE(cb.exchange_rate,1),cb.account_id
      INTO v_cash_currency,v_rate,v_cash_account
    FROM public.cash_boxes cb
    WHERE cb.id=v_cash_box AND cb.company_id=v_session.company_id
      AND COALESCE(cb.is_active,false) AND NOT COALESCE(cb.is_closed,false)
      AND NOT COALESCE(cb.is_deleted,false)
    FOR UPDATE;
    IF NOT FOUND OR v_rate IS NULL OR v_rate<=0 THEN
      RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='صندوق جلسة POS غير صالح أو سعر صرفه غير صحيح';
    END IF;
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=v_session.company_id LIMIT 1;
  v_base_currency:=COALESCE(v_base_currency,'YER');
  IF v_cash_currency=v_base_currency AND abs(v_rate-1)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='سعر صرف صندوق العملة الأساسية يجب أن يساوي واحداً';
  END IF;

  v_expected:=COALESCE(v_session.opening_balance,0)+COALESCE(v_session.total_cash,0);
  v_difference:=round(p_actual_cash-v_expected,2);
  v_base_difference:=round(abs(v_difference)/v_rate,2);

  IF v_cash_account IS NULL THEN
    SELECT id INTO v_cash_account FROM public.chart_of_accounts
    WHERE company_id=v_session.company_id AND code='1100'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  END IF;
  SELECT id INTO v_difference_account FROM public.chart_of_accounts
  WHERE company_id=v_session.company_id AND code='5990'
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;

  v_journal_id:=NULL;
  IF abs(v_difference)>0.01 THEN
    IF v_cash_account IS NULL OR v_difference_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب الصندوق 1100 أو فروقات الصندوق 5990 غير مهيأ';
    END IF;
    IF v_cash_box IS NOT NULL THEN
      SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
      WHERE fp.company_id=v_session.company_id AND COALESCE(fp.is_active,false)
        AND NOT COALESCE(fp.is_closed,false)
        AND current_date BETWEEN fp.start_date AND fp.end_date
      ORDER BY fp.start_date DESC,fp.period_number DESC LIMIT 1 FOR UPDATE;
    ELSE
      SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
      WHERE fp.company_id=v_session.company_id AND COALESCE(fp.is_active,false)
        AND NOT COALESCE(fp.is_closed,false)
        AND current_date BETWEEN fp.start_date AND fp.end_date
      ORDER BY fp.start_date DESC,fp.period_number DESC LIMIT 1 FOR UPDATE;
    END IF;
    IF v_period_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='لا توجد فترة مالية مفتوحة تشمل تاريخ إغلاق الجلسة';
    END IF;

    -- Positive difference is a cash surplus; negative difference is a shortage.
    IF v_difference>0 THEN
      v_journal_details:=jsonb_build_array(
        jsonb_build_object('account_id',v_cash_account,'debit',v_base_difference,'credit',0,
          'cash_box_id',v_cash_box::text,'description','إثبات فائض صندوق جلسة '||v_session.session_number),
        jsonb_build_object('account_id',v_difference_account,'debit',0,'credit',v_base_difference,
          'description','فائض صندوق جلسة '||v_session.session_number)
      );
    ELSE
      v_journal_details:=jsonb_build_array(
        jsonb_build_object('account_id',v_difference_account,'debit',v_base_difference,'credit',0,
          'description','عجز صندوق جلسة '||v_session.session_number),
        jsonb_build_object('account_id',v_cash_account,'debit',0,'credit',v_base_difference,
          'cash_box_id',v_cash_box::text,'description','تسوية عجز صندوق جلسة '||v_session.session_number)
      );
    END IF;

    v_journal_result:=public.post_journal_entry_v3(
      v_session.company_id,v_period_id,current_date,
      'تسوية إغلاق جلسة نقاط البيع '||v_session.session_number,
      'POS-CLOSE-'||v_session.session_number,v_actor,'ADJUSTMENT',
      v_journal_details,v_base_currency,1,v_cash_box,NULL,v_session.branch_id,NULL,
      'pos-close:'||v_session.id::text
    );
    IF COALESCE((v_journal_result->>'success')::boolean,false)=false
       OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',
        MESSAGE='فشل قيد تسوية الجلسة؛ لم تُغلق الجلسة ولم تُسجل حركة الصندوق';
    END IF;
    v_journal_id:=(v_journal_result->>'entry_id')::uuid;

  END IF;

  v_operation_id:=(
    substr(md5('pos-session-close:'||v_session.id::text),1,8)||'-'||
    substr(md5('pos-session-close:'||v_session.id::text),9,4)||'-'||
    substr(md5('pos-session-close:'||v_session.id::text),13,4)||'-'||
    substr(md5('pos-session-close:'||v_session.id::text),17,4)||'-'||
    substr(md5('pos-session-close:'||v_session.id::text),21,12)
  )::uuid;

  UPDATE public.pos_sessions
  SET status='closed',closed_at=now(),actual_cash=p_actual_cash,
      expected_cash=v_expected,cash_difference=v_difference,
      closing_balance=p_actual_cash,closed_by=v_actor,cash_box_id=COALESCE(cash_box_id,v_cash_box),
      cash_difference_entry_created=(v_journal_id IS NOT NULL),
      closing_journal_entry_id=v_journal_id,
      closing_operation_id=v_operation_id,
      close_notes=NULLIF(left(btrim(COALESCE(p_notes,'')),2000),'')
  WHERE id=v_session.id AND status='open';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت حالة جلسة POS أثناء الإغلاق';
  END IF;
  SELECT * INTO v_session FROM public.pos_sessions WHERE id=v_session.id;

  RETURN jsonb_build_object('success',true,'duplicate',false,'session_id',v_session.id,
    'session',to_jsonb(v_session),
    'closing_journal_entry_id',v_journal_id,'expected_cash',v_expected,
    'actual_cash',p_actual_cash,'cash_difference',v_difference);
END;
$function$
;


CREATE OR REPLACE FUNCTION public.create_pos_return_full_v1(p_original_transaction_id uuid, p_session_id uuid, p_company_id uuid, p_branch_id uuid, p_warehouse_id uuid, p_user_id uuid, p_return_number text, p_items jsonb, p_reason text, p_period_id uuid, p_currency text, p_exchange_rate numeric, p_cash_box_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_result jsonb;
  v_sorted_items jsonb;
  v_return_id uuid;
  v_return public.pos_returns%rowtype;
  v_original public.pos_transactions%rowtype;
  v_session public.pos_sessions%rowtype;
  v_actor uuid := auth.uid();
  v_base_currency text;
  v_total numeric;
  v_refund_amount numeric;
  v_tax numeric;
  v_discount numeric;
  v_net numeric;
  v_total_base numeric;
  v_tax_base numeric;
  v_discount_base numeric;
  v_returned_cost_base numeric;
  v_return_account uuid;
  v_customer_account uuid;
  v_tax_account uuid;
  v_discount_account uuid;
  v_inventory_account uuid;
  v_cogs_account uuid;
  v_cash_account uuid;
  v_details jsonb := '[]'::jsonb;
  v_journal_result jsonb;
  v_journal_id uuid;
  v_effective_cash_box uuid;
  v_is_cash boolean;
BEGIN
  IF v_actor IS NULL OR (p_user_id IS NOT NULL AND p_user_id<>v_actor) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='هوية مستخدم مرتجع نقاط البيع غير مطابقة للجلسة';
  END IF;
  p_user_id := v_actor;
  IF NOT (
    private.has_company_permission(p_company_id,'pos','cancel')
    OR private.has_company_permission(p_company_id,'sales_returns','create')
  ) OR NOT private.can_access_branch(p_company_id,p_branch_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='POS return creation permission or branch scope is missing';
  END IF;

  SELECT jsonb_agg(value ORDER BY value->>'source_item_id')
    INTO v_sorted_items
  FROM jsonb_array_elements(p_items);
  v_result := public.create_pos_return_full_v1_core(
    p_original_transaction_id,p_session_id,p_company_id,p_branch_id,p_warehouse_id,
    p_user_id,p_return_number,COALESCE(v_sorted_items,p_items),p_reason,p_period_id,p_currency,p_exchange_rate
  );

  IF COALESCE((v_result->>'success')::boolean,false)=false
     OR NULLIF(v_result->>'return_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='تعذر إنشاء مرتجع نقاط البيع';
  END IF;
  v_return_id := (v_result->>'return_id')::uuid;

  SELECT * INTO v_return FROM public.pos_returns
  WHERE id=v_return_id AND company_id=p_company_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='مرتجع نقاط البيع غير موجود بعد الإنشاء';
  END IF;
  IF v_return.session_id IS DISTINCT FROM p_session_id
     OR v_return.original_transaction_id IS DISTINCT FROM p_original_transaction_id
     OR v_return.branch_id IS DISTINCT FROM p_branch_id
     OR v_return.warehouse_id IS DISTINCT FROM p_warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='معرّف المرتجع موجود لكنه مرتبط بجلسة أو بيع أو فرع أو مخزن مختلف';
  END IF;
  IF COALESCE(v_return.status,'completed') IN ('cancelled','canceled','voided') THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إعادة اعتماد مرتجع POS سبق إلغاؤه';
  END IF;

  SELECT * INTO v_original FROM public.pos_transactions
  WHERE id=p_original_transaction_id AND company_id=p_company_id FOR UPDATE;
  IF NOT FOUND OR v_original.status IS DISTINCT FROM 'completed'
     OR COALESCE(v_original.is_voided,false)
     OR COALESCE(v_original.is_posted,false)=false
     OR v_original.journal_entry_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.journal_entries je
       WHERE je.id=v_original.journal_entry_id AND je.company_id=p_company_id
         AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
         AND je.idempotency_key='pos:'||v_original.id::text
     )
     OR v_original.warehouse_id IS DISTINCT FROM p_warehouse_id
     OR v_original.branch_id IS DISTINCT FROM p_branch_id THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='عملية البيع الأصلية غير صالحة أو لا تطابق فرع ومستودع المرتجع';
  END IF;
  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=v_return.session_id FOR UPDATE;
  IF NOT FOUND OR v_session.status IS DISTINCT FROM 'open'
     OR v_session.branch_id IS DISTINCT FROM p_branch_id
     OR v_session.warehouse_id IS DISTINCT FROM p_warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='جلسة POS لا تطابق فرع ومستودع المرتجع أو أنها مغلقة';
  END IF;
  IF v_original.payment_method='cash'
     AND v_session.cash_box_id IS NOT NULL
     AND p_cash_box_id IS NOT NULL
     AND p_cash_box_id IS DISTINCT FROM v_session.cash_box_id THEN
    RAISE EXCEPTION USING ERRCODE='22023',
      MESSAGE='صندوق رد المرتجع يجب أن يطابق صندوق جلسة الكاشير';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.pos_return_items ri
    WHERE ri.return_id=v_return_id
      AND NOT EXISTS (
        SELECT 1 FROM public.stock_movements sm
        WHERE sm.company_id=p_company_id AND sm.reference_type='pos_return'
          AND sm.reference_id=v_return_id AND sm.reference_line_id=ri.id
          AND sm.product_id=ri.product_id AND sm.type='return_in'
          AND abs(sm.quantity-ri.quantity)<=0.000001
          AND abs(COALESCE((
            SELECT sum(a.quantity) FROM public.stock_movement_batch_allocations a
            WHERE a.stock_movement_id=sm.id AND a.direction='in'
          ),0)-sm.quantity)<=0.000001
      )
  ) OR (
    SELECT count(*) FROM public.stock_movements sm
    WHERE sm.company_id=p_company_id AND sm.reference_type='pos_return'
      AND sm.reference_id=v_return_id AND sm.type='return_in'
  ) <> (
    SELECT count(*) FROM public.pos_return_items ri WHERE ri.return_id=v_return_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن ترحيل مرتجع POS قبل مطابقة كل سطر مع حركة إرجاع وتخصيص دفعاتها';
  END IF;

  IF v_return.journal_entry_id IS NOT NULL OR COALESCE(v_return.is_posted,false) THEN
    IF v_return.journal_entry_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.journal_entries je
      WHERE je.id=v_return.journal_entry_id AND je.company_id=p_company_id
        AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
        AND je.idempotency_key='sales-return:'||v_return.id::text
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='مرتجع POS مرتبط بقيد مفقود أو غير مرحّل';
    END IF;
    RETURN v_result || jsonb_build_object(
      'is_posted',true,'journal_entry_id',v_return.journal_entry_id,'duplicate',true
    );
  END IF;

  v_effective_cash_box := CASE
    WHEN v_original.payment_method='cash'
      THEN COALESCE(v_session.cash_box_id,p_cash_box_id,v_original.cash_box_id)
    ELSE NULL END;
  v_is_cash := v_original.payment_method IN ('cash','bank');
  IF v_original.payment_method='cash' AND v_effective_cash_box IS NULL THEN
    SELECT cb.id INTO v_effective_cash_box
    FROM public.cash_boxes cb
    WHERE cb.company_id=p_company_id
      AND COALESCE(cb.is_default,false) AND COALESCE(cb.is_active,false)
      AND NOT COALESCE(cb.is_closed,false) AND NOT COALESCE(cb.is_deleted,false)
      AND (cb.branch_id IS NULL OR cb.branch_id=p_branch_id)
    ORDER BY cb.created_at,cb.id LIMIT 1;
  END IF;

  IF v_effective_cash_box IS NOT NULL AND v_session.cash_box_id IS NULL THEN
    UPDATE public.pos_sessions SET cash_box_id=v_effective_cash_box
    WHERE id=v_session.id AND status='open';
    v_session.cash_box_id:=v_effective_cash_box;
  END IF;

  IF v_effective_cash_box IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cash_boxes cb
    WHERE cb.id=v_effective_cash_box AND cb.company_id=p_company_id
      AND COALESCE(cb.is_active,false) AND NOT COALESCE(cb.is_closed,false)
      AND NOT COALESCE(cb.is_deleted,false)
      AND (cb.branch_id IS NULL OR cb.branch_id=p_branch_id)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='صندوق رد مرتجع نقاط البيع غير صالح';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=p_company_id LIMIT 1;
  v_base_currency:=COALESCE(v_base_currency,'YER');

  SELECT COALESCE(r.total_amount,0),
         COALESCE(sum(i.tax_amount),0),
         COALESCE(sum(i.discount_amount),0),
         COALESCE(sum(i.quantity*COALESCE(i.cost_per_unit_base,i.cost_per_unit,0)),0)
    INTO v_total,v_tax,v_discount,v_returned_cost_base
  FROM public.pos_returns r
  LEFT JOIN public.pos_return_items i ON i.return_id=r.id
  WHERE r.id=v_return_id
  GROUP BY r.total_amount;

  IF v_total<=0 OR v_tax<0 OR v_discount<0 OR v_tax+v_discount>v_total+0.01
     OR p_exchange_rate IS NULL OR p_exchange_rate<=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='إجمالي أو ضريبة أو خصم أو تكلفة مرتجع POS غير صالحة';
  END IF;
  v_refund_amount:=v_total-v_discount;
  v_total_base:=round(v_total/p_exchange_rate,2);
  v_tax_base:=round(v_tax/p_exchange_rate,2);
  v_discount_base:=round(v_discount/p_exchange_rate,2);
  v_net:=v_total_base-v_tax_base-v_discount_base;
  IF v_net<0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='صافي مردودات المبيعات غير صالح';
  END IF;

  SELECT id INTO v_return_account FROM public.chart_of_accounts
  WHERE company_id=p_company_id AND code='4010'
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  SELECT id INTO v_customer_account FROM public.chart_of_accounts
  WHERE company_id=p_company_id AND code='1300'
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  IF v_return_account IS NULL OR v_customer_account IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب مردودات المبيعات 4010 أو العملاء 1300 غير مهيأ';
  END IF;

  v_details:=jsonb_build_array();
  IF v_net>0 THEN
    v_details:=v_details||jsonb_build_array(jsonb_build_object(
      'account_id',v_return_account,'debit',v_net,'credit',0,
      'description','مردودات نقاط البيع - '||v_return.return_number
    ));
  END IF;
  IF v_tax_base>0 THEN
    SELECT id INTO v_tax_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='2140'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_tax_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب ضريبة المبيعات 2140 غير مهيأ';
    END IF;
    v_details:=v_details||jsonb_build_array(jsonb_build_object(
      'account_id',v_tax_account,'debit',v_tax_base,'credit',0,
      'description','عكس ضريبة مرتجع نقاط البيع - '||v_return.return_number
    ));
  END IF;

  IF v_is_cash THEN
    IF v_original.payment_method='bank' THEN
      SELECT id INTO v_cash_account FROM public.chart_of_accounts
      WHERE company_id=p_company_id AND code='1110'
        AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    ELSIF v_effective_cash_box IS NOT NULL THEN
      SELECT account_id INTO v_cash_account FROM public.cash_boxes
      WHERE id=v_effective_cash_box AND company_id=p_company_id;
    ELSE
      SELECT id INTO v_cash_account FROM public.chart_of_accounts
      WHERE company_id=p_company_id AND code='1100'
        AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    END IF;
    IF v_cash_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب رد النقدية أو البنك غير مهيأ';
    END IF;
  ELSE
    v_cash_account:=v_customer_account;
  END IF;

  v_details:=v_details||jsonb_build_array(jsonb_build_object(
    'account_id',v_cash_account,'debit',0,'credit',v_total_base-v_discount_base,
    'party_id',CASE WHEN NOT v_is_cash THEN v_original.customer_id::text ELSE NULL END,
    'party_type',CASE WHEN NOT v_is_cash AND v_original.customer_id IS NOT NULL THEN 'customer' ELSE NULL END,
    'cash_box_id',CASE WHEN v_original.payment_method='cash' THEN v_effective_cash_box::text ELSE NULL END,
    'description','رد قيمة مرتجع نقاط البيع - '||v_return.return_number
  ));

  IF v_returned_cost_base>0 THEN
    SELECT id INTO v_inventory_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='1200'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    SELECT id INTO v_cogs_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='5000'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_inventory_account IS NULL OR v_cogs_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب المخزون 1200 أو تكلفة المبيعات 5000 غير مهيأ';
    END IF;
    v_details:=v_details||jsonb_build_array(
      jsonb_build_object('account_id',v_inventory_account,'debit',v_returned_cost_base,'credit',0,
        'description','استعادة تكلفة مخزون مرتجع نقاط البيع - '||v_return.return_number),
      jsonb_build_object('account_id',v_cogs_account,'debit',0,'credit',v_returned_cost_base,
        'description','عكس تكلفة المبيعات لمرتجع نقاط البيع - '||v_return.return_number)
    );
  END IF;

  v_journal_result:=public.post_journal_entry_v3(
    p_company_id,p_period_id,COALESCE(v_return.created_at::date,current_date),
    'مرتجع نقاط البيع رقم '||v_return.return_number,
    v_return.return_number,v_actor,'ADJUSTMENT',v_details,v_base_currency,1,
    v_effective_cash_box,NULL,p_branch_id,v_original.customer_id,
    'sales-return:'||v_return_id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='فشل القيد المحاسبي؛ تم التراجع عن مرتجع نقاط البيع وحركات المخزون';
  END IF;
  v_journal_id:=(v_journal_result->>'entry_id')::uuid;

  IF COALESCE(v_session.total_sales,0)+0.01<v_refund_amount
     OR (v_original.payment_method='cash' AND COALESCE(v_session.total_cash,0)+0.01<(v_total-v_discount))
     OR (v_original.payment_method='card' AND COALESCE(v_session.total_card,0)+0.01<(v_total-v_discount))
     OR (v_original.payment_method IN ('bank','transfer') AND COALESCE(v_session.total_transfer,0)+0.01<(v_total-v_discount))
     OR (v_original.payment_method='wallet' AND COALESCE(v_session.total_wallet,0)+0.01<(v_total-v_discount)) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='إجماليات جلسة POS لا تغطي قيمة المرتجع؛ تم إيقاف الترحيل للمراجعة';
  END IF;

  UPDATE public.pos_sessions
  SET total_sales=GREATEST(COALESCE(total_sales,0)-v_refund_amount,0),
      total_cash=CASE WHEN v_original.payment_method='cash'
        THEN GREATEST(COALESCE(total_cash,0)-(v_total-v_discount),0) ELSE total_cash END,
      total_card=CASE WHEN v_original.payment_method='card'
        THEN GREATEST(COALESCE(total_card,0)-(v_total-v_discount),0) ELSE total_card END,
      total_transfer=CASE WHEN v_original.payment_method IN ('bank','transfer')
        THEN GREATEST(COALESCE(total_transfer,0)-(v_total-v_discount),0) ELSE total_transfer END,
      total_wallet=CASE WHEN v_original.payment_method='wallet'
        THEN GREATEST(COALESCE(total_wallet,0)-(v_total-v_discount),0) ELSE total_wallet END
  WHERE id=v_session.id AND status='open';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت جلسة POS أثناء تحديث إجماليات المرتجع';
  END IF;

  UPDATE public.pos_returns
  SET journal_entry_id=v_journal_id,is_posted=true,posted_at=now(),
      posting_error=NULL,cash_box_id=v_effective_cash_box,
      discount_amount=v_discount,tax_amount=v_tax
  WHERE id=v_return_id AND company_id=p_company_id
    AND COALESCE(is_posted,false)=false AND journal_entry_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تعارض أثناء تثبيت قيد مرتجع نقاط البيع';
  END IF;

  RETURN v_result||jsonb_build_object(
    'is_posted',true,'journal_entry_id',v_journal_id,'duplicate',COALESCE((v_result->>'duplicate')::boolean,false)
  );
END;
$function$
;


CREATE OR REPLACE FUNCTION public.post_voucher_v1(p_voucher_kind text, p_voucher_id uuid, p_operation_id uuid, p_cash_box_id uuid DEFAULT NULL::uuid, p_period_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_company_id uuid;
  v_hash text;
  v_existing record;
  v_result jsonb;
BEGIN
  IF v_actor IS NULL OR p_operation_id IS NULL OR p_voucher_id IS NULL
     OR p_voucher_kind NOT IN ('receipt','payment') THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='بيانات ترحيل السند أو جلسة المستخدم غير صالحة';
  END IF;
  IF p_voucher_kind='receipt' THEN
    SELECT company_id INTO v_company_id FROM public.receipt_vouchers WHERE id=p_voucher_id;
  ELSE
    SELECT company_id INTO v_company_id FROM public.payment_vouchers WHERE id=p_voucher_id;
  END IF;
  IF v_company_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='السند غير موجود';
  END IF;
  IF NOT private.has_company_permission(v_company_id,'payments','approve') THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='Voucher posting requires the independent payments.approve permission';
  END IF;
  v_hash := md5(jsonb_build_object('kind',p_voucher_kind,'voucher_id',p_voucher_id,'cash_box_id',p_cash_box_id,'period_id',p_period_id)::text);
  PERFORM pg_advisory_xact_lock(hashtextextended('voucher-post-operation:'||p_operation_id::text,0));
  SELECT * INTO v_existing FROM public.offline_operation_inbox WHERE operation_id=p_operation_id FOR UPDATE;
  IF FOUND THEN
    IF v_existing.operation_type<>p_voucher_kind||'_voucher.post'
       OR v_existing.company_id IS DISTINCT FROM v_company_id
       OR v_existing.created_by IS DISTINCT FROM v_actor
       OR v_existing.payload_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: معرّف عملية الترحيل مستخدم ببيانات مختلفة';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result,'{duplicate}','true'::jsonb,true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='عملية ترحيل السند قيد المعالجة';
  END IF;
  INSERT INTO public.offline_operation_inbox(operation_id,company_id,operation_type,payload_hash,status,created_by)
  VALUES(p_operation_id,v_company_id,p_voucher_kind||'_voucher.post',v_hash,'processing',v_actor);
  v_result := public.post_voucher_header_core_v1(p_voucher_kind,p_voucher_id,v_actor,p_cash_box_id,p_period_id);
  UPDATE public.offline_operation_inbox SET status='completed',result=v_result,completed_at=now()
  WHERE operation_id=p_operation_id;
  RETURN v_result;
END;
$function$
;


-- Harden every public SECURITY DEFINER routine against mutable search_path resolution.
REVOKE CREATE ON SCHEMA public FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

DO $rbac_search_path$
DECLARE
  v_function record;
BEGIN
  FOR v_function IN
    SELECT p.oid::regprocedure AS signature
    FROM pg_catalog.pg_proc p
    JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.prosecdef
  LOOP
    EXECUTE format(
      'ALTER FUNCTION %s SET search_path = pg_catalog, public, auth, extensions, storage, private, pg_temp',
      v_function.signature
    );
  END LOOP;
END;
$rbac_search_path$;


COMMIT;
