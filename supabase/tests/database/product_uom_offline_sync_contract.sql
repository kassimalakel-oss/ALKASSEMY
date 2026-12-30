-- Contract for authenticated, idempotent offline UoM master-data sync.
DO $contract$
DECLARE
  v_rejected boolean := false;
  v_is_definer boolean;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='product_uoms'
      AND column_name='last_sync_operation_id'
  ) THEN
    RAISE EXCEPTION 'PRODUCT_UOM_OFFLINE_SYNC_FAILED: operation receipt column missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.products'::regclass
      AND tgname='products_seed_base_uom_after_insert'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'PRODUCT_UOM_OFFLINE_SYNC_FAILED: new-product base unit trigger missing';
  END IF;

  SELECT p.prosecdef INTO v_is_definer
  FROM pg_proc p
  WHERE p.oid='public.sync_product_uom_upsert_v1(uuid,jsonb)'::regprocedure;
  IF v_is_definer IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'PRODUCT_UOM_OFFLINE_SYNC_FAILED: sync RPC must be security definer';
  END IF;

  IF NOT has_function_privilege(
    'authenticated',
    'public.sync_product_uom_upsert_v1(uuid,jsonb)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'PRODUCT_UOM_OFFLINE_SYNC_FAILED: authenticated execute grant missing';
  END IF;

  IF position('STALE_PRODUCT_UOM_VERSION' IN pg_get_functiondef(
    'public.sync_product_uom_upsert_v1(uuid,jsonb)'::regprocedure
  )) = 0
     OR position('PENDING_PRODUCT_UOM_VERSION' IN pg_get_functiondef(
       'public.sync_product_uom_upsert_v1(uuid,jsonb)'::regprocedure
     )) = 0
     OR position('expected_last_sync_operation_id' IN pg_get_functiondef(
       'public.sync_product_uom_upsert_v1(uuid,jsonb)'::regprocedure
     )) = 0 THEN
    RAISE EXCEPTION 'PRODUCT_UOM_OFFLINE_SYNC_FAILED: optimistic concurrency guard missing';
  END IF;

  BEGIN
    PERFORM public.sync_product_uom_upsert_v1(gen_random_uuid(), '{}'::jsonb);
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_rejected := true;
  END;

  IF NOT v_rejected THEN
    RAISE EXCEPTION 'PRODUCT_UOM_OFFLINE_SYNC_FAILED: anonymous call was not rejected';
  END IF;

  RAISE NOTICE 'PRODUCT_UOM_OFFLINE_SYNC_CONTRACT: PASS';
END;
$contract$;
