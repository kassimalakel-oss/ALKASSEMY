-- Cross-check the Flutter document contract against the restored PostgreSQL schema.
-- This is a read-only contract assertion; it does not alter application data.
DO $$
DECLARE
  v_missing_columns text;
  v_missing_functions text;
  v_missing_triggers text;
BEGIN
  SELECT string_agg(format('%s.%s', required.table_name, required.column_name), ', ')
    INTO v_missing_columns
  FROM (VALUES
    ('sales_invoices','id'),
    ('sales_invoices','company_id'),
    ('sales_invoices','party_id'),
    ('sales_invoices','invoice_number'),
    ('sales_invoices','date'),
    ('sales_invoices','status'),
    ('sales_invoices','total_amount'),
    ('sales_invoices','paid_amount'),
    ('sales_invoices','remaining_amount'),
    ('sales_invoices','currency'),
    ('sales_invoices','exchange_rate'),
    ('sales_invoices','branch_id'),
    ('sales_invoices','warehouse_id'),
    ('sales_invoices','period_id'),
    ('sales_invoices','cash_box_id'),
    ('sales_invoices','is_posted'),
    ('sales_invoices','journal_entry_id'),
    ('sales_invoice_items','invoice_id'),
    ('sales_invoice_items','cost_per_unit_base'),
    ('sales_invoice_items','cost_currency_code'),
    ('purchases','id'),
    ('purchases','company_id'),
    ('purchases','party_id'),
    ('purchases','purchase_number'),
    ('purchases','date'),
    ('purchases','status'),
    ('purchases','total_amount'),
    ('purchases','paid_amount'),
    ('purchases','remaining_amount'),
    ('purchases','currency'),
    ('purchases','exchange_rate'),
    ('purchases','branch_id'),
    ('purchases','warehouse_id'),
    ('purchases','period_id'),
    ('purchases','cash_box_id'),
    ('purchases','is_posted'),
    ('purchases','journal_entry_id'),
    ('purchase_items','purchase_id'),
    ('sales_returns','id'),
    ('sales_returns','company_id'),
    ('sales_returns','party_id'),
    ('sales_returns','original_invoice_id'),
    ('sales_returns','return_number'),
    ('sales_returns','return_date'),
    ('sales_returns','total_amount'),
    ('sales_returns','status'),
    ('sales_returns','journal_entry_id'),
    ('purchase_returns','id'),
    ('purchase_returns','company_id'),
    ('purchase_returns','party_id'),
    ('purchase_returns','purchase_id'),
    ('purchase_returns','return_number'),
    ('purchase_returns','return_date'),
    ('purchase_returns','total_amount'),
    ('purchase_returns','status'),
    ('purchase_returns','journal_entry_id'),
    ('sales_return_items','return_id'),
    ('sales_return_items','source_item_id'),
    ('sales_return_items','cost_per_unit_base'),
    ('purchase_return_items','return_id'),
    ('purchase_return_items','source_item_id'),
    ('purchase_return_items','cost_per_unit_base'),
    ('receipt_vouchers','party_id'),
    ('receipt_vouchers','cash_box_id'),
    ('receipt_vouchers','period_id'),
    ('receipt_vouchers','journal_entry_id'),
    ('receipt_vouchers','source_document_type'),
    ('receipt_vouchers','source_document_id'),
    ('payment_vouchers','party_id'),
    ('payment_vouchers','cash_box_id'),
    ('payment_vouchers','period_id'),
    ('payment_vouchers','journal_entry_id'),
    ('payment_vouchers','source_document_type'),
    ('payment_vouchers','source_document_id'),
    ('party_transactions','reference_id'),
    ('party_transactions','reference_type'),
    ('party_transactions','amount'),
    ('party_transactions','type'),
    ('party_transactions','is_posted'),
    ('cash_box_transactions','base_currency_amount'),
    ('cash_box_transactions','journal_entry_id'),
    ('journal_details','base_currency_debit'),
    ('journal_details','base_currency_credit'),
    ('stock_movements','type'),
    ('stock_movements','reference_id'),
    ('stock_movements','reference_type'),
    ('stock_movements','reference_line_id'),
    ('stock_movements','reverses_movement_id'),
    ('offline_operation_inbox','operation_id'),
    ('offline_operation_inbox','payload_hash'),
    ('offline_operation_inbox','status')
  ) AS required(table_name, column_name)
  LEFT JOIN information_schema.columns actual
    ON actual.table_schema = 'public'
   AND actual.table_name = required.table_name
   AND actual.column_name = required.column_name
  WHERE actual.column_name IS NULL;

  IF v_missing_columns IS NOT NULL THEN
    RAISE EXCEPTION 'APP_DB_SCHEMA_CONTRACT_FAILED: missing columns: %', v_missing_columns;
  END IF;

  SELECT string_agg(signature, ', ')
    INTO v_missing_functions
  FROM unnest(ARRAY[
    'public.sync_sales_invoice_create_v1(uuid,jsonb)',
    'public.sync_purchase_invoice_create_v1(uuid,jsonb)',
    'public.sync_sales_return_create_v1(uuid,jsonb)',
    'public.sync_purchase_return_create_v1(uuid,jsonb)',
    'public.cancel_sales_invoice_v1(uuid,text)',
    'public.cancel_return_v1(text,uuid,text)',
    'public.post_voucher_v1(text,uuid,uuid,uuid,uuid)',
    'public.cancel_voucher_v1(text,uuid,text)',
    'public.sync_invoice_payment_create_v1(uuid,jsonb)',
    'public.cancel_invoice_payment_v1(text,uuid,text)'
  ]) AS required(signature)
  WHERE to_regprocedure(signature) IS NULL;

  IF v_missing_functions IS NOT NULL THEN
    RAISE EXCEPTION 'APP_DB_SCHEMA_CONTRACT_FAILED: missing RPCs: %', v_missing_functions;
  END IF;

  SELECT string_agg(required.trigger_name, ', ')
    INTO v_missing_triggers
  FROM (VALUES
    ('stock_movements','trg_stock_movements_apply'),
    ('sales_returns','trg_sync_flutter_sales_return_columns'),
    ('purchase_returns','trg_sync_flutter_purchase_return_columns'),
    ('sales_return_items','trg_guard_sales_return_source_line'),
    ('purchase_return_items','trg_guard_purchase_return_source_line'),
    ('sales_invoices','trg_guard_sales_invoice_linked_vouchers_cancel'),
    ('purchases','trg_guard_purchase_invoice_linked_vouchers_cancel')
  ) AS required(table_name, trigger_name)
  LEFT JOIN pg_trigger actual
    ON actual.tgrelid = format('public.%I', required.table_name)::regclass
   AND actual.tgname = required.trigger_name
   AND NOT actual.tgisinternal
  WHERE actual.oid IS NULL;

  IF v_missing_triggers IS NOT NULL THEN
    RAISE EXCEPTION 'APP_DB_SCHEMA_CONTRACT_FAILED: missing triggers: %', v_missing_triggers;
  END IF;

  IF to_regprocedure('public.guard_invoice_linked_vouchers_before_cancel()') IS NULL THEN
    RAISE EXCEPTION 'APP_DB_SCHEMA_CONTRACT_FAILED: missing linked invoice voucher cancellation guard';
  END IF;

  RAISE NOTICE 'APP_DB_SCHEMA_CONTRACT: PASS';
END
$$;
