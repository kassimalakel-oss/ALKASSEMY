DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE p.prokind='f' AND n.nspname IN ('public','private')
      AND NOT EXISTS (
        SELECT 1 FROM unnest(COALESCE(p.proconfig, ARRAY[]::text[])) cfg
        WHERE cfg LIKE 'search_path=%'
      )
  ) THEN
    RAISE EXCEPTION 'Application function without fixed search_path detected';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE p.prokind='f' AND p.prosecdef
      AND n.nspname IN ('public','private')
      AND has_function_privilege('anon',p.oid,'EXECUTE')
  ) THEN
    RAISE EXCEPTION 'anon can execute an application SECURITY DEFINER function';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname='get_user_permissions'
      AND position('p.name <> ''system.owner''' in pg_get_functiondef(p.oid))>0
  ) THEN
    RAISE EXCEPTION 'get_user_permissions must filter system.owner';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname='close_pos_session_v1'
      AND position('private.can_access_branch' in pg_get_functiondef(p.oid))>0
      AND position('private.is_company_admin' in pg_get_functiondef(p.oid))>0
      AND position('lower(COALESCE(v_profile.role' in pg_get_functiondef(p.oid))=0
      AND position('lower(COALESCE(v_profile.user_type' in pg_get_functiondef(p.oid))=0
  ) THEN
    RAISE EXCEPTION 'close_pos_session_v1 branch authorization is not hardened';
  END IF;
END
$$;
