DO $test$
DECLARE
  v_count integer;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='purchase_return_items'
      AND column_name='source_item_id' AND data_type='uuid'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='sales_return_items'
      AND column_name='source_item_id' AND data_type='uuid'
  ) THEN
    RAISE EXCEPTION 'return source_item_id columns are missing';
  END IF;

  SELECT count(*) INTO v_count
  FROM information_schema.key_column_usage
  WHERE table_schema='public'
    AND (table_name,constraint_name,column_name) IN (
      ('purchase_return_items','purchase_return_items_source_item_id_fkey','source_item_id'),
      ('sales_return_items','sales_return_items_source_item_id_fkey','source_item_id')
    );
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'return source_item_id foreign keys are missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname='public' AND indexname='idx_purchase_return_items_source_item_id'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname='public' AND indexname='idx_sales_return_items_source_item_id'
  ) THEN
    RAISE EXCEPTION 'return source_item_id indexes are missing';
  END IF;
END;
$test$;
