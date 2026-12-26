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

  IF NOT private.is_company_admin(v_company_id)
     AND NOT private.can_access_branch(v_company_id,p_branch_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='لا يمكن إسناد أو إزالة مستخدم من فرع خارج نطاق وصول المدير';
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
  v_branch_access jsonb := '{}'::jsonb;
  v_default_branch_id uuid;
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

  IF NOT private.is_company_admin(v_company_id) AND EXISTS (
    SELECT 1 FROM unnest(p_branch_ids) AS selected(branch_id)
    WHERE NOT private.can_access_branch(v_company_id,selected.branch_id)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='لا يمكن إسناد مستخدم إلى فرع خارج نطاق وصول المدير';
  END IF;

  IF NULLIF(btrim(COALESCE(p_full_name,'')),'') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='اسم المستخدم مطلوب';
  END IF;

  SELECT COALESCE(
    jsonb_object_agg(ub.branch_id::text,COALESCE(ub.access_level,'write')),
    '{}'::jsonb
  ) INTO v_branch_access
  FROM public.user_branches ub
  WHERE ub.user_id=p_user_id AND ub.company_id=v_company_id;

  v_default_branch_id:=CASE
    WHEN v_target.default_branch_id=ANY(p_branch_ids)
      THEN v_target.default_branch_id
    ELSE p_branch_ids[1]
  END;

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
  SELECT p_user_id,x,v_company_id,(x=v_default_branch_id),
         COALESCE(v_branch_access->>x::text,'write'),v_actor_id,now(),now()
  FROM unnest(p_branch_ids) AS b(x);

  UPDATE public.user_profiles
  SET default_branch_id=v_default_branch_id,
      current_branch_id=CASE
        WHEN current_branch_id=ANY(p_branch_ids) THEN current_branch_id
        ELSE v_default_branch_id END,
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
