-- Contract for voucher-backed Zakat payment lifecycle.
DO $test$
DECLARE
  v_source text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname='zakat_private'
      AND indexname='ux_zakat_payments_voucher_id'
      AND indexdef ILIKE '%UNIQUE%'
  ) THEN
    RAISE EXCEPTION 'Zakat payments must have a unique voucher link';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='zakat_private.payments'::regclass
      AND conname='payments_voucher_id_fkey'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='zakat_private.payments'::regclass
      AND conname='payments_journal_entry_id_fkey'
  ) THEN
    RAISE EXCEPTION 'Zakat payment voucher and journal references must be constrained';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname='trg_sync_zakat_payment_voucher_cancellation'
      AND tgrelid='public.payment_vouchers'::regclass
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Cancelling a linked payment voucher must reverse its Zakat payment';
  END IF;

  v_source:=pg_get_functiondef('public.record_company_zakat_payment(uuid,uuid,uuid,text)'::regprocedure);
  IF position('auth.uid()' in v_source)=0
     OR position('has_company_permission' in v_source)=0
     OR position('posted' in lower(v_source))=0
     OR position('journal_details' in v_source)=0
     OR position('amount_due' in v_source)=0
     OR position('voucher_id' in v_source)=0 THEN
    RAISE EXCEPTION 'Zakat payment RPC must authorize, validate posted voucher GL, enforce amount due and link voucher';
  END IF;

  v_source:=pg_get_functiondef('zakat_private.sync_zakat_payment_voucher_cancellation()'::regprocedure);
  IF position('status=''reversed''' in v_source)=0
     OR position('partially_paid' in v_source)=0
     OR position('approved' in v_source)=0
     OR position('cancellation_journal_entry_id' in v_source)=0
     OR position('journal_entries' in v_source)=0 THEN
    RAISE EXCEPTION 'Voucher cancellation must require a posted reversal journal and restore calculation status';
  END IF;

  v_source:=pg_get_functiondef('public.get_company_zakat_payments(uuid,uuid)'::regprocedure);
  IF position('''review''' in v_source)=0
     OR position('''approve''' in v_source)=0 THEN
    RAISE EXCEPTION 'Reviewers and approvers must be able to read Zakat payment history';
  END IF;

  IF has_function_privilege('anon','public.get_company_zakat_available_payment_vouchers(uuid)','EXECUTE')
     OR has_function_privilege('anon','public.get_company_zakat_payments(uuid,uuid)','EXECUTE')
     OR has_function_privilege('anon','public.record_company_zakat_payment(uuid,uuid,uuid,text)','EXECUTE')
     OR has_function_privilege('authenticated','zakat_private.sync_zakat_payment_voucher_cancellation()','EXECUTE') THEN
    RAISE EXCEPTION 'Zakat payment functions expose anonymous or private trigger execution';
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.role_table_grants
    WHERE table_schema='zakat_private'
      AND grantee IN ('anon','authenticated')
  ) THEN
    RAISE EXCEPTION 'Zakat private tables must not be directly accessible';
  END IF;
END;
$test$;
