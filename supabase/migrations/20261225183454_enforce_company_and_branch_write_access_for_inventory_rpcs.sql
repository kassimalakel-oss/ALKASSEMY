-- Enforce company membership and branch write access even for zero-value stock operations.
CREATE OR REPLACE FUNCTION public.add_product_opening_stock_atomic_v1(p_company_id uuid, p_product_id uuid, p_warehouse_id uuid, p_quantity numeric, p_unit_cost_base numeric, p_user_id uuid, p_period_id uuid, p_batch_id uuid DEFAULT NULL::uuid, p_batch_no text DEFAULT NULL::text, p_production_date date DEFAULT NULL::date, p_expiry_date date DEFAULT NULL::date, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
 v_actor uuid:=auth.uid();
 v_branch_id uuid;
 v_current_quantity numeric:=0;
 v_existing_movement uuid;
 v_batch_id uuid:=p_batch_id;
 v_period_id uuid:=p_period_id;
 v_base_currency text;
 v_inventory_account uuid;
 v_capital_account uuid;
 v_product_code text;
 v_selling_price numeric;
 v_value numeric;
 v_journal_result jsonb;
 v_was_existing boolean:=false;
BEGIN
 IF v_actor IS NULL OR (p_user_id IS NOT NULL AND p_user_id<>v_actor) THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='هوية المستخدم غير صالحة للرصيد الافتتاحي';
 END IF;
 IF p_company_id IS NULL OR p_product_id IS NULL OR p_warehouse_id IS NULL
    OR p_quantity IS NULL OR p_quantity<=0
    OR p_unit_cost_base IS NULL OR p_unit_cost_base<0 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='بيانات الرصيد الافتتاحي غير صالحة';
 END IF;

 PERFORM pg_advisory_xact_lock(
  hashtextextended('product-opening:'||p_company_id::text||':'||p_product_id::text||':'||p_warehouse_id::text,0)
 );

 SELECT p.code,p.selling_price INTO v_product_code,v_selling_price
 FROM public.products p
 WHERE p.id=p_product_id AND p.company_id=p_company_id
   AND p.is_active IS DISTINCT FROM false
 FOR SHARE;
 IF NOT FOUND THEN
  RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='الصنف غير تابع للشركة أو غير نشط';
 END IF;

 SELECT w.branch_id INTO v_branch_id
 FROM public.warehouses w
 WHERE w.id=p_warehouse_id AND w.company_id=p_company_id
   AND w.is_active IS DISTINCT FROM false
 FOR SHARE;
 IF NOT FOUND THEN
  RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='المخزن غير تابع للشركة أو غير نشط';
 END IF;
 PERFORM public.assert_company_branch_write_access(p_company_id,v_branch_id,v_actor);

 SELECT id INTO v_existing_movement
 FROM public.stock_movements
 WHERE reference_type='product_opening'
   AND reference_id=p_product_id
   AND reference_line_id=p_warehouse_id
 LIMIT 1;
 IF v_existing_movement IS NOT NULL THEN
  SELECT quantity,unit_cost INTO p_quantity,p_unit_cost_base
  FROM public.stock_movements WHERE id=v_existing_movement;
 ELSE
  SELECT COALESCE(s.quantity,0) INTO v_current_quantity
  FROM public.item_warehouse_stock s
  WHERE s.product_id=p_product_id AND s.warehouse_id=p_warehouse_id
  FOR UPDATE;
  v_current_quantity:=COALESCE(v_current_quantity,0);
  IF v_current_quantity<>0 THEN
   RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا يمكن إنشاء رصيد افتتاحي فوق رصيد موجود؛ استخدم تسوية المخزون';
  END IF;
 END IF;

 IF v_existing_movement IS NULL THEN
  IF v_batch_id IS NOT NULL THEN
   IF NOT EXISTS(SELECT 1 FROM public.product_batches pb
     WHERE pb.id=v_batch_id AND pb.company_id=p_company_id AND pb.product_id=p_product_id) THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='دفعة الصنف غير مطابقة للشركة والصنف';
   END IF;
  ELSIF NULLIF(btrim(p_batch_no),'') IS NOT NULL OR p_production_date IS NOT NULL OR p_expiry_date IS NOT NULL THEN
   INSERT INTO public.product_batches(company_id,product_id,batch_no,production_date,expiry_date)
   VALUES(p_company_id,p_product_id,NULLIF(btrim(p_batch_no),''),p_production_date,p_expiry_date)
   RETURNING id INTO v_batch_id;
  END IF;

  INSERT INTO public.stock_movements(
   company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,unit_price,
   batch_id,reference_type,reference_id,reference_line_id,movement_number,notes,
   created_by,period_id,created_at
  ) VALUES(
   p_company_id,p_product_id,p_warehouse_id,v_branch_id,'initial_balance',
   p_quantity,p_unit_cost_base,COALESCE(v_selling_price,0),
   v_batch_id,'product_opening',p_product_id,p_warehouse_id,
   'MV-OPEN-'||replace(gen_random_uuid()::text,'-',''),
   COALESCE(NULLIF(btrim(p_notes),''),'Opening stock'),
   v_actor,v_period_id,now()
  ) RETURNING id INTO v_existing_movement;
 ELSE
  SELECT quantity,unit_cost,batch_id INTO p_quantity,p_unit_cost_base,v_batch_id
  FROM public.stock_movements WHERE id=v_existing_movement;
 END IF;

 IF v_period_id IS NULL OR NOT EXISTS(
  SELECT 1 FROM public.fiscal_periods fp
  WHERE fp.id=v_period_id AND fp.company_id=p_company_id
    AND fp.is_active IS DISTINCT FROM false
    AND fp.is_closed IS DISTINCT FROM true
    AND current_date BETWEEN fp.start_date AND fp.end_date
    AND fp.deleted_at IS NULL
 ) THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا توجد فترة مالية مفتوحة للرصيد الافتتاحي';
 END IF;
 SELECT NULLIF(cs.base_currency_code,'') INTO v_base_currency
 FROM public.company_settings cs WHERE cs.company_id=p_company_id LIMIT 1;
 SELECT id INTO v_inventory_account FROM public.chart_of_accounts
 WHERE company_id=p_company_id AND code='1200' AND is_active IS DISTINCT FROM false AND is_parent=false LIMIT 1;
 SELECT id INTO v_capital_account FROM public.chart_of_accounts
 WHERE company_id=p_company_id AND code='3100' AND is_active IS DISTINCT FROM false AND is_parent=false LIMIT 1;
 IF v_base_currency IS NULL OR v_inventory_account IS NULL OR v_capital_account IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='حساب المخزون أو رأس المال أو العملة الأساسية غير مهيأ';
 END IF;

 v_value:=round(p_quantity*p_unit_cost_base,2);
 IF v_value>0 THEN
  v_journal_result:=public.post_journal_entry_v3(
   p_company_id,v_period_id,current_date,
   'Opening stock - '||v_product_code||' - '||p_warehouse_id::text,
   'PRODUCT-OPENING-'||p_product_id::text||'-'||p_warehouse_id::text,
   v_actor,'OPENING',
   jsonb_build_array(
    jsonb_build_object('account_id',v_inventory_account,'debit',v_value,'credit',0,'description','Opening inventory - '||v_product_code),
    jsonb_build_object('account_id',v_capital_account,'debit',0,'credit',v_value,'description','Opening inventory offset - '||v_product_code)
   ),
   v_base_currency,1,NULL,NULL,v_branch_id,NULL,
   'product-opening:'||p_product_id::text||':'||p_warehouse_id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false) IS NOT TRUE THEN
   RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='فشل ترحيل قيد الرصيد الافتتاحي';
  END IF;
 END IF;

 RETURN jsonb_build_object(
  'success',true,'duplicate',v_was_existing,
  'movement_id',v_existing_movement,
  'journal_entry_id',v_journal_result->>'entry_id',
  'quantity',p_quantity,'unit_cost_base',p_unit_cost_base,'value',v_value
 );
END;
$function$;

CREATE OR REPLACE FUNCTION public.assert_company_branch_write_access(p_company_id uuid, p_branch_id uuid, p_actor_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE v_profile public.user_profiles%ROWTYPE;
BEGIN
 IF p_actor_id IS NULL OR p_actor_id IS DISTINCT FROM auth.uid() THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='هوية المستخدم غير صالحة';
 END IF;
 SELECT * INTO v_profile FROM public.user_profiles WHERE id=p_actor_id;
 IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false OR v_profile.company_id IS DISTINCT FROM p_company_id THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول للعمل على هذه الشركة';
 END IF;
 IF p_branch_id IS NOT NULL THEN
  IF NOT EXISTS(SELECT 1 FROM public.company_branches b WHERE b.id=p_branch_id AND b.company_id=p_company_id AND COALESCE(b.is_active,false)=true) THEN
   RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='الفرع غير نشط أو لا يتبع الشركة';
  END IF;
  IF lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS(SELECT 1 FROM public.user_branches ub WHERE ub.user_id=p_actor_id AND ub.company_id=p_company_id AND ub.branch_id=p_branch_id AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')) THEN
   RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية الكتابة في هذا الفرع';
  END IF;
 END IF;
END;
$function$;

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
  PERFORM public.assert_company_branch_write_access(v_company_id,v_branch_id,COALESCE(p_user_id,auth.uid()));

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
$function$;

CREATE OR REPLACE FUNCTION public.create_stock_adjustment_atomic_v1(p_company_id uuid, p_product_id uuid, p_warehouse_id uuid, p_new_quantity numeric, p_user_id uuid, p_period_id uuid, p_notes text DEFAULT NULL::text, p_fallback_unit_cost numeric DEFAULT NULL::numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
 v_actor uuid;
 v_branch_id uuid;
 v_current_quantity numeric := 0;
 v_difference numeric := 0;
 v_unit_cost numeric;
 v_amount numeric;
 v_period_id uuid;
 v_base_currency_code text;
 v_inventory_account_id uuid;
 v_cogs_account_id uuid;
 v_movement_id uuid;
 v_journal_result jsonb;
 v_movement_type text;
BEGIN
 v_actor:=auth.uid();
 IF v_actor IS NULL OR (p_user_id IS NOT NULL AND p_user_id<>v_actor) THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='هوية المستخدم غير صالحة لتسوية المخزون';
 END IF;
 IF p_new_quantity IS NULL OR p_new_quantity<0 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='الكمية المستهدفة لا يمكن أن تكون سالبة';
 END IF;

 PERFORM pg_advisory_xact_lock(
  hashtextextended('stock-adjustment:'||p_company_id::text||':'||p_product_id::text||':'||p_warehouse_id::text,0)
 );

 IF NOT EXISTS(
  SELECT 1 FROM public.products p
  WHERE p.id=p_product_id AND p.company_id=p_company_id
    AND p.is_active IS DISTINCT FROM false
 ) THEN
  RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='الصنف غير تابع للشركة أو غير نشط';
 END IF;

 SELECT w.branch_id INTO v_branch_id
 FROM public.warehouses w
 WHERE w.id=p_warehouse_id AND w.company_id=p_company_id
   AND w.is_active IS DISTINCT FROM false
 FOR SHARE;
 IF NOT FOUND THEN
  RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='المخزن غير تابع للشركة أو غير نشط';
 END IF;
 PERFORM public.assert_company_branch_write_access(p_company_id,v_branch_id,v_actor);

 SELECT COALESCE(s.quantity,0) INTO v_current_quantity
 FROM public.item_warehouse_stock s
 WHERE s.product_id=p_product_id AND s.warehouse_id=p_warehouse_id
 FOR UPDATE;
 v_current_quantity:=COALESCE(v_current_quantity,0);
 v_difference:=p_new_quantity-v_current_quantity;

 IF v_difference=0 THEN
  RETURN jsonb_build_object(
   'success',true,'no_change',true,
   'previous_quantity',v_current_quantity,
   'new_quantity',v_current_quantity,
   'movement_id',NULL,'journal_entry_id',NULL
  );
 END IF;

 IF v_current_quantity<0 THEN
  RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='لا يمكن تسوية رصيد سالب تاريخياً تلقائياً؛ يجب مطابقة سجل الحركات أولاً';
 ELSIF v_current_quantity>0 THEN
  v_unit_cost:=public.get_product_warehouse_average_cost(
   p_company_id,p_product_id,p_warehouse_id
  );
  IF v_unit_cost IS NULL OR v_unit_cost<0 THEN
   RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='لا يمكن تسوية الصنف: متوسط تكلفة المخزن غير موثوق';
  END IF;
 ELSE
  v_unit_cost:=p_fallback_unit_cost;
  IF v_unit_cost IS NULL OR v_unit_cost<0 THEN
   RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='أدخل تكلفة أساس معتمدة لبدء رصيد الصنف في هذا المخزن';
  END IF;
 END IF;

 v_period_id:=p_period_id;
 IF v_period_id IS NULL OR NOT EXISTS(
  SELECT 1 FROM public.fiscal_periods fp
  WHERE fp.id=v_period_id AND fp.company_id=p_company_id
    AND fp.is_active IS DISTINCT FROM false
    AND fp.is_closed IS DISTINCT FROM true
    AND current_date BETWEEN fp.start_date AND fp.end_date
    AND fp.deleted_at IS NULL
 ) THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا توجد فترة مالية مفتوحة لتسوية المخزون';
 END IF;

 SELECT NULLIF(cs.base_currency_code,'') INTO v_base_currency_code
 FROM public.company_settings cs WHERE cs.company_id=p_company_id LIMIT 1;
 SELECT id INTO v_inventory_account_id FROM public.chart_of_accounts
 WHERE company_id=p_company_id AND code='1200' AND is_active IS DISTINCT FROM false AND is_parent=false LIMIT 1;
 SELECT id INTO v_cogs_account_id FROM public.chart_of_accounts
 WHERE company_id=p_company_id AND code='5000' AND is_active IS DISTINCT FROM false AND is_parent=false LIMIT 1;
 IF v_base_currency_code IS NULL OR v_inventory_account_id IS NULL OR v_cogs_account_id IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='حساب المخزون أو تكلفة المبيعات أو العملة الأساسية غير مهيأ';
 END IF;

 v_movement_type:=CASE WHEN v_difference>0 THEN 'adjustment_in' ELSE 'adjustment_out' END;
 INSERT INTO public.stock_movements(
  company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,
  reference_type,reference_id,movement_number,notes,created_by,period_id,created_at
 ) VALUES(
  p_company_id,p_product_id,p_warehouse_id,v_branch_id,v_movement_type,abs(v_difference),v_unit_cost,
  'adjustment',gen_random_uuid(),
  'MV-ADJ-'||replace(gen_random_uuid()::text,'-',''),
  COALESCE(NULLIF(btrim(p_notes),''),'Inventory quantity adjustment'),
  v_actor,v_period_id,now()
 ) RETURNING id INTO v_movement_id;

 v_amount:=round(abs(v_difference)*v_unit_cost,2);
 IF v_amount>0 THEN
  v_journal_result:=public.post_journal_entry_v3(
   p_company_id,
   v_period_id,
   current_date,
   'Inventory adjustment - product '||p_product_id::text,
   'STOCK-ADJUSTMENT-'||v_movement_id::text,
   v_actor,
   'ADJUSTMENT',
   CASE WHEN v_difference>0 THEN
    jsonb_build_array(
     jsonb_build_object('account_id',v_inventory_account_id,'debit',v_amount,'credit',0,'description','Inventory increase'),
     jsonb_build_object('account_id',v_cogs_account_id,'debit',0,'credit',v_amount,'description','Inventory adjustment gain against COGS')
    )
   ELSE
    jsonb_build_array(
     jsonb_build_object('account_id',v_cogs_account_id,'debit',v_amount,'credit',0,'description','Inventory shrinkage / adjustment loss'),
     jsonb_build_object('account_id',v_inventory_account_id,'debit',0,'credit',v_amount,'description','Inventory decrease')
    )
   END,
   v_base_currency_code,
   1,
   NULL,
   NULL,
   v_branch_id,
   NULL,
   'stock-adjustment:'||v_movement_id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false) IS NOT TRUE THEN
   RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='فشل ترحيل قيد تسوية المخزون: '||COALESCE(v_journal_result->>'error','unknown');
  END IF;
 END IF;

 RETURN jsonb_build_object(
  'success',true,
  'no_change',false,
  'movement_id',v_movement_id,
  'journal_entry_id',v_journal_result->>'entry_id',
  'previous_quantity',v_current_quantity,
  'new_quantity',p_new_quantity,
  'adjusted_quantity',abs(v_difference),
  'unit_cost',v_unit_cost,
  'adjustment_value',v_amount
 );
END;
$function$;
