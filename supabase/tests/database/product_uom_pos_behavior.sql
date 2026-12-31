\ir product_uom_path_fixture.sql

DO $test$
DECLARE
  c uuid := 'e2222222-2222-4222-8222-222222222222';
  b uuid := 'e3333333-3333-4333-8333-333333333333';
  w uuid := 'e5555555-5555-4555-8555-555555555555';
  actor uuid := 'e1111111-1111-4111-8111-111111111111';
  supplier uuid := 'e6666666-6666-4666-8666-666666666666';
  customer uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  product uuid := 'e8888888-8888-4888-8888-888888888888';
  unit_id uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';
  session_id uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa12';
  purchase_payload jsonb;
  purchase_result jsonb;
  pos_items jsonb;
  return_items jsonb;
  pos_result jsonb;
  pos_retry jsonb;
  return_result jsonb;
  return_retry jsonb;
  v_transaction_id uuid;
  transaction_item_id uuid;
  pos_return_id uuid;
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
  purchase_result := public.sync_purchase_invoice_create_v1(
    'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa13',purchase_payload);
  IF COALESCE((purchase_result->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'POS_UOM_STOCK_SEED_FAILED: %',purchase_result;
  END IF;

  INSERT INTO public.pos_sessions(id,company_id,warehouse_id,cashier_id,session_number,branch_id,status)
  VALUES(session_id,c,w,actor,'UOM-POS-SESSION',b,'open');

  pos_items := jsonb_build_array(jsonb_build_object(
    'product_id',product,'product_name','UoM test product','quantity',2,
    'unit_price',400,'cost_per_unit_base',280,'cost_per_unit',280,
    'selected_unit_id',unit_id,'selected_unit_name','Carton',
    'selected_quantity',0.2,'unit_factor_to_base',10,
    'discount_percent',0,'discount_amount',0,'tax_rate',0,'tax_amount',0
  ));

  pos_result := public.create_pos_transaction_full_v2_core(
    session_id,c,b,w,actor,'UOM-POS-TXN-001',pos_items,'cash',0,0,
    customer,'UoM test customer','e4444444-4444-4444-8444-444444444444',
    'YER',1,'ebbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  );
  IF COALESCE((pos_result->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'POS_UOM_CREATE_FAILED: %',pos_result;
  END IF;
  pos_retry := public.create_pos_transaction_full_v2_core(
    session_id,c,b,w,actor,'UOM-POS-TXN-001',pos_items,'cash',0,0,
    customer,'UoM test customer','e4444444-4444-4444-8444-444444444444',
    'YER',1,'ebbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  );
  IF COALESCE((pos_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'POS_UOM_RETRY_FAILED: %',pos_retry;
  END IF;

  v_transaction_id := (pos_result->>'transaction_id')::uuid;
  SELECT id INTO transaction_item_id FROM public.pos_transaction_items pti
    WHERE pti.transaction_id=v_transaction_id;
  IF NOT EXISTS(SELECT 1 FROM public.pos_transaction_items
      WHERE transaction_id=v_transaction_id AND quantity=2 AND unit_price=400
        AND selected_unit_id=unit_id AND selected_unit_name='Carton'
        AND selected_quantity=0.2 AND unit_factor_to_base=10)
     OR (SELECT quantity FROM public.product_stock WHERE company_id=c AND product_id=product AND warehouse_id=w)<>8
     OR (SELECT total_sales FROM public.pos_sessions WHERE id=session_id)<>800
     OR (SELECT count(*) FROM public.stock_movements
         WHERE reference_type='pos_transaction' AND reference_id=v_transaction_id)<>1 THEN
    RAISE EXCEPTION 'POS_UOM_CREATE_STOCK_OR_TOTAL_FAILED';
  END IF;

  return_items := jsonb_build_array(jsonb_build_object(
    'source_item_id',transaction_item_id,'product_id',product,
    'product_name','UoM test product','quantity',1,'unit_price',400,
    'cost_per_unit_base',280,'discount_amount',0,'tax_amount',0,
    'selected_unit_id',unit_id,'selected_unit_name','Carton',
    'selected_quantity',0.1,'unit_factor_to_base',10
  ));
  return_result := public.create_pos_return_full_v1_core(
    v_transaction_id,session_id,c,b,w,actor,'UOM-POS-RETURN-001',
    return_items,'UoM POS return test',
    'e4444444-4444-4444-8444-444444444444','YER',1
  );
  IF COALESCE((return_result->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'POS_RETURN_UOM_CREATE_FAILED: %',return_result;
  END IF;
  return_retry := public.create_pos_return_full_v1_core(
    v_transaction_id,session_id,c,b,w,actor,'UOM-POS-RETURN-001',
    return_items,'UoM POS return test',
    'e4444444-4444-4444-8444-444444444444','YER',1
  );
  IF COALESCE((return_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'POS_RETURN_UOM_RETRY_FAILED: %',return_retry;
  END IF;
  pos_return_id := (return_result->>'return_id')::uuid;

  IF NOT EXISTS(SELECT 1 FROM public.pos_return_items
      WHERE return_id=pos_return_id AND quantity=1 AND unit_price=400
        AND selected_unit_id=unit_id AND selected_unit_name='Carton'
        AND selected_quantity=0.1 AND unit_factor_to_base=10)
     OR (SELECT quantity FROM public.product_stock WHERE company_id=c AND product_id=product AND warehouse_id=w)<>9
     OR (SELECT count(*) FROM public.stock_movements
         WHERE reference_type='pos_return' AND reference_id=pos_return_id)<>1 THEN
    RAISE EXCEPTION 'POS_RETURN_UOM_STOCK_OR_SNAPSHOT_FAILED';
  END IF;

  RAISE NOTICE 'POS_SALE_AND_RETURN_UOM_CREATE_RETRY_SYNC: PASS';
END
$test$;

ROLLBACK;
