-- End-to-end ERP posting test. All fixture rows and business effects are rolled back.
BEGIN;

-- The CI schema-only restore intentionally contains no lookup rows.
INSERT INTO public.movement_type_direction(type,direction)
VALUES
  ('purchase_in','in'),
  ('sale_out','out'),
  ('return_in','in'),
  ('return_out','out'),
  ('reversal_in','in'),
  ('reversal_out','out')
ON CONFLICT (type) DO NOTHING;

-- Schema-only CI restores contain no lookup rows. Seed the canonical
-- currency required by the company-creation trigger; this is test-only data.
INSERT INTO public.currencies(code,name,name_ar,symbol,iso_numeric,is_active)
VALUES ('YER','Yemeni Rial','ريال يمني','﷼',886,true)
ON CONFLICT (code) DO UPDATE SET
  name=EXCLUDED.name,
  name_ar=EXCLUDED.name_ar,
  symbol=EXCLUDED.symbol,
  iso_numeric=EXCLUDED.iso_numeric,
  is_active=true;

INSERT INTO auth.users(
  id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES (
  'e1111111-1111-4111-8111-111111111111',
  'authenticated','authenticated','sales-purchase-return-test@example.invalid','',
  '{}'::jsonb,'{}'::jsonb,now(),now()
);

-- The company trigger creates company_settings from the canonical currency.
INSERT INTO public.companies(id,name,email,currency_code,subscription_status,is_active,owner_id)
VALUES ('e2222222-2222-4222-8222-222222222222','Sales/purchase/return integration test',
        'alakelalakel341@gmail.com','YER','active',true,
        'e1111111-1111-4111-8111-111111111111');



UPDATE public.user_profiles SET
  full_name='Sales purchase return integration actor',
  email='sales-purchase-return-test@example.invalid',
  company_id='e2222222-2222-4222-8222-222222222222',
  role='admin',is_active=true,user_type='admin'
WHERE id='e1111111-1111-4111-8111-111111111111';

UPDATE public.company_settings
SET company_name='Sales/purchase/return integration test',
    base_currency_code='YER',
    base_currency_name='ريال يمني',
    language='ar',
    country='YE'
WHERE company_id='e2222222-2222-4222-8222-222222222222';

INSERT INTO public.company_branches(id,company_id,code,name,name_ar,is_active)
VALUES ('e3333333-3333-4333-8333-333333333333','e2222222-2222-4222-8222-222222222222',
        'FLOW-TEST','Flow test branch','فرع اختبار التدفق',true);

INSERT INTO public.user_branches(user_id,branch_id,company_id,access_level,is_default)
VALUES ('e1111111-1111-4111-8111-111111111111',
        'e3333333-3333-4333-8333-333333333333',
        'e2222222-2222-4222-8222-222222222222','admin',true);

INSERT INTO public.fiscal_periods(
  id,company_id,period_number,period_name,start_date,end_date,year,is_active,is_closed
) VALUES (
  'e4444444-4444-4444-8444-444444444444',
  'e2222222-2222-4222-8222-222222222222',
  1,'Flow test period','2000-01-01','2100-12-31',2026,true,false
);

INSERT INTO public.warehouses(id,company_id,branch_id,code,name,is_default,is_active)
VALUES ('e5555555-5555-4555-8555-555555555555',
        'e2222222-2222-4222-8222-222222222222',
        'e3333333-3333-4333-8333-333333333333','FLOW-WH','Flow test warehouse',true,true);

INSERT INTO public.cash_boxes(
  id,company_id,branch_id,code,name,name_ar,opening_balance,base_currency_balance,
  currency_code,company_currency_code,is_active,is_default,is_closed,is_deleted,account_id
) VALUES (
  'ebbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'e2222222-2222-4222-8222-222222222222',
  'e3333333-3333-4333-8333-333333333333',
  'FLOW-CASH','Flow test cash box','صندوق اختبار التدفق',10000,10000,
  'YER','YER',true,true,false,false,
  (SELECT id FROM public.chart_of_accounts
   WHERE company_id='e2222222-2222-4222-8222-222222222222' AND code='1100' LIMIT 1)
);

INSERT INTO public.parties(id,company_id,party_type,roles,code,first_name,full_name,is_active)
VALUES
 ('e6666666-6666-4666-8666-666666666666','e2222222-2222-4222-8222-222222222222',
  'supplier',ARRAY['supplier']::text[],'FLOW-SUP','Supplier','Flow test supplier',true),
 ('e7777777-7777-4777-8777-777777777777','e2222222-2222-4222-8222-222222222222',
  'customer',ARRAY['customer']::text[],'FLOW-CUS','Customer','Flow test customer',true);

INSERT INTO public.suppliers(id,company_id,code,name)
VALUES ('e9999999-9999-4999-8999-999999999999',
        'e2222222-2222-4222-8222-222222222222','FLOW-SUP','Flow test supplier');

INSERT INTO public.customers(id,company_id,code,name)
VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        'e2222222-2222-4222-8222-222222222222','FLOW-CUS','Flow test customer');

UPDATE public.parties SET supplier_id='e9999999-9999-4999-8999-999999999999'
WHERE id='e6666666-6666-4666-8666-666666666666';
UPDATE public.parties SET customer_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
WHERE id='e7777777-7777-4777-8777-777777777777';

INSERT INTO public.products(
  id,company_id,code,name,name_ar,unit,purchase_price,selling_price,quantity,
  is_active,branch_id,warehouse_id,purchase_price_currency_code
) VALUES (
  'e8888888-8888-4888-8888-888888888888','e2222222-2222-4222-8222-222222222222',
  'FLOW-PRODUCT','Flow test product','صنف اختبار التدفق','piece',280,400,0,
  true,'e3333333-3333-4333-8333-333333333333','e5555555-5555-4555-8555-555555555555','YER'
);

INSERT INTO public.product_stock(company_id,product_id,warehouse_id,quantity)
VALUES ('e2222222-2222-4222-8222-222222222222',
        'e8888888-8888-4888-8888-888888888888',
        'e5555555-5555-4555-8555-555555555555',0);

CREATE TEMP TABLE flow_test_result(result jsonb) ON COMMIT DROP;

CREATE OR REPLACE FUNCTION public.test_fail_sales_invoice_revision_repost()
RETURNS trigger LANGUAGE plpgsql AS $test$
BEGIN
  IF current_setting('app.test_fail_sales_invoice_revision_repost',true)='on'
     AND COALESCE(NEW.description,'') LIKE 'ترحيل فاتورة بيع%' THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='forced sales invoice revision repost failure';
  END IF;
  RETURN NEW;
END;
$test$;
CREATE TRIGGER trg_test_fail_sales_invoice_revision_repost
  BEFORE INSERT ON public.journal_entries
  FOR EACH ROW EXECUTE FUNCTION public.test_fail_sales_invoice_revision_repost();

CREATE OR REPLACE FUNCTION public.test_fail_sales_return_revision_repost()
RETURNS trigger LANGUAGE plpgsql AS $test$
BEGIN
  IF current_setting('app.test_fail_sales_return_revision_repost',true)='on'
     AND COALESCE(NEW.description,'') LIKE 'مرتجع مبيعات رقم%' THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='forced sales return revision repost failure';
  END IF;
  RETURN NEW;
END;
$test$;
CREATE TRIGGER trg_test_fail_sales_return_revision_repost
  BEFORE INSERT ON public.journal_entries
  FOR EACH ROW EXECUTE FUNCTION public.test_fail_sales_return_revision_repost();

