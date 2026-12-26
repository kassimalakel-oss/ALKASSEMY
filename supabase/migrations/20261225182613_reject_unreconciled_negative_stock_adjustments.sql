-- Do not let routine stock adjustments conceal historical negative balances.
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
$function$
