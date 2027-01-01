-- Contract for the single forward recovery migration covering absent historical worker/journal effects.
DO $contract$
DECLARE
  v_definition text;
BEGIN
  IF to_regprocedure('integration_private.api_worker_schedule_cron()') IS NULL
     OR to_regprocedure('integration_private.api_schedule_inbound_worker()') IS NULL
     OR to_regprocedure('integration_private.api_worker_get_scheduler_token()') IS NULL
     OR to_regprocedure('public.integration_worker_get_scheduler_token()') IS NULL THEN
    RAISE EXCEPTION 'INTEGRATION_RECOVERY_FAILED: Vault-token scheduler functions are incomplete';
  END IF;

  SELECT pg_get_functiondef('integration_private.api_worker_schedule_cron()'::regprocedure)
    INTO v_definition;
  IF position('integration-dispatcher-token' in v_definition)=0
     OR position('x-integration-worker-token' in v_definition)=0
     OR position('integration-worker-service-role' in v_definition)>0
     OR position('request.jwt.claim.role' in v_definition)>0 THEN
    RAISE EXCEPTION 'INTEGRATION_RECOVERY_FAILED: dispatcher scheduler is not using the private Vault bearer token';
  END IF;

  SELECT pg_get_functiondef('integration_private.api_schedule_inbound_worker()'::regprocedure)
    INTO v_definition;
  IF position('integration-dispatcher-token' in v_definition)=0
     OR position('x-integration-worker-token' in v_definition)=0 THEN
    RAISE EXCEPTION 'INTEGRATION_RECOVERY_FAILED: inbound scheduler token contract is incomplete';
  END IF;

  SELECT pg_get_functiondef('integration_private.api_worker_get_scheduler_token()'::regprocedure)
    INTO v_definition;
  IF position('vault.decrypted_secrets' in v_definition)=0
     OR position('integration-dispatcher-token' in v_definition)=0 THEN
    RAISE EXCEPTION 'INTEGRATION_RECOVERY_FAILED: worker token lookup does not use Vault';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM unnest(ARRAY[
      'integration_private.api_worker_record_inbound_event(uuid,text,text,jsonb,timestamptz)',
      'integration_private.api_worker_claim_deliveries(integer)',
      'integration_private.api_worker_finish_delivery(uuid,boolean,integer,text,text,text)',
      'integration_private.api_worker_get_delivery_secret(uuid)',
      'integration_private.api_worker_get_inbound_endpoint(uuid)'
    ]::text[]) AS f(signature)
    WHERE position('request.jwt.claim.role' in pg_get_functiondef(f.signature::regprocedure))>0
  ) THEN
    RAISE EXCEPTION 'INTEGRATION_RECOVERY_FAILED: legacy request.jwt.claim.role guard remains in a service-role worker RPC';
  END IF;

  IF NOT has_function_privilege('service_role','integration_private.api_worker_claim_deliveries(integer)','EXECUTE')
     OR NOT has_function_privilege('service_role','integration_private.api_worker_record_inbound_event(uuid,text,text,jsonb,timestamptz)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.integration_worker_get_scheduler_token()','EXECUTE')
     OR has_function_privilege('authenticated','integration_private.api_worker_claim_deliveries(integer)','EXECUTE')
     OR has_function_privilege('authenticated','integration_private.api_worker_record_inbound_event(uuid,text,text,jsonb,timestamptz)','EXECUTE')
     OR has_function_privilege('authenticated','public.integration_worker_get_scheduler_token()','EXECUTE')
     OR has_function_privilege('service_role','integration_private.api_schedule_inbound_worker()','EXECUTE') THEN
    RAISE EXCEPTION 'INTEGRATION_RECOVERY_FAILED: worker execution ACLs are too broad or incomplete';
  END IF;

  IF to_regprocedure('integration_private.api_worker_store_scheduler_secret(text)') IS NOT NULL
     OR to_regprocedure('public.integration_worker_store_scheduler_secret(text)') IS NOT NULL THEN
    RAISE EXCEPTION 'INTEGRATION_RECOVERY_FAILED: obsolete service-role-JWT scheduler secret API remains';
  END IF;

  IF NOT has_function_privilege('authenticated',
       'public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)','EXECUTE')
     OR NOT has_function_privilege('service_role',
       'public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)','EXECUTE')
     OR has_function_privilege('anon',
       'public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)','EXECUTE') THEN
    RAISE EXCEPTION 'INTEGRATION_RECOVERY_FAILED: journal RPC execute permissions are incorrect';
  END IF;
END;
$contract$;
SELECT 'integration worker and journal recovery contract: PASS' AS result;
