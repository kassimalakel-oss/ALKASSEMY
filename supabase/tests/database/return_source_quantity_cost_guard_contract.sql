DO $test$
DECLARE
  v_count integer;
  v_definition text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='sales_return_items'
      AND column_name='cost_per_unit_base' AND data_type='numeric'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='purchase_return_items'
      AND column_name='cost_per_unit_base' AND data_type='numeric'
  ) THEN
    RAISE EXCEPTION 'Return historical base-cost snapshot columns are missing';
  END IF;

  SELECT count(*) INTO v_count
  FROM pg_trigger
  WHERE NOT tgisinternal
    AND tgname IN (
      'trg_guard_sales_return_source_line',
      'trg_guard_purchase_return_source_line'
    );
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'Source-line return guards are not installed';
  END IF;

  SELECT pg_get_functiondef('public.guard_sales_return_source_line()'::regprocedure)
    INTO v_definition;
  IF position('FOR UPDATE' IN upper(v_definition)) = 0
     OR position('cost_per_unit_base' IN v_definition) = 0
     OR position('v_already_returned + NEW.quantity > v_source_quantity' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Sales return guard must lock source row, validate cumulative quantity, and snapshot historical cost';
  END IF;

  SELECT regexp_replace(pg_get_functiondef('public.guard_purchase_return_source_line()'::regprocedure),'[[:space:]]+','','g')
    INTO v_definition;
  IF position('FORUPDATE' IN upper(v_definition)) = 0
     OR (position('v_saved_cost' IN v_definition) = 0 OR position('(v_line_net-v_discount_share-v_bonus_share)/v_source_quantity/v_exchange_rate' IN v_definition) = 0)
     OR position('v_already_returned+NEW.quantity>v_source_quantity' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Purchase return guard must lock source row, validate cumulative quantity, and prefer the saved base-cost snapshot with a net-discount fallback';
  END IF;
END;
$test$;
