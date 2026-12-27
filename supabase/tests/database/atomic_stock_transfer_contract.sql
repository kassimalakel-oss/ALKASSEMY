-- Structural contract for the single atomic stock transfer write path.
DO $contract$
DECLARE
  v_rpc oid;
  v_definition text;
  v_legacy oid;
BEGIN
  SELECT p.oid,pg_get_functiondef(p.oid)
    INTO v_rpc,v_definition
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='sync_stock_transfer_v1'
    AND pg_get_function_identity_arguments(p.oid)=
      'p_operation_id uuid, p_payload jsonb';
  IF v_rpc IS NULL THEN
    RAISE EXCEPTION 'Missing public.sync_stock_transfer_v1(uuid,jsonb)';
  END IF;
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid=v_rpc) THEN
    RAISE EXCEPTION 'Stock transfer RPC must be SECURITY DEFINER';
  END IF;
  IF position('offline_operation_inbox' IN v_definition)=0
     OR position('payload_hash' IN v_definition)=0
     OR position('pg_advisory_xact_lock' IN v_definition)=0
     OR position('assert_company_branch_write_access' IN v_definition)=0
     OR position('transfer_out' IN v_definition)=0
     OR position('transfer_in' IN v_definition)=0
     OR position('stock_movement_batch_allocations' IN v_definition)=0
     OR position('duplicate' IN v_definition)=0
     OR position('CONFLICT:' IN v_definition)=0 THEN
    RAISE EXCEPTION 'Atomic stock transfer RPC is missing integrity/replay safeguards';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='stock_movements'
      AND t.tgname='a0_guard_stock_transfer_movement_write'
      AND NOT t.tgisinternal
  ) THEN
    RAISE EXCEPTION 'Direct transfer movement inserts must be guarded by the canonical RPC';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='stock_transfers'
      AND column_name='from_warehouse_id'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='stock_transfers'
      AND column_name='to_warehouse_id'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='stock_transfers'
      AND column_name='operation_id'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='stock_transfers'
      AND column_name='from_movement_id'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='stock_transfers'
      AND column_name='to_movement_id'
  ) THEN
    RAISE EXCEPTION 'Canonical stock transfer linkage columns are missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.stock_movement_batch_allocations'::regclass
      AND conname='stock_movement_batch_allocations_allocation_method_check'
      AND pg_get_constraintdef(oid) LIKE '%transfer%'
  ) THEN
    RAISE EXCEPTION 'Batch allocations must support transfer provenance';
  END IF;

  SELECT p.oid INTO v_legacy
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public'
    AND p.proname='transfer_stock_between_branches'
    AND pg_get_function_identity_arguments(p.oid)=
      'p_product_id uuid, p_from_branch_id uuid, p_to_branch_id uuid, p_quantity numeric, p_user_id uuid, p_notes text';
  IF v_legacy IS NOT NULL AND EXISTS (
    SELECT 1 FROM aclexplode(COALESCE(
      (SELECT proacl FROM pg_proc WHERE oid=v_legacy),
      acldefault('f',(SELECT proowner FROM pg_proc WHERE oid=v_legacy))
    )) a
    WHERE a.privilege_type='EXECUTE'
      AND a.grantee IN (0,(SELECT oid FROM pg_roles WHERE rolname='anon'),
                          (SELECT oid FROM pg_roles WHERE rolname='authenticated'))
  ) THEN
    RAISE EXCEPTION 'Legacy branch_inventory-only transfer RPC must not be executable by clients';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_proc p,
      LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a
    WHERE p.oid=v_rpc AND a.privilege_type='EXECUTE'
      AND a.grantee IN (0,(SELECT oid FROM pg_roles WHERE rolname='anon'))
  ) THEN
    RAISE EXCEPTION 'PUBLIC/anon must not execute the canonical stock transfer RPC';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p,
      LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a
    WHERE p.oid=v_rpc AND a.privilege_type='EXECUTE'
      AND a.grantee=(SELECT oid FROM pg_roles WHERE rolname='authenticated')
  ) THEN
    RAISE EXCEPTION 'Authenticated role must have explicit transfer RPC permission';
  END IF;

  RAISE NOTICE 'ATOMIC_STOCK_TRANSFER_CONTRACT: PASS';
END;
$contract$;
