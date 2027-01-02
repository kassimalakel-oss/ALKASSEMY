DO $$
DECLARE
  v_function regprocedure := 'public.create_company_zakat_calculation(jsonb,jsonb)'::regprocedure;
  v_expected_comment text := 'Captures row changes, authenticated actor, device/operation context, and request IP/user-agent when exposed by PostgREST headers.';
BEGIN
  IF has_function_privilege('anon', v_function, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute create_company_zakat_calculation';
  END IF;
  IF has_function_privilege('authenticated', v_function, 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must not execute create_company_zakat_calculation';
  END IF;
  IF NOT has_function_privilege('service_role', v_function, 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must execute create_company_zakat_calculation';
  END IF;
  IF obj_description('public.audit_log_trigger()'::regprocedure, 'pg_proc') IS DISTINCT FROM v_expected_comment THEN
    RAISE EXCEPTION 'audit_log_trigger comment does not match reconciled production metadata';
  END IF;
  RAISE NOTICE 'LIVE_ZAKAT_ACL_AND_AUDIT_COMMENT_RECONCILIATION: PASS';
END;
$$;
