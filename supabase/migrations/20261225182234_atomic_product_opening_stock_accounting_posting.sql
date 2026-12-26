-- Keep product creation, warehouse opening movements and opening journal posting atomic.
CREATE OR REPLACE FUNCTION public.create_product_with_opening_stocks_v1(p_product jsonb, p_openings jsonb DEFAULT '[]'::jsonb, p_batch jsonb DEFAULT NULL::jsonb, p_user_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
 v_product_id uuid;
 v_company_id uuid;
 v_code text;
 v_product public.products%ROWTYPE;
 v_opening jsonb;
 v_warehouse_id uuid;
 v_branch_id uuid;
 v_quantity numeric;
 v_unit_cost numeric;
 v_batch_id uuid;
 v_batch_no text;
 v_production_date date;
 v_expiry_date date;
 v_existing_movement uuid;
 v_period_id uuid;
 v_inventory_account_id uuid;
 v_capital_account_id uuid;
 v_base_currency_code text;
 v_journal_result jsonb;
 v_opening_value numeric;
BEGIN
 IF p_product IS NULL OR jsonb_typeof(p_product)<>'object' THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='بيانات الصنف غير صالحة';
 END IF;
 v_product_id:=COALESCE(NULLIF(p_product->>'id','')::uuid,gen_random_uuid());
 v_company_id:=NULLIF(p_product->>'company_id','')::uuid;
 v_code:=NULLIF(btrim(p_product->>'code'),'');
 IF v_company_id IS NULL OR v_code IS NULL OR NULLIF(btrim(p_product->>'name'),'') IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='الشركة ورقم الصنف واسمه حقول إلزامية';
 END IF;
 IF COALESCE(NULLIF(p_product->>'purchase_price','')::numeric,0)<0
    OR COALESCE(NULLIF(p_product->>'selling_price','')::numeric,0)<0
    OR COALESCE(NULLIF(p_product->>'min_quantity','')::numeric,0)<0
    OR COALESCE(NULLIF(p_product->>'max_quantity','')::numeric,0)<0 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='أسعار أو حدود المخزون لا يمكن أن تكون سالبة';
 END IF;
 IF p_openings IS NULL THEN p_openings:='[]'::jsonb; END IF;
 IF jsonb_typeof(p_openings)<>'array' THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='قائمة أرصدة المخازن غير صالحة';
 END IF;
 IF EXISTS(
  SELECT 1 FROM jsonb_array_elements(p_openings) x
  GROUP BY NULLIF(x->>'warehouse_id','')
  HAVING count(*)>1
 ) THEN
  RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='لا يجوز تكرار المخزن في أرصدة الصنف الافتتاحية';
 END IF;

 SELECT * INTO v_product FROM public.products WHERE id=v_product_id FOR UPDATE;
 IF NOT FOUND THEN
  INSERT INTO public.products(
   id,company_id,code,barcode,name,name_ar,unit,purchase_price,purchase_price_currency_code,
   selling_price,min_quantity,max_quantity,is_active,created_at,updated_at,category,brand,
   branch_id,warehouse_id,branch_specific_price
  ) VALUES(
   v_product_id,v_company_id,v_code,NULLIF(p_product->>'barcode',''),btrim(p_product->>'name'),
   NULLIF(p_product->>'name_ar',''),COALESCE(NULLIF(p_product->>'unit',''),'piece'),
   COALESCE(NULLIF(p_product->>'purchase_price','')::numeric,0),
   NULLIF(p_product->>'purchase_price_currency_code',''),
   COALESCE(NULLIF(p_product->>'selling_price','')::numeric,0),
   COALESCE(NULLIF(p_product->>'min_quantity','')::numeric,0),
   COALESCE(NULLIF(p_product->>'max_quantity','')::numeric,0),
   COALESCE(NULLIF(p_product->>'is_active','')::boolean,true),
   COALESCE(NULLIF(p_product->>'created_at','')::timestamptz,now()),
   COALESCE(NULLIF(p_product->>'updated_at','')::timestamptz,now()),
   NULLIF(p_product->>'category',''),NULLIF(p_product->>'brand',''),
   NULLIF(p_product->>'branch_id','')::uuid,NULLIF(p_product->>'warehouse_id','')::uuid,
   NULLIF(p_product->>'branch_specific_price','')::numeric
  ) RETURNING * INTO v_product;
 ELSE
  IF v_product.company_id IS DISTINCT FROM v_company_id OR v_product.code IS DISTINCT FROM v_code THEN
   RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='معرف الصنف مستخدم لصنف آخر';
  END IF;
 END IF;

 IF EXISTS(
  SELECT 1 FROM jsonb_array_elements(p_openings) x
  WHERE COALESCE(NULLIF(x->>'quantity','')::numeric,0)>0
 ) THEN
  v_period_id:=NULLIF(p_product->>'opening_period_id','')::uuid;
  IF v_period_id IS NULL OR NOT EXISTS(
   SELECT 1 FROM public.fiscal_periods fp
   WHERE fp.id=v_period_id AND fp.company_id=v_company_id
     AND fp.is_active IS DISTINCT FROM false
     AND fp.is_closed IS DISTINCT FROM true
     AND current_date BETWEEN fp.start_date AND fp.end_date
     AND fp.deleted_at IS NULL
  ) THEN
   RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا توجد فترة مالية مفتوحة تغطي تاريخ الرصيد الافتتاحي';
  END IF;

  SELECT id INTO v_inventory_account_id
  FROM public.chart_of_accounts
  WHERE company_id=v_company_id AND code='1200'
    AND is_active IS DISTINCT FROM false AND is_parent=false
  LIMIT 1;
  SELECT id INTO v_capital_account_id
  FROM public.chart_of_accounts
  WHERE company_id=v_company_id AND code='3100'
    AND is_active IS DISTINCT FROM false AND is_parent=false
  LIMIT 1;
  SELECT NULLIF(base_currency_code,'') INTO v_base_currency_code
  FROM public.company_settings WHERE company_id=v_company_id LIMIT 1;
  IF v_inventory_account_id IS NULL OR v_capital_account_id IS NULL
     OR v_base_currency_code IS NULL THEN
   RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='حساب المخزون أو رأس المال أو العملة الأساسية غير مهيأ';
  END IF;
 END IF;

 v_batch_no:=NULLIF(p_batch->>'batch_no','');
 v_production_date:=NULLIF(p_batch->>'production_date','')::date;
 v_expiry_date:=NULLIF(p_batch->>'expiry_date','')::date;
 IF p_batch IS NOT NULL AND jsonb_typeof(p_batch)='object'
    AND (v_batch_no IS NOT NULL OR v_production_date IS NOT NULL OR v_expiry_date IS NOT NULL)
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(p_openings) x
               WHERE COALESCE(NULLIF(x->>'quantity','')::numeric,0)>0) THEN
  SELECT id INTO v_batch_id FROM public.product_batches
  WHERE product_id=v_product_id
    AND batch_no IS NOT DISTINCT FROM v_batch_no
    AND production_date IS NOT DISTINCT FROM v_production_date
    AND expiry_date IS NOT DISTINCT FROM v_expiry_date
  ORDER BY created_at,id LIMIT 1;
  IF v_batch_id IS NULL THEN
   INSERT INTO public.product_batches(company_id,product_id,batch_no,production_date,expiry_date)
   VALUES(v_company_id,v_product_id,v_batch_no,v_production_date,v_expiry_date)
   RETURNING id INTO v_batch_id;
  END IF;
 END IF;

 FOR v_opening IN SELECT value FROM jsonb_array_elements(p_openings)
 LOOP
  v_warehouse_id:=NULLIF(v_opening->>'warehouse_id','')::uuid;
  v_quantity:=COALESCE(NULLIF(v_opening->>'quantity','')::numeric,0);
  v_unit_cost:=COALESCE(NULLIF(v_opening->>'unit_cost','')::numeric,
                        COALESCE(v_product.purchase_price,0));
  IF v_quantity<0 OR v_unit_cost<0 THEN
   RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='كمية أو تكلفة الرصيد الافتتاحي غير صالحة';
  END IF;
  IF v_quantity=0 THEN CONTINUE; END IF;
  SELECT w.branch_id INTO v_branch_id FROM public.warehouses w
  WHERE w.id=v_warehouse_id AND w.company_id=v_company_id FOR SHARE;
  IF NOT FOUND THEN
   RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='أحد المخازن المحددة لا يتبع الشركة';
  END IF;

  SELECT id INTO v_existing_movement FROM public.stock_movements
  WHERE reference_type='product_opening' AND reference_id=v_product_id
    AND reference_line_id=v_warehouse_id LIMIT 1;
  IF v_existing_movement IS NULL THEN
   INSERT INTO public.stock_movements(
    company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,unit_price,
    batch_id,reference_type,reference_id,reference_line_id,movement_number,notes,
    created_by,created_at
   ) VALUES(
    v_company_id,v_product_id,v_warehouse_id,v_branch_id,'initial_balance',v_quantity,v_unit_cost,
    COALESCE(v_product.selling_price,0),v_batch_id,'product_opening',v_product_id,v_warehouse_id,
    'MV-OPEN-'||replace(gen_random_uuid()::text,'-',''),
    'Opening stock created atomically with product',
    COALESCE(p_user_id,auth.uid()),now()
   );
  ELSE
   SELECT quantity,unit_cost INTO v_quantity,v_unit_cost
   FROM public.stock_movements WHERE id=v_existing_movement;
  END IF;

  v_opening_value:=round(v_quantity*v_unit_cost,2);
  IF v_opening_value>0 THEN
   v_journal_result:=public.post_journal_entry_v3(
    v_company_id,
    v_period_id,
    current_date,
    'Opening stock - '||v_code||' - '||v_warehouse_id::text,
    'PRODUCT-OPENING-'||v_product_id::text||'-'||v_warehouse_id::text,
    auth.uid(),
    'OPENING',
    jsonb_build_array(
     jsonb_build_object(
      'account_id',v_inventory_account_id,
      'debit',v_opening_value,
      'credit',0,
      'description','Opening inventory - '||v_code
     ),
     jsonb_build_object(
      'account_id',v_capital_account_id,
      'debit',0,
      'credit',v_opening_value,
      'description','Opening inventory offset - '||v_code
     )
    ),
    v_base_currency_code,
    1,
    NULL,
    NULL,
    v_branch_id,
    NULL,
    'product-opening:'||v_product_id::text||':'||v_warehouse_id::text
   );
   IF COALESCE((v_journal_result->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='فشل إنشاء قيد الرصيد الافتتاحي للصنف: '||COALESCE(v_journal_result->>'error','unknown');
   END IF;
  END IF;
 END LOOP;

 SELECT * INTO v_product FROM public.products WHERE id=v_product_id;
 RETURN to_jsonb(v_product);
END;
$function$
