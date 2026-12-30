-- Read-only schema contract for product UoM and packaging snapshots.
DO $contract$
DECLARE
  v_missing text;
BEGIN
  SELECT string_agg(required.table_name || '.' || required.column_name, ', ')
    INTO v_missing
  FROM (VALUES
    ('product_uoms','company_id'),
    ('product_uoms','product_id'),
    ('product_uoms','name'),
    ('product_uoms','kind'),
    ('product_uoms','factor_to_base'),
    ('product_uoms','barcode'),
    ('product_uoms','is_base'),
    ('sales_invoice_items','selected_unit_id'),
    ('sales_invoice_items','selected_quantity'),
    ('sales_invoice_items','unit_factor_to_base'),
    ('purchase_items','selected_unit_id'),
    ('purchase_items','selected_quantity'),
    ('purchase_items','unit_factor_to_base'),
    ('pos_transaction_items','selected_unit_id'),
    ('pos_transaction_items','selected_quantity'),
    ('pos_transaction_items','unit_factor_to_base'),
    ('sales_return_items','selected_unit_id'),
    ('sales_return_items','selected_quantity'),
    ('sales_return_items','unit_factor_to_base'),
    ('purchase_return_items','selected_unit_id'),
    ('purchase_return_items','selected_quantity'),
    ('purchase_return_items','unit_factor_to_base')
  ) AS required(table_name, column_name)
  LEFT JOIN information_schema.columns actual
    ON actual.table_schema = 'public'
   AND actual.table_name = required.table_name
   AND actual.column_name = required.column_name
  WHERE actual.column_name IS NULL;

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'PRODUCT_UOM_SCHEMA_FAILED: missing columns: %', v_missing;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'product_uoms'
      AND c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'PRODUCT_UOM_SCHEMA_FAILED: product_uoms RLS is disabled';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'product_uoms'
      AND policyname = 'product_uoms_select_company'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'product_uoms'
      AND policyname = 'product_uoms_insert_company'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'product_uoms'
      AND policyname = 'product_uoms_update_company'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'product_uoms'
      AND policyname = 'product_uoms_delete_company'
  ) THEN
    RAISE EXCEPTION 'PRODUCT_UOM_SCHEMA_FAILED: company-scoped policies are incomplete';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.products'::regclass
      AND tgname='products_sync_base_uom'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'PRODUCT_UOM_SCHEMA_FAILED: new products do not receive a base UoM';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.product_uoms'::regclass
      AND conname='product_uoms_base_active_guard'
  ) THEN
    RAISE EXCEPTION 'PRODUCT_UOM_SCHEMA_FAILED: base UoM can be deactivated';
  END IF;

  RAISE NOTICE 'PRODUCT_UOM_SCHEMA_CONTRACT: PASS';
END;
$contract$;
