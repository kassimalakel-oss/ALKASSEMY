\ir product_uom_path_fixture.sql

DO $test$
DECLARE
  c uuid := 'e2222222-2222-4222-8222-222222222222';
  b uuid := 'e3333333-3333-4333-8333-333333333333';
  w uuid := 'e5555555-5555-4555-8555-555555555555';
  actor uuid := 'e1111111-1111-4111-8111-111111111111';
  supplier uuid := 'e6666666-6666-4666-8666-666666666666';
  product uuid := 'e8888888-8888-4888-8888-888888888888';
  unit_id uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';
  op uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2';
  edit_op uuid := 'eaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3';
  payload jsonb;
  edit_payload jsonb;
  created jsonb;
  retried jsonb;
  edited jsonb;
  edited_retry jsonb;
  v_purchase_id uuid;
  version_before integer;
  version_after integer;
  movement_count integer;
  line_count integer;
  stock_quantity numeric;
  actual_quantity numeric;
  actual_unit_price numeric;
  actual_unit_id uuid;
  actual_unit_name text;
  actual_selected_quantity numeric;
  actual_factor numeric;
BEGIN
  INSERT INTO public.product_uoms(id,company_id,product_id,name,kind,factor_to_base,
    purchase_price,selling_price,is_base,is_active)
  VALUES(unit_id,c,product,'Carton','packaging',10,2800,4000,false,true);

  payload := jsonb_build_object(
    'header',jsonb_build_object('company_id',c,'branch_id',b,'warehouse_id',w,
      'party_id',supplier,'period_id','e4444444-4444-4444-8444-444444444444',
      'created_by',actor,'date',current_date,'due_date',current_date+30,
      'currency','YER','exchange_rate',1,'base_currency_code','YER',
      'payment_method','credit','paid_amount',0,'requested_status','confirmed'),
    'items',jsonb_build_array(jsonb_build_object('product_id',product,
      'product_name','UoM test product','quantity',8,'unit_price',280,
      'discount_percent',0,'tax_rate',0,'selected_unit_id',unit_id,
      'selected_unit_name','Carton','selected_quantity',0.8,'unit_factor_to_base',10))
  );

  created := public.sync_purchase_invoice_create_v1(op,payload);
  IF COALESCE((created->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'PURCHASE_UOM_CREATE_FAILED: %',created;
  END IF;
  retried := public.sync_purchase_invoice_create_v1(op,payload);
  IF COALESCE((retried->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'PURCHASE_UOM_RETRY_FAILED: %',retried;
  END IF;

  v_purchase_id := (created->>'purchase_id')::uuid;
  SELECT document_version INTO version_before FROM public.purchases WHERE id=v_purchase_id;
  SELECT count(*) INTO movement_count FROM public.stock_movements
    WHERE reference_id=v_purchase_id AND reference_type='purchase';
  SELECT count(*), max(quantity), max(unit_price), (array_agg(selected_unit_id))[1],
         max(selected_unit_name), max(selected_quantity), max(unit_factor_to_base)
    INTO line_count, actual_quantity, actual_unit_price, actual_unit_id,
         actual_unit_name, actual_selected_quantity, actual_factor
  FROM public.purchase_items pi WHERE pi.purchase_id=v_purchase_id;
  SELECT COALESCE((SELECT ps.quantity FROM public.product_stock ps
    WHERE ps.company_id=c AND ps.product_id=product AND ps.warehouse_id=w),-999)
    INTO stock_quantity;
  IF line_count<>1 THEN
    RAISE EXCEPTION 'PURCHASE_UOM_CREATE_LINE_COUNT_FAILED: actual=% expected=1 purchase=%',line_count,v_purchase_id;
  END IF;
  IF actual_quantity IS DISTINCT FROM 8 OR actual_unit_price IS DISTINCT FROM 280
     OR actual_unit_id IS DISTINCT FROM unit_id OR actual_unit_name IS DISTINCT FROM 'Carton'
     OR actual_selected_quantity IS DISTINCT FROM 0.8 OR actual_factor IS DISTINCT FROM 10 THEN
    RAISE EXCEPTION 'PURCHASE_UOM_CREATE_SNAPSHOT_FAILED: qty=% price=% unit=% name=% selected_qty=% factor=%',
      actual_quantity,actual_unit_price,actual_unit_id,actual_unit_name,actual_selected_quantity,actual_factor;
  END IF;
  IF stock_quantity IS DISTINCT FROM 8 THEN
    RAISE EXCEPTION 'PURCHASE_UOM_CREATE_STOCK_FAILED: actual=% expected=8',stock_quantity;
  END IF;
  IF movement_count<>1 THEN
    RAISE EXCEPTION 'PURCHASE_UOM_CREATE_MOVEMENT_FAILED: actual=% expected=1 purchase=%',movement_count,v_purchase_id;
  END IF;

  edit_payload := jsonb_build_object('operation','update','purchase_id',v_purchase_id,
    'expected_version',version_before,
    'header',jsonb_build_object('company_id',c,'branch_id',b,'warehouse_id',w,
      'party_id',supplier,'period_id','e4444444-4444-4444-8444-444444444444',
      'created_by',actor,'date',current_date,'due_date',current_date+30,
      'currency','YER','exchange_rate',1,'base_currency_code','YER',
      'payment_method','credit','paid_amount',0,'requested_status','confirmed'),
    'items',jsonb_build_array(jsonb_build_object('product_id',product,
      'product_name','UoM test product','quantity',10,'unit_price',300,
      'discount_percent',0,'tax_rate',0,'selected_unit_id',unit_id,
      'selected_unit_name','Carton','selected_quantity',1,'unit_factor_to_base',10))
  );
  edited := public.sync_purchase_invoice_create_v1(edit_op,edit_payload);
  IF COALESCE((edited->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'PURCHASE_UOM_UPDATE_FAILED: %',edited;
  END IF;
  edited_retry := public.sync_purchase_invoice_create_v1(edit_op,edit_payload);
  IF COALESCE((edited_retry->>'duplicate')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'PURCHASE_UOM_UPDATE_RETRY_FAILED: %',edited_retry;
  END IF;

  SELECT document_version INTO version_after FROM public.purchases WHERE id=v_purchase_id;
  IF version_after<=version_before
     OR NOT EXISTS(SELECT 1 FROM public.purchase_items pi WHERE pi.purchase_id=v_purchase_id
       AND pi.quantity=10 AND pi.unit_price=300 AND pi.selected_unit_id=unit_id
       AND pi.selected_quantity=1 AND pi.unit_factor_to_base=10)
     OR (SELECT quantity FROM public.product_stock WHERE company_id=c AND product_id=product AND warehouse_id=w)<>10
     OR (SELECT count(*) FROM public.purchase_items pi WHERE pi.purchase_id=v_purchase_id)<>1 THEN
    RAISE EXCEPTION 'PURCHASE_UOM_UPDATE_INVARIANT_FAILED: revision, snapshot or stock mismatch';
  END IF;

  BEGIN
    PERFORM public.sync_purchase_invoice_create_v1(gen_random_uuid(),
      jsonb_set(edit_payload,'{expected_version}',to_jsonb(version_before),true));
    RAISE EXCEPTION 'PURCHASE_UOM_STALE_VERSION_ACCEPTED';
  EXCEPTION WHEN SQLSTATE '40001' THEN NULL;
  END;
  IF NOT EXISTS(SELECT 1 FROM public.purchases WHERE id=v_purchase_id AND document_version=version_after)
     OR (SELECT quantity FROM public.product_stock WHERE company_id=c AND product_id=product AND warehouse_id=w)<>10 THEN
    RAISE EXCEPTION 'PURCHASE_UOM_STALE_VERSION_SIDE_EFFECT';
  END IF;

  RAISE NOTICE 'PURCHASE_UOM_CREATE_UPDATE_RETRY_SYNC: PASS';
END
$test$;

ROLLBACK;
