
DO $migration$
DECLARE
  r record;
  v_def text;
  v_old text;
  v_new text;
  v_count integer;
BEGIN
  -- Pin a deterministic, safe search_path on every application function
  -- that currently inherits the caller/session search_path.
  FOR r IN
    SELECT p.oid, n.nspname
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE p.prokind='f'
      AND n.nspname IN ('public','private')
      AND NOT EXISTS (
        SELECT 1 FROM unnest(COALESCE(p.proconfig, ARRAY[]::text[])) cfg
        WHERE cfg LIKE 'search_path=%'
      )
  LOOP
    EXECUTE format(
      'ALTER FUNCTION %s SET search_path TO pg_catalog, public, auth, extensions, storage, private, pg_temp',
      r.oid::regprocedure
    );
  END LOOP;

  -- Never return the platform-only permission in ordinary company permission lists.
  SELECT pg_get_functiondef(p.oid) INTO v_def
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='get_user_permissions'
    AND pg_get_function_identity_arguments(p.oid)='p_user_id uuid';
  IF v_def IS NULL THEN RAISE EXCEPTION 'get_user_permissions(uuid) not found'; END IF;
  v_old := 'AND COALESCE(p.is_active, false);';
  v_new := 'AND COALESCE(p.is_active, false)' || chr(10) ||
           '    AND p.name <> ''system.owner'';';
  IF position(v_old in v_def)=0 THEN
    RAISE EXCEPTION 'Expected permission filter not found in get_user_permissions';
  END IF;
  v_def := replace(v_def, v_old, v_new);
  EXECUTE v_def;

  -- POS close must use the central company/branch identity, never a mutable
  -- profile role label such as "owner" as an authorization bypass.
  SELECT pg_get_functiondef(p.oid) INTO v_def
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='close_pos_session_v1'
    AND pg_get_function_identity_arguments(p.oid) =
      'p_session_id uuid, p_actual_cash numeric, p_user_id uuid, p_notes text';
  IF v_def IS NULL THEN RAISE EXCEPTION 'close_pos_session_v1 signature not found'; END IF;

  v_old := $old$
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
$old$;
  v_new := $new$
  IF v_session.branch_id IS NOT NULL
     AND NOT private.can_access_branch(v_session.company_id,v_session.branch_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم وصول إلى فرع جلسة POS';
  END IF;
  IF v_session.branch_id IS NOT NULL
     AND NOT private.is_company_admin(v_session.company_id)
     AND NOT private.is_platform_admin()
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_session.company_id
         AND ub.branch_id=v_session.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='يتطلب إغلاق جلسة POS صلاحية كتابة على الفرع';
  END IF;
$new$;
  v_count := (length(v_def)-length(replace(v_def,v_old,''))) / greatest(length(v_old),1);
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'Expected two duplicated POS branch guards, found %; refusing unsafe rewrite', v_count;
  END IF;
  v_def := replace(v_def,v_old,v_new);
  EXECUTE v_def;
END
$migration$;
