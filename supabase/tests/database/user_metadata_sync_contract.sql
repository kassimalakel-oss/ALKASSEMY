-- Contract for authoritative and tenant-scoped JWT metadata synchronization.
DO $contract$
DECLARE v_def text;
BEGIN
  IF to_regprocedure('public.get_user_metadata_sync_payload_v1(uuid)') IS NULL THEN
    RAISE EXCEPTION 'Missing metadata sync payload RPC';
  END IF;
  IF has_function_privilege('anon','public.get_user_metadata_sync_payload_v1(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute metadata sync RPC';
  END IF;
  IF NOT has_function_privilege('authenticated','public.get_user_metadata_sync_payload_v1(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must execute metadata sync RPC';
  END IF;

  IF to_regprocedure('public.get_company_user_ids_for_metadata_sync_v1(uuid,uuid)') IS NULL
     OR has_function_privilege('anon','public.get_company_user_ids_for_metadata_sync_v1(uuid,uuid)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.get_company_user_ids_for_metadata_sync_v1(uuid,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'Scoped metadata batch lookup RPC grants are incorrect';
  END IF;

  SELECT pg_get_functiondef(
    'public.get_user_metadata_sync_payload_v1(uuid)'::regprocedure
  ) INTO v_def;
  IF position('private.is_platform_admin' in v_def)=0
     OR position('private.has_company_permission' in v_def)=0
     OR position('private.platform_admins' in v_def)=0
     OR position('role_permissions' in v_def)=0
     OR position('is_active' in v_def)=0 THEN
    RAISE EXCEPTION 'Metadata sync RPC is missing platform, tenant, or active-permission checks';
  END IF;
END;
$contract$;
