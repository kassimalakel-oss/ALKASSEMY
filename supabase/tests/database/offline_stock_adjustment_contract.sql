-- Read-only contract for idempotent offline stock adjustment replay.
DO $contract$
DECLARE
  v_rpc oid;
  v_definition text;
BEGIN
  SELECT p.oid, pg_get_functiondef(p.oid)
    INTO v_rpc, v_definition
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'sync_stock_adjustment_v1'
    AND pg_get_function_identity_arguments(p.oid) =
      'p_operation_id uuid, p_payload jsonb';

  IF v_rpc IS NULL THEN
    RAISE EXCEPTION 'Missing public.sync_stock_adjustment_v1(uuid,jsonb)';
  END IF;
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_rpc) THEN
    RAISE EXCEPTION 'Stock adjustment sync RPC must remain SECURITY DEFINER';
  END IF;
  IF position('offline_operation_inbox' IN v_definition) = 0
     OR position('payload_hash' IN v_definition) = 0
     OR position('pg_advisory_xact_lock' IN v_definition) = 0
     OR position('apply_stock_adjustment_delta_atomic_v1' IN v_definition) = 0
     OR position('CONFLICT:' IN v_definition) = 0
     OR position('duplicate' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Stock adjustment sync RPC is missing replay/idempotency safeguards';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM pg_proc p,
         LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid = v_rpc
      AND a.privilege_type = 'EXECUTE'
      AND a.grantee IN (0, (SELECT oid FROM pg_roles WHERE rolname = 'anon'))
  ) THEN
    RAISE EXCEPTION 'PUBLIC/anon must not execute stock adjustment sync RPC';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc p,
         LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid = v_rpc
      AND a.privilege_type = 'EXECUTE'
      AND a.grantee = (SELECT oid FROM pg_roles WHERE rolname = 'authenticated')
  ) THEN
    RAISE EXCEPTION 'Authenticated role must have explicit stock adjustment sync permission';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'offline_operation_inbox'
      AND c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'Private offline operation inbox with RLS must exist';
  END IF;
  RAISE NOTICE 'OFFLINE_STOCK_ADJUSTMENT_CONTRACT: PASS';
END;
$contract$;
