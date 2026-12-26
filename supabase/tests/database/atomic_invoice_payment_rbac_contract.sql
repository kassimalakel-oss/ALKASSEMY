BEGIN;
DO $contract$
DECLARE a text; b text; c text; d text; e text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='payments' AND column_name='operation_id')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='payments' AND column_name='receipt_voucher_id')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='payments' AND column_name='payment_voucher_id') THEN
    RAISE EXCEPTION 'Payment projection link columns missing';
  END IF;
  SELECT pg_get_functiondef('public.sync_invoice_payment_create_v1(uuid,jsonb)'::regprocedure) INTO a;
  SELECT pg_get_functiondef('public.sync_voucher_create_core_v1(uuid,jsonb,text)'::regprocedure) INTO b;
  SELECT pg_get_functiondef('public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid)'::regprocedure) INTO c;
  SELECT pg_get_functiondef('public.cancel_invoice_payment_v1(text,uuid,text)'::regprocedure) INTO d;
  SELECT pg_get_functiondef('public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)'::regprocedure) INTO e;
  IF position('has_company_permission' in a)=0 OR position('can_access_branch' in a)=0 OR position('upsert_invoice_payment_projection_v1' in a)=0 THEN RAISE EXCEPTION 'Invoice payment permissions/projection missing'; END IF;
  IF position('receipt_vouchers' in b)=0 OR position('payment_vouchers' in b)=0 OR position('has_company_permission' in b)=0 OR position('can_access_branch' in b)=0 THEN RAISE EXCEPTION 'Voucher create permissions missing'; END IF;
  IF position('payments' in c)=0 OR position('approve' in c)=0 OR position('can_access_branch' in c)=0 THEN RAISE EXCEPTION 'Voucher approval permission missing'; END IF;
  IF position('payment_transactions' in d)=0 OR position('DELETE FROM public.payments' in d)=0 OR position('can_access_branch' in d)=0 THEN RAISE EXCEPTION 'Payment cancellation projection cleanup missing'; END IF;
  IF position('can_access_branch' in e)=0 THEN RAISE EXCEPTION 'Journal branch scope helper missing'; END IF;

  IF NOT has_function_privilege('authenticated','public.sync_invoice_payment_create_v1(uuid,jsonb)','EXECUTE')
     OR has_function_privilege('anon','public.sync_invoice_payment_create_v1(uuid,jsonb)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.cancel_invoice_payment_v1(text,uuid,text)','EXECUTE')
     OR has_function_privilege('anon','public.cancel_invoice_payment_v1(text,uuid,text)','EXECUTE') THEN
    RAISE EXCEPTION 'App-facing invoice payment RPC grants must be authenticated-only';
  END IF;

  IF has_function_privilege('authenticated','public.sync_voucher_create_core_v1(uuid,jsonb,text)','EXECUTE')
     OR has_function_privilege('anon','public.sync_voucher_create_core_v1(uuid,jsonb,text)','EXECUTE')
     OR has_function_privilege('authenticated','public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid)','EXECUTE')
     OR has_function_privilege('anon','public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid)','EXECUTE')
     OR has_function_privilege('authenticated','public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)','EXECUTE')
     OR has_function_privilege('anon','public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)','EXECUTE') THEN
    RAISE EXCEPTION 'Internal payment/voucher SECURITY DEFINER helpers must not be directly executable';
  END IF;
END;
$contract$;
ROLLBACK;