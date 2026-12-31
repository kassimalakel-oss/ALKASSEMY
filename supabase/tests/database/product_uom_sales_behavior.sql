\ir product_uom_path_fixture.sql

DO $test$
DECLARE
  c uuid := 'e2222222-2222-4222-8222-222222222222';
  b uuid := 'e3333333-3333-4333-8333-333333333333';
  w uuid := 'e5555555-5555-4555-8555-555555555555';
  actor uuid := 'e1111111-1111-4111-8111-111111111111';
  supplier uuid := 'e6666666-6666-4666-8666-666666666666';
  customer uuid := 'e7777777-7777-4777-8777-777777777777';
  product uuid := 'e8888888-8888-4888-8888-888888888888';
  unit_id uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';
  purchase_op uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa4';
  sale_op uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa5';
  edit_op uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa6';
  purchase_payload jsonb;
  sale_payload jsonb;
  edit_payload jsonb;
  purchase_result jsonb;
  sale_result jsonb;
  sale_retry jsonb;
  edit_result jsonb;
  edit_retry jsonb;
  v_invoice_id uuid;
  sale_item_id uuid;
  version_before integer;
  version_after integer;
  journal_id uuid;
  unbalanced integer;
BEGIN
  INSERT INTO public.product_uoms(id,company_id,product_id,name,kind,factor_to_base,
    purchase_price,selling_price,is_base,is_active)
  VALUES(unit_id,c,product,'Carton','packaging',10,2800,4000,false,true);

  purchase_payload := jsonb_build_object(
    'header',jsonb_build_object('company_id',c,'branch_id',b,'warehouse_id',w,
      'party_id',supplier,'period_id','e4444444-4444-4444-8444-444444444444',
      'created_by',actor,'date',current_date,'currency','YER','exchange_rate',1,
      'base_currency_code','YER','payment_method','credit','paid_amount',0,
      'requested_status','confirmed'),
    'items',jsonb_build_array(jsonb_build_object('product_id',product,
      'product_name','UoM test product','quantity',10,'unit_price',280,
      'discount_percent',0,'tax_rate',0))
  );
  purchase_result := public.sync_purchase_invoice_create_v1(purchase_op,purchase_payload);
  IF COALESCE((purchase_result->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'SALES_UOM_STOCK_SEED_FAILED: %',purchase_result;
  END IF;

  sale_payload := jsonb_build_object(
    'header',jsonb_build_object('company_id',c,'branch_id',b,'warehouse_id',w,
      'party_id',customer,'period_id','e4444444-4444-4444-8444-444444444444',
      'created_by',actor,'date',current_date,'currency','YER','exchange_rate',1,
      'base_currency_code','YER','payment_method','credit','paid_amount',0,
      'requested_status','confirmed','subtotal',800,'discount_amount',0,
      'discount_percent',0,'bonus_amount',0,'bonus_percent',0,
      'tax_amount',0,'tax_rate',0,'total_amount',800),
    'items',jsonb_build_array(jsonb_build_object('product_id',product,
      'product_name','UoM test product','quantity',2,'unit_price',400,
      'discount_percent',0,'tax_rate',0,'cost_per_unit_base',280,
      'cost_currency_code','YER','selected_unit_id',unit_id,
      'selected_unit_name','Carton','selected_quantity',0.2,'unit_factor_to_base',10))
  );
  sale_result := public.sync_sales_invoice_create_v1(sale_op,sale_payload);
  IF COALESCE((sale_result->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'SALES_UOM_CREATE_FAILED: %',sale_result;
  END IF;
  sale_retry := public.sync_sales_invoice_create_v1(sale_op,sale_payload);
  IF COALESCE((sale_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'SALES_UOM_RETRY_FAILED: %',sale_retry;
  END IF;

  v_invoice_id := (sale_result->>'invoice_id')::uuid;
  SELECT si.id INTO sale_item_id FROM public.sales_invoice_items si WHERE si.invoice_id=v_invoice_id;
  SELECT document_version,journal_entry_id INTO version_before,journal_id
    FROM public.sales_invoices WHERE id=v_invoice_id;
  IF NOT EXISTS(SELECT 1 FROM public.sales_invoice_items WHERE invoice_id=v_invoice_id
      AND quantity=2 AND unit_price=400 AND selected_unit_id=unit_id
      AND selected_unit_name='Carton' AND selected_quantity=0.2 AND unit_factor_to_base=10)
     OR (SELECT quantity FROM public.product_stock WHERE company_id=c AND product_id=product AND warehouse_id=w)<>8
     OR journal_id IS NULL THEN
    RAISE EXCEPTION 'SALES_UOM_CREATE_INVARIANT_FAILED: snapshot, stock or posting mismatch';
  END IF;

  edit_payload := jsonb_build_object('operation','update','invoice_id',v_invoice_id,
    'expected_version',version_before,
    'header',jsonb_build_object('company_id',c,'branch_id',b,'warehouse_id',w,
      'party_id',customer,'period_id','e4444444-4444-4444-8444-444444444444',
      'created_by',actor,'date',current_date,'currency','YER','exchange_rate',1,
      'base_currency_code','YER','payment_method','credit','paid_amount',0,
      'requested_status','confirmed','subtotal',820,'discount_amount',0,
      'discount_percent',0,'bonus_amount',0,'bonus_percent',0,
      'tax_amount',0,'tax_rate',0,'total_amount',820),
    'items',jsonb_build_array(jsonb_build_object('product_id',product,
      'product_name','UoM test product','quantity',2,'unit_price',410,
      'discount_percent',0,'tax_rate',0,'cost_per_unit_base',280,
      'cost_currency_code','YER','selected_unit_id',unit_id,
      'selected_unit_name','Carton','selected_quantity',0.2,'unit_factor_to_base',10))
  );
  edit_result := public.sync_sales_invoice_update_v1(edit_op,edit_payload);
  IF COALESCE((edit_result->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'SALES_UOM_UPDATE_FAILED: %',edit_result;
  END IF;
  edit_retry := public.sync_sales_invoice_update_v1(edit_op,edit_payload);
  IF COALESCE((edit_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'SALES_UOM_UPDATE_RETRY_FAILED: %',edit_retry;
  END IF;

  SELECT document_version,journal_entry_id INTO version_after,journal_id
    FROM public.sales_invoices WHERE id=v_invoice_id;
  SELECT count(*) INTO unbalanced FROM (
    SELECT sum(COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))) debit,
           sum(COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))) credit
    FROM public.journal_details jd WHERE jd.entry_id=journal_id
    GROUP BY jd.entry_id
  ) j WHERE abs(debit-credit)>0.01;
  IF version_after<=version_before
     OR NOT EXISTS(SELECT 1 FROM public.sales_invoice_items WHERE invoice_id=v_invoice_id
       AND quantity=2 AND unit_price=410 AND selected_unit_id=unit_id
       AND selected_unit_name='Carton' AND selected_quantity=0.2 AND unit_factor_to_base=10)
     OR (SELECT quantity FROM public.product_stock WHERE company_id=c AND product_id=product AND warehouse_id=w)<>8
     OR unbalanced<>0
     OR (SELECT count(*) FROM public.sales_invoice_items WHERE invoice_id=v_invoice_id)<>1 THEN
    RAISE EXCEPTION 'SALES_UOM_UPDATE_INVARIANT_FAILED: revision snapshot, stock or balanced journal mismatch';
  END IF;

  BEGIN
    PERFORM public.sync_sales_invoice_update_v1(gen_random_uuid(),
      jsonb_set(edit_payload,'{expected_version}',to_jsonb(version_before),true));
    RAISE EXCEPTION 'SALES_UOM_STALE_VERSION_ACCEPTED';
  EXCEPTION WHEN SQLSTATE '40001' THEN NULL;
  END;
  IF NOT EXISTS(SELECT 1 FROM public.sales_invoices WHERE id=v_invoice_id AND document_version=version_after)
     OR (SELECT quantity FROM public.product_stock WHERE company_id=c AND product_id=product AND warehouse_id=w)<>8 THEN
    RAISE EXCEPTION 'SALES_UOM_STALE_VERSION_SIDE_EFFECT';
  END IF;

  RAISE NOTICE 'SALES_UOM_CREATE_UPDATE_RETRY_SYNC: PASS';
END
$test$;

ROLLBACK;