DO $flow$
DECLARE
  v_company uuid := 'e2222222-2222-4222-8222-222222222222';
  v_actor uuid := 'e1111111-1111-4111-8111-111111111111';
  v_branch uuid := 'e3333333-3333-4333-8333-333333333333';
  v_warehouse uuid := 'e5555555-5555-4555-8555-555555555555';
  v_period uuid := 'e4444444-4444-4444-8444-444444444444';
  v_supplier uuid := 'e6666666-6666-4666-8666-666666666666';
  v_customer uuid := 'e7777777-7777-4777-8777-777777777777';
  v_product uuid := 'e8888888-8888-4888-8888-888888888888';
  v_uom uuid := 'e9999999-9999-4999-8999-999999999999';
  v_purchase_op uuid := gen_random_uuid();
  v_invalid_purchase_op uuid := gen_random_uuid();
  v_purchase_update_op uuid := gen_random_uuid();
  v_purchase_update_second_op uuid := gen_random_uuid();
  v_purchase_update_payload jsonb;
  v_purchase_update_second_payload jsonb;
  v_purchase_update jsonb;
  v_purchase_update_retry jsonb;
  v_purchase_update_second jsonb;
  v_purchase_update_second_retry jsonb;
  v_sales_op uuid := gen_random_uuid();
  v_sales_update_op uuid := gen_random_uuid();
  v_sales_update_payload jsonb;
  v_sales_update_result jsonb;
  v_sales_update_retry jsonb;
  v_sales_stale_rejected boolean := false;
  v_sales_update_rollback_rejected boolean := false;
  v_sales_expected_version integer;
  v_sales_stock_before_update numeric;
  v_sales_journal_count_before_rollback integer;
  v_sales_party_count_before_rollback integer;
  v_sales_version_before_rollback integer;
  v_sales_return_stock_before_rollback numeric;
  v_sales_return_journal_count_before_rollback integer;
  v_sales_return_party_count_before_rollback integer;
  v_sales_return_update_op uuid := gen_random_uuid();
  v_sales_return_update_payload jsonb;
  v_sales_return_update_result jsonb;
  v_sales_return_update_retry jsonb;
  v_sales_return_stale_rejected boolean := false;
  v_sales_return_rollback_rejected boolean := false;
  v_sales_return_expected_version integer;
  v_purchase_return_op uuid := gen_random_uuid();
  v_sales_return_op uuid := gen_random_uuid();
  v_sales_payment_op uuid := gen_random_uuid();
  v_purchase_payment_op uuid := gen_random_uuid();
  v_purchase_payload jsonb;
  v_sales_payload jsonb;
  v_purchase_return_payload jsonb;
  v_sales_return_payload jsonb;
  v_sales_payment_payload jsonb; v_purchase_payment_payload jsonb;
  v_purchase jsonb; v_purchase_retry jsonb;
  v_sales jsonb; v_sales_retry jsonb;
  v_purchase_return jsonb; v_purchase_return_retry jsonb;
  v_sales_return jsonb; v_sales_return_retry jsonb;
  v_sales_payment jsonb; v_sales_payment_retry jsonb;
  v_purchase_payment jsonb; v_purchase_payment_retry jsonb;
  v_cancel_sales_payment jsonb; v_cancel_sales_payment_retry jsonb;
  v_cancel_purchase_payment jsonb; v_cancel_purchase_payment_retry jsonb;
  v_cancel_sales_return jsonb; v_cancel_sales_return_retry jsonb;
  v_cancel_purchase_return jsonb; v_cancel_purchase_return_retry jsonb;
  v_cancel_sales_invoice jsonb; v_cancel_sales_invoice_retry jsonb;
  v_cancel_purchase_invoice jsonb; v_cancel_purchase_invoice_retry jsonb;
  v_purchase_cancel_rollback_rejected boolean := false;
  v_purchase_id uuid; v_sales_id uuid; v_purchase_item_id uuid; v_sales_item_id uuid;
  v_purchase_return_id uuid; v_sales_return_id uuid;
  v_sales_payment_id uuid; v_purchase_payment_id uuid;
  v_stock_after_purchase_sale numeric;
  v_stock_after_returns numeric;
  v_stock_after_return_cancellations numeric;
  v_stock_final numeric;
  v_journal_count integer;
  v_unbalanced_count integer;
  v_party_purchase_count integer;
  v_party_sales_count integer;
  v_party_purchase_return_count integer;
  v_party_sales_return_count integer;
  v_inventory_account_id uuid;
  v_update_rollback_rejected boolean := false;
