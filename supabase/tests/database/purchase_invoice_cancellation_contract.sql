DO $test$
DECLARE
  v_cancel oid;
  v_definition text;
  v_return_guard text;
  v_atomic_guard text;
BEGIN
  SELECT p.oid,pg_get_functiondef(p.oid)
    INTO v_cancel,v_definition
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public'
     AND p.oid=to_regprocedure('public.cancel_purchase_invoice_v1(uuid,text)');

  IF v_cancel IS NULL THEN
    RAISE EXCEPTION 'Missing public.cancel_purchase_invoice_v1(uuid,text)';
  END IF;
  IF (SELECT prosecdef FROM pg_proc WHERE oid=v_cancel) THEN
    RAISE EXCEPTION 'Purchase cancellation must remain SECURITY INVOKER while RLS/grants are deferred';
  END IF;
  IF position('offline_operation_inbox' in v_definition)=0
     OR position('payload_hash' in v_definition)=0
     OR position('pg_advisory_xact_lock' in v_definition)=0
     OR position('FOR UPDATE' in upper(v_definition))=0 THEN
    RAISE EXCEPTION 'Purchase cancellation is missing row locking or idempotency';
  END IF;
  IF position('post_journal_entry_v3' in v_definition)=0
     OR position('reverses_movement_id' in v_definition)=0
     OR position('reversal_out' in v_definition)=0
     OR position('purchase_cancellation' in v_definition)=0 THEN
    RAISE EXCEPTION 'Purchase cancellation is missing atomic journal or stock reversal';
  END IF;
  IF position('reverses_transaction_id' in v_definition)=0
     OR position('purchase_invoice' in v_definition)=0 THEN
    RAISE EXCEPTION 'Purchase cancellation is missing linked supplier-ledger reversal';
  END IF;
  IF position('public.payments' in v_definition)=0
     OR position('public.payment_vouchers' in v_definition)=0
     OR position('public.purchase_returns' in v_definition)=0 THEN
    RAISE EXCEPTION 'Purchase cancellation must reject active linked allocations and returns';
  END IF;
  IF position('movement_type_direction' in v_definition)=0
     OR position('historical stock valuation' in v_definition)=0
     OR position('public.purchase_items' in v_definition)=0 THEN
    RAISE EXCEPTION 'Purchase cancellation must protect downstream stock consumption';
  END IF;
  IF position('user_profiles' in v_definition)=0
     OR position('user_branches' in v_definition)=0 THEN
    RAISE EXCEPTION 'Purchase cancellation must enforce company and branch authorization';
  END IF;

  SELECT pg_get_functiondef('public.guard_purchase_invoice_atomic_cancellation()'::regprocedure)
    INTO v_atomic_guard;
  IF position('app.operation_id' in v_atomic_guard)=0
     OR position('offline_operation_inbox' in v_atomic_guard)=0
     OR position('cancellation_journal_entry_id' in v_atomic_guard)=0
     OR position('reverses_movement_id' in v_atomic_guard)=0
     OR position('reverses_transaction_id' in v_atomic_guard)=0 THEN
    RAISE EXCEPTION 'Direct purchase status changes must be blocked unless the complete atomic reversal exists';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
     WHERE tgname='trg_guard_purchase_invoice_atomic_cancellation'
       AND tgrelid='public.purchases'::regclass
       AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Missing trigger that blocks non-atomic purchase invoice cancellation';
  END IF;

  SELECT pg_get_functiondef('public.guard_purchase_return_source_line()'::regprocedure)
    INTO v_return_guard;
  IF position('v_purchase_status' in v_return_guard)=0
     OR position('cancelled' in v_return_guard)=0
     OR position('v_purchase_posted' in v_return_guard)=0 THEN
    RAISE EXCEPTION 'Purchase return source-line guard must reject returns against cancelled or unposted invoices';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
     WHERE schemaname='public'
       AND tablename='purchases'
       AND indexname='purchases_one_cancellation_operation_uidx'
  ) THEN
    RAISE EXCEPTION 'Missing unique purchase cancellation operation index';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema='public' AND table_name='purchases'
       AND column_name='cancellation_journal_entry_id'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema='public' AND table_name='purchases'
       AND column_name='cancellation_operation_id'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema='public' AND table_name='purchases'
       AND column_name='cancelled_at'
  ) THEN
    RAISE EXCEPTION 'Purchase header is missing cancellation audit links';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
     WHERE schemaname='public'
       AND tablename='stock_movements'
       AND indexdef ILIKE '%UNIQUE%'
       AND indexdef ILIKE '%reverses_movement_id%'
  ) THEN
    RAISE EXCEPTION 'Stock reversal uniqueness guard is missing';
  END IF;
END
$test$;

SELECT 'atomic purchase invoice cancellation contract: PASS' AS result;
