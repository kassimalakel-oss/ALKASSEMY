-- Harden company branch membership writes.
-- All membership and default-branch changes are performed in one transaction.
CREATE OR REPLACE FUNCTION public.set_company_user_branch_v1(
  p_user_id uuid,
  p_branch_id uuid,
  p_access_level text DEFAULT 'write',
  p_is_default boolean DEFAULT false,
  p_remove boolean DEFAULT false
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $branch_rbac$
DECLARE
  v_company_id uuid;
  v_target_company_id uuid;
  v_access_level text := lower(btrim(COALESCE(p_access_level,'write')));
  v_existing_id uuid;
  v_was_default boolean := false;
  v_next_branch_id uuid;
  v_profile_default_branch_id uuid;
  v_profile_current_branch_id uuid;
  v_reset_default boolean := false;
  v_make_default boolean := COALESCE(p_is_default,false);
BEGIN
  IF (SELECT auth.uid()) IS NULL OR p_user_id IS NULL OR p_branch_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Authenticated user and branch are required';
  END IF;

  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id=(SELECT auth.uid()) AND COALESCE(up.is_active,false)
  FOR UPDATE;
  IF NOT FOUND OR v_company_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Active company administrator is required';
  END IF;

  IF NOT (
    private.is_company_admin(v_company_id)
    OR private.has_company_permission(v_company_id,'settings','manage_users')
    OR private.has_company_permission(v_company_id,'users','update')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='User branch management permission required';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('company-user-branches:'||p_user_id::text,0)
  );

  SELECT up.company_id INTO v_target_company_id
  FROM public.user_profiles up
  WHERE up.id=p_user_id AND COALESCE(up.is_active,false)
  FOR UPDATE;
  IF NOT FOUND OR v_target_company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Target user is not active in this company';
  END IF;

  PERFORM 1 FROM public.company_branches b
  WHERE b.id=p_branch_id AND b.company_id=v_company_id AND COALESCE(b.is_active,false)
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Branch is not active in the same company';
  END IF;

  SELECT up.default_branch_id,up.current_branch_id
  INTO v_profile_default_branch_id,v_profile_current_branch_id
  FROM public.user_profiles up
  WHERE up.id=p_user_id AND up.company_id=v_company_id
  FOR UPDATE;

  SELECT ub.id,COALESCE(ub.is_default,false)
  INTO v_existing_id,v_was_default
  FROM public.user_branches ub
  WHERE ub.user_id=p_user_id AND ub.company_id=v_company_id AND ub.branch_id=p_branch_id
  FOR UPDATE;

  IF COALESCE(p_remove,false) THEN
    IF v_existing_id IS NULL
       AND v_profile_default_branch_id IS DISTINCT FROM p_branch_id
       AND v_profile_current_branch_id IS DISTINCT FROM p_branch_id THEN
      RETURN true;
    END IF;
    IF v_existing_id IS NOT NULL THEN
      DELETE FROM public.user_branches
      WHERE id=v_existing_id AND user_id=p_user_id AND company_id=v_company_id;
    END IF;
    v_reset_default := v_was_default
      OR v_profile_default_branch_id IS NOT DISTINCT FROM p_branch_id;

    SELECT b.id INTO v_next_branch_id
    FROM public.user_branches ub
    JOIN public.company_branches b
      ON b.id=ub.branch_id AND b.company_id=ub.company_id
    WHERE ub.user_id=p_user_id AND ub.company_id=v_company_id
      AND COALESCE(b.is_active,false)
    ORDER BY COALESCE(ub.is_default,false) DESC,
             COALESCE(b.is_headquarters,false) DESC,
             b.created_at,b.id
    LIMIT 1;

    UPDATE public.user_profiles
    SET default_branch_id=CASE
          WHEN v_reset_default THEN v_next_branch_id
          ELSE default_branch_id END,
        current_branch_id=CASE
          WHEN current_branch_id=p_branch_id THEN v_next_branch_id
          ELSE current_branch_id END,
        updated_at=now()
    WHERE id=p_user_id AND company_id=v_company_id;

    IF v_reset_default THEN
      UPDATE public.user_branches
      SET is_default=(branch_id=v_next_branch_id),updated_at=now()
      WHERE user_id=p_user_id AND company_id=v_company_id;
    END IF;
    RETURN true;
  END IF;

  IF v_access_level NOT IN ('read','write','admin') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Branch access level must be read, write, or admin';
  END IF;
  IF v_access_level='admin' AND NOT private.is_company_admin(v_company_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Only the company administrator may grant branch admin access';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.user_branches ub
    WHERE ub.user_id=p_user_id AND ub.company_id=v_company_id
      AND COALESCE(ub.is_default,false)
  ) THEN
    v_make_default := true;
  END IF;

  IF v_make_default THEN
    UPDATE public.user_branches
    SET is_default=false,updated_at=now()
    WHERE user_id=p_user_id AND company_id=v_company_id
      AND branch_id<>p_branch_id AND COALESCE(is_default,false);
  END IF;

  IF v_existing_id IS NULL THEN
    INSERT INTO public.user_branches(
      user_id,branch_id,company_id,access_level,is_default,assigned_by,created_at,updated_at
    ) VALUES (
      p_user_id,p_branch_id,v_company_id,v_access_level,v_make_default,(SELECT auth.uid()),now(),now()
    );
  ELSE
    UPDATE public.user_branches
    SET access_level=v_access_level,
        is_default=v_make_default OR (COALESCE(is_default,false) AND NOT v_make_default),
        assigned_by=(SELECT auth.uid()),
        updated_at=now()
    WHERE id=v_existing_id;
  END IF;

  IF v_make_default THEN
    UPDATE public.user_profiles
    SET default_branch_id=p_branch_id,
        current_branch_id=COALESCE(current_branch_id,p_branch_id),
        updated_at=now()
    WHERE id=p_user_id AND company_id=v_company_id;
  ELSIF NOT EXISTS (
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=p_user_id AND up.default_branch_id IS NOT NULL
  ) THEN
    UPDATE public.user_profiles
    SET default_branch_id=p_branch_id,updated_at=now()
    WHERE id=p_user_id AND company_id=v_company_id;
  END IF;

  RETURN true;
END;
$branch_rbac$;

REVOKE ALL ON FUNCTION public.set_company_user_branch_v1(uuid,uuid,text,boolean,boolean)
  FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.set_company_user_branch_v1(uuid,uuid,text,boolean,boolean)
  TO authenticated;

-- Validate the profile's default branch against an actual active membership.
CREATE OR REPLACE FUNCTION private.validate_user_profile_default_branch()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $default_branch_guard$
BEGIN
  IF NEW.default_branch_id IS DISTINCT FROM OLD.default_branch_id
     AND NEW.default_branch_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1
       FROM public.user_branches ub
       JOIN public.company_branches b
         ON b.id=ub.branch_id AND b.company_id=ub.company_id
       WHERE ub.user_id=NEW.id
         AND ub.company_id=NEW.company_id
         AND ub.branch_id=NEW.default_branch_id
         AND COALESCE(b.is_active,false)
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='الفرع الافتراضي يجب أن يكون فرعاً نشطاً مسنداً للمستخدم ضمن شركته';
  END IF;
  RETURN NEW;
END;
$default_branch_guard$;

DROP TRIGGER IF EXISTS trg_validate_user_profile_default_branch ON public.user_profiles;
CREATE TRIGGER trg_validate_user_profile_default_branch
BEFORE UPDATE OF default_branch_id ON public.user_profiles
FOR EACH ROW EXECUTE FUNCTION private.validate_user_profile_default_branch();
REVOKE ALL ON FUNCTION private.validate_user_profile_default_branch() FROM PUBLIC,anon,authenticated;

-- Keep user_profiles.default_branch_id synchronized for every default
-- membership, including users provisioned through the invitation RPC.
CREATE OR REPLACE FUNCTION private.sync_user_profile_default_branch()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $sync_default_branch$
BEGIN
  IF COALESCE(NEW.is_default,false) THEN
    UPDATE public.user_profiles
    SET default_branch_id=NEW.branch_id,updated_at=now()
    WHERE id=NEW.user_id
      AND company_id=NEW.company_id
      AND default_branch_id IS DISTINCT FROM NEW.branch_id;
  END IF;
  RETURN NEW;
END;
$sync_default_branch$;

DROP TRIGGER IF EXISTS trg_sync_user_profile_default_branch ON public.user_branches;
CREATE TRIGGER trg_sync_user_profile_default_branch
AFTER INSERT OR UPDATE OF is_default,branch_id,company_id ON public.user_branches
FOR EACH ROW EXECUTE FUNCTION private.sync_user_profile_default_branch();
REVOKE ALL ON FUNCTION private.sync_user_profile_default_branch() FROM PUBLIC,anon,authenticated;

-- Replace legacy company policies with active-membership and company-admin scopes.
DROP POLICY IF EXISTS companies_authenticated_write ON public.companies;
DROP POLICY IF EXISTS "Company owners can manage company" ON public.companies;
DROP POLICY IF EXISTS "Company users can view company" ON public.companies;

CREATE POLICY rbac_active_company_member_read_companies
ON public.companies FOR SELECT TO authenticated
USING (
  private.is_platform_admin()
  OR EXISTS (
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=(SELECT auth.uid())
      AND up.company_id=companies.id
      AND COALESCE(up.is_active,false)
  )
);

CREATE POLICY rbac_company_admin_manage_companies
ON public.companies FOR ALL TO authenticated
USING (
  private.is_platform_admin()
  OR private.is_company_admin(id)
  OR private.has_company_permission(id,'settings','manage_company')
)
WITH CHECK (
  private.is_platform_admin()
  OR private.is_company_admin(id)
  OR private.has_company_permission(id,'settings','manage_company')
);
