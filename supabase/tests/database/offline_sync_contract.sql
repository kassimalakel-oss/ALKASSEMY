DO $$
DECLARE
  v_rpc oid;
  v_rpc_definition text;
  v_stock_trigger oid;
  v_stock_definition text;
BEGIN
  SELECT p.oid, pg_get_functiondef(p.oid)
    INTO v_rpc, v_rpc_definition
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'sync_sales_invoice_create_v1'
    AND pg_get_function_identity_arguments(p.oid) = 'p_operation_id uuid, p_payload jsonb';

  IF v_rpc IS NULL THEN
    RAISE EXCEPTION 'Missing public.sync_sales_invoice_create_v1(uuid,jsonb)';
  END IF;
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_rpc) THEN
    RAISE EXCEPTION 'Offline sales sync RPC must remain SECURITY DEFINER';
  END IF;
  -- Inspect the function ACL itself. has_function_privilege() also resolves
  -- inherited privileges and can obscure whether the migration revoked PUBLIC.
  IF EXISTS (
    SELECT 1
    FROM pg_proc p,
         LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid = v_rpc
      AND a.privilege_type = 'EXECUTE'
      AND a.grantee IN (0, (SELECT oid FROM pg_roles WHERE rolname = 'anon'))
  ) THEN
    RAISE EXCEPTION 'PUBLIC/anon must not have a direct EXECUTE grant on offline sales sync RPC';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc p,
         LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid = v_rpc
      AND a.privilege_type = 'EXECUTE'
      AND a.grantee = (SELECT oid FROM pg_roles WHERE rolname = 'authenticated')
  ) THEN
    RAISE EXCEPTION 'Authenticated role must have an explicit EXECUTE grant on offline sales sync RPC';
  END IF;

  IF position('pg_advisory_xact_lock' in v_rpc_definition) = 0
     OR position('payload_hash' in v_rpc_definition) = 0
     OR position('duplicate' in v_rpc_definition) = 0
     OR position('CONFLICT:' in v_rpc_definition) = 0
     OR position('offline_operation_inbox' in v_rpc_definition) = 0 THEN
    RAISE EXCEPTION 'Offline sales RPC is missing its idempotency/concurrency contract';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'offline_operation_inbox'
      AND c.relkind = 'r'
      AND c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'Offline operation inbox must exist with RLS enabled';
  END IF;
  IF has_table_privilege('anon', 'public.offline_operation_inbox', 'SELECT')
     OR has_table_privilege('authenticated', 'public.offline_operation_inbox', 'SELECT')
     OR has_table_privilege('anon', 'public.offline_operation_inbox', 'INSERT')
     OR has_table_privilege('authenticated', 'public.offline_operation_inbox', 'INSERT') THEN
    RAISE EXCEPTION 'API roles must not access the offline operation inbox directly';
  END IF;

  SELECT p.oid, pg_get_functiondef(p.oid)
    INTO v_stock_trigger, v_stock_definition
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'trg_stock_movement_apply';

  IF v_stock_trigger IS NULL THEN
    RAISE EXCEPTION 'Missing stock movement trigger function';
  END IF;
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_stock_trigger)
     OR position('FOR UPDATE' in v_stock_definition) = 0
     OR position('INSUFFICIENT_STOCK' in v_stock_definition) = 0 THEN
    RAISE EXCEPTION 'Stock movement trigger must lock balances and reject insufficient stock';
  END IF;
END
$$;

SELECT 'offline sales synchronization database contract: PASS' AS result;
