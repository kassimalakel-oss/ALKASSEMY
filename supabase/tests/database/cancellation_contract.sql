DO $$
DECLARE
  v_proc oid;
  v_definition text;
BEGIN
  SELECT p.oid, pg_get_functiondef(p.oid)
    INTO v_proc, v_definition
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'cancel_sales_invoice_v1'
    AND pg_get_function_identity_arguments(p.oid) = 'p_invoice_id uuid, p_reason text';

  IF v_proc IS NULL THEN
    RAISE EXCEPTION 'Missing public.cancel_sales_invoice_v1(uuid,text)';
  END IF;

  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_proc) THEN
    RAISE EXCEPTION 'Cancellation RPC must remain SECURITY DEFINER';
  END IF;

  IF position('offline_operation_inbox' in v_definition) = 0
     OR position('post_journal_entry_v3' in v_definition) = 0
     OR position('reverses_movement_id' in v_definition) = 0 THEN
    RAISE EXCEPTION 'Cancellation RPC is missing inbox, journal reversal, or stock reversal integration';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'stock_movements'
      AND indexdef ILIKE '%UNIQUE%'
      AND indexdef ILIKE '%reverses_movement_id%'
  ) THEN
    RAISE EXCEPTION 'Missing unique guard for one reversal per stock movement';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'sales_invoices'
      AND indexdef ILIKE '%UNIQUE%'
      AND indexdef ILIKE '%cancellation_operation_id%'
  ) THEN
    RAISE EXCEPTION 'Missing unique cancellation operation guard';
  END IF;

  IF has_function_privilege('anon', v_proc, 'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous role must not execute cancellation RPC';
  END IF;

  IF NOT has_function_privilege('authenticated', v_proc, 'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated role must execute cancellation RPC';
  END IF;
END
$$;

SELECT 'cancellation database contract: PASS' AS result;
