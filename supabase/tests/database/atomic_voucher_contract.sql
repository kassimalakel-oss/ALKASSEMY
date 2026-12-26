-- Contract for atomic voucher creation, posting and cancellation RPCs.
DO $$
DECLARE
  v_def text;
  v_sig regprocedure;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='receipt_vouchers'
      AND column_name='cancellation_operation_id' AND data_type='uuid'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='payment_vouchers'
      AND column_name='cancellation_journal_entry_id' AND data_type='uuid'
  ) THEN
    RAISE EXCEPTION 'Voucher cancellation audit columns are missing';
  END IF;

  IF to_regprocedure('public.sync_receipt_voucher_create_v1(uuid,jsonb)') IS NULL
     OR to_regprocedure('public.sync_payment_voucher_create_v1(uuid,jsonb)') IS NULL
     OR to_regprocedure('public.post_voucher_v1(text,uuid,uuid,uuid,uuid)') IS NULL
     OR to_regprocedure('public.cancel_voucher_v1(text,uuid,text)') IS NULL THEN
    RAISE EXCEPTION 'One or more public voucher RPCs are missing';
  END IF;

  FOREACH v_sig IN ARRAY ARRAY[
    'public.sync_receipt_voucher_create_v1(uuid,jsonb)'::regprocedure,
    'public.sync_payment_voucher_create_v1(uuid,jsonb)'::regprocedure,
    'public.post_voucher_v1(text,uuid,uuid,uuid,uuid)'::regprocedure,
    'public.cancel_voucher_v1(text,uuid,text)'::regprocedure
  ] LOOP
    IF NOT (SELECT prosecdef FROM pg_proc WHERE oid=v_sig) THEN
      RAISE EXCEPTION 'Voucher RPC % must be SECURITY DEFINER',v_sig;
    END IF;
    IF NOT has_function_privilege('authenticated',v_sig,'EXECUTE') THEN
      RAISE EXCEPTION 'authenticated cannot execute voucher RPC %',v_sig;
    END IF;
    IF has_function_privilege('anon',v_sig,'EXECUTE') THEN
      RAISE EXCEPTION 'anon must not execute voucher RPC %',v_sig;
    END IF;
  END LOOP;

  v_sig := 'public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid)'::regprocedure;
  IF has_function_privilege('authenticated',v_sig,'EXECUTE')
     OR has_function_privilege('anon',v_sig,'EXECUTE') THEN
    RAISE EXCEPTION 'Internal voucher posting helper must not be directly executable';
  END IF;

  v_sig := 'public.sync_voucher_create_core_v1(uuid,jsonb,text)'::regprocedure;
  IF has_function_privilege('authenticated',v_sig,'EXECUTE')
     OR has_function_privilege('anon',v_sig,'EXECUTE') THEN
    RAISE EXCEPTION 'Internal voucher creation helper must not be directly executable';
  END IF;

  v_def := pg_get_functiondef('public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid)'::regprocedure);
  IF position('post_journal_entry_v3' in v_def)=0
     OR position('party_transactions' in v_def)=0
     OR position('voucher-post:' in v_def)=0 THEN
    RAISE EXCEPTION 'Atomic posting helper is missing journal, party or idempotency integration';
  END IF;
  IF position('cash_box_transactions' in v_def)>0 THEN
    RAISE EXCEPTION 'Posting helper must not insert a second cash-box movement outside the journal engine';
  END IF;

  v_def := pg_get_functiondef('public.sync_voucher_create_core_v1(uuid,jsonb,text)'::regprocedure);
  IF position('offline_operation_inbox' in v_def)=0
     OR position('voucher-number:' in v_def)=0
     OR position('post_voucher_header_core_v1' in v_def)=0 THEN
    RAISE EXCEPTION 'Voucher create helper is missing idempotency, serialized numbering or atomic posting';
  END IF;

  v_def := pg_get_functiondef('public.cancel_voucher_v1(text,uuid,text)'::regprocedure);
  IF position('post_journal_entry_v3' in v_def)=0
     OR position('party_transactions' in v_def)=0
     OR position('cancellation_journal_entry_id' in v_def)=0
     OR position('offline_operation_inbox' in v_def)=0 THEN
    RAISE EXCEPTION 'Voucher cancellation helper is missing reversal or idempotency links';
  END IF;
END;
$$;