BEGIN
  PERFORM set_config('request.jwt.claim.sub',v_actor::text,true);
  PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',v_actor::text,'role','authenticated')::text,true);

  INSERT INTO public.product_uoms(
    id,company_id,product_id,name,kind,factor_to_base,
    purchase_price,selling_price,is_base,is_active
  ) VALUES (
    v_uom,v_company,v_product,'Carton','packaging',10,
    2800,4000,false,true
  );

  v_purchase_payload := jsonb_build_object(
    'header',jsonb_build_object(
      'company_id',v_company,'branch_id',v_branch,'warehouse_id',v_warehouse,
      'party_id',v_supplier,'period_id',v_period,'created_by',v_actor,
      'date',current_date,'due_date',current_date+30,'currency','YER',
      'exchange_rate',1,'base_currency_code','YER','payment_method','credit',
      'paid_amount',0,'requested_status','confirmed'
    ),
    -- Start with two persisted lines. The first atomic revision below sends
    -- only one line, proving omitted source lines are deleted on the server.
    'items',jsonb_build_array(
      jsonb_build_object(
        'product_id',v_product,'product_name','Flow test product',
        'quantity',3,'unit_price',280,'discount_percent',0,'tax_rate',0,
        'selected_unit_id',v_uom,'selected_unit_name','Carton',
        'selected_quantity',0.3,'unit_factor_to_base',10
      ),
      jsonb_build_object(
        'product_id',v_product,'product_name','Flow test product',
        'quantity',5,'unit_price',280,'discount_percent',0,'tax_rate',0
      )
    )
  );
  v_purchase := public.sync_purchase_invoice_create_v1(v_purchase_op,v_purchase_payload);
  IF COALESCE((v_purchase->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Purchase create failed: %',v_purchase;
  END IF;
  v_purchase_retry := public.sync_purchase_invoice_create_v1(v_purchase_op,v_purchase_payload);
  IF COALESCE((v_purchase_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Purchase retry was not idempotent: %',v_purchase_retry;
  END IF;
  v_purchase_id := (v_purchase->>'purchase_id')::uuid;

  -- Replaying the same create operation must not duplicate any committed
  -- inventory movement or accounting journal. The invoice has two source lines.
  IF (SELECT count(*) FROM public.stock_movements
       WHERE reference_type='purchase' AND reference_id=v_purchase_id)
       <> (SELECT count(*) FROM public.purchase_items WHERE purchase_id=v_purchase_id)
     OR (SELECT count(*) FROM public.journal_entries
          WHERE id=(v_purchase->>'journal_entry_id')::uuid)<>1
     OR (SELECT count(*) FROM public.purchases WHERE id=v_purchase_id)<>1 THEN
    RAISE EXCEPTION 'Purchase create retry duplicated or lost inventory/accounting effects: purchase=%, stock=%, lines=%, journal=%',
      (SELECT count(*) FROM public.purchases WHERE id=v_purchase_id),
      (SELECT count(*) FROM public.stock_movements WHERE reference_type='purchase' AND reference_id=v_purchase_id),
      (SELECT count(*) FROM public.purchase_items WHERE purchase_id=v_purchase_id),
      (SELECT count(*) FROM public.journal_entries WHERE id=(v_purchase->>'journal_entry_id')::uuid);
  END IF;

  SELECT id INTO v_purchase_item_id FROM public.purchase_items WHERE purchase_id=v_purchase_id AND selected_unit_id=v_uom;

  -- The shared RPC must not silently interpret an unknown operation as create.
  BEGIN
    PERFORM public.sync_purchase_invoice_create_v1(
      v_invalid_purchase_op,
      jsonb_set(v_purchase_payload,'{operation}',to_jsonb('delete'::text),true)
    );
    RAISE EXCEPTION 'Unknown purchase invoice operation was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;
  IF EXISTS (SELECT 1 FROM public.offline_operation_inbox WHERE operation_id=v_invalid_purchase_op)
     OR (SELECT count(*) FROM public.purchases WHERE company_id=v_company)<>1 THEN
    RAISE EXCEPTION 'Unknown purchase invoice operation created partial records';
  END IF;

  -- Revise the posted purchase through the same RPC endpoint. The original
  -- journal and stock rows remain immutable; the revision posts reversals and replacements.
  v_purchase_update_payload := jsonb_build_object(
    'operation','update',
    'purchase_id',v_purchase_id,
    'expected_version',2,
    'header',jsonb_build_object(
      'company_id',v_company,'branch_id',v_branch,'warehouse_id',v_warehouse,
      'party_id',v_supplier,'period_id',v_period,'created_by',v_actor,
      'date',current_date,'due_date',current_date+30,'currency','YER',
      'exchange_rate',1,'base_currency_code','YER','payment_method','credit',
      'paid_amount',0,'requested_status','confirmed','discount_percent',5,
      'tax_rate',0,'bonus_percent',0,'bonus_amount',0,'notes','Atomic revision test'
    ),
    'items',jsonb_build_array(jsonb_build_object(
      'product_id',v_product,'product_name','Flow test product',
      'quantity',8,'unit_price',280,'discount_percent',0,'tax_rate',0,
      'selected_unit_id',v_uom,'selected_unit_name','Carton',
      'selected_quantity',0.8,'unit_factor_to_base',10
    ))
  );
  IF NOT EXISTS (
    SELECT 1 FROM public.resolve_product_uom_snapshot(
      v_company,v_product,8,v_purchase_update_payload->'items'->0
    )
    WHERE selected_unit_id=v_uom AND selected_unit_name='Carton'
      AND selected_quantity=0.8 AND unit_factor_to_base=10
  ) THEN
    RAISE EXCEPTION 'Direct purchase UoM snapshot resolver did not accept the revision payload';
  END IF;
  v_purchase_update := public.sync_purchase_invoice_create_v1(v_purchase_update_op,v_purchase_update_payload);
  IF COALESCE((v_purchase_update->>'success')::boolean,false) IS NOT TRUE
     OR (v_purchase_update->>'document_version')::integer<>3 THEN
    RAISE EXCEPTION 'Atomic purchase update failed: %',v_purchase_update;
  END IF;
  v_purchase_update_retry := public.sync_purchase_invoice_create_v1(v_purchase_update_op,v_purchase_update_payload);
  IF COALESCE((v_purchase_update_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Purchase update retry was not idempotent: %',v_purchase_update_retry;
  END IF;

  -- Reusing the same operation id with a different payload must be rejected
  -- without changing the invoice, journal link, or completed inbox result.
  BEGIN
    PERFORM public.sync_purchase_invoice_create_v1(
      v_purchase_update_op,
      jsonb_set(v_purchase_update_payload,'{header,notes}',to_jsonb('tampered revision payload'::text))
    );
    RAISE EXCEPTION 'Purchase update operation id accepted a changed payload';
  EXCEPTION WHEN SQLSTATE '40001' THEN
    NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.offline_operation_inbox
     WHERE operation_id=v_purchase_update_op
       AND operation_type='purchase_invoice.update'
       AND status='completed'
       AND payload_hash=md5(v_purchase_update_payload::text)
  ) OR NOT EXISTS (
    SELECT 1 FROM public.purchases
     WHERE id=v_purchase_id AND document_version=3
       AND journal_entry_id=(v_purchase_update->>'journal_entry_id')::uuid
  ) THEN
    RAISE EXCEPTION 'Rejected purchase update payload mismatch changed the committed operation';
  END IF;
  SELECT id INTO v_purchase_item_id FROM public.purchase_items WHERE purchase_id=v_purchase_id;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchases
     WHERE id=v_purchase_id AND document_version=3 AND total_amount=2128
       AND remaining_amount=2128 AND journal_entry_id=(v_purchase_update->>'journal_entry_id')::uuid
  ) THEN
    RAISE EXCEPTION 'Purchase revision did not atomically update the header, revision or journal link';
  END IF;
  IF (SELECT count(*) FROM public.purchase_items WHERE purchase_id=v_purchase_id)<>1 THEN
    RAISE EXCEPTION 'Purchase revision line count mismatch: count=%, rows=%',
      (SELECT count(*) FROM public.purchase_items WHERE purchase_id=v_purchase_id),
      (SELECT jsonb_agg(jsonb_build_object(
        'quantity',quantity,'selected_unit_id',selected_unit_id,
        'selected_unit_name',selected_unit_name,'selected_quantity',selected_quantity,
        'unit_factor_to_base',unit_factor_to_base
      )) FROM public.purchase_items WHERE purchase_id=v_purchase_id);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchase_items
     WHERE purchase_id=v_purchase_id AND product_id=v_product AND quantity=8
       AND selected_unit_id=v_uom AND selected_unit_name='Carton'
       AND selected_quantity=0.8 AND unit_factor_to_base=10
  ) THEN
    RAISE EXCEPTION 'Purchase revision UoM snapshot mismatch: rows=%',
      (SELECT jsonb_agg(jsonb_build_object(
        'quantity',quantity,'selected_unit_id',selected_unit_id,
        'selected_unit_name',selected_unit_name,'selected_quantity',selected_quantity,
        'unit_factor_to_base',unit_factor_to_base
      )) FROM public.purchase_items WHERE purchase_id=v_purchase_id);
  END IF;
  IF (SELECT quantity FROM public.product_stock
       WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse)<>8 THEN
    RAISE EXCEPTION 'Purchase revision changed stock quantity unexpectedly';
  END IF;

  -- A second revision must reverse only the current party transaction and
  -- unreversed stock movements, not duplicate historical reversals.
  v_purchase_update_second_payload := jsonb_set(
    jsonb_set(
      jsonb_set(v_purchase_update_payload,'{expected_version}','3'::jsonb),
      '{header,discount_percent}','6'::jsonb
    ),
    '{header,notes}',to_jsonb('Second atomic revision test'::text)
  );
  v_purchase_update_second := public.sync_purchase_invoice_create_v1(
    v_purchase_update_second_op,v_purchase_update_second_payload
  );
  IF COALESCE((v_purchase_update_second->>'success')::boolean,false) IS NOT TRUE
     OR (v_purchase_update_second->>'document_version')::integer<>4 THEN
    RAISE EXCEPTION 'Second atomic purchase update failed: %',v_purchase_update_second;
  END IF;
  v_purchase_update_second_retry := public.sync_purchase_invoice_create_v1(
    v_purchase_update_second_op,v_purchase_update_second_payload
  );
  IF COALESCE((v_purchase_update_second_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Second purchase update retry was not idempotent: %',v_purchase_update_second_retry;
  END IF;
  SELECT id INTO v_purchase_item_id FROM public.purchase_items WHERE purchase_id=v_purchase_id;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchases
     WHERE id=v_purchase_id AND document_version=4
       AND abs(total_amount-2105.6)<0.01 AND journal_entry_id=(v_purchase_update_second->>'journal_entry_id')::uuid
  ) THEN
    RAISE EXCEPTION 'Second purchase revision did not update the current document';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchase_items
     WHERE purchase_id=v_purchase_id AND quantity=8
       AND selected_unit_id=v_uom AND selected_unit_name='Carton'
       AND selected_quantity=0.8 AND unit_factor_to_base=10
  ) THEN
    RAISE EXCEPTION 'Second purchase revision did not preserve the selected-unit snapshot';
  END IF;
  IF (SELECT quantity FROM public.product_stock
       WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse)<>8 THEN
    RAISE EXCEPTION 'Second purchase revision reversed stock more than once';
  END IF;

  -- An editor holding revision 3 must not overwrite revision 4.
  BEGIN
    PERFORM public.sync_purchase_invoice_create_v1(gen_random_uuid(),
      v_purchase_update_second_payload);
    RAISE EXCEPTION 'Stale purchase revision was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '40001' THEN
    NULL;
  END;
  IF NOT EXISTS (SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND document_version=4) THEN
    RAISE EXCEPTION 'Stale purchase update changed the document revision';
  END IF;
  -- The second successful edit consumed revision 3; subsequent rejection
  -- cases use the current revision so they exercise their intended guards.
  v_purchase_update_payload := jsonb_set(v_purchase_update_second_payload,'{expected_version}','4'::jsonb);

  -- Force a failure after the update has begun its reversal path. The failed
  -- revision must roll back stock reversals, audit/version changes and journals.
  SELECT id INTO v_inventory_account_id FROM public.chart_of_accounts
   WHERE company_id=v_company AND code='1200' LIMIT 1;
  UPDATE public.chart_of_accounts SET is_active=false WHERE id=v_inventory_account_id;
  BEGIN
    PERFORM public.sync_purchase_invoice_create_v1(
      gen_random_uuid(),
      v_purchase_update_payload
    );
  EXCEPTION WHEN OTHERS THEN
    v_update_rollback_rejected := true;
  END;
  UPDATE public.chart_of_accounts SET is_active=true WHERE id=v_inventory_account_id;
  IF NOT v_update_rollback_rejected THEN
    RAISE EXCEPTION 'Purchase update unexpectedly succeeded while its inventory account was disabled';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND document_version=4)
     OR (SELECT quantity FROM public.product_stock
          WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse)<>8
     OR (SELECT count(*) FROM public.stock_movements
          WHERE reference_id=v_purchase_id AND reference_type='purchase_revision')<>3
     OR (SELECT count(*) FROM public.journal_entries
          WHERE company_id=v_company AND reference LIKE (v_purchase->>'purchase_number')||'%')<>5 THEN
    RAISE EXCEPTION 'Failed purchase revision left partial stock, journal or version side effects';
  END IF;

  v_sales_payload := jsonb_build_object(
    'header',jsonb_build_object(
      'company_id',v_company,'branch_id',v_branch,'warehouse_id',v_warehouse,
      'party_id',v_customer,'period_id',v_period,'created_by',v_actor,
      'date',current_date,'currency','YER','exchange_rate',1,'base_currency_code','YER',
      'payment_method','credit','paid_amount',0,'requested_status','confirmed',
      'subtotal',800,'discount_amount',0,'discount_percent',0,'bonus_amount',0,
      'bonus_percent',0,'tax_amount',0,'tax_rate',0,'total_amount',800
    ),
    'items',jsonb_build_array(jsonb_build_object(
      'product_id',v_product,'product_name','Flow test product','quantity',2,
      'unit_price',400,'discount_percent',0,'tax_rate',0,
      'cost_per_unit_base',280,'cost_currency_code','YER',
      'selected_unit_id',v_uom,'selected_unit_name','Carton',
      'selected_quantity',0.2,'unit_factor_to_base',10
    ))
  );
  v_sales := public.sync_sales_invoice_create_v1(v_sales_op,v_sales_payload);
  IF COALESCE((v_sales->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Sales create failed: %',v_sales;
  END IF;
  v_sales_retry := public.sync_sales_invoice_create_v1(v_sales_op,v_sales_payload);
  IF COALESCE((v_sales_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Sales retry was not idempotent: %',v_sales_retry;
  END IF;
  v_sales_id := (v_sales->>'invoice_id')::uuid;
  SELECT id INTO v_sales_item_id FROM public.sales_invoice_items WHERE invoice_id=v_sales_id;
  IF NOT EXISTS (
    SELECT 1 FROM public.sales_invoice_items
     WHERE invoice_id=v_sales_id AND quantity=2 AND unit_price=400
       AND selected_unit_id=v_uom AND selected_unit_name='Carton'
       AND selected_quantity=0.2 AND unit_factor_to_base=10
  ) THEN
    RAISE EXCEPTION 'Initial sales create UoM snapshot mismatch: %',
      (SELECT COALESCE(jsonb_agg(to_jsonb(si)),'[]'::jsonb)
         FROM public.sales_invoice_items si WHERE si.invoice_id=v_sales_id);
  END IF;

  -- Revision preserves the invoice UUID while the database reverses and reposts
  -- journal, stock and party history in the same transaction.
  SELECT document_version INTO v_sales_expected_version
    FROM public.sales_invoices WHERE id=v_sales_id;
  SELECT quantity INTO v_sales_stock_before_update FROM public.product_stock
   WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse;
  v_sales_update_payload := jsonb_build_object(
    'operation','update','invoice_id',v_sales_id,
    'expected_version',v_sales_expected_version,
    'header',jsonb_build_object(
      'company_id',v_company,'branch_id',v_branch,'warehouse_id',v_warehouse,
      'party_id',v_customer,'period_id',v_period,'created_by',v_actor,
      'date',current_date,'currency','YER','exchange_rate',1,'base_currency_code','YER',
      'payment_method','credit','paid_amount',0,'requested_status','confirmed',
      'subtotal',820,'discount_amount',0,'discount_percent',0,'bonus_amount',0,
      'bonus_percent',0,'tax_amount',0,'tax_rate',0,'total_amount',820
    ),
    'items',jsonb_build_array(jsonb_build_object(
      'product_id',v_product,'product_name','Flow test product','quantity',2,
      'unit_price',410,'discount_percent',0,'tax_rate',0,
      'cost_per_unit_base',280,'cost_currency_code','YER',
      'selected_unit_id',v_uom,'selected_unit_name','Carton',
      'selected_quantity',0.2,'unit_factor_to_base',10
    ))
  );
  v_sales_update_result := public.sync_sales_invoice_update_v1(v_sales_update_op,v_sales_update_payload);
  v_sales := v_sales_update_result;
  IF COALESCE((v_sales_update_result->>'success')::boolean,false) IS NOT TRUE
     OR (v_sales_update_result->>'invoice_id')::uuid IS DISTINCT FROM v_sales_id THEN
    RAISE EXCEPTION 'Sales invoice revision failed or changed identity: %',v_sales_update_result;
  END IF;
  v_sales_update_retry := public.sync_sales_invoice_update_v1(v_sales_update_op,v_sales_update_payload);
  IF COALESCE((v_sales_update_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Sales invoice revision retry was not idempotent: %',v_sales_update_retry;
  END IF;
  SELECT id INTO v_sales_item_id FROM public.sales_invoice_items WHERE invoice_id=v_sales_id;
  IF NOT EXISTS (SELECT 1 FROM public.sales_invoices
      WHERE id=v_sales_id AND total_amount=820 AND status='confirmed' AND is_posted=true) THEN
    RAISE EXCEPTION 'Sales revision header mismatch: %',
      (SELECT to_jsonb(si) FROM public.sales_invoices si WHERE si.id=v_sales_id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.stock_movements
      WHERE reference_id=v_sales_id AND reference_type='sale' AND type='sale_out') THEN
    RAISE EXCEPTION 'Sales revision stock movement missing: %',
      (SELECT COALESCE(jsonb_agg(to_jsonb(sm)),'[]'::jsonb) FROM public.stock_movements sm WHERE sm.reference_id=v_sales_id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.party_transactions
      WHERE reference_id=v_sales_id AND reference_type='sales_invoice' AND is_posted=true) THEN
    RAISE EXCEPTION 'Sales revision posted party transaction missing: %',
      (SELECT COALESCE(jsonb_agg(to_jsonb(pt)),'[]'::jsonb) FROM public.party_transactions pt WHERE pt.reference_id=v_sales_id);
  END IF;
  IF (SELECT count(*) FROM public.sales_invoice_items WHERE invoice_id=v_sales_id)<>1 THEN
    RAISE EXCEPTION 'Sales revision active line count mismatch: %',
      (SELECT count(*) FROM public.sales_invoice_items WHERE invoice_id=v_sales_id);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.sales_invoice_items
     WHERE invoice_id=v_sales_id AND quantity=2 AND unit_price=410
       AND selected_unit_id=v_uom AND selected_unit_name='Carton'
       AND selected_quantity=0.2 AND unit_factor_to_base=10
  ) THEN
    RAISE EXCEPTION 'Sales revision line/UoM snapshot mismatch: %',
      (SELECT COALESCE(jsonb_agg(to_jsonb(si)),'[]'::jsonb) FROM public.sales_invoice_items si WHERE si.invoice_id=v_sales_id);
  END IF;
  IF (SELECT count(*) FROM public.financial_document_revision_lines
       WHERE document_type='sales_invoice' AND document_id=v_sales_id)<>1 THEN
    RAISE EXCEPTION 'Sales revision immutable line history mismatch: %',
      (SELECT count(*) FROM public.financial_document_revision_lines
        WHERE document_type='sales_invoice' AND document_id=v_sales_id);
  END IF;

  -- A stale writer must be rejected without a second posting.
  BEGIN
    PERFORM public.sync_sales_invoice_update_v1(gen_random_uuid(),
      jsonb_set(v_sales_update_payload,'{expected_version}',to_jsonb(v_sales_expected_version),true));
    RAISE EXCEPTION 'Stale sales invoice revision was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '40001' THEN
    v_sales_stale_rejected := true;
  END;
  IF NOT v_sales_stale_rejected OR NOT EXISTS (
    SELECT 1 FROM public.sales_invoices WHERE id=v_sales_id
      AND total_amount=820 AND document_version=(v_sales_update_result->>'document_version')::integer
  ) THEN
    RAISE EXCEPTION 'Stale sales invoice revision changed persisted state';
  END IF;

  -- Fail only the repost journal (not the cancellation journal) and prove the
  -- whole outer revision transaction restores the original sale and stock.
  SELECT count(*) INTO v_sales_journal_count_before_rollback
    FROM public.journal_entries WHERE company_id=v_company;
  SELECT count(*) INTO v_sales_party_count_before_rollback
    FROM public.party_transactions WHERE company_id=v_company;
  PERFORM set_config('app.test_fail_sales_invoice_revision_repost','on',true);
  SELECT document_version INTO v_sales_version_before_rollback
    FROM public.sales_invoices WHERE id=v_sales_id FOR UPDATE;
  BEGIN
    PERFORM public.sync_sales_invoice_update_v1(gen_random_uuid(),
      jsonb_set(v_sales_update_payload,'{expected_version}',
        to_jsonb(v_sales_version_before_rollback),true));
    RAISE EXCEPTION USING ERRCODE='22000', MESSAGE='Forced sales invoice revision failure was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
    v_sales_update_rollback_rejected := true;
  END;
  PERFORM set_config('app.test_fail_sales_invoice_revision_repost','',true);
  IF NOT v_sales_update_rollback_rejected
     OR NOT EXISTS (SELECT 1 FROM public.sales_invoices WHERE id=v_sales_id
       AND status='confirmed' AND total_amount=820)
     OR (SELECT quantity FROM public.product_stock
         WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse)
         IS DISTINCT FROM v_sales_stock_before_update
     OR (SELECT count(*) FROM public.sales_invoice_items WHERE invoice_id=v_sales_id)<>1
     OR (SELECT count(*) FROM public.financial_document_revision_lines
          WHERE document_type='sales_invoice' AND document_id=v_sales_id)<>1
     OR (SELECT count(*) FROM public.journal_entries WHERE company_id=v_company)
          IS DISTINCT FROM v_sales_journal_count_before_rollback
     OR (SELECT count(*) FROM public.party_transactions WHERE company_id=v_company)
          IS DISTINCT FROM v_sales_party_count_before_rollback THEN
    RAISE EXCEPTION 'Failed sales invoice revision left partial header, stock, journal or party effects';
  END IF;

  -- A second edit of the same invoice must create a fresh reversal id rather
  -- than replaying the first cancellation's completed inbox record.
  v_sales_update_op := gen_random_uuid();
  v_sales_update_payload := jsonb_set(v_sales_update_payload,'{expected_version}',
    to_jsonb(v_sales_version_before_rollback),true);
  v_sales_update_result := public.sync_sales_invoice_update_v1(v_sales_update_op,v_sales_update_payload);
  IF COALESCE((v_sales_update_result->>'success')::boolean,false) IS NOT TRUE
     OR (v_sales_update_result->>'invoice_id')::uuid IS DISTINCT FROM v_sales_id
     OR (SELECT count(*) FROM public.sales_invoice_items WHERE invoice_id=v_sales_id)<>1
     OR (SELECT count(*) FROM public.financial_document_revision_lines
          WHERE document_type='sales_invoice' AND document_id=v_sales_id)<>2 THEN
    RAISE EXCEPTION 'Repeated sales invoice revision failed or duplicated active lines: %',v_sales_update_result;
  END IF;
  v_sales := v_sales_update_result;
  SELECT id INTO v_sales_item_id FROM public.sales_invoice_items WHERE invoice_id=v_sales_id;

  -- A later outbound movement makes historical purchase-cost rewriting unsafe.
  BEGIN
    PERFORM public.sync_purchase_invoice_create_v1(gen_random_uuid(),v_purchase_update_payload);
    RAISE EXCEPTION 'Purchase revision after downstream COGS movement was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND document_version=4) THEN
    RAISE EXCEPTION 'Rejected COGS-sensitive purchase update changed the document';
  END IF;

  SELECT quantity INTO v_stock_after_purchase_sale FROM public.product_stock
  WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse;

  -- A linked receipt/payment updates the invoice balance and all ledgers atomically.
  v_sales_payment_payload := jsonb_build_object('header',jsonb_build_object(
    'source_document_type','sales_invoice','source_document_id',v_sales_id,
    'company_id',v_company,'branch_id',v_branch,'party_id',v_customer,
    'period_id',v_period,'created_by',v_actor,'date',current_date,
    'amount',820,'currency','YER','exchange_rate',1,'payment_method','cash',
    'cash_box_id','ebbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'reference_number',v_sales->>'invoice_number','notes','Linked sales installment test'
  ));
  v_sales_payment := public.sync_invoice_payment_create_v1(v_sales_payment_op,v_sales_payment_payload);
  IF COALESCE((v_sales_payment->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Linked sales receipt failed: %',v_sales_payment;
  END IF;
  v_sales_payment_retry := public.sync_invoice_payment_create_v1(v_sales_payment_op,v_sales_payment_payload);
  IF COALESCE((v_sales_payment_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Linked sales receipt retry was not idempotent: %',v_sales_payment_retry;
  END IF;
  v_sales_payment_id := (v_sales_payment->>'voucher_id')::uuid;
  IF NOT EXISTS (
    SELECT 1 FROM public.sales_invoices
    WHERE id=v_sales_id AND paid_amount=820 AND remaining_amount=0 AND payment_status='paid'
  ) THEN
    RAISE EXCEPTION 'Sales invoice balance did not reflect linked receipt';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.receipt_vouchers
    WHERE id=v_sales_payment_id AND source_document_type='sales_invoice'
      AND source_document_id=v_sales_id AND status='posted'
  ) THEN
    RAISE EXCEPTION 'Receipt voucher is not linked to its sales invoice';
  END IF;

  -- An invoice with a linked receipt cannot be revised until the allocation
  -- is reversed/reallocated explicitly.
  BEGIN
    -- The linked receipt advances the invoice document_version. Read the
    -- current version so this assertion reaches the payment-allocation guard
    -- instead of failing earlier as an unrelated stale-writer conflict.
    PERFORM public.sync_sales_invoice_update_v1(gen_random_uuid(),
      jsonb_set(v_sales_update_payload,'{expected_version}',
        to_jsonb((SELECT document_version FROM public.sales_invoices WHERE id=v_sales_id)),true));
    RAISE EXCEPTION USING ERRCODE='22000', MESSAGE='Sales invoice revision with a linked receipt was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;

  v_purchase_payment_payload := jsonb_build_object('header',jsonb_build_object(
    'source_document_type','purchase_invoice','source_document_id',v_purchase_id,
    'company_id',v_company,'branch_id',v_branch,'party_id',v_supplier,
    'period_id',v_period,'created_by',v_actor,'date',current_date,
    'amount',100,'currency','YER','exchange_rate',1,'payment_method','cash',
    'cash_box_id','ebbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'reference_number',v_purchase->>'purchase_number','notes','Linked purchase installment test'
  ));
  v_purchase_payment := public.sync_invoice_payment_create_v1(v_purchase_payment_op,v_purchase_payment_payload);
  IF COALESCE((v_purchase_payment->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Linked purchase payment failed: %',v_purchase_payment;
  END IF;
  v_purchase_payment_retry := public.sync_invoice_payment_create_v1(v_purchase_payment_op,v_purchase_payment_payload);
  IF COALESCE((v_purchase_payment_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Linked purchase payment retry was not idempotent: %',v_purchase_payment_retry;
  END IF;
  v_purchase_payment_id := (v_purchase_payment->>'voucher_id')::uuid;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchases
    WHERE id=v_purchase_id AND paid_amount=100 AND remaining_amount=2005.6 AND payment_status='partial'
  ) THEN
    RAISE EXCEPTION 'Purchase invoice balance did not reflect linked payment';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.payment_vouchers
    WHERE id=v_purchase_payment_id AND source_document_type='purchase_invoice'
      AND source_document_id=v_purchase_id AND status='posted'
  ) THEN
    RAISE EXCEPTION 'Payment voucher is not linked to its purchase invoice';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND document_version=5) THEN
    RAISE EXCEPTION 'Linked payment did not advance the purchase document revision';
  END IF;
  v_purchase_update_payload := jsonb_set(v_purchase_update_payload,'{expected_version}','5'::jsonb);

  -- Active linked payment vouchers must prevent a purchase revision.
  BEGIN
    PERFORM public.sync_purchase_invoice_create_v1(gen_random_uuid(),
      v_purchase_update_payload);
    RAISE EXCEPTION 'Purchase revision with an active linked payment voucher was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND document_version=5) THEN
    RAISE EXCEPTION 'Rejected linked-payment purchase update changed the document';
  END IF;

  -- Overpayment must be rejected before any voucher or ledger side effect.
  BEGIN
    PERFORM public.sync_invoice_payment_create_v1(gen_random_uuid(),
      jsonb_set(v_sales_payment_payload,'{header,amount}','1'::jsonb));
    RAISE EXCEPTION 'Overpayment was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;

  -- An invoice cannot be cancelled while its linked installment voucher is active.
  -- The guard must reject the status change without changing the invoice or voucher.
  BEGIN
    UPDATE public.sales_invoices SET status='cancelled' WHERE id=v_sales_id;
    RAISE EXCEPTION 'Sales invoice cancellation with an active linked receipt was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  BEGIN
    UPDATE public.purchases SET status='cancelled' WHERE id=v_purchase_id;
    RAISE EXCEPTION 'Purchase invoice cancellation with an active linked payment was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.sales_invoices WHERE id=v_sales_id AND status='confirmed'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND status='confirmed'
  ) THEN
    RAISE EXCEPTION 'Linked voucher cancellation guard changed invoice state after rejection';
  END IF;

  v_cancel_sales_payment := public.cancel_invoice_payment_v1('receipt',v_sales_payment_id,'integration test installment reversal');
  IF COALESCE((v_cancel_sales_payment->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Linked sales receipt cancellation failed: %',v_cancel_sales_payment;
  END IF;
  v_cancel_sales_payment_retry := public.cancel_invoice_payment_v1('receipt',v_sales_payment_id,'integration test installment reversal');
  IF COALESCE((v_cancel_sales_payment_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Linked sales receipt cancellation retry was not idempotent: %',v_cancel_sales_payment_retry;
  END IF;
  -- Atomic purchase cancellation must reject an active linked installment voucher.
  BEGIN
    PERFORM public.cancel_purchase_invoice_v1(v_purchase_id,'active voucher guard');
    RAISE EXCEPTION 'Purchase cancellation with an active linked payment was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND status='confirmed'
  ) OR EXISTS (
    SELECT 1 FROM public.offline_operation_inbox
     WHERE operation_type='purchase_invoice.cancel' AND company_id=v_company
  ) THEN
    RAISE EXCEPTION 'Rejected purchase cancellation with an active voucher left side effects';
  END IF;

  v_cancel_purchase_payment := public.cancel_invoice_payment_v1('payment',v_purchase_payment_id,'integration test installment reversal');
  IF COALESCE((v_cancel_purchase_payment->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Linked purchase payment cancellation failed: %',v_cancel_purchase_payment;
  END IF;
  v_cancel_purchase_payment_retry := public.cancel_invoice_payment_v1('payment',v_purchase_payment_id,'integration test installment reversal');
  IF COALESCE((v_cancel_purchase_payment_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Linked purchase payment cancellation retry was not idempotent: %',v_cancel_purchase_payment_retry;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.sales_invoices
    WHERE id=v_sales_id AND paid_amount=0 AND remaining_amount=820 AND payment_status='unpaid'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.purchases
    WHERE id=v_purchase_id AND paid_amount=0 AND remaining_amount=2105.6 AND payment_status='unpaid'
  ) THEN
    RAISE EXCEPTION 'Invoice balances were not restored after linked voucher cancellation';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND document_version=6) THEN
    RAISE EXCEPTION 'Linked payment cancellation did not advance the purchase document revision';
  END IF;

  -- A direct status-only update is forbidden even after linked vouchers were
  -- cancelled; only the compensating RPC may set the cancelled status.
  BEGIN
    UPDATE public.purchases SET status='cancelled' WHERE id=v_purchase_id;
    RAISE EXCEPTION 'Direct purchase status-only cancellation bypassed the atomic RPC';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchases
     WHERE id=v_purchase_id AND status='confirmed'
       AND cancellation_journal_entry_id IS NULL
       AND cancellation_operation_id IS NULL
  ) THEN
    RAISE EXCEPTION 'Direct status-only cancellation changed purchase state or metadata';
  END IF;
  v_purchase_update_payload := jsonb_set(v_purchase_update_payload,'{expected_version}','6'::jsonb);

  IF v_stock_after_purchase_sale<>6 THEN
    RAISE EXCEPTION 'Unexpected stock after purchase and sale: %',v_stock_after_purchase_sale;
  END IF;

  v_purchase_return_payload := jsonb_build_object(
    'header',jsonb_build_object(
      'company_id',v_company,'branch_id',v_branch,'warehouse_id',v_warehouse,
      'party_id',v_supplier,'purchase_id',v_purchase_id,'period_id',v_period,
      'created_by',v_actor,'return_date',current_date,'currency','YER',
      'exchange_rate',1,'bonus_amount',0,'reason','Integration test purchase return'
    ),
    'items',jsonb_build_array(jsonb_build_object(
      'source_item_id',v_purchase_item_id,'product_id',v_product,'product_name','Flow test product',
      'quantity',2,'unit_price',280,'discount_amount',0,'tax_amount',0,'total',560,
      'selected_unit_id',v_uom,'selected_unit_name','Carton',
      'selected_quantity',0.2,'unit_factor_to_base',10
    ))
  );
  v_purchase_return := public.sync_purchase_return_create_v1(v_purchase_return_op,v_purchase_return_payload);
  IF COALESCE((v_purchase_return->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Purchase return create failed: %',v_purchase_return;
  END IF;
  v_purchase_return_retry := public.sync_purchase_return_create_v1(v_purchase_return_op,v_purchase_return_payload);
  IF COALESCE((v_purchase_return_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Purchase return retry was not idempotent: %',v_purchase_return_retry;
  END IF;
  v_purchase_return_id := (v_purchase_return->>'return_id')::uuid;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchase_return_items
    WHERE return_id=v_purchase_return_id AND quantity=2
      AND selected_unit_id=v_uom AND selected_quantity=0.2
      AND unit_factor_to_base=10
  ) THEN
    RAISE EXCEPTION 'Purchase return did not preserve selected-unit snapshot';
  END IF;

  -- An active return allocation also freezes purchase revisions.
  BEGIN
    PERFORM public.sync_purchase_invoice_create_v1(gen_random_uuid(),
      v_purchase_update_payload);
    RAISE EXCEPTION 'Purchase revision with an active linked return was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND document_version=6) THEN
    RAISE EXCEPTION 'Rejected linked-return purchase update changed the document';
  END IF;

  -- The same invariant applies to purchase source lines.
  BEGIN
    UPDATE public.purchase_items SET quantity=1 WHERE id=v_purchase_item_id;
    RAISE EXCEPTION 'Purchase source quantity reduction below active returns was accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchase_items
    WHERE id=v_purchase_item_id AND quantity=8
  ) THEN
    RAISE EXCEPTION 'Rejected purchase source quantity reduction changed the source line';
  END IF;
  BEGIN
    DELETE FROM public.purchase_items WHERE id=v_purchase_item_id;
    RAISE EXCEPTION 'Purchase source line deletion with an active return was accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  BEGIN
    UPDATE public.purchase_items
    SET product_id='eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    WHERE id=v_purchase_item_id;
    RAISE EXCEPTION 'Purchase source product reassignment with an active return was accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchase_items
    WHERE id=v_purchase_item_id AND product_id=v_product AND quantity=8
  ) THEN
    RAISE EXCEPTION 'Rejected purchase source mutation changed the source line';
  END IF;

  v_sales_return_payload := jsonb_build_object(
    'header',jsonb_build_object(
      'company_id',v_company,'branch_id',v_branch,'warehouse_id',v_warehouse,
      'party_id',v_customer,'original_invoice_id',v_sales_id,'period_id',v_period,
      'created_by',v_actor,'return_date',current_date,'currency','YER',
      'exchange_rate',1,'bonus_amount',0,'reason','Integration test sales return'
    ),
    'items',jsonb_build_array(jsonb_build_object(
      'source_item_id',v_sales_item_id,'product_id',v_product,'product_name','Flow test product',
      'quantity',1,'unit_price',400,'discount_amount',0,'tax_amount',0,'total',400,
      'selected_unit_id',v_uom,'selected_unit_name','Carton',
      'selected_quantity',0.1,'unit_factor_to_base',10
    ))
  );
  v_sales_return := public.sync_sales_return_create_v1(v_sales_return_op,v_sales_return_payload);
  IF COALESCE((v_sales_return->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Sales return create failed: %',v_sales_return;
  END IF;
  v_sales_return_retry := public.sync_sales_return_create_v1(v_sales_return_op,v_sales_return_payload);
  IF COALESCE((v_sales_return_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Sales return retry was not idempotent: %',v_sales_return_retry;
  END IF;
  v_sales_return_id := (v_sales_return->>'return_id')::uuid;
  IF NOT EXISTS (
    SELECT 1 FROM public.sales_return_items
    WHERE return_id=v_sales_return_id AND quantity=1
      AND selected_unit_id=v_uom AND selected_quantity=0.1
      AND unit_factor_to_base=10
  ) THEN
    RAISE EXCEPTION 'Sales return did not preserve selected-unit snapshot';
  END IF;

  -- Revise a return while its original invoice is locked. The active return is
  -- excluded from the source-line quantity calculation only after its reversal.
  SELECT document_version INTO v_sales_return_expected_version
    FROM public.sales_returns WHERE id=v_sales_return_id;
  v_sales_return_update_payload := jsonb_build_object(
    'operation','update','return_id',v_sales_return_id,
    'original_invoice_id',v_sales_id,'expected_version',v_sales_return_expected_version,
    'header',jsonb_build_object(
      'company_id',v_company,'branch_id',v_branch,'warehouse_id',v_warehouse,
      'party_id',v_customer,'original_invoice_id',v_sales_id,'period_id',v_period,
      'created_by',v_actor,'return_date',current_date,'currency','YER',
      'exchange_rate',1,'bonus_amount',0,'reason','Revised integration test sales return'
    ),
    'items',jsonb_build_array(jsonb_build_object(
      'source_item_id',v_sales_item_id,'product_id',v_product,'product_name','Flow test product',
      'quantity',1,'unit_price',390,'discount_amount',0,'tax_amount',0,'total',390,
      'selected_unit_id',v_uom,'selected_unit_name','Carton',
      'selected_quantity',0.1,'unit_factor_to_base',10
    ))
  );
  v_sales_return_update_result := public.sync_sales_return_update_v1(
    v_sales_return_update_op,v_sales_return_update_payload
  );
  IF COALESCE((v_sales_return_update_result->>'success')::boolean,false) IS NOT TRUE
     OR (v_sales_return_update_result->>'return_id')::uuid IS DISTINCT FROM v_sales_return_id THEN
    RAISE EXCEPTION 'Sales return revision failed or changed identity: %',v_sales_return_update_result;
  END IF;
  v_sales_return_update_retry := public.sync_sales_return_update_v1(
    v_sales_return_update_op,v_sales_return_update_payload
  );
  IF COALESCE((v_sales_return_update_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Sales return revision retry was not idempotent: %',v_sales_return_update_retry;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.sales_returns
      WHERE id=v_sales_return_id AND total_amount=390 AND status='completed')
     OR NOT EXISTS (
       SELECT 1 FROM public.sales_return_items
        WHERE return_id=v_sales_return_id AND quantity=1
          AND selected_unit_id=v_uom AND selected_quantity=0.1
          AND unit_factor_to_base=10
     )
     OR NOT EXISTS (SELECT 1 FROM public.stock_movements
      WHERE reference_id=v_sales_return_id AND reference_type='sales_return' AND type='return_in')
     OR NOT EXISTS (SELECT 1 FROM public.party_transactions
      WHERE reference_id=v_sales_return_id AND reference_type='sales_return' AND is_posted=true)
     OR (SELECT count(*) FROM public.sales_return_items WHERE return_id=v_sales_return_id)<>1
     OR (SELECT count(*) FROM public.financial_document_revision_lines
          WHERE document_type='sales_return' AND document_id=v_sales_return_id)<>1 THEN
    RAISE EXCEPTION 'Sales return revision did not preserve aligned header, stock, party and active line rows';
  END IF;

  BEGIN
    PERFORM public.sync_sales_return_update_v1(gen_random_uuid(),
      jsonb_set(v_sales_return_update_payload,'{expected_version}',
        to_jsonb(v_sales_return_expected_version),true));
    RAISE EXCEPTION 'Stale sales return revision was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '40001' THEN
    v_sales_return_stale_rejected := true;
  END;
  IF NOT v_sales_return_stale_rejected OR NOT EXISTS (
    SELECT 1 FROM public.sales_returns WHERE id=v_sales_return_id AND total_amount=390
  ) THEN
    RAISE EXCEPTION 'Stale sales return revision changed persisted state';
  END IF;

  -- Force the repost journal to fail after cancellation and stock reversal.
  SELECT quantity INTO v_sales_return_stock_before_rollback FROM public.product_stock
   WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse;
  SELECT count(*) INTO v_sales_return_journal_count_before_rollback
    FROM public.journal_entries WHERE company_id=v_company;
  SELECT count(*) INTO v_sales_return_party_count_before_rollback
    FROM public.party_transactions WHERE company_id=v_company;
  PERFORM set_config('app.test_fail_sales_return_revision_repost','on',true);
  SELECT document_version INTO v_sales_version_before_rollback
    FROM public.sales_returns WHERE id=v_sales_return_id FOR UPDATE;
  BEGIN
    PERFORM public.sync_sales_return_update_v1(gen_random_uuid(),
      jsonb_set(v_sales_return_update_payload,'{expected_version}',
        to_jsonb(v_sales_version_before_rollback),true));
    RAISE EXCEPTION USING ERRCODE='22000', MESSAGE='Forced sales return revision failure was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
    v_sales_return_rollback_rejected := true;
  END;
  PERFORM set_config('app.test_fail_sales_return_revision_repost','',true);
  IF NOT v_sales_return_rollback_rejected
     OR NOT EXISTS (SELECT 1 FROM public.sales_returns WHERE id=v_sales_return_id
       AND status='completed' AND total_amount=390)
     OR (SELECT count(*) FROM public.sales_return_items WHERE return_id=v_sales_return_id)<>1
     OR (SELECT count(*) FROM public.financial_document_revision_lines
          WHERE document_type='sales_return' AND document_id=v_sales_return_id)<>1
     OR (SELECT quantity FROM public.product_stock
          WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse)
          IS DISTINCT FROM v_sales_return_stock_before_rollback
     OR (SELECT count(*) FROM public.journal_entries WHERE company_id=v_company)
          IS DISTINCT FROM v_sales_return_journal_count_before_rollback
     OR (SELECT count(*) FROM public.party_transactions WHERE company_id=v_company)
          IS DISTINCT FROM v_sales_return_party_count_before_rollback THEN
    RAISE EXCEPTION 'Failed sales return revision left partial stock, journal, party or document effects';
  END IF;

  -- A second edit must not collide with the previous return cancellation key.
  v_sales_return_update_op := gen_random_uuid();
  v_sales_return_update_payload := jsonb_set(v_sales_return_update_payload,'{expected_version}',
    to_jsonb(v_sales_version_before_rollback),true);
  v_sales_return_update_result := public.sync_sales_return_update_v1(
    v_sales_return_update_op,v_sales_return_update_payload
  );
  IF COALESCE((v_sales_return_update_result->>'success')::boolean,false) IS NOT TRUE
     OR (v_sales_return_update_result->>'return_id')::uuid IS DISTINCT FROM v_sales_return_id
     OR (SELECT count(*) FROM public.sales_return_items WHERE return_id=v_sales_return_id)<>1
     OR (SELECT count(*) FROM public.financial_document_revision_lines
          WHERE document_type='sales_return' AND document_id=v_sales_return_id)<>2 THEN
    RAISE EXCEPTION 'Repeated sales return revision failed or duplicated active lines: %',v_sales_return_update_result;
  END IF;

  -- Source-side protection must reject reducing a posted sales line below
  -- active returned quantity, deleting it, or changing its product identity.
  BEGIN
    UPDATE public.sales_invoice_items SET quantity=0.5 WHERE id=v_sales_item_id;
    RAISE EXCEPTION 'Sales source quantity reduction below active returns was accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.sales_invoice_items
    WHERE id=v_sales_item_id AND quantity=2
  ) THEN
    RAISE EXCEPTION 'Rejected sales source quantity reduction changed the source line';
  END IF;
  BEGIN
    DELETE FROM public.sales_invoice_items WHERE id=v_sales_item_id;
    RAISE EXCEPTION 'Sales source line deletion with an active return was accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  BEGIN
    UPDATE public.sales_invoice_items
    SET product_id='eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    WHERE id=v_sales_item_id;
    RAISE EXCEPTION 'Sales source product reassignment with an active return was accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.sales_invoice_items
    WHERE id=v_sales_item_id AND product_id=v_product AND quantity=2
  ) THEN
    RAISE EXCEPTION 'Rejected sales source mutation changed the source line';
  END IF;

  SELECT quantity INTO v_stock_after_returns FROM public.product_stock
  WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse;
  IF v_stock_after_returns<>5 THEN
    RAISE EXCEPTION 'Unexpected stock after returns: %',v_stock_after_returns;
  END IF;

  v_cancel_sales_return := public.cancel_return_v1('sales',v_sales_return_id,'integration test cancellation');
  IF COALESCE((v_cancel_sales_return->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Sales return cancellation failed: %',v_cancel_sales_return;
  END IF;
  v_cancel_sales_return_retry := public.cancel_return_v1('sales',v_sales_return_id,'integration test cancellation');
  IF COALESCE((v_cancel_sales_return_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Sales return cancellation retry was not idempotent: %',v_cancel_sales_return_retry;
  END IF;

  -- A live purchase return must be cancelled before its source invoice.
  BEGIN
    PERFORM public.cancel_purchase_invoice_v1(v_purchase_id,'active return guard');
    RAISE EXCEPTION 'Purchase cancellation with an active purchase return was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND status='confirmed'
  ) THEN
    RAISE EXCEPTION 'Rejected purchase cancellation with an active return changed the invoice';
  END IF;

  v_cancel_purchase_return := public.cancel_return_v1('purchase',v_purchase_return_id,'integration test cancellation');
  IF COALESCE((v_cancel_purchase_return->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Purchase return cancellation failed: %',v_cancel_purchase_return;
  END IF;
  v_cancel_purchase_return_retry := public.cancel_return_v1('purchase',v_purchase_return_id,'integration test cancellation');
  IF COALESCE((v_cancel_purchase_return_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Purchase return cancellation retry was not idempotent: %',v_cancel_purchase_return_retry;
  END IF;

  -- Cancelled returns must stop consuming the source-line quantity ceiling.
  -- Change each source quantity and restore it before downstream stock reversal checks.
  UPDATE public.sales_invoice_items SET quantity=1 WHERE id=v_sales_item_id;
  IF NOT EXISTS (
    SELECT 1 FROM public.sales_invoice_items WHERE id=v_sales_item_id AND quantity=1
  ) THEN
    RAISE EXCEPTION 'Sales source line remained locked by a cancelled return';
  END IF;
  UPDATE public.sales_invoice_items SET quantity=2 WHERE id=v_sales_item_id;

  UPDATE public.purchase_items SET quantity=7 WHERE id=v_purchase_item_id;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchase_items WHERE id=v_purchase_item_id AND quantity=7
  ) THEN
    RAISE EXCEPTION 'Purchase source line remained locked by a cancelled return';
  END IF;
  UPDATE public.purchase_items SET quantity=8 WHERE id=v_purchase_item_id;

  SELECT quantity INTO v_stock_after_return_cancellations FROM public.product_stock
  WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse;
  IF v_stock_after_return_cancellations<>6 THEN
    RAISE EXCEPTION 'Unexpected stock after return cancellations: %',v_stock_after_return_cancellations;
  END IF;

  -- The purchase receipt cannot be removed while a later sale still consumes it.
  BEGIN
    PERFORM public.cancel_purchase_invoice_v1(v_purchase_id,'stock consumption guard');
    RAISE EXCEPTION 'Purchase cancellation after a later outbound sale was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND status='confirmed'
  ) OR EXISTS (
    SELECT 1 FROM public.stock_movements
     WHERE reference_id=v_purchase_id AND reference_type='purchase_cancellation'
  ) THEN
    RAISE EXCEPTION 'Rejected purchase cancellation after stock consumption left side effects';
  END IF;

  v_cancel_sales_invoice := public.cancel_sales_invoice_v1(v_sales_id,'integration test invoice cancellation');
  IF COALESCE((v_cancel_sales_invoice->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Sales invoice cancellation failed: %',v_cancel_sales_invoice;
  END IF;
  v_cancel_sales_invoice_retry := public.cancel_sales_invoice_v1(v_sales_id,'integration test invoice cancellation');
  IF COALESCE((v_cancel_sales_invoice_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Sales invoice cancellation retry was not idempotent: %',v_cancel_sales_invoice_retry;
  END IF;

  -- A return header must acquire the source invoice lock and reject a
  -- cancelled invoice. This also protects the invoice-update/return-create
  -- race: whichever transaction locks the invoice first determines the order.
  BEGIN
    INSERT INTO public.sales_returns(
      company_id,customer_id,invoice_id,original_invoice_id,date,return_date,
      subtotal,tax_amount,total,created_by,bonus_amount,currency,exchange_rate,
      party_id,period_id,cash_box_id,warehouse_id,branch_id,discount_amount,
      total_amount,reason,status
    )
    SELECT company_id,customer_id,invoice_id,original_invoice_id,current_date,current_date,
      1,0,1,created_by,0,currency,exchange_rate,party_id,period_id,cash_box_id,
      warehouse_id,branch_id,0,1,'late return after cancelled invoice','completed'
    FROM public.sales_returns WHERE id=v_sales_return_id;
    RAISE EXCEPTION USING ERRCODE='22000',
      MESSAGE='A sales return header was accepted after its source invoice was cancelled';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;

  SELECT quantity INTO v_stock_final FROM public.product_stock
  WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse;
  IF v_stock_final<>8 THEN
    RAISE EXCEPTION 'Unexpected final stock after sales invoice cancellation: %',v_stock_final;
  END IF;

  -- A changed source quantity without a matching stock receipt must be rejected.
  UPDATE public.purchase_items SET quantity=7 WHERE id=v_purchase_item_id;
  BEGIN
    PERFORM public.cancel_purchase_invoice_v1(v_purchase_id,'stock receipt mismatch guard');
    RAISE EXCEPTION 'Purchase cancellation accepted source lines that differ from active stock receipts';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;
  UPDATE public.purchase_items SET quantity=8 WHERE id=v_purchase_item_id;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND status='confirmed'
  ) OR (SELECT quantity FROM public.product_stock
         WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse)<>8 THEN
    RAISE EXCEPTION 'Stock receipt mismatch rejection changed purchase or stock state';
  END IF;

  -- Force journal insertion to fail after stock reversals have been inserted.
  -- The entire cancellation transaction, including stock and inbox rows, must roll back.
  EXECUTE $ddl$
    CREATE OR REPLACE FUNCTION public.test_fail_purchase_cancel_journal()
    RETURNS trigger
    LANGUAGE plpgsql
    AS $test$
    BEGIN
      RAISE EXCEPTION USING ERRCODE='P0001',
        MESSAGE='forced purchase cancellation journal failure';
    END;
    $test$;
  $ddl$;
  EXECUTE 'CREATE TRIGGER trg_test_fail_purchase_cancel_journal
           BEFORE INSERT ON public.journal_entries
           FOR EACH ROW EXECUTE FUNCTION public.test_fail_purchase_cancel_journal()';
  BEGIN
    PERFORM public.cancel_purchase_invoice_v1(v_purchase_id,'rollback integration test');
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
    v_purchase_cancel_rollback_rejected := true;
  END;
  EXECUTE 'DROP TRIGGER trg_test_fail_purchase_cancel_journal ON public.journal_entries';
  EXECUTE 'DROP FUNCTION public.test_fail_purchase_cancel_journal()';
  IF NOT v_purchase_cancel_rollback_rejected
     OR NOT EXISTS (SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND status='confirmed')
     OR (SELECT quantity FROM public.product_stock
          WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse)<>8
     OR EXISTS (SELECT 1 FROM public.stock_movements
          WHERE reference_id=v_purchase_id AND reference_type='purchase_cancellation')
     OR EXISTS (SELECT 1 FROM public.offline_operation_inbox
          WHERE operation_type='purchase_invoice.cancel' AND company_id=v_company) THEN
    RAISE EXCEPTION 'Failed purchase cancellation left partial journal, stock, inbox or header effects';
  END IF;

  v_cancel_purchase_invoice := public.cancel_purchase_invoice_v1(
    v_purchase_id,'integration test purchase invoice cancellation'
  );
  IF COALESCE((v_cancel_purchase_invoice->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Purchase invoice cancellation failed: %',v_cancel_purchase_invoice;
  END IF;
  v_cancel_purchase_invoice_retry := public.cancel_purchase_invoice_v1(
    v_purchase_id,'integration test purchase invoice cancellation'
  );
  IF COALESCE((v_cancel_purchase_invoice_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Purchase invoice cancellation retry was not idempotent: %',v_cancel_purchase_invoice_retry;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchases
     WHERE id=v_purchase_id AND status='cancelled' AND payment_status='cancelled'
       AND cancellation_journal_entry_id=(v_cancel_purchase_invoice->>'cancellation_journal_entry_id')::uuid
       AND cancellation_operation_id=(v_cancel_purchase_invoice->>'cancellation_operation_id')::uuid
       AND cancelled_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Purchase cancellation metadata was not saved atomically';
  END IF;
  IF (SELECT quantity FROM public.product_stock
       WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_warehouse)<>0
     OR (SELECT count(*) FROM public.stock_movements
          WHERE reference_id=v_purchase_id AND reference_type='purchase_cancellation'
            AND reverses_movement_id IS NOT NULL)<>1 THEN
    RAISE EXCEPTION 'Purchase cancellation did not reverse the active receipt exactly once';
  END IF;
  IF (SELECT count(*) FROM public.party_transactions
       WHERE reference_id=v_purchase_id AND reference_type='purchase_invoice'
         AND reference_number='CANCEL-'||(SELECT purchase_number FROM public.purchases WHERE id=v_purchase_id)
         AND type='debit' AND reverses_transaction_id IS NOT NULL)<>1 THEN
    RAISE EXCEPTION 'Purchase cancellation did not reverse the active supplier ledger row exactly once';
  END IF;

  -- A return item that arrives after cancellation must not attach to the
  -- cancelled source purchase, even when its return header already exists.
  BEGIN
    INSERT INTO public.purchase_return_items(
      return_id,product_id,source_item_id,product_name,quantity,unit_price,
      discount_amount,tax_amount,total,reason,created_at
    ) VALUES (
      v_purchase_return_id,v_product,v_purchase_item_id,'Flow test product',
      0.1,280,0,0,28,'late return after cancellation',now()
    );
    RAISE EXCEPTION 'A purchase return item was accepted after source invoice cancellation';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    NULL;
  END;

  SELECT count(*) INTO v_journal_count FROM public.journal_entries
  WHERE company_id=v_company AND id IN (
    (v_purchase->>'journal_entry_id')::uuid,
    (v_purchase_update->>'reversal_journal_entry_id')::uuid,
    (v_purchase_update->>'journal_entry_id')::uuid,
    (v_purchase_update_second->>'reversal_journal_entry_id')::uuid,
    (v_purchase_update_second->>'journal_entry_id')::uuid,
    (v_sales->>'journal_entry_id')::uuid,
    (v_purchase_return->>'journal_entry_id')::uuid,
    (v_sales_return->>'journal_entry_id')::uuid,
    (v_cancel_sales_return->>'cancellation_journal_entry_id')::uuid,
    (v_cancel_purchase_return->>'cancellation_journal_entry_id')::uuid,
    (v_cancel_sales_invoice->>'cancellation_journal_entry_id')::uuid,
    (v_cancel_purchase_invoice->>'cancellation_journal_entry_id')::uuid,
    (v_sales_payment->>'journal_entry_id')::uuid,
    (v_purchase_payment->>'journal_entry_id')::uuid,
    (v_cancel_sales_payment->>'cancellation_journal_entry_id')::uuid,
    (v_cancel_purchase_payment->>'cancellation_journal_entry_id')::uuid
  );
  IF v_journal_count<>16 THEN
    RAISE EXCEPTION 'Expected 16 linked journal entries including purchase invoice cancellation, found %',v_journal_count;
  END IF;

  SELECT count(*) INTO v_unbalanced_count FROM (
    SELECT je.id,
      sum(COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))) AS debit,
      sum(COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))) AS credit
    FROM public.journal_entries je
    JOIN public.journal_details jd ON jd.entry_id=je.id
    WHERE je.company_id=v_company AND je.id IN (
      (v_purchase->>'journal_entry_id')::uuid,
      (v_purchase_update->>'reversal_journal_entry_id')::uuid,
      (v_purchase_update->>'journal_entry_id')::uuid,
      (v_purchase_update_second->>'reversal_journal_entry_id')::uuid,
      (v_purchase_update_second->>'journal_entry_id')::uuid,
      (v_sales->>'journal_entry_id')::uuid,
      (v_purchase_return->>'journal_entry_id')::uuid,
      (v_sales_return->>'journal_entry_id')::uuid,
      (v_cancel_sales_return->>'cancellation_journal_entry_id')::uuid,
      (v_cancel_purchase_return->>'cancellation_journal_entry_id')::uuid,
      (v_cancel_sales_invoice->>'cancellation_journal_entry_id')::uuid,
      (v_cancel_purchase_invoice->>'cancellation_journal_entry_id')::uuid,
      (v_sales_payment->>'journal_entry_id')::uuid,
      (v_purchase_payment->>'journal_entry_id')::uuid,
      (v_cancel_sales_payment->>'cancellation_journal_entry_id')::uuid,
      (v_cancel_purchase_payment->>'cancellation_journal_entry_id')::uuid
    )
    GROUP BY je.id
  ) x WHERE abs(debit-credit)>0.01;
  IF v_unbalanced_count<>0 THEN
    RAISE EXCEPTION 'Found % unbalanced journal entries',v_unbalanced_count;
  END IF;

  SELECT count(*) INTO v_party_purchase_count FROM public.party_transactions
  WHERE reference_id=v_purchase_id AND reference_type='purchase_invoice';
  SELECT count(*) INTO v_party_sales_count FROM public.party_transactions
  WHERE reference_id=v_sales_id AND reference_type='sales_invoice';
  SELECT count(*) INTO v_party_purchase_return_count FROM public.party_transactions
  WHERE reference_id=v_purchase_return_id AND reference_type='purchase_return';
  SELECT count(*) INTO v_party_sales_return_count FROM public.party_transactions
  WHERE reference_id=v_sales_return_id AND reference_type='sales_return';
  IF v_party_purchase_count<>4 OR v_party_sales_count<>6
     OR v_party_purchase_return_count<>2 OR v_party_sales_return_count<>6 THEN
    RAISE EXCEPTION 'Party ledger rows mismatch after purchase cancellation: purchase %, sales %, purchase return %, sales return %',
      v_party_purchase_count,v_party_sales_count,v_party_purchase_return_count,v_party_sales_return_count;
  END IF;
  IF (
    SELECT count(*) FROM public.party_transactions
     WHERE reference_id=v_purchase_id
       AND reference_type='purchase_invoice_revision_reversal'
       AND reverses_transaction_id IS NOT NULL
  )<>2 THEN
    RAISE EXCEPTION 'Repeated purchase revisions did not preserve one-to-one party-ledger reversal links';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.party_transactions
    WHERE company_id=v_company AND reference_id IN (v_purchase_id,v_sales_id,v_purchase_return_id,v_sales_return_id)
      AND amount<=0
  ) THEN
    RAISE EXCEPTION 'Party ledger contains a non-positive amount';
  END IF;

  RAISE NOTICE 'sales/purchase/return end-to-end behavior: PASS';
END
$flow$;

ROLLBACK;
