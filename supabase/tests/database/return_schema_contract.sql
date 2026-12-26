DO $test$
DECLARE
  v_count integer;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='purchase_returns' AND column_name='return_date')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='purchase_returns' AND column_name='updated_at')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='purchase_returns' AND column_name='generic_return_id') THEN
    RAISE EXCEPTION 'purchase_returns Flutter compatibility columns are missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='sales_returns' AND column_name='return_date')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='sales_returns' AND column_name='updated_at')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='sales_returns' AND column_name='generic_return_id') THEN
    RAISE EXCEPTION 'sales_returns Flutter compatibility columns are missing';
  END IF;
  IF to_regclass('public.purchase_return_items') IS NULL OR to_regclass('public.sales_return_items') IS NULL THEN
    RAISE EXCEPTION 'Flutter return detail tables are missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='purchase_return_items' AND column_name='reason')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='sales_return_items' AND column_name='reason') THEN
    RAISE EXCEPTION 'Flutter return detail reason columns are missing';
  END IF;
  SELECT count(*) INTO v_count
  FROM information_schema.key_column_usage k
  WHERE k.table_schema='public'
    AND k.table_name IN ('purchase_return_items','sales_return_items')
    AND k.column_name='return_id'
    AND k.position_in_unique_constraint IS NOT NULL;
  IF v_count <> 2 THEN RAISE EXCEPTION 'return detail tables must have return_id foreign keys'; END IF;
  SELECT count(*) INTO v_count
  FROM information_schema.key_column_usage k
  WHERE k.table_schema='public'
    AND k.table_name IN ('purchase_return_items','sales_return_items')
    AND k.column_name='product_id'
    AND k.position_in_unique_constraint IS NOT NULL;
  IF v_count <> 2 THEN RAISE EXCEPTION 'return detail tables must expose product_id foreign-key relationships'; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_sync_flutter_purchase_return_columns' AND tgrelid='public.purchase_returns'::regclass AND NOT tgisinternal)
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_sync_flutter_sales_return_columns' AND tgrelid='public.sales_returns'::regclass AND NOT tgisinternal) THEN
    RAISE EXCEPTION 'Flutter return compatibility triggers are missing';
  END IF;
END;
$test$;
