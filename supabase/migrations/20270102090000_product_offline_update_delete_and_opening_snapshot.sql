BEGIN;
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS document_version integer NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS last_sync_operation_id uuid;
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='products_document_version_positive') THEN
    ALTER TABLE public.products ADD CONSTRAINT products_document_version_positive CHECK (document_version > 0);
  END IF;
END $$;

ALTER TABLE public.stock_movements
  ADD COLUMN IF NOT EXISTS source_unit_cost numeric,
  ADD COLUMN IF NOT EXISTS source_currency_code text,
  ADD COLUMN IF NOT EXISTS fx_rate numeric,
  ADD COLUMN IF NOT EXISTS fx_snapshot_at timestamptz;
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='stock_movements_fx_rate_positive') THEN
    ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_fx_rate_positive
      CHECK (fx_rate IS NULL OR fx_rate > 0);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='stock_movements_source_unit_cost_nonnegative') THEN
    ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_source_unit_cost_nonnegative
      CHECK (source_unit_cost IS NULL OR source_unit_cost >= 0);
  END IF;
END $$;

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
 v_opening_date date;
 v_inventory_account_id uuid;
 v_capital_account_id uuid;
 v_base_currency_code text;
 v_journal_result jsonb;
 v_opening_value numeric;
BEGIN
 v_opening_date:=COALESCE(NULLIF(p_product->>'opening_date','')::date,current_date);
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
     AND v_opening_date BETWEEN fp.start_date AND fp.end_date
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
    created_by,created_at,source_unit_cost,source_currency_code,fx_rate,fx_snapshot_at
   ) VALUES(
    v_company_id,v_product_id,v_warehouse_id,v_branch_id,'initial_balance',v_quantity,v_unit_cost,
    COALESCE(v_product.selling_price,0),v_batch_id,'product_opening',v_product_id,v_warehouse_id,
    'MV-OPEN-'||replace(gen_random_uuid()::text,'-',''),
    'Opening stock created atomically with product',
    COALESCE(p_user_id,auth.uid()),now(),
    NULLIF(v_opening->>'source_unit_cost','')::numeric,
    NULLIF(v_opening->>'source_currency_code',''),
    NULLIF(v_opening->>'fx_rate','')::numeric,
    NULLIF(v_opening->>'fx_snapshot_at','')::timestamptz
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
    v_opening_date,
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

CREATE OR REPLACE FUNCTION public.sync_product_update_v1(
  p_operation_id uuid,
  p_payload jsonb
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','auth','extensions','private','pg_temp'
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_company_id uuid := NULLIF(p_payload->>'company_id','')::uuid;
  v_product_id uuid := NULLIF(p_payload->>'product_id','')::uuid;
  v_expected_version integer := NULLIF(p_payload->>'expected_version','')::integer;
  v_changes jsonb := p_payload->'changes';
  v_hash text;
  v_inserted integer;
  v_inbox public.offline_operation_inbox%ROWTYPE;
  v_product public.products%ROWTYPE;
  v_target_branch_id uuid;
  v_target_warehouse_id uuid;
  v_warehouse_branch_id uuid;
  v_result jsonb;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب تسجيل الدخول لمزامنة تعديل الصنف';
  END IF;
  IF p_operation_id IS NULL OR v_company_id IS NULL OR v_product_id IS NULL
     OR v_expected_version IS NULL OR v_expected_version < 1
     OR jsonb_typeof(v_changes) IS DISTINCT FROM 'object'
     OR v_changes = '{}'::jsonb THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='بيانات تعديل الصنف غير مكتملة';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_object_keys(v_changes) AS keys(key)
    WHERE key NOT IN (
      'code','barcode','name','name_ar','unit','purchase_price',
      'purchase_price_currency_code','selling_price','min_quantity',
      'max_quantity','category','category_id','brand','branch_id',
      'warehouse_id','branch_specific_price','production_date','expiry_date'
    )
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='يتضمن تعديل الصنف حقولاً غير مسموح بتغييرها';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=v_user_id AND up.company_id=v_company_id
      AND up.is_active IS DISTINCT FROM false
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='لا يملك المستخدم صلاحية تعديل أصناف هذه الشركة';
  END IF;

  v_hash := md5(p_payload::text);
  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,created_by
  ) VALUES (
    p_operation_id,v_company_id,'product.update',v_hash,'processing',v_user_id
  ) ON CONFLICT(operation_id) DO NOTHING;
  GET DIAGNOSTICS v_inserted=ROW_COUNT;

  IF v_inserted=0 THEN
    SELECT * INTO v_inbox FROM public.offline_operation_inbox
    WHERE operation_id=p_operation_id FOR UPDATE;
    IF v_inbox.company_id IS DISTINCT FROM v_company_id
       OR v_inbox.operation_type IS DISTINCT FROM 'product.update'
       OR v_inbox.payload_hash IS DISTINCT FROM v_hash
       OR v_inbox.created_by IS DISTINCT FROM v_user_id THEN
      RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='معرّف مزامنة تعديل الصنف مستخدم ببيانات مختلفة';
    END IF;
    IF v_inbox.status='completed' THEN
      RETURN COALESCE(v_inbox.result,'{}'::jsonb) || jsonb_build_object('duplicate',true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='تعديل الصنف قيد المعالجة؛ أعد المحاولة';
  END IF;

  SELECT * INTO v_product FROM public.products
  WHERE id=v_product_id AND company_id=v_company_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='الصنف المطلوب تعديله غير موجود في الشركة';
  END IF;
  IF v_product.is_active IS FALSE THEN
    RAISE EXCEPTION USING ERRCODE='55000', MESSAGE='لا يمكن تعديل صنف غير نشط';
  END IF;
  IF v_changes ? 'branch_id' OR v_changes ? 'warehouse_id' THEN
    v_target_branch_id := CASE
      WHEN v_changes ? 'branch_id' THEN NULLIF(v_changes->>'branch_id','')::uuid
      ELSE v_product.branch_id
    END;
    v_target_warehouse_id := CASE
      WHEN v_changes ? 'warehouse_id' THEN NULLIF(v_changes->>'warehouse_id','')::uuid
      ELSE v_product.warehouse_id
    END;
    IF v_target_branch_id IS NOT NULL THEN
      PERFORM public.assert_company_branch_write_access(
        v_company_id, v_target_branch_id, v_user_id
      );
    END IF;
    IF v_target_warehouse_id IS NOT NULL THEN
      SELECT w.branch_id INTO v_warehouse_branch_id
      FROM public.warehouses w
      WHERE w.id=v_target_warehouse_id
        AND w.company_id=v_company_id
        AND w.is_active IS DISTINCT FROM false;
      IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='المخزن المحدد غير نشط أو لا يتبع الشركة';
      END IF;
      IF v_warehouse_branch_id IS NOT NULL THEN
        IF v_target_branch_id IS DISTINCT FROM v_warehouse_branch_id THEN
          RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='الفرع المحدد لا يطابق فرع المخزن';
        END IF;
        PERFORM public.assert_company_branch_write_access(
          v_company_id, v_warehouse_branch_id, v_user_id
        );
      END IF;
    END IF;
  END IF;
  IF v_product.document_version IS DISTINCT FROM v_expected_version THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE='STALE_DOCUMENT_VERSION: تغير الصنف على جهاز آخر؛ أعد تحميل بياناته قبل اعتماد التعديل';
  END IF;
  IF v_changes ? 'name' AND NULLIF(btrim(v_changes->>'name'),'') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='اسم الصنف لا يمكن أن يكون فارغاً';
  END IF;
  IF v_changes ? 'code' AND NULLIF(btrim(v_changes->>'code'),'') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='رقم الصنف لا يمكن أن يكون فارغاً';
  END IF;
  IF COALESCE(NULLIF(v_changes->>'purchase_price','')::numeric,v_product.purchase_price,0)<0
     OR COALESCE(NULLIF(v_changes->>'selling_price','')::numeric,v_product.selling_price,0)<0
     OR COALESCE(NULLIF(v_changes->>'min_quantity','')::numeric,v_product.min_quantity,0)<0
     OR COALESCE(NULLIF(v_changes->>'max_quantity','')::numeric,v_product.max_quantity,0)<0 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='أسعار وحدود المخزون لا يمكن أن تكون سالبة';
  END IF;

  UPDATE public.products p SET
    code = CASE WHEN v_changes ? 'code' THEN btrim(v_changes->>'code') ELSE p.code END,
    barcode = CASE WHEN v_changes ? 'barcode' THEN NULLIF(v_changes->>'barcode','') ELSE p.barcode END,
    name = CASE WHEN v_changes ? 'name' THEN btrim(v_changes->>'name') ELSE p.name END,
    name_ar = CASE WHEN v_changes ? 'name_ar' THEN NULLIF(v_changes->>'name_ar','') ELSE p.name_ar END,
    unit = CASE WHEN v_changes ? 'unit' THEN COALESCE(NULLIF(btrim(v_changes->>'unit'),''),'piece') ELSE p.unit END,
    purchase_price = CASE WHEN v_changes ? 'purchase_price' THEN NULLIF(v_changes->>'purchase_price','')::numeric ELSE p.purchase_price END,
    purchase_price_currency_code = CASE WHEN v_changes ? 'purchase_price_currency_code' THEN NULLIF(v_changes->>'purchase_price_currency_code','') ELSE p.purchase_price_currency_code END,
    selling_price = CASE WHEN v_changes ? 'selling_price' THEN NULLIF(v_changes->>'selling_price','')::numeric ELSE p.selling_price END,
    min_quantity = CASE WHEN v_changes ? 'min_quantity' THEN NULLIF(v_changes->>'min_quantity','')::numeric ELSE p.min_quantity END,
    max_quantity = CASE WHEN v_changes ? 'max_quantity' THEN NULLIF(v_changes->>'max_quantity','')::numeric ELSE p.max_quantity END,
    category = CASE WHEN v_changes ? 'category' THEN NULLIF(v_changes->>'category','') ELSE p.category END,
    category_id = CASE WHEN v_changes ? 'category_id' THEN NULLIF(v_changes->>'category_id','')::uuid ELSE p.category_id END,
    brand = CASE WHEN v_changes ? 'brand' THEN NULLIF(v_changes->>'brand','') ELSE p.brand END,
    branch_id = CASE WHEN v_changes ? 'branch_id' THEN NULLIF(v_changes->>'branch_id','')::uuid ELSE p.branch_id END,
    warehouse_id = CASE WHEN v_changes ? 'warehouse_id' THEN NULLIF(v_changes->>'warehouse_id','')::uuid ELSE p.warehouse_id END,
    branch_specific_price = CASE WHEN v_changes ? 'branch_specific_price' THEN NULLIF(v_changes->>'branch_specific_price','')::numeric ELSE p.branch_specific_price END,
    production_date = CASE WHEN v_changes ? 'production_date' THEN NULLIF(v_changes->>'production_date','')::date ELSE p.production_date END,
    expiry_date = CASE WHEN v_changes ? 'expiry_date' THEN NULLIF(v_changes->>'expiry_date','')::date ELSE p.expiry_date END,
    document_version = p.document_version + 1,
    last_sync_operation_id = p_operation_id,
    updated_at = now()
  WHERE p.id=v_product_id AND p.company_id=v_company_id
  RETURNING * INTO v_product;

  v_result := jsonb_build_object(
    'success',true,'duplicate',false,
    'product_id',v_product.id,'product_code',v_product.code,
    'product',to_jsonb(v_product)
  );
  UPDATE public.offline_operation_inbox
  SET status='completed',result=v_result,completed_at=now()
  WHERE operation_id=p_operation_id AND created_by=v_user_id;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.sync_product_delete_v1(
  p_operation_id uuid,
  p_payload jsonb
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','auth','extensions','private','pg_temp'
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_company_id uuid := NULLIF(p_payload->>'company_id','')::uuid;
  v_product_id uuid := NULLIF(p_payload->>'product_id','')::uuid;
  v_expected_version integer := NULLIF(p_payload->>'expected_version','')::integer;
  v_hash text;
  v_inserted integer;
  v_inbox public.offline_operation_inbox%ROWTYPE;
  v_product public.products%ROWTYPE;
  v_result jsonb;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب تسجيل الدخول لمزامنة حذف الصنف';
  END IF;
  IF p_operation_id IS NULL OR v_company_id IS NULL OR v_product_id IS NULL
     OR v_expected_version IS NULL OR v_expected_version < 1 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='بيانات حذف الصنف غير مكتملة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=v_user_id AND up.company_id=v_company_id
      AND up.is_active IS DISTINCT FROM false
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='لا يملك المستخدم صلاحية حذف أصناف هذه الشركة';
  END IF;

  v_hash := md5(p_payload::text);
  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,created_by
  ) VALUES (
    p_operation_id,v_company_id,'product.delete',v_hash,'processing',v_user_id
  ) ON CONFLICT(operation_id) DO NOTHING;
  GET DIAGNOSTICS v_inserted=ROW_COUNT;

  IF v_inserted=0 THEN
    SELECT * INTO v_inbox FROM public.offline_operation_inbox
    WHERE operation_id=p_operation_id FOR UPDATE;
    IF v_inbox.company_id IS DISTINCT FROM v_company_id
       OR v_inbox.operation_type IS DISTINCT FROM 'product.delete'
       OR v_inbox.payload_hash IS DISTINCT FROM v_hash
       OR v_inbox.created_by IS DISTINCT FROM v_user_id THEN
      RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='معرّف مزامنة حذف الصنف مستخدم ببيانات مختلفة';
    END IF;
    IF v_inbox.status='completed' THEN
      RETURN COALESCE(v_inbox.result,'{}'::jsonb) || jsonb_build_object('duplicate',true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='حذف الصنف قيد المعالجة؛ أعد المحاولة';
  END IF;

  SELECT * INTO v_product FROM public.products
  WHERE id=v_product_id AND company_id=v_company_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='الصنف المطلوب حذفه غير موجود في الشركة';
  END IF;
  IF v_product.is_active IS FALSE THEN
    RAISE EXCEPTION USING ERRCODE='55000', MESSAGE='الصنف غير نشط بالفعل';
  END IF;
  IF v_product.branch_id IS NOT NULL THEN
    PERFORM public.assert_company_branch_write_access(
      v_company_id, v_product.branch_id, v_user_id
    );
  END IF;
  IF v_product.document_version IS DISTINCT FROM v_expected_version THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE='STALE_DOCUMENT_VERSION: تغير الصنف على جهاز آخر؛ أعد تحميل بياناته قبل الحذف';
  END IF;

  UPDATE public.products p SET
    is_active=false,
    document_version=p.document_version+1,
    last_sync_operation_id=p_operation_id,
    updated_at=now()
  WHERE p.id=v_product_id AND p.company_id=v_company_id
  RETURNING * INTO v_product;

  v_result := jsonb_build_object(
    'success',true,'duplicate',false,
    'product_id',v_product.id,'product_code',v_product.code,
    'product',to_jsonb(v_product)
  );
  UPDATE public.offline_operation_inbox
  SET status='completed',result=v_result,completed_at=now()
  WHERE operation_id=p_operation_id AND created_by=v_user_id;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_product_update_v1(uuid,jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.sync_product_delete_v1(uuid,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.sync_product_update_v1(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sync_product_delete_v1(uuid,jsonb) TO authenticated;
COMMIT;
