-- Successful creation, retries, manual posting, reversal, and rollback guarantees.
BEGIN;
DO $test$
DECLARE
  v_actor uuid := 'f1111111-1111-4111-8111-111111111111';
  v_company uuid := 'f2222222-2222-4222-8222-222222222222';
  v_branch uuid := 'f3333333-3333-4333-8333-333333333333';
  v_period uuid := 'f4444444-4444-4444-8444-444444444444';
  v_box uuid := 'f5555555-5555-4555-8555-555555555555';
  v_party uuid := 'f6666666-6666-4666-8666-666666666666';
  v_receipt_op uuid := 'f8888888-8888-4888-8888-888888888801';
  v_payment_op uuid := 'f8888888-8888-4888-8888-888888888802';
  v_failed_op uuid := 'f8888888-8888-4888-8888-888888888803';
  v_manual_post_op uuid := 'f8888888-8888-4888-8888-888888888804';
  v_receipt_payload jsonb;
  v_payment_payload jsonb;
  v_result jsonb;
  v_receipt_id uuid;
  v_payment_id uuid;
  v_manual_id uuid := 'f7777777-7777-4777-8777-777777777777';
  v_foreign_id uuid := 'f7777777-7777-4777-8777-777777777779';
  v_count_before integer;
  v_count_after integer;
  v_balance numeric;
  v_party_amount numeric;
