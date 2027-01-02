-- Contract checks for offline product master-data revisions and opening-stock snapshots.
DO $contract$
DECLARE
  v_update oid;
  v_delete oid;
  v_opening text;
  v_update_def text;
  v_delete_def text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='products'
      AND column_name='document_version' AND data_type='integer'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='products'
      AND column_name='last_sync_operation_id' AND data_type='uuid'
  ) THEN
    RAISE EXCEPTION 'Products must expose versioned offline sync metadata';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='stock_movements'
      AND column_name='source_unit_cost'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='stock_movements'
      AND column_name='source_currency_code'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='stock_movements'
      AND column_name='fx_rate'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='stock_movements'
      AND column_name='fx_snapshot_at'
  ) THEN
    RAISE EXCEPTION 'Opening stock movements must retain source-cost and FX snapshot fields';
  END IF;

  SELECT pg_get_functiondef(
    'public.create_product_with_opening_stocks_v1(jsonb,jsonb,jsonb,uuid)'::regprocedure
  ) INTO v_opening;
  IF position('opening_date' IN v_opening)=0
     OR position('v_opening_date' IN v_opening)=0
     OR position('source_unit_cost' IN v_opening)=0
     OR position('fx_snapshot_at' IN v_opening)=0 THEN
    RAISE EXCEPTION 'Atomic product opening-stock RPC must honor the queued date and persist the FX snapshot';
  END IF;

  SELECT p.oid, pg_get_functiondef(p.oid)
    INTO v_update, v_update_def
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='sync_product_update_v1'
    AND pg_get_function_identity_arguments(p.oid)='p_operation_id uuid, p_payload jsonb';
  SELECT p.oid, pg_get_functiondef(p.oid)
    INTO v_delete, v_delete_def
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='sync_product_delete_v1'
    AND pg_get_function_identity_arguments(p.oid)='p_operation_id uuid, p_payload jsonb';

  IF v_update IS NULL OR v_delete IS NULL THEN
    RAISE EXCEPTION 'Missing idempotent product update/delete RPCs';
  END IF;
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid=v_update)
     OR NOT (SELECT prosecdef FROM pg_proc WHERE oid=v_delete) THEN
    RAISE EXCEPTION 'Product sync RPCs must use their audited SECURITY DEFINER boundary';
  END IF;
  IF position('offline_operation_inbox' IN v_update_def)=0
     OR position('payload_hash' IN v_update_def)=0
     OR position('expected_version' IN v_update_def)=0
     OR position('STALE_DOCUMENT_VERSION' IN v_update_def)=0
     OR position('document_version = p.document_version + 1' IN v_update_def)=0 THEN
    RAISE EXCEPTION 'Product update RPC is missing idempotency or optimistic concurrency';
  END IF;
  IF position('offline_operation_inbox' IN v_delete_def)=0
     OR position('payload_hash' IN v_delete_def)=0
     OR position('expected_version' IN v_delete_def)=0
     OR position('STALE_DOCUMENT_VERSION' IN v_delete_def)=0
     OR position('is_active=false' IN v_delete_def)=0 THEN
    RAISE EXCEPTION 'Product delete RPC must be an idempotent soft delete with version checks';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_proc p,
      LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a
    WHERE p.oid IN (v_update,v_delete)
      AND a.privilege_type='EXECUTE'
      AND a.grantee IN (0,(SELECT oid FROM pg_roles WHERE rolname='anon'))
  ) THEN
    RAISE EXCEPTION 'PUBLIC/anon must not execute product sync RPCs';
  END IF;
  IF EXISTS (
    SELECT required.oid
    FROM (VALUES(v_update),(v_delete)) required(oid)
    WHERE NOT EXISTS (
      SELECT 1 FROM pg_proc p,
        LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a
      WHERE p.oid=required.oid
        AND a.privilege_type='EXECUTE'
        AND a.grantee=(SELECT oid FROM pg_roles WHERE rolname='authenticated')
    )
  ) THEN
    RAISE EXCEPTION 'Authenticated must have explicit product sync RPC execution rights';
  END IF;

  RAISE NOTICE 'OFFLINE_PRODUCT_MASTER_SYNC_CONTRACT: PASS';
END;
$contract$;
