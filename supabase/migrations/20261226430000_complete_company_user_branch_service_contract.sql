-- Complete company/user/branch write paths with transaction boundaries and tenant guards.

-- Company-level administrator identity belongs only to the registered principal.
WITH candidates AS MATERIALIZED (
  SELECT up.id,up.company_id,to_jsonb(up) AS old_data
  FROM public.user_profiles up
  JOIN public.companies c ON c.id=up.company_id
  WHERE lower(COALESCE(up.user_type,''))='admin'
    AND c.owner_id IS DISTINCT FROM up.id
    AND NOT EXISTS (
      SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=up.id
    )
),
changed AS (
  UPDATE public.user_profiles up
  SET user_type='user',updated_at=now()
  FROM candidates c
  WHERE up.id=c.id AND up.company_id=c.company_id
  RETURNING up.id,up.company_id,to_jsonb(up) AS new_data
)
INSERT INTO public.audit_logs(
  company_id,table_name,record_id,action,old_data,new_data,changed_at,data
)
SELECT ch.company_id,'user_profiles',ch.id::text,'UPDATE',
       c.old_data,ch.new_data,now(),
       jsonb_build_object('source','company_admin_identity_normalization')
FROM changed ch JOIN candidates c ON c.id=ch.id;

CREATE OR REPLACE FUNCTION private.guard_company_user_type()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $company_user_type$
BEGIN
  IF NEW.company_id IS NOT NULL
     AND lower(COALESCE(NEW.user_type,''))='admin'
     AND NOT EXISTS (
       SELECT 1 FROM public.companies c
       WHERE c.id=NEW.company_id AND c.owner_id=NEW.id
     )
     AND NOT EXISTS (
       SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=NEW.id
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='صفة مدير الشركة محجوزة لصاحب الشركة المسجل فقط';
  END IF;
  RETURN NEW;
END;
$company_user_type$;

DROP TRIGGER IF EXISTS trg_guard_company_user_type ON public.user_profiles;
CREATE TRIGGER trg_guard_company_user_type
BEFORE INSERT OR UPDATE OF company_id,user_type ON public.user_profiles
FOR EACH ROW EXECUTE FUNCTION private.guard_company_user_type();
REVOKE ALL ON FUNCTION private.guard_company_user_type() FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION private.guard_company_tenant_fields()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $company_guard$
BEGIN
  IF current_setting('request.jwt.claim.role',true)='authenticated'
     AND NOT private.is_platform_admin()
     AND (
       NEW.id IS DISTINCT FROM OLD.id
       OR NEW.owner_id IS DISTINCT FROM OLD.owner_id
       OR NEW.subscription_status IS DISTINCT FROM OLD.subscription_status
       OR NEW.trial_ends_at IS DISTINCT FROM OLD.trial_ends_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='لا يمكن تعديل هوية الشركة أو مالكها أو حالة اشتراكها من جلسة الشركة';
  END IF;
  RETURN NEW;
END;
$company_guard$;

DROP TRIGGER IF EXISTS trg_guard_company_tenant_fields ON public.companies;
CREATE TRIGGER trg_guard_company_tenant_fields
BEFORE UPDATE ON public.companies
FOR EACH ROW EXECUTE FUNCTION private.guard_company_tenant_fields();
REVOKE ALL ON FUNCTION private.guard_company_tenant_fields() FROM PUBLIC,anon,authenticated;

-- Parent links must remain inside one company. Headquarters changes are serialized
-- and committed with the branch insert/update rather than as a separate client write.
CREATE OR REPLACE FUNCTION private.guard_company_branch_scope_and_headquarters()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $branch_scope$
DECLARE
  v_parent_company uuid;
BEGIN
  IF TG_OP='UPDATE'
     AND NEW.company_id IS DISTINCT FROM OLD.company_id
     AND current_setting('request.jwt.claim.role',true)='authenticated'
     AND NOT private.is_platform_admin() THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='لا يمكن نقل فرع من شركة إلى شركة أخرى';
  END IF;

  IF NEW.parent_branch_id IS NOT NULL THEN
    IF NEW.parent_branch_id IS NOT DISTINCT FROM NEW.id THEN
      RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا يمكن جعل الفرع أباً لنفسه';
    END IF;
    SELECT b.company_id INTO v_parent_company
    FROM public.company_branches b
    WHERE b.id=NEW.parent_branch_id;
    IF NOT FOUND OR v_parent_company IS DISTINCT FROM NEW.company_id THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='الفرع الأب يجب أن يتبع الشركة نفسها';
    END IF;

    IF NEW.id IS NOT NULL AND EXISTS (
      WITH RECURSIVE parent_chain(id,parent_branch_id) AS (
        SELECT b.id,b.parent_branch_id
        FROM public.company_branches b
        WHERE b.id=NEW.parent_branch_id AND b.company_id=NEW.company_id
        UNION
        SELECT b.id,b.parent_branch_id
        FROM public.company_branches b
        JOIN parent_chain pc ON b.id=pc.parent_branch_id
        WHERE b.company_id=NEW.company_id
      )
      SELECT 1 FROM parent_chain WHERE id=NEW.id
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='تعيين الفرع الأب سيؤدي إلى دورة في هيكل الفروع';
    END IF;
  END IF;

  IF COALESCE(NEW.is_headquarters,false) AND NOT COALESCE(NEW.is_active,false) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن اعتماد فرع غير نشط كمقر رئيسي';
  END IF;

  IF COALESCE(NEW.is_headquarters,false) THEN
    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended('company-headquarters:'||NEW.company_id::text,0)
    );
    UPDATE public.company_branches
    SET is_headquarters=false,updated_at=now()
    WHERE company_id=NEW.company_id
      AND id IS DISTINCT FROM NEW.id
      AND COALESCE(is_headquarters,false);
  END IF;

  IF TG_OP='UPDATE'
     AND COALESCE(OLD.is_headquarters,false)
     AND COALESCE(OLD.is_active,false)
     AND NOT COALESCE(NEW.is_active,false) THEN
    NEW.is_headquarters=false;
  END IF;

  RETURN NEW;
END;
$branch_scope$;

DROP TRIGGER IF EXISTS trg_guard_company_branch_scope_and_headquarters ON public.company_branches;
CREATE TRIGGER trg_guard_company_branch_scope_and_headquarters
BEFORE INSERT OR UPDATE ON public.company_branches
FOR EACH ROW EXECUTE FUNCTION private.guard_company_branch_scope_and_headquarters();
REVOKE ALL ON FUNCTION private.guard_company_branch_scope_and_headquarters() FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION private.promote_headquarters_after_deactivation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $promote_hq$
DECLARE
  v_next_branch_id uuid;
BEGIN
  IF COALESCE(OLD.is_headquarters,false)
     AND COALESCE(OLD.is_active,false)
     AND NOT COALESCE(NEW.is_active,false) THEN
    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended('company-headquarters:'||NEW.company_id::text,0)
    );
    SELECT b.id INTO v_next_branch_id
    FROM public.company_branches b
    WHERE b.company_id=NEW.company_id
      AND b.id<>NEW.id
      AND COALESCE(b.is_active,false)
    ORDER BY COALESCE(b.is_headquarters,false) DESC,b.created_at,b.id
    LIMIT 1
    FOR UPDATE;
    IF v_next_branch_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='لا يمكن تعطيل آخر فرع نشط قبل إنشاء أو تفعيل فرع بديل';
    END IF;
    UPDATE public.company_branches
    SET is_headquarters=true,updated_at=now()
    WHERE id=v_next_branch_id AND company_id=NEW.company_id;
  END IF;
  RETURN NEW;
END;
$promote_hq$;

DROP TRIGGER IF EXISTS trg_promote_headquarters_after_deactivation ON public.company_branches;
CREATE TRIGGER trg_promote_headquarters_after_deactivation
AFTER UPDATE OF is_active ON public.company_branches
FOR EACH ROW EXECUTE FUNCTION private.promote_headquarters_after_deactivation();
REVOKE ALL ON FUNCTION private.promote_headquarters_after_deactivation() FROM PUBLIC,anon,authenticated;

-- A user can choose only their own default branch, and only from existing active memberships.
CREATE OR REPLACE FUNCTION public.set_my_default_branch_v1(p_branch_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $default_branch$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_company_id uuid;
BEGIN
  IF v_user_id IS NULL OR p_branch_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='جلسة المستخدم والفرع مطلوبان';
  END IF;

  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id=v_user_id AND COALESCE(up.is_active,false)
  FOR UPDATE;
  IF NOT FOUND OR v_company_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير نشط أو لا يتبع شركة';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('company-user-branches:'||v_user_id::text,0)
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.company_branches b
    JOIN public.user_branches ub
      ON ub.branch_id=b.id AND ub.company_id=b.company_id
    WHERE b.id=p_branch_id AND b.company_id=v_company_id
      AND ub.user_id=v_user_id AND COALESCE(b.is_active,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='يمكن اختيار فرع افتراضي من الفروع النشطة المسندة للمستخدم فقط';
  END IF;

  UPDATE public.user_branches
  SET is_default=false,updated_at=now()
  WHERE user_id=v_user_id AND company_id=v_company_id
    AND branch_id<>p_branch_id AND COALESCE(is_default,false);

  UPDATE public.user_branches
  SET is_default=true,updated_at=now()
  WHERE user_id=v_user_id AND company_id=v_company_id AND branch_id=p_branch_id;

  UPDATE public.user_profiles
  SET default_branch_id=p_branch_id,current_branch_id=p_branch_id,updated_at=now()
  WHERE id=v_user_id AND company_id=v_company_id;

  RETURN FOUND;
END;
$default_branch$;
REVOKE ALL ON FUNCTION public.set_my_default_branch_v1(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.set_my_default_branch_v1(uuid) TO authenticated;

-- Save editable profile fields, role, and the complete branch set atomically.
CREATE OR REPLACE FUNCTION public.save_company_user_v1(
  p_user_id uuid,
  p_full_name text,
  p_phone text,
  p_job_title text,
  p_department text,
  p_role_id uuid,
  p_branch_ids uuid[]
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $save_user$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_company_id uuid;
  v_target public.user_profiles%rowtype;
  v_role_name text;
  v_role_id uuid;
  v_branch_count integer;
  v_valid_branch_count integer;
  v_old_data jsonb;
BEGIN
  IF v_actor_id IS NULL OR p_user_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='جلسة المستخدم والملف المستهدف مطلوبان';
  END IF;

  SELECT up.company_id INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id=v_actor_id AND COALESCE(up.is_active,false)
  FOR UPDATE;
  IF NOT FOUND OR v_company_id IS NULL OR NOT (
    private.is_company_admin(v_company_id)
    OR private.has_company_permission(v_company_id,'settings','manage_users')
    OR private.has_company_permission(v_company_id,'users','update')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='صلاحية إدارة مستخدمي الشركة مطلوبة';
  END IF;

  IF p_user_id=v_actor_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='لا يمكن تغيير دور المستخدم أو فروعه من مسار تعديل ملفه الشخصي';
  END IF;

  SELECT * INTO v_target
  FROM public.user_profiles up
  WHERE up.id=p_user_id AND up.company_id=v_company_id
  FOR UPDATE;
  IF NOT FOUND OR NOT COALESCE(v_target.is_active,false) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم المستهدف غير نشط أو لا يتبع الشركة';
  END IF;

  IF EXISTS (SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=p_user_id)
     OR EXISTS (
       SELECT 1 FROM public.companies c
       WHERE c.id=v_company_id AND c.owner_id=p_user_id
     )
     OR lower(COALESCE(v_target.user_type,''))='admin' THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='حساب إدارة المنصة ومدير الشركة الرئيسي محميان من إعادة الإسناد';
  END IF;

  v_role_id := COALESCE(p_role_id,v_target.role_id);
  SELECT r.name INTO v_role_name
  FROM public.roles r
  WHERE r.id=v_role_id AND r.company_id=v_company_id
    AND COALESCE(r.is_active,false)
    AND NOT COALESCE(r.is_super_admin,false)
    AND lower(btrim(r.name))<>'admin';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='الدور المحدد غير نشط أو محمي أو لا يخص الشركة';
  END IF;

  IF NOT private.is_company_admin(v_company_id) AND EXISTS (
    SELECT 1 FROM public.role_permissions rp
    JOIN public.permissions p ON p.id=rp.permission_id
    WHERE rp.role_id=v_role_id
      AND COALESCE(p.is_active,false)
      AND NOT private.has_company_permission(v_company_id,p.module,p.action)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='لا يمكن إسناد دور يحتوي على صلاحيات لا يملكها مدير المستخدمين';
  END IF;

  SELECT count(DISTINCT x) INTO v_branch_count
  FROM unnest(COALESCE(p_branch_ids,ARRAY[]::uuid[])) AS x;
  SELECT count(*) INTO v_valid_branch_count
  FROM public.company_branches b
  WHERE b.id=ANY(COALESCE(p_branch_ids,ARRAY[]::uuid[]))
    AND b.company_id=v_company_id AND COALESCE(b.is_active,false);
  IF COALESCE(cardinality(p_branch_ids),0)=0
     OR v_branch_count<>cardinality(p_branch_ids)
     OR v_valid_branch_count<>v_branch_count THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='يجب اختيار فروع نشطة وغير مكررة من الشركة نفسها';
  END IF;

  IF NULLIF(btrim(COALESCE(p_full_name,'')),'') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='اسم المستخدم مطلوب';
  END IF;

  v_old_data:=jsonb_build_object(
    'profile',to_jsonb(v_target),
    'branches',COALESCE((
      SELECT jsonb_agg(to_jsonb(ub) ORDER BY ub.branch_id)
      FROM public.user_branches ub WHERE ub.user_id=p_user_id AND ub.company_id=v_company_id
    ),'[]'::jsonb)
  );

  UPDATE public.user_profiles
  SET full_name=btrim(p_full_name),
      phone=p_phone,
      job_title=p_job_title,
      department=p_department,
      role_id=v_role_id,
      role=v_role_name,
      updated_at=now()
  WHERE id=p_user_id AND company_id=v_company_id;

  DELETE FROM public.user_branches
  WHERE user_id=p_user_id AND company_id=v_company_id;

  INSERT INTO public.user_branches(
    user_id,branch_id,company_id,is_default,access_level,assigned_by,created_at,updated_at
  )
  SELECT p_user_id,x,v_company_id,(ord=1),'write',v_actor_id,now(),now()
  FROM unnest(p_branch_ids) WITH ORDINALITY AS b(x,ord);

  UPDATE public.user_profiles
  SET default_branch_id=p_branch_ids[1],
      current_branch_id=CASE
        WHEN current_branch_id=ANY(p_branch_ids) THEN current_branch_id
        ELSE p_branch_ids[1] END,
      updated_at=now()
  WHERE id=p_user_id AND company_id=v_company_id;

  INSERT INTO public.audit_logs(
    company_id,table_name,record_id,action,old_data,new_data,changed_by,changed_at,data
  ) VALUES (
    v_company_id,'user_profiles',p_user_id::text,'UPDATE',v_old_data,
    jsonb_build_object(
      'profile',(SELECT to_jsonb(up) FROM public.user_profiles up WHERE up.id=p_user_id),
      'branch_ids',to_jsonb(p_branch_ids)
    ),
    v_actor_id,now(),jsonb_build_object('source','save_company_user_v1')
  );

  RETURN true;
END;
$save_user$;
REVOKE ALL ON FUNCTION public.save_company_user_v1(uuid,text,text,text,text,uuid,uuid[]) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.save_company_user_v1(uuid,text,text,text,text,uuid,uuid[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.replace_company_user_branches_v1(
  p_user_id uuid,p_branch_ids uuid[]
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $replace_branches$
DECLARE
  v_target public.user_profiles%rowtype;
BEGIN
  SELECT * INTO v_target FROM public.user_profiles WHERE id=p_user_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='المستخدم غير موجود';
  END IF;
  RETURN public.save_company_user_v1(
    p_user_id,v_target.full_name,v_target.phone,v_target.job_title,
    v_target.department,v_target.role_id,p_branch_ids
  );
END;
$replace_branches$;
REVOKE ALL ON FUNCTION public.replace_company_user_branches_v1(uuid,uuid[]) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.replace_company_user_branches_v1(uuid,uuid[]) TO authenticated;
