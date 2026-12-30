-- Historical offline UoM snapshots survive later master-data edits.
-- Run after stock_transfer_test_fixture.sql in the disposable CI database.
DO $test$
DECLARE
  v_snapshot record;
  v_rejected boolean := false;
  v_unit_id uuid := 'f7777777-7777-4777-8777-777777777706';
BEGIN
  INSERT INTO public.product_uoms (
    id, company_id, product_id, name, kind, factor_to_base,
    purchase_price, selling_price, is_base, is_active
  ) VALUES (
    v_unit_id,
    'f2222222-2222-4222-8222-222222222222',
    'f7777777-7777-4777-8777-777777777703',
    'Carton', 'packaging', 24, 240, 360, false, true
  );

  SELECT * INTO v_snapshot
  FROM public.resolve_product_uom_snapshot(
    'f2222222-2222-4222-8222-222222222222',
    'f7777777-7777-4777-8777-777777777703',
    24,
    jsonb_build_object(
      'selected_unit_id', v_unit_id,
      'selected_unit_name', 'Carton',
      'selected_quantity', 1,
      'unit_factor_to_base', 24
    )
  );

  IF v_snapshot.selected_unit_name <> 'Carton'
     OR v_snapshot.selected_quantity <> 1
     OR v_snapshot.unit_factor_to_base <> 24 THEN
    RAISE EXCEPTION 'PRODUCT_UOM_HISTORY_FAILED: initial transaction snapshot was not preserved';
  END IF;

  -- Change and deactivate the master unit after the offline transaction was
  -- created. The queued transaction must still resolve with its old factor.
  UPDATE public.product_uoms
  SET name = 'Carton revised',
      factor_to_base = 12,
      is_active = false
  WHERE id = v_unit_id;

  SELECT * INTO v_snapshot
  FROM public.resolve_product_uom_snapshot(
    'f2222222-2222-4222-8222-222222222222',
    'f7777777-7777-4777-8777-777777777703',
    24,
    jsonb_build_object(
      'selected_unit_id', v_unit_id,
      'selected_unit_name', 'Carton',
      'selected_quantity', 1,
      'unit_factor_to_base', 24
    )
  );

  IF v_snapshot.selected_unit_name <> 'Carton'
     OR v_snapshot.unit_factor_to_base <> 24 THEN
    RAISE EXCEPTION 'PRODUCT_UOM_HISTORY_FAILED: master-data edits changed an existing transaction snapshot';
  END IF;

  BEGIN
    PERFORM *
    FROM public.resolve_product_uom_snapshot(
      'f2222222-2222-4222-8222-222222222222',
      'f7777777-7777-4777-8777-777777777703',
      12,
      jsonb_build_object(
        'selected_unit_id', v_unit_id,
        'selected_unit_name', 'Carton',
        'selected_quantity', 1,
        'unit_factor_to_base', 24
      )
    );
  EXCEPTION WHEN SQLSTATE '22023' THEN
    v_rejected := true;
  END;

  IF NOT v_rejected THEN
    RAISE EXCEPTION 'PRODUCT_UOM_HISTORY_FAILED: inconsistent base quantity was accepted';
  END IF;

  RAISE NOTICE 'PRODUCT_UOM_HISTORICAL_SNAPSHOT_BEHAVIOR: PASS';
END;
$test$;
