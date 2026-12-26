DO $test$
DECLARE
  v_cancel oid;
  v_cancel_def text;
  v_core_def text;
  v_sales_guard_def text;
  v_purchase_guard_def text;
  v_security_definer boolean;
BEGIN
  SELECT p.oid,pg_get_functiondef(p.oid)
    INTO v_cancel,v_cancel_def
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='cancel_return_v1'
    AND pg_get_function_identity_arguments(p.oid)=
      'p_return_kind text, p_return_id uuid, p_reason text';
  IF v_cancel IS NULL THEN
    RAISE EXCEPTION 'Missing cancel_return_v1(text,uuid,text)';
  END IF;

  SELECT prosecdef INTO v_security_definer FROM pg_proc WHERE oid=v_cancel;
  IF NOT COALESCE(v_security_definer,false) THEN
    RAISE EXCEPTION 'Return cancellation RPC must be SECURITY DEFINER';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_proc p,
      LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a
    WHERE p.oid=v_cancel AND a.privilege_type='EXECUTE'
      AND a.grantee IN (0,(SELECT oid FROM pg_roles WHERE rolname='anon'))
  ) THEN
    RAISE EXCEPTION 'PUBLIC/anon must not execute return cancellation RPC';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p,
      LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a
    WHERE p.oid=v_cancel AND a.privilege_type='EXECUTE'
      AND a.grantee=(SELECT oid FROM pg_roles WHERE rolname='authenticated')
  ) THEN
    RAISE EXCEPTION 'authenticated must execute return cancellation RPC';
  END IF;

  FOREACH v_cancel IN ARRAY ARRAY[
    'sales_returns'::regclass::oid,'purchase_returns'::regclass::oid
  ] LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_attribute
      WHERE attrelid=v_cancel AND attname='journal_entry_id' AND NOT attisdropped
    ) OR NOT EXISTS (
      SELECT 1 FROM pg_attribute
      WHERE attrelid=v_cancel AND attname='cancellation_journal_entry_id' AND NOT attisdropped
    ) OR NOT EXISTS (
      SELECT 1 FROM pg_attribute
      WHERE attrelid=v_cancel AND attname='cancellation_operation_id' AND NOT attisdropped
    ) THEN
      RAISE EXCEPTION 'Return header is missing original/cancellation journal linkage';
    END IF;
  END LOOP;

  SELECT pg_get_functiondef(p.oid) INTO v_core_def
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='sync_return_create_core_v1'
    AND pg_get_function_identity_arguments(p.oid)=
      'p_operation_id uuid, p_payload jsonb, p_return_kind text';
  IF v_core_def IS NULL OR position('journal_entry_id' in v_core_def)=0
     OR position('UPDATE public.sales_returns' in v_core_def)=0
     OR position('UPDATE public.purchase_returns' in v_core_def)=0 THEN
    RAISE EXCEPTION 'Atomic return create RPC must persist the original journal link';
  END IF;

  IF position('offline_operation_inbox' in v_cancel_def)=0
     OR position('payload_hash' in v_cancel_def)=0
     OR position('duplicate' in v_cancel_def)=0
     OR position('post_journal_entry_v3' in v_cancel_def)=0
     OR position('reverses_movement_id' in v_cancel_def)=0
     OR position('FOR UPDATE' in v_cancel_def)=0
     OR position('cancellation_journal_entry_id' in v_cancel_def)=0
     OR position('status=''cancelled''' in v_cancel_def)=0 THEN
    RAISE EXCEPTION 'Return cancellation RPC is missing locking, idempotency or atomic ledger reversal';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname='public'
      AND indexname='stock_movements_one_reversal_per_movement_uidx'
  ) THEN
    RAISE EXCEPTION 'Unique stock reversal index is required';
  END IF;
  SELECT pg_get_functiondef('public.guard_sales_return_source_line()'::regprocedure)
    INTO v_sales_guard_def;
  SELECT pg_get_functiondef('public.guard_purchase_return_source_line()'::regprocedure)
    INTO v_purchase_guard_def;
  IF position('rh.status' in v_sales_guard_def)=0
     OR position('cancelled' in v_sales_guard_def)=0
     OR position('rh.status' in v_purchase_guard_def)=0
     OR position('cancelled' in v_purchase_guard_def)=0 THEN
    RAISE EXCEPTION 'Cancelled returns must release source-line returnable quantities';
  END IF;
END
$test$;

SELECT 'atomic return cancellation database contract: PASS' AS result;
