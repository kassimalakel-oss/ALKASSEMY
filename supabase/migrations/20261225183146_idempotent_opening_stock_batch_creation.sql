-- Make retries reuse the existing opening movement and batch before posting its journal.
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
  'success',true,'duplicate',v_existing_movement IS NOT NULL,
  'movement_id',v_existing_movement,
  'journal_entry_id',v_journal_result->>'entry_id',
  'quantity',p_quantity,'unit_cost_base',p_unit_cost_base,'value',v_value
 );
END;
$function$