BEGIN
  PERFORM set_config('request.jwt.claim.sub',v_actor::text,true);
  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub',v_actor::text,'role','authenticated')::text,true);

  v_receipt_payload := jsonb_build_object('header',jsonb_build_object(
    'company_id',v_company,'branch_id',v_branch,'date',current_date,
    'party_id',v_party,'party_name','Voucher test customer','amount',100,
    'payment_method','cash','created_by',v_actor,'currency','YER',
    'exchange_rate',1,'period_id',v_period,'cash_box_id',v_box,
    'notes','receipt atomic test'
  ));

  SELECT count(*) INTO v_count_before FROM public.cash_box_transactions WHERE cash_box_id=v_box;
  v_result := public.sync_receipt_voucher_create_v1(v_receipt_op,v_receipt_payload);
  IF v_result->>'success'<>'true' OR v_result->>'voucher_number'<>'RC-0001'
     OR COALESCE((v_result->>'duplicate')::boolean,true) THEN
    RAISE EXCEPTION 'Receipt voucher create did not return the expected result: %',v_result;
  END IF;
  v_receipt_id := (v_result->>'voucher_id')::uuid;

  v_result := public.sync_receipt_voucher_create_v1(v_receipt_op,v_receipt_payload);
  IF COALESCE((v_result->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Receipt create retry did not return cached idempotent result: %',v_result;
  END IF;
  SELECT count(*) INTO v_count_after FROM public.cash_box_transactions WHERE cash_box_id=v_box;
  IF v_count_after<>v_count_before+1 THEN
    RAISE EXCEPTION 'Receipt retry duplicated or omitted the cash-box movement';
  END IF;

  BEGIN
    PERFORM public.sync_receipt_voucher_create_v1(
      v_receipt_op,
      jsonb_set(v_receipt_payload,'{header,notes}','"tampered payload"'::jsonb,true)
    );
    RAISE EXCEPTION 'Receipt operation id accepted a changed payload';
  EXCEPTION WHEN SQLSTATE '40001' THEN NULL;
  END;

  v_payment_payload := jsonb_build_object('header',jsonb_build_object(
    'company_id',v_company,'branch_id',v_branch,'date',current_date,
    'party_id',v_party,'party_name','Voucher test customer','amount',20,
    'payment_method','cash','created_by',v_actor,'currency','YER',
    'exchange_rate',1,'period_id',v_period,'cash_box_id',v_box,
    'notes','payment atomic test'
  ));
  v_result := public.sync_payment_voucher_create_v1(v_payment_op,v_payment_payload);
  IF v_result->>'success'<>'true' OR v_result->>'voucher_number'<>'PV-0001' THEN
    RAISE EXCEPTION 'Payment voucher create failed: %',v_result;
  END IF;
  v_payment_id := (v_result->>'voucher_id')::uuid;

  SELECT base_currency_balance INTO v_balance FROM public.cash_boxes WHERE id=v_box;
  IF abs(v_balance-1080)>0.01 THEN
    RAISE EXCEPTION 'Cash balance did not reflect receipt and payment exactly once: %',v_balance;
  END IF;

  -- A cash payment larger than the locked box balance must roll back its inbox,
  -- header, journal, party movement and cash movement together.
  SELECT count(*) INTO v_count_before FROM public.journal_entries WHERE company_id=v_company;
  BEGIN
    PERFORM public.sync_payment_voucher_create_v1(v_failed_op,
      jsonb_set(v_payment_payload,'{header,amount}','5000'::jsonb,true));
    RAISE EXCEPTION 'Insufficient cash payment was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN NULL;
  END;
  IF EXISTS (SELECT 1 FROM public.offline_operation_inbox WHERE operation_id=v_failed_op)
     OR EXISTS (SELECT 1 FROM public.payment_vouchers WHERE company_id=v_company AND voucher_number='PV-0002')
     OR (SELECT count(*) FROM public.journal_entries WHERE company_id=v_company)<>v_count_before THEN
    RAISE EXCEPTION 'Failed payment left partial inbox, voucher or journal effects';
  END IF;

  -- A pre-existing draft is posted through the same atomic path, including overrides.
  INSERT INTO public.receipt_vouchers(
    id,voucher_number,date,party_id,party_name,amount,payment_method,
    status,created_by,company_id,branch_id,currency,exchange_rate,cash_box_id,period_id
  ) VALUES (
    v_manual_id,'RC-DRAFT-TEST',current_date,v_party,'Voucher test customer',10,'cash',
    'draft',v_actor,v_company,v_branch,'YER',1,NULL,v_period
  );
  -- Simulate a legacy party movement already written for this draft. Posting
  -- must validate and reuse it rather than insert a duplicate.
  INSERT INTO public.party_transactions(
    party_id,reference_id,reference_type,reference_number,amount,type,
    transaction_date,description,is_posted,posted_at,posted_by,
    company_id,created_at,updated_at
  ) VALUES (
    v_party,v_manual_id,'receipt_voucher','RC-DRAFT-TEST',10,'credit',
    current_date,'legacy pre-post party movement',true,now(),v_actor,
    v_company,now(),now()
  );
  v_result := public.post_voucher_v1('receipt',v_manual_id,v_manual_post_op,v_box,v_period);
  IF v_result->>'success'<>'true' OR v_result->>'journal_entry_id' IS NULL THEN
    RAISE EXCEPTION 'Manual draft posting failed: %',v_result;
  END IF;
  v_result := public.post_voucher_v1('receipt',v_manual_id,v_manual_post_op,v_box,v_period);
  IF COALESCE((v_result->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Manual posting retry was not idempotent: %',v_result;
  END IF;

  -- A foreign-currency voucher stores party movements in company base currency.
  -- At rate 2 transaction units per base unit, 200 USD-equivalent units = 100 base.
  INSERT INTO public.receipt_vouchers(
    id,voucher_number,date,party_id,party_name,amount,payment_method,
    status,created_by,company_id,branch_id,currency,exchange_rate,period_id
  ) VALUES (
    v_foreign_id,'RC-FOREIGN-TEST',current_date,v_party,'Voucher test customer',
    200,'cash','draft',v_actor,v_company,v_branch,'USD',2,v_period
  );
  v_result := public.post_voucher_v1(
    'receipt',v_foreign_id,'f8888888-8888-4888-8888-888888888806',v_box,v_period
  );
  IF v_result->>'success'<>'true' THEN
    RAISE EXCEPTION 'Foreign-currency voucher posting failed: %',v_result;
  END IF;
  SELECT amount INTO v_party_amount FROM public.party_transactions
  WHERE reference_id=v_foreign_id AND reference_type='receipt_voucher'
    AND reference_number='RC-FOREIGN-TEST' AND type='credit';
  IF abs(COALESCE(v_party_amount,0)-100)>0.01 THEN
    RAISE EXCEPTION 'Foreign-currency party movement is not stored in base currency: %',v_party_amount;
  END IF;

  -- Simulate a legacy draft carrying an existing journal link. Posting and
  -- cancellation must reject it rather than creating another financial effect.
  INSERT INTO public.receipt_vouchers(
    id,voucher_number,date,party_id,party_name,amount,payment_method,
    status,created_by,company_id,branch_id,currency,exchange_rate,
    journal_entry_id,period_id
  ) VALUES (
    'f7777777-7777-4777-8777-777777777778','RC-ORPHAN-TEST',current_date,
    v_party,'Voucher test customer',5,'cash','draft',v_actor,v_company,v_branch,
    'YER',1,(v_result->>'journal_entry_id')::uuid,v_period
  );
  BEGIN
    PERFORM public.post_voucher_v1(
      'receipt','f7777777-7777-4777-8777-777777777778',
      'f8888888-8888-4888-8888-888888888805',v_box,v_period
    );
    RAISE EXCEPTION 'A draft with an existing journal link was posted again';
  EXCEPTION WHEN SQLSTATE '40001' THEN NULL;
  END;
  BEGIN
    PERFORM public.cancel_voucher_v1(
      'receipt','f7777777-7777-4777-8777-777777777778','orphan draft'
    );
    RAISE EXCEPTION 'A draft with an existing journal link was cancelled without reversal';
  EXCEPTION WHEN SQLSTATE '23503' THEN NULL;
  END;

  v_result := public.cancel_voucher_v1('receipt',v_receipt_id,'test receipt reversal');
  IF v_result->>'success'<>'true' OR v_result->>'cancellation_journal_entry_id' IS NULL THEN
    RAISE EXCEPTION 'Receipt cancellation did not create a reversal journal: %',v_result;
  END IF;
  v_result := public.cancel_voucher_v1('receipt',v_receipt_id,'test receipt reversal');
  IF COALESCE((v_result->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Receipt cancellation retry was not idempotent';
  END IF;

  v_result := public.cancel_voucher_v1('payment',v_payment_id,'test payment reversal');
  IF v_result->>'success'<>'true' OR v_result->>'cancellation_journal_entry_id' IS NULL THEN
    RAISE EXCEPTION 'Payment cancellation did not create a reversal journal: %',v_result;
  END IF;
  v_result := public.cancel_voucher_v1('receipt',v_manual_id,'test manual reversal');
  IF v_result->>'success'<>'true' THEN
    RAISE EXCEPTION 'Posted draft cancellation failed: %',v_result;
  END IF;
  v_result := public.cancel_voucher_v1('receipt',v_foreign_id,'test foreign reversal');
  IF v_result->>'success'<>'true' THEN
    RAISE EXCEPTION 'Foreign-currency voucher cancellation failed: %',v_result;
  END IF;
  SELECT amount INTO v_party_amount FROM public.party_transactions
  WHERE reference_id=v_foreign_id AND reference_type='receipt_voucher'
    AND reference_number='CANCEL-RC-FOREIGN-TEST' AND type='debit';
  IF abs(COALESCE(v_party_amount,0)-100)>0.01 THEN
    RAISE EXCEPTION 'Foreign-currency reversal party movement is not in base currency: %',v_party_amount;
  END IF;

  IF EXISTS (SELECT 1 FROM public.receipt_vouchers WHERE id IN (v_receipt_id,v_manual_id,v_foreign_id) AND status<>'cancelled')
     OR EXISTS (SELECT 1 FROM public.payment_vouchers WHERE id=v_payment_id AND status<>'cancelled') THEN
    RAISE EXCEPTION 'Voucher status was not updated after reversal';
  END IF;
  SELECT base_currency_balance INTO v_balance FROM public.cash_boxes WHERE id=v_box;
  IF abs(v_balance-1000)>0.01 THEN
    RAISE EXCEPTION 'Reversal movements did not restore the cash-box balance: %',v_balance;
  END IF;
  IF (SELECT count(*) FROM public.party_transactions
      WHERE reference_id IN (v_receipt_id,v_payment_id,v_manual_id,v_foreign_id))<>8 THEN
    RAISE EXCEPTION 'Original and reversal party transactions are incomplete or duplicated';
  END IF;

  -- Every voucher's party movement must be exactly neutralized by one
  -- opposite movement of the same amount, not merely have a total row count.
  IF EXISTS (
    SELECT 1
    FROM public.party_transactions pt
    WHERE pt.reference_id IN (v_receipt_id,v_payment_id,v_manual_id,v_foreign_id)
    GROUP BY pt.reference_id
    HAVING count(*)<>2
       OR count(*) FILTER (WHERE pt.type='credit')<>1
       OR count(*) FILTER (WHERE pt.type='debit')<>1
       OR abs(
         COALESCE(sum(pt.amount) FILTER (WHERE pt.type='credit'),0) -
         COALESCE(sum(pt.amount) FILTER (WHERE pt.type='debit'),0)
       )>0.01
  ) THEN
    RAISE EXCEPTION 'A voucher party movement was not exactly neutralized by its reversal';
  END IF;

  -- The original and reversal journals together must net to zero per account.
  -- This catches a reversal that exists but has incorrect debit/credit values.
  IF EXISTS (
    SELECT jd.account_id
    FROM public.journal_details jd
    WHERE jd.entry_id IN (
      SELECT journal_entry_id FROM public.receipt_vouchers
      WHERE id IN (v_receipt_id,v_manual_id,v_foreign_id)
      UNION
      SELECT cancellation_journal_entry_id FROM public.receipt_vouchers
      WHERE id IN (v_receipt_id,v_manual_id,v_foreign_id)
      UNION
      SELECT journal_entry_id FROM public.payment_vouchers
      WHERE id=v_payment_id
      UNION
      SELECT cancellation_journal_entry_id FROM public.payment_vouchers
      WHERE id=v_payment_id
    )
    GROUP BY jd.account_id
    HAVING abs(COALESCE(sum(jd.debit),0)-COALESCE(sum(jd.credit),0))>0.01
  ) THEN
    RAISE EXCEPTION 'Voucher original and reversal journals do not net to zero per account';
  END IF;

  -- Every cash voucher journal and its reversal must have exactly one
  -- journal-linked operational cash movement.
  IF (
    SELECT count(*) FROM public.cash_box_transactions
    WHERE journal_entry_id IN (
      SELECT journal_entry_id FROM public.receipt_vouchers
      WHERE id IN (v_receipt_id,v_manual_id,v_foreign_id)
      UNION
      SELECT cancellation_journal_entry_id FROM public.receipt_vouchers
      WHERE id IN (v_receipt_id,v_manual_id,v_foreign_id)
      UNION
      SELECT journal_entry_id FROM public.payment_vouchers WHERE id=v_payment_id
      UNION
      SELECT cancellation_journal_entry_id FROM public.payment_vouchers WHERE id=v_payment_id
    )
  ) <> 8 THEN
    RAISE EXCEPTION 'Cash-box movement audit does not contain one row per voucher/reversal journal';
  END IF;
END
$test$;
ROLLBACK;

SELECT 'atomic voucher posting, idempotency, rollback and cancellation tests: PASS' AS result;
