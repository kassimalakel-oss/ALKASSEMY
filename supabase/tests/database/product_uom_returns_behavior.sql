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
  purchase_op uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa7';
  sale_op uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa8';
  pr_op uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa9';
  sr_op uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa10';
  sr_edit_op uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11';
  purchase_payload jsonb;
  sale_payload jsonb;
  pr_payload jsonb;
  sr_payload jsonb;
  sr_edit_payload jsonb;
  purchase_result jsonb;
  sale_result jsonb;
  pr_result jsonb;
  pr_retry jsonb;
  sr_result jsonb;
  sr_retry jsonb;
  sr_edit_result jsonb;
  sr_edit_retry jsonb;
  v_purchase_id uuid;
  sale_id uuid;
  purchase_line_id uuid;
  sale_line_id uuid;
  purchase_return_id uuid;
  sales_return_id uuid;
  sales_return_version integer;
  new_version integer;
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
    RAISE EXCEPTION 'RETURN_UOM_PURCHASE_SEED_FAILED: %',purchase_result;
  END IF;
  v_purchase_id := (purchase_result->>'purchase_id')::uuid;
  SELECT pi.id INTO purchase_line_id FROM public.purchase_items pi WHERE pi.purchase_id=v_purchase_id;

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
    RAISE EXCEPTION 'RETURN_UOM_SALES_SEED_FAILED: %',sale_result;
  END IF;
  sale_id := (sale_result->>'invoice_id')::uuid;
  SELECT id INTO sale_line_id FROM public.sales_invoice_items WHERE invoice_id=sale_id;

  pr_payload := jsonb_build_object(
    'header',jsonb_build_object('company_id',c,'branch_id',b,'warehouse_id',w,
      'party_id',supplier,'purchase_id',v_purchase_id,'period_id','e4444444-4444-4444-8444-444444444444',
      'created_by',actor,'return_date',current_date,'currency','YER',
      'exchange_rate',1,'bonus_amount',0,'reason','UoM purchase return test'),
    'items',jsonb_build_array(jsonb_build_object('source_item_id',purchase_line_id,
      'product_id',product,'product_name','UoM test product','quantity',2,
      'unit_price',280,'discount_amount',0,'tax_amount',0,'total',560,
      'selected_unit_id',unit_id,'selected_unit_name','Carton',
      'selected_quantity',0.2,'unit_factor_to_base',10))
  );
  pr_result := public.sync_purchase_return_create_v1(pr_op,pr_payload);
  IF COALESCE((pr_result->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'PURCHASE_RETURN_UOM_CREATE_FAILED: %',pr_result;
  END IF;
  pr_retry := public.sync_purchase_return_create_v1(pr_op,pr_payload);
  IF COALESCE((pr_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'PURCHASE_RETURN_UOM_RETRY_FAILED: %',pr_retry;
  END IF;
  purchase_return_id := (pr_result->>'return_id')::uuid;
  IF NOT EXISTS(SELECT 1 FROM public.purchase_return_items
      WHERE return_id=purchase_return_id AND quantity=2 AND unit_price=280
        AND selected_unit_id=unit_id AND selected_unit_name='Carton'
        AND selected_quantity=0.2 AND unit_factor_to_base=10) THEN
    RAISE EXCEPTION 'PURCHASE_RETURN_UOM_SNAPSHOT_FAILED';
  END IF;

  sr_payload := jsonb_build_object(
    'header',jsonb_build_object('company_id',c,'branch_id',b,'warehouse_id',w,
      'party_id',customer,'original_invoice_id',sale_id,
      'period_id','e4444444-4444-4444-8444-444444444444',
      'created_by',actor,'return_date',current_date,'currency','YER',
      'exchange_rate',1,'bonus_amount',0,'reason','UoM sales return test'),
    'items',jsonb_build_array(jsonb_build_object('source_item_id',sale_line_id,
      'product_id',product,'product_name','UoM test product','quantity',1,
      'unit_price',400,'discount_amount',0,'tax_amount',0,'total',400,
      'selected_unit_id',unit_id,'selected_unit_name','Carton',
      'selected_quantity',0.1,'unit_factor_to_base',10))
  );
  sr_result := public.sync_sales_return_create_v1(sr_op,sr_payload);
  IF COALESCE((sr_result->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'SALES_RETURN_UOM_CREATE_FAILED: %',sr_result;
  END IF;
  sr_retry := public.sync_sales_return_create_v1(sr_op,sr_payload);
  IF COALESCE((sr_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'SALES_RETURN_UOM_RETRY_FAILED: %',sr_retry;
  END IF;
  sales_return_id := (sr_result->>'return_id')::uuid;
  SELECT document_version INTO sales_return_version
    FROM public.sales_returns WHERE id=sales_return_id;
  IF NOT EXISTS(SELECT 1 FROM public.sales_return_items
      WHERE return_id=sales_return_id AND quantity=1 AND unit_price=400
        AND selected_unit_id=unit_id AND selected_unit_name='Carton'
        AND selected_quantity=0.1 AND unit_factor_to_base=10) THEN
    RAISE EXCEPTION 'SALES_RETURN_UOM_SNAPSHOT_FAILED';
  END IF;

  sr_edit_payload := jsonb_build_object('operation','update','return_id',sales_return_id,
    'original_invoice_id',sale_id,'expected_version',sales_return_version,
    'header',jsonb_build_object('company_id',c,'branch_id',b,'warehouse_id',w,
      'party_id',customer,'original_invoice_id',sale_id,
      'period_id','e4444444-4444-4444-8444-444444444444',
      'created_by',actor,'return_date',current_date,'currency','YER',
      'exchange_rate',1,'bonus_amount',0,'reason','UoM revised sales return'),
    'items',jsonb_build_array(jsonb_build_object('source_item_id',sale_line_id,
      'product_id',product,'product_name','UoM test product','quantity',1,
      'unit_price',390,'discount_amount',0,'tax_amount',0,'total',390,
      'selected_unit_id',unit_id,'selected_unit_name','Carton',
      'selected_quantity',0.1,'unit_factor_to_base',10))
  );
  sr_edit_result := public.sync_sales_return_update_v1(sr_edit_op,sr_edit_payload);
  IF COALESCE((sr_edit_result->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'SALES_RETURN_UOM_UPDATE_FAILED: %',sr_edit_result;
  END IF;
  sr_edit_retry := public.sync_sales_return_update_v1(sr_edit_op,sr_edit_payload);
  IF COALESCE((sr_edit_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'SALES_RETURN_UOM_UPDATE_RETRY_FAILED: %',sr_edit_retry;
  END IF;
  SELECT document_version INTO new_version FROM public.sales_returns WHERE id=sales_return_id;
  IF new_version<=sales_return_version
     OR NOT EXISTS(SELECT 1 FROM public.sales_returns WHERE id=sales_return_id AND total_amount=390)
     OR NOT EXISTS(SELECT 1 FROM public.sales_return_items
       WHERE return_id=sales_return_id AND quantity=1 AND unit_price=390
         AND selected_unit_id=unit_id AND selected_quantity=0.1 AND unit_factor_to_base=10)
     OR (SELECT quantity FROM public.product_stock WHERE company_id=c AND product_id=product AND warehouse_id=w)<>7 THEN
    RAISE EXCEPTION 'RETURN_UOM_UPDATE_STOCK_OR_TOTAL_FAILED';
  END IF;

  RAISE NOTICE 'PURCHASE_AND_SALES_RETURN_UOM_CREATE_UPDATE_RETRY_SYNC: PASS';
END
$test$;

ROLLBACK;
