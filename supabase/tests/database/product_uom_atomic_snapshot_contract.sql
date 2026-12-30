-- Behavioral contract for atomic transaction-time product UoM snapshots.
DO $contract$
DECLARE
  v_snapshot record;
  v_rejected boolean;
BEGIN
  SELECT * INTO v_snapshot
  FROM public.resolve_product_uom_snapshot(NULL, NULL, 1, '{}'::jsonb);

  IF v_snapshot.selected_unit_id IS NOT NULL
     OR v_snapshot.selected_unit_name IS NOT NULL
     OR v_snapshot.selected_quantity IS NOT NULL
     OR v_snapshot.unit_factor_to_base IS NOT NULL THEN
    RAISE EXCEPTION 'PRODUCT_UOM_SNAPSHOT_FAILED: legacy base-unit payload was not preserved as null';
  END IF;

  v_rejected := false;
  BEGIN
    PERFORM *
    FROM public.resolve_product_uom_snapshot(
      NULL, NULL, 1,
      jsonb_build_object('selected_quantity', 1)
    );
  EXCEPTION WHEN SQLSTATE '22023' THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'PRODUCT_UOM_SNAPSHOT_FAILED: incomplete unit snapshot was accepted';
  END IF;

  v_rejected := false;
  BEGIN
    PERFORM *
    FROM public.resolve_product_uom_snapshot(
      gen_random_uuid(),
      gen_random_uuid(),
      24,
      jsonb_build_object(
        'selected_unit_id', gen_random_uuid(),
        'selected_quantity', 1,
        'unit_factor_to_base', 24
      )
    );
  EXCEPTION WHEN SQLSTATE '22023' THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'PRODUCT_UOM_SNAPSHOT_FAILED: unknown or cross-company unit was accepted';
  END IF;

  IF position('selected_unit_id' IN pg_get_functiondef(
       'public.sync_sales_invoice_create_v1(uuid,jsonb)'::regprocedure
     )) = 0
     OR position('selected_unit_id' IN pg_get_functiondef(
       'public.sync_purchase_invoice_create_v1(uuid,jsonb)'::regprocedure
     )) = 0
     OR position('selected_unit_id' IN pg_get_functiondef(
       'public.create_pos_transaction_full_v2_core(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid)'::regprocedure
     )) = 0
     OR position('selected_unit_id' IN pg_get_functiondef(
       'public.sync_purchase_invoice_update_internal_v1(uuid,jsonb)'::regprocedure
     )) = 0
     OR position('selected_unit_id' IN pg_get_functiondef(
       'public.sync_return_create_core_v1(uuid,jsonb,text)'::regprocedure
     )) = 0
     OR position('selected_unit_id' IN pg_get_functiondef(
       'public.create_pos_return_full_v1_core(uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric)'::regprocedure
     )) = 0
     OR NOT EXISTS (
       SELECT 1 FROM information_schema.columns
       WHERE table_schema='public' AND table_name='pos_return_items'
         AND column_name='selected_unit_id'
     ) THEN
    RAISE EXCEPTION 'PRODUCT_UOM_SNAPSHOT_FAILED: atomic create RPCs do not persist snapshots';
  END IF;

  IF position('u.is_active = true' IN pg_get_functiondef(
    'public.resolve_product_uom_snapshot(uuid,uuid,numeric,jsonb)'::regprocedure
  )) > 0 THEN
    RAISE EXCEPTION 'PRODUCT_UOM_SNAPSHOT_FAILED: inactive units must remain valid for queued offline snapshots';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public'
      AND tablename='product_uoms'
      AND policyname='product_uoms_delete_company'
      AND qual='false'
  ) THEN
    RAISE EXCEPTION 'PRODUCT_UOM_SNAPSHOT_FAILED: hard delete must be disabled; use deactivation';
  END IF;

  RAISE NOTICE 'PRODUCT_UOM_ATOMIC_SNAPSHOT_CONTRACT: PASS';
END;
$contract$;
