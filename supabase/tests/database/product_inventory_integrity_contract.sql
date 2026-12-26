DO $contract$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes WHERE schemaname='public'
      AND indexname='products_company_barcode_normalized_uidx'
      AND indexdef ILIKE '%UNIQUE%'
  ) THEN RAISE EXCEPTION 'Missing company-scoped normalized barcode uniqueness index'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes WHERE schemaname='public'
      AND indexname='product_batches_company_product_batch_no_uidx'
      AND indexdef ILIKE '%UNIQUE%'
  ) THEN RAISE EXCEPTION 'Missing deterministic product batch uniqueness index'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='stock_movements'
      AND t.tgname='a_stock_purchase_batch_assign' AND NOT t.tgisinternal
  ) THEN RAISE EXCEPTION 'Missing purchase stock batch assignment trigger'; END IF;

  IF position('purchase_items' IN pg_get_functiondef(
    'public.assign_purchase_stock_batch_v1()'::regprocedure
  ))=0 OR position('product_batches' IN pg_get_functiondef(
    'public.assign_purchase_stock_batch_v1()'::regprocedure
  ))=0 THEN RAISE EXCEPTION 'Batch assignment function does not use source purchase metadata'; END IF;
END;
$contract$;
