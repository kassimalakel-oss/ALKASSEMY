-- Contract tests for unified party dimension in journal, voucher and invoice-payment paths.
DO $test$
DECLARE
  v_source text;
  v_bad bigint;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname='trg_journal_detail_party_dimension'
      AND tgrelid='public.journal_details'::regclass
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'journal detail party-dimension trigger is missing';
  END IF;

  v_source := pg_get_functiondef('private.enforce_journal_party_dimension()'::regprocedure);
  IF position('customer_account_id' in v_source)=0
     OR position('supplier_account_id' in v_source)=0
     OR position('1300' in v_source)=0
     OR position('2100' in v_source)=0 THEN
    RAISE EXCEPTION 'journal party-dimension trigger does not cover configured and default control accounts';
  END IF;

  v_source := pg_get_functiondef('public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid)'::regprocedure);
  IF position('CASE WHEN p_voucher_kind=''receipt'' THEN ''customer'' ELSE ''supplier'' END' in v_source)=0
     OR position('p.customer_account_id' in v_source)=0
     OR position('p.supplier_account_id' in v_source)=0 THEN
    RAISE EXCEPTION 'voucher posting does not derive party role and control account from voucher kind';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname='trg_payment_party_dimension'
      AND tgrelid='public.payments'::regclass
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'invoice payment projection party-dimension trigger is missing';
  END IF;

  v_source := pg_get_functiondef('public.sync_sales_invoice_create_v1(uuid,jsonb)'::regprocedure);
  IF position('app.party_ledger_net_invoice' in v_source)=0 THEN
    RAISE EXCEPTION 'sales invoice sync does not protect net party projection';
  END IF;
  v_source := pg_get_functiondef('public.sync_purchase_invoice_create_v1(uuid,jsonb)'::regprocedure);
  IF position('app.party_ledger_net_invoice' in v_source)=0 THEN
    RAISE EXCEPTION 'purchase invoice sync does not protect net party projection';
  END IF;
  v_source := pg_get_functiondef('public.sync_purchase_invoice_update_internal_v1(uuid,jsonb)'::regprocedure);
  IF position('app.party_ledger_net_invoice' in v_source)=0 THEN
    RAISE EXCEPTION 'purchase invoice update does not protect net party projection';
  END IF;

  -- The customer/supplier statement is derived from posted GL detail rows,
  -- never summed again from the auxiliary party_transactions projection.
  v_source := pg_get_functiondef('public.get_party_ledger(uuid,text,date,date,uuid,uuid,uuid)'::regprocedure);
  IF position('public.journal_details' in v_source)=0
     OR position('party_transactions' in v_source)>0
     OR position('jd.party_id=p_party_id' in v_source)=0 THEN
    RAISE EXCEPTION 'party ledger is not exclusively sourced from party-tagged GL details';
  END IF;

  SELECT count(*) INTO v_bad
  FROM public.payments p
  LEFT JOIN public.sales_invoices si ON si.id=p.invoice_id
  LEFT JOIN public.purchases pu ON pu.id=p.purchase_id
  WHERE (p.invoice_id IS NOT NULL AND (si.id IS NULL OR p.party_id IS DISTINCT FROM si.party_id))
     OR (p.purchase_id IS NOT NULL AND (pu.id IS NULL OR p.party_id IS DISTINCT FROM pu.party_id));
  IF v_bad<>0 THEN
    RAISE EXCEPTION 'invoice payment projection has % party mismatches',v_bad;
  END IF;

  SELECT count(*) INTO v_bad
  FROM public.receipt_vouchers rv
  JOIN public.sales_invoices si ON si.id=rv.source_document_id
  WHERE rv.source_document_type='sales_invoice'
    AND (rv.party_id IS DISTINCT FROM si.party_id OR rv.journal_entry_id IS NULL
      OR NOT EXISTS (
        SELECT 1 FROM public.journal_details jd
        JOIN public.chart_of_accounts a ON a.id=jd.account_id
        WHERE jd.entry_id=rv.journal_entry_id AND jd.party_id=rv.party_id
          AND jd.account_id=COALESCE(
            (SELECT p.customer_account_id FROM public.parties p WHERE p.id=rv.party_id),
            (SELECT ca.id FROM public.chart_of_accounts ca
             WHERE ca.company_id=rv.company_id AND ca.code='1300' LIMIT 1)
          )
      ));
  IF v_bad<>0 THEN RAISE EXCEPTION 'linked receipt vouchers have % party/GL mismatches',v_bad; END IF;

  SELECT count(*) INTO v_bad
  FROM public.payment_vouchers pv
  JOIN public.purchases pu ON pu.id=pv.source_document_id
  WHERE pv.source_document_type='purchase_invoice'
    AND (pv.party_id IS DISTINCT FROM pu.party_id OR pv.journal_entry_id IS NULL
      OR NOT EXISTS (
        SELECT 1 FROM public.journal_details jd
        JOIN public.chart_of_accounts a ON a.id=jd.account_id
        WHERE jd.entry_id=pv.journal_entry_id AND jd.party_id=pv.party_id
          AND jd.account_id=COALESCE(
            (SELECT p.supplier_account_id FROM public.parties p WHERE p.id=pv.party_id),
            (SELECT ca.id FROM public.chart_of_accounts ca
             WHERE ca.company_id=pv.company_id AND ca.code='2100' LIMIT 1)
          )
      ));
  IF v_bad<>0 THEN RAISE EXCEPTION 'linked payment vouchers have % party/GL mismatches',v_bad; END IF;
END;
$test$;
