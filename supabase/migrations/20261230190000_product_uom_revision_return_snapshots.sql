-- Preserve UoM snapshots when invoices are revised or returns are posted.
-- The original source quantity and historical cost guards remain unchanged.
BEGIN;

CREATE OR REPLACE FUNCTION public.sync_purchase_invoice_update_internal_v1(p_operation_id uuid, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_purchase_id uuid;
  v_expected_version integer;
  v_old public.purchases%ROWTYPE;
  v_profile record;
  v_company record;
  v_header jsonb;
  v_item jsonb;
  v_uom record;
  v_payload_hash text;
  v_existing record;
  v_company_id uuid;
  v_party_id uuid;
  v_branch_id uuid;
  v_warehouse_id uuid;
  v_period_id uuid;
  v_cash_box_id uuid;
  v_cost_center_id uuid;
  v_date date;
  v_due_date date;
  v_currency text;
  v_rate numeric;
  v_base_currency text;
  v_payment_method text;
  v_paid numeric;
  v_discount_percent numeric;
  v_bonus_percent numeric;
  v_bonus numeric;
  v_tax_rate numeric;
  v_subtotal numeric := 0;
  v_discount numeric := 0;
  v_tax numeric := 0;
  v_total numeric := 0;
  v_remaining numeric := 0;
  v_base_subtotal numeric;
  v_base_discount numeric;
  v_base_bonus numeric;
  v_base_tax numeric;
  v_base_inventory numeric;
  v_base_total numeric;
  v_base_paid numeric;
  v_item_id uuid;
  v_product_id uuid;
  v_quantity numeric;
  v_unit_price numeric;
  v_item_discount_percent numeric;
  v_item_discount numeric;
  v_item_discount_total numeric := 0;
  v_line_tax_total numeric := 0;
  v_header_discount numeric := 0;
  v_taxable_ratio numeric := 0;
  v_item_header_discount numeric := 0;
  v_item_bonus numeric := 0;
  v_cost_per_unit_base numeric := 0;
  v_item_tax_rate numeric;
  v_item_tax numeric;
  v_item_total numeric;
  v_inventory_account uuid;
  v_supplier_account uuid;
  v_vat_account uuid;
  v_bonus_account uuid;
  v_discount_account uuid;
  v_payment_account uuid;
  v_cash_box_account uuid;
  v_journal_result jsonb;
  v_reversal_result jsonb;
  v_journal_id uuid;
  v_journal_number integer;
  v_reversal_id uuid;
  v_result jsonb;
  v_movement record;
  v_party_tx record;
BEGIN
  PERFORM set_config('app.device_id', COALESCE(NULLIF(p_payload->>'device_id', ''), NULLIF(p_payload#>>'{_audit_context,device_id}', ''), ''), true);
  PERFORM set_config('app.operation_id', COALESCE(NULLIF(p_operation_id::text, ''), NULLIF(p_payload->>'operation_id', ''), ''), true);  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب تسجيل الدخول لتعديل فاتورة الشراء';
  END IF;
  IF p_operation_id IS NULL OR p_payload IS NULL
     OR jsonb_typeof(p_payload) <> 'object'
     OR jsonb_typeof(p_payload->'header') <> 'object'
     OR jsonb_typeof(p_payload->'items') <> 'array'
     OR jsonb_array_length(p_payload->'items') = 0 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='بيانات تعديل فاتورة الشراء غير صالحة';
  END IF;

  v_purchase_id := NULLIF(p_payload->>'purchase_id','')::uuid;
  v_expected_version := NULLIF(p_payload->>'expected_version','')::integer;
  IF v_purchase_id IS NULL OR v_expected_version IS NULL OR v_expected_version < 1 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='رقم الفاتورة وإصدارها المتوقع مطلوبان للتعديل';
  END IF;
  v_payload_hash := md5(p_payload::text);
  PERFORM pg_advisory_xact_lock(hashtextextended('purchase-invoice-update:'||p_operation_id::text,0));
  PERFORM set_config('app.operation_id',p_operation_id::text,true);
  SELECT * INTO v_existing FROM public.offline_operation_inbox
   WHERE operation_id=p_operation_id FOR UPDATE;
  IF FOUND THEN
    IF v_existing.operation_type <> 'purchase_invoice.update'
       OR v_existing.payload_hash <> v_payload_hash THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: معرّف عملية التعديل مستخدم ببيانات مختلفة';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result,'{duplicate}','true'::jsonb,true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='عملية تعديل الفاتورة قيد المعالجة؛ أعد المحاولة';
  END IF;

  SELECT * INTO v_old FROM public.purchases
   WHERE id=v_purchase_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='فاتورة الشراء المطلوب تعديلها غير موجودة';
  END IF;
  IF v_old.document_version IS DISTINCT FROM v_expected_version THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE=format('STALE_DOCUMENT_VERSION: الإصدار الحالي %s والإصدار المرسل %s',v_old.document_version,v_expected_version);
  END IF;
  IF NOT v_old.is_posted OR lower(COALESCE(v_old.status,'')) NOT IN ('confirmed','posted') THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='لا يمكن تعديل فاتورة شراء غير مرحلة بهذا المسار';
  END IF;

  v_header := p_payload->'header';
  IF COALESCE(v_header->>'requested_status','confirmed') <> 'confirmed' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='هذه العملية ليست فاتورة شراء مؤكدة';
  END IF;
  v_company_id := NULLIF(v_header->>'company_id','')::uuid;
  v_party_id := NULLIF(v_header->>'party_id','')::uuid;
  v_branch_id := NULLIF(v_header->>'branch_id','')::uuid;
  v_warehouse_id := NULLIF(v_header->>'warehouse_id','')::uuid;
  v_period_id := NULLIF(v_header->>'period_id','')::uuid;
  v_cash_box_id := NULLIF(v_header->>'cash_box_id','')::uuid;
  v_cost_center_id := COALESCE(NULLIF(v_header->>'cost_center_id','')::uuid,v_old.cost_center_id);
  v_date := NULLIF(v_header->>'date','')::date;
  v_due_date := NULLIF(v_header->>'due_date','')::date;
  v_currency := COALESCE(NULLIF(v_header->>'currency',''),(SELECT cs.base_currency_code FROM public.company_settings cs WHERE cs.company_id=v_company_id));
  v_rate := COALESCE(NULLIF(v_header->>'exchange_rate','')::numeric,1);
  v_payment_method := COALESCE(NULLIF(v_header->>'payment_method',''),'credit');
  v_paid := COALESCE(NULLIF(v_header->>'paid_amount','')::numeric,0);
  v_discount_percent := COALESCE(NULLIF(v_header->>'discount_percent','')::numeric,0);
  v_bonus_percent := COALESCE(NULLIF(v_header->>'bonus_percent','')::numeric,0);
  v_bonus := COALESCE(NULLIF(v_header->>'bonus_amount','')::numeric,0);
  v_tax_rate := COALESCE(NULLIF(v_header->>'tax_rate','')::numeric,0);

  IF v_company_id IS DISTINCT FROM v_old.company_id
     OR v_party_id IS DISTINCT FROM v_old.party_id
     OR v_branch_id IS DISTINCT FROM v_old.branch_id
     OR v_warehouse_id IS DISTINCT FROM v_old.warehouse_id
     OR v_period_id IS DISTINCT FROM v_old.period_id
     OR v_cash_box_id IS DISTINCT FROM v_old.cash_box_id
     OR v_currency IS DISTINCT FROM v_old.currency
     OR abs(v_rate-v_old.exchange_rate)>0.000001
     OR v_payment_method IS DISTINCT FROM v_old.payment_method
     OR abs(v_paid-COALESCE(v_old.paid_amount,0))>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='تعديل الفاتورة حالياً يدعم تغيير التاريخ والتفاصيل والخصومات والضريبة والملاحظات فقط؛ تغيير المورد أو الفرع أو المستودع أو العملة أو السداد يتطلب إعادة تخصيص مستقلة';
  END IF;
  IF v_date IS NULL OR v_rate<=0 OR v_paid<0 OR v_discount_percent<0
     OR v_bonus_percent<0 OR v_bonus<0 OR v_tax_rate<0 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='قيم رأس فاتورة الشراء غير صالحة';
  END IF;
  IF NULLIF(v_header->>'created_by','')::uuid IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='هوية منفذ تعديل الفاتورة غير مطابقة للمستخدم الحالي';
  END IF;
  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='المستخدم غير نشط أو لا ينتمي إلى الشركة المالكة للفاتورة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.company_branches b
     WHERE b.id=v_old.branch_id AND b.company_id=v_company_id AND COALESCE(b.is_active,false)=true
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='فرع الفاتورة غير نشط أو لا يتبع الشركة';
  END IF;
  IF lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
        WHERE ub.user_id=v_actor AND ub.company_id=v_company_id AND ub.branch_id=v_old.branch_id
          AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='ليس للمستخدم صلاحية تعديل فاتورة الشراء في هذا الفرع';
  END IF;
  SELECT c.email,c.subscription_status,c.trial_ends_at,c.is_active
    INTO v_company FROM public.companies c WHERE c.id=v_company_id;
  IF NOT FOUND OR COALESCE(v_company.is_active,false)=false THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='الشركة غير موجودة أو غير نشطة';
  END IF;
  IF lower(COALESCE(v_company.email,'')) <> 'alakelalakel341@gmail.com'
     AND NOT EXISTS (
       SELECT 1 FROM public.company_subscriptions cs
        WHERE cs.company_id=v_company_id AND cs.status IN ('active','trial')
          AND (cs.end_date IS NULL OR cs.end_date>current_date)
     )
     AND NOT (v_company.subscription_status='trial' AND v_company.trial_ends_at>current_date) THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='SUBSCRIPTION_EXPIRED: اشتراك الشركة غير صالح';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.warehouses w
     WHERE w.id=v_old.warehouse_id AND w.company_id=v_company_id
       AND (w.branch_id IS NULL OR w.branch_id=v_old.branch_id)
       AND COALESCE(w.is_active,false)=true
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='مستودع فاتورة الشراء غير نشط أو لم يعد صالحاً للفرع';
  END IF;
  IF v_old.cash_box_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cash_boxes cb
     WHERE cb.id=v_old.cash_box_id AND cb.company_id=v_company_id
       AND (cb.branch_id IS NULL OR cb.branch_id=v_old.branch_id)
       AND COALESCE(cb.is_active,false)=true AND COALESCE(cb.is_closed,false)=false
       AND COALESCE(cb.is_deleted,false)=false
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='صندوق الفاتورة غير نشط أو مغلق';
  END IF;
  IF v_old.cost_center_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cost_centers cc
     WHERE cc.id=v_old.cost_center_id AND cc.company_id=v_company_id
       AND COALESCE(cc.is_active,false)=true AND COALESCE(cc.is_deleted,false)=false
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='مركز تكلفة الفاتورة غير نشط أو محذوف';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.parties p
     WHERE p.id=v_old.party_id AND p.company_id=v_company_id
       AND (p.party_type='supplier' OR 'supplier'=ANY(COALESCE(p.roles,ARRAY[]::text[])))
       AND COALESCE(p.is_active,false)=true
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='مورد الفاتورة غير نشط أو غير صالح';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.fiscal_periods fp
     WHERE fp.id=v_old.period_id AND fp.company_id=v_old.company_id
       AND COALESCE(fp.is_active,false) AND NOT COALESCE(fp.is_closed,false)
       AND v_date BETWEEN fp.start_date AND fp.end_date
  ) THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='FISCAL_PERIOD_CLOSED: تاريخ التعديل خارج الفترة الأصلية أو أن الفترة مغلقة';
  END IF;

  -- Explicitly block external allocations/returns until their balances can be reallocated atomically.
  IF EXISTS (SELECT 1 FROM public.payments p WHERE p.purchase_id=v_purchase_id)
     OR EXISTS (SELECT 1 FROM public.payment_vouchers pv
       WHERE pv.source_document_type='purchase_invoice' AND pv.source_document_id=v_purchase_id
         AND lower(COALESCE(pv.status,'')) NOT IN ('cancelled','canceled'))
     OR EXISTS (SELECT 1 FROM public.purchase_returns pr
       WHERE pr.purchase_id=v_purchase_id
         AND lower(COALESCE(pr.status,'')) NOT IN ('cancelled','canceled')) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن تعديل الفاتورة لوجود دفعات أو سندات أو مرتجعات مرتبطة؛ عالج التخصيصات المرتبطة أولاً';
  END IF;
  IF v_old.journal_entry_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.journal_entries je
     WHERE je.id=v_old.journal_entry_id AND je.company_id=v_old.company_id
       AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='القيد الأصلي للفاتورة غير موجود أو غير مرحل';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code)
    INTO v_base_currency
    FROM public.company_settings cs
    LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
   WHERE cs.company_id=v_company_id LIMIT 1;
  IF v_base_currency IS NULL OR btrim(v_base_currency) = '' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Company base currency is not configured';
  END IF;
  IF NULLIF(v_header->>'base_currency_code','') IS DISTINCT FROM v_base_currency THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: العملة الأساسية للشركة تغيرت منذ تحميل الفاتورة';
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_payload->'items') LOOP
    v_quantity:=COALESCE(NULLIF(v_item->>'quantity','')::numeric,0);
    v_unit_price:=COALESCE(NULLIF(v_item->>'unit_price','')::numeric,0);
    v_item_discount_percent:=COALESCE(NULLIF(v_item->>'discount_percent','')::numeric,0);
    v_item_discount:=COALESCE(NULLIF(v_item->>'discount_amount','')::numeric,0);
    IF v_item_discount<=0 THEN v_item_discount:=v_quantity*v_unit_price*(v_item_discount_percent/100); END IF;
    v_item_tax_rate:=COALESCE(NULLIF(v_item->>'tax_rate','')::numeric,0);
    IF v_item_tax_rate<=0 THEN v_item_tax_rate:=v_tax_rate; END IF;
    IF v_quantity<=0 OR v_unit_price<0 OR v_item_discount_percent<0 OR v_item_discount_percent>100
       OR v_item_tax_rate<0 OR v_item_discount<0 OR v_item_discount>v_quantity*v_unit_price THEN
      RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='كمية أو سعر أو خصم أو ضريبة أحد الأصناف غير صالح';
    END IF;
    IF NULLIF(v_item->>'product_id','') IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM public.products p WHERE p.id=(v_item->>'product_id')::uuid AND p.company_id=v_company_id AND COALESCE(p.is_active,false)=true
    ) THEN RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='أحد الأصناف لا يتبع الشركة أو غير نشط'; END IF;
    v_subtotal:=v_subtotal+(v_quantity*v_unit_price);
    v_item_discount_total:=v_item_discount_total+v_item_discount;
    v_line_tax_total:=v_line_tax_total+((v_quantity*v_unit_price-v_item_discount)*(v_item_tax_rate/100));
  END LOOP;
  v_header_discount:=(v_subtotal-v_item_discount_total)*(v_discount_percent/100);
  v_discount:=v_item_discount_total+v_header_discount;
  IF v_bonus>0 THEN
    v_bonus_percent:=CASE WHEN v_subtotal-v_discount>0 THEN v_bonus/(v_subtotal-v_discount)*100 ELSE 0 END;
  ELSIF v_bonus_percent>0 THEN
    v_bonus:=(v_subtotal-v_discount)*(v_bonus_percent/100);
  END IF;
  IF v_discount>v_subtotal OR v_bonus>v_subtotal-v_discount THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='الخصم أو البونص يتجاوز قيمة المشتريات';
  END IF;
  v_taxable_ratio:=CASE WHEN (v_subtotal-v_item_discount_total)>0
    THEN (v_subtotal-v_discount-v_bonus)/(v_subtotal-v_item_discount_total) ELSE 0 END;
  v_tax:=v_line_tax_total*v_taxable_ratio;
  v_total:=v_subtotal-v_discount-v_bonus+v_tax;
  IF v_paid>v_total+0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='الدفعة أكبر من إجمالي فاتورة الشراء';
  END IF;
  v_remaining:=v_total-v_paid;
  v_base_subtotal:=round(v_subtotal/v_rate,2);
  v_base_discount:=round(v_discount/v_rate,2);
  v_base_bonus:=round(v_bonus/v_rate,2);
  v_base_tax:=round(v_tax/v_rate,2);
  v_base_total:=round(v_total/v_rate,2);
  v_base_inventory:=v_base_total-v_base_tax;
  v_base_paid:=round(v_paid/v_rate,2);

  INSERT INTO public.offline_operation_inbox(operation_id,company_id,operation_type,payload_hash,status,created_by)
  VALUES(p_operation_id,v_company_id,'purchase_invoice.update',v_payload_hash,'processing',v_actor);

  -- Serialize against sales/stock issues on every product/warehouse touched by this invoice.
  -- If a concurrent sale wins the row lock first, its movement is visible to the guard below;
  -- if this revision wins, the sale waits and uses the revised stock state after commit.
  PERFORM ps.company_id
    FROM public.product_stock ps
   WHERE EXISTS (
     SELECT 1 FROM public.stock_movements original
      WHERE original.reference_id=v_purchase_id
        AND original.reference_type='purchase'
        AND original.type='purchase_in'
        AND original.company_id=ps.company_id
        AND original.product_id=ps.product_id
        AND original.warehouse_id=ps.warehouse_id
   )
   ORDER BY ps.company_id,ps.product_id,ps.warehouse_id
   FOR UPDATE;

  -- Do not rewrite historical cost underneath later outbound movements: this ERP has no
  -- purchase-lot COGS revaluation contract yet. Reject if any later outbound movement
  -- touched a product/warehouse from this invoice; otherwise the original COGS stays valid.
  IF EXISTS (
    SELECT 1
      FROM public.stock_movements original
      JOIN public.stock_movements later
        ON later.company_id=original.company_id
       AND later.product_id=original.product_id
       AND later.warehouse_id=original.warehouse_id
       AND later.created_at>=original.created_at
       AND later.reference_type IS DISTINCT FROM 'purchase_revision'
      JOIN public.movement_type_direction direction
        ON direction.type=later.type AND direction.direction='out'
     WHERE original.reference_id=v_purchase_id
       AND original.reference_type='purchase'
       AND original.type='purchase_in'
       AND later.id<>original.id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن تعديل الفاتورة بعد استهلاك أصنافها في حركات صرف لاحقة؛ يلزم أولاً معالجة تكلفة المبيعات المرتبطة';
  END IF;

  -- Reverse each immutable stock movement. Any insufficient stock causes full rollback.
  FOR v_movement IN
    SELECT * FROM public.stock_movements
     WHERE reference_id=v_purchase_id AND reference_type='purchase' AND type='purchase_in'
       AND NOT EXISTS (
         SELECT 1 FROM public.stock_movements reversed
          WHERE reversed.reverses_movement_id=stock_movements.id
       )
     ORDER BY id FOR UPDATE
  LOOP
    INSERT INTO public.stock_movements(
      company_id,product_id,warehouse_id,type,quantity,unit_cost,reference_type,reference_id,
      reference_line_id,reverses_movement_id,notes,created_by,period_id,branch_id,created_at
    ) VALUES(
      v_movement.company_id,v_movement.product_id,v_movement.warehouse_id,'reversal_out',
      v_movement.quantity,COALESCE(v_movement.unit_cost,0),'purchase_revision',v_purchase_id,
      v_movement.reference_line_id,v_movement.id,'Reverse purchase revision '||v_old.purchase_number,
      v_actor,v_old.period_id,v_old.branch_id,now()
    );
  END LOOP;

  -- Keep the original journal immutable and post a balanced reversing entry.
  SELECT jsonb_agg(jsonb_build_object(
    'account_id',jd.account_id,'debit',COALESCE(jd.credit,0),'credit',COALESCE(jd.debit,0),
    'description','عكس قيد فاتورة شراء '||v_old.purchase_number,
    'party_id',jd.party_id,'party_type',jd.party_type,'cash_box_id',jd.cash_box_id,
    'currency_code',v_base_currency,'exchange_rate',1
  )) INTO v_item
  FROM public.journal_details jd WHERE jd.entry_id=v_old.journal_entry_id;
  IF v_item IS NULL OR jsonb_array_length(v_item)<2 THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='تفاصيل القيد الأصلي غير مكتملة ولا يمكن عكسه';
  END IF;
  v_reversal_result:=public.post_journal_entry_v3(
    v_company_id,v_old.period_id,v_old.date,'عكس تعديل فاتورة شراء '||v_old.purchase_number,
    v_old.purchase_number||'-REV-'||p_operation_id::text,v_actor,'MANUAL',v_item,v_base_currency,1,v_old.cash_box_id,
    v_old.cost_center_id,v_old.branch_id,v_old.party_id,
    'purchase-invoice-update-reversal:'||p_operation_id::text
  );
  IF COALESCE((v_reversal_result->>'success')::boolean,false)=false THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل ترحيل القيد العكسي لفاتورة الشراء';
  END IF;
  v_reversal_id:=(v_reversal_result->>'entry_id')::uuid;

  FOR v_party_tx IN
    SELECT pt.* FROM public.party_transactions pt
     WHERE pt.reference_id=v_purchase_id AND pt.reference_type='purchase_invoice' AND pt.is_posted=true
       AND NOT EXISTS (
         SELECT 1 FROM public.party_transactions reversal
          WHERE reversal.reverses_transaction_id=pt.id
       )
     ORDER BY pt.id FOR UPDATE
  LOOP
    INSERT INTO public.party_transactions(
      party_id,reference_id,reference_type,reference_number,amount,type,transaction_date,
      description,is_posted,posted_at,posted_by,company_id,created_at,updated_at,reverses_transaction_id
    ) VALUES(
      v_party_tx.party_id,v_purchase_id,'purchase_invoice_revision_reversal',v_old.purchase_number,
      v_party_tx.amount,CASE WHEN lower(v_party_tx.type)='credit' THEN 'debit' ELSE 'credit' END,
      v_date,'عكس رصيد فاتورة الشراء عند التعديل',true,now(),v_actor,v_company_id,now(),now(),v_party_tx.id
    );
  END LOOP;

  DELETE FROM public.purchase_items WHERE purchase_id=v_purchase_id;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_payload->'items') LOOP
    v_quantity:=(v_item->>'quantity')::numeric;
    v_unit_price:=(v_item->>'unit_price')::numeric;
    v_item_discount_percent:=COALESCE(NULLIF(v_item->>'discount_percent','')::numeric,0);
    v_item_discount:=COALESCE(NULLIF(v_item->>'discount_amount','')::numeric,0);
    IF v_item_discount<=0 THEN v_item_discount:=(v_quantity*v_unit_price)*(v_item_discount_percent/100); END IF;
    v_item_tax_rate:=COALESCE(NULLIF(v_item->>'tax_rate','')::numeric,0);
    IF v_item_tax_rate<=0 THEN v_item_tax_rate:=v_tax_rate; END IF;
    v_item_header_discount:=CASE WHEN (v_subtotal-v_item_discount_total)>0
      THEN (v_quantity*v_unit_price-v_item_discount)*v_header_discount/(v_subtotal-v_item_discount_total) ELSE 0 END;
    v_item_bonus:=CASE WHEN (v_subtotal-v_discount)>0
      THEN (v_quantity*v_unit_price-v_item_discount-v_item_header_discount)*v_bonus/(v_subtotal-v_discount) ELSE 0 END;
    v_item_tax:=(v_quantity*v_unit_price-v_item_discount)*(v_item_tax_rate/100)*v_taxable_ratio;
    v_item_total:=v_quantity*v_unit_price-v_item_discount-v_item_header_discount-v_item_bonus+v_item_tax;
    v_cost_per_unit_base:=CASE WHEN v_quantity>0 THEN round((v_quantity*v_unit_price-v_item_discount-v_item_header_discount-v_item_bonus)/v_quantity/v_rate,6) ELSE 0 END;
    v_product_id:=NULLIF(v_item->>'product_id','')::uuid;
    SELECT * INTO v_uom
    FROM public.resolve_product_uom_snapshot(v_company_id,v_product_id,v_quantity,v_item);
    INSERT INTO public.purchase_items(
      purchase_id,product_id,product_name,quantity,unit_price,discount_percent,discount_amount,
      tax_rate,tax_amount,total,created_at,expiry_date,cost_per_unit_base,
      selected_unit_id,selected_unit_name,selected_quantity,unit_factor_to_base
    ) VALUES(
      v_purchase_id,v_product_id,NULLIF(v_item->>'product_name',''),v_quantity,v_unit_price,
      v_item_discount_percent,v_item_discount,v_item_tax_rate,v_item_tax,v_item_total,now(),
      NULLIF(v_item->>'expiry_date','')::date,v_cost_per_unit_base,
      v_uom.selected_unit_id,v_uom.selected_unit_name,v_uom.selected_quantity,v_uom.unit_factor_to_base
    ) RETURNING id INTO v_item_id;
    IF v_product_id IS NOT NULL THEN
      INSERT INTO public.stock_movements(
        company_id,product_id,warehouse_id,type,quantity,unit_cost,reference_type,reference_id,
        reference_line_id,notes,created_by,period_id,branch_id,created_at
      ) VALUES(
        v_company_id,v_product_id,v_warehouse_id,'purchase_in',v_quantity,v_cost_per_unit_base,
        'purchase',v_purchase_id,v_item_id,'Purchase invoice revision '||v_old.purchase_number,
        v_actor,v_period_id,v_branch_id,now()
      );
    END IF;
  END LOOP;

  SELECT id INTO v_inventory_account FROM public.chart_of_accounts
   WHERE company_id=v_company_id AND code='1200' AND is_active=true AND is_postable=true LIMIT 1;
  SELECT id INTO v_supplier_account FROM public.chart_of_accounts
   WHERE company_id=v_company_id AND code='2100' AND is_active=true AND is_postable=true LIMIT 1;
  IF v_inventory_account IS NULL OR v_supplier_account IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب المخزون 1200 أو الموردين 2100 غير مهيأ';
  END IF;
  IF v_tax>0 THEN
    SELECT id INTO v_vat_account FROM public.chart_of_accounts
     WHERE company_id=v_company_id AND code='2145' AND is_active=true AND is_postable=true LIMIT 1;
    IF v_vat_account IS NULL THEN RAISE EXCEPTION 'حساب ضريبة المدخلات 2145 غير مهيأ'; END IF;
  END IF;
  IF v_bonus>0 THEN
    SELECT id INTO v_bonus_account FROM public.chart_of_accounts
     WHERE company_id=v_company_id AND code='5020' AND is_active=true AND is_postable=true LIMIT 1;
    IF v_bonus_account IS NULL THEN RAISE EXCEPTION 'حساب بونص المشتريات 5020 غير مهيأ'; END IF;
  END IF;
  IF v_discount>0 THEN
    SELECT id INTO v_discount_account FROM public.chart_of_accounts
     WHERE company_id=v_company_id AND code='5010' AND is_active=true AND is_postable=true LIMIT 1;
    IF v_discount_account IS NULL THEN RAISE EXCEPTION 'حساب خصومات المشتريات 5010 غير مهيأ'; END IF;
  END IF;
  IF v_paid>0 THEN
    IF v_payment_method='cash' THEN
      SELECT account_id INTO v_cash_box_account FROM public.cash_boxes WHERE id=v_cash_box_id AND company_id=v_company_id;
      v_payment_account:=v_cash_box_account;
      IF v_payment_account IS NULL THEN
        SELECT id INTO v_payment_account FROM public.chart_of_accounts
         WHERE company_id=v_company_id AND code='1100' AND is_active=true AND is_postable=true LIMIT 1;
      END IF;
    ELSE
      SELECT id INTO v_payment_account FROM public.chart_of_accounts
       WHERE company_id=v_company_id AND code='1110' AND is_active=true AND is_postable=true LIMIT 1;
    END IF;
    IF v_payment_account IS NULL THEN RAISE EXCEPTION 'حساب السداد غير مهيأ'; END IF;
  END IF;

  v_journal_result:=public.post_journal_entry_v3(
    v_company_id,v_period_id,v_date,'ترحيل تعديل فاتورة شراء '||v_old.purchase_number,
    v_old.purchase_number||'-EDIT-'||p_operation_id::text,v_actor,'MANUAL',
    (SELECT jsonb_agg(d) FROM (
      SELECT jsonb_build_object('account_id',v_supplier_account,'debit',0,'credit',v_base_total,
        'description','ذمم المورد - '||v_old.purchase_number,'party_id',v_party_id,'party_type','supplier',
        'currency_code',v_base_currency,'exchange_rate',1) d
      UNION ALL SELECT jsonb_build_object('account_id',v_inventory_account,'debit',v_base_inventory,'credit',0,
        'description','مشتريات '||v_old.purchase_number,'currency_code',v_base_currency,'exchange_rate',1)
      UNION ALL SELECT jsonb_build_object('account_id',v_vat_account,'debit',v_base_tax,'credit',0,
        'description','ضريبة مدخلات المشتريات','currency_code',v_base_currency,'exchange_rate',1) WHERE v_tax>0
      UNION ALL SELECT jsonb_build_object('account_id',v_bonus_account,'debit',0,'credit',v_base_bonus,
        'description','بونص المشتريات','currency_code',v_base_currency,'exchange_rate',1) WHERE false
      UNION ALL SELECT jsonb_build_object('account_id',v_discount_account,'debit',0,'credit',v_base_discount,
        'description','خصومات المشتريات','currency_code',v_base_currency,'exchange_rate',1) WHERE false
      UNION ALL SELECT jsonb_build_object('account_id',v_supplier_account,'debit',v_base_paid,'credit',0,
        'description','سداد فاتورة شراء '||v_old.purchase_number,'party_id',v_party_id,'party_type','supplier',
        'currency_code',v_base_currency,'exchange_rate',1) WHERE v_paid>0
      UNION ALL SELECT jsonb_build_object('account_id',v_payment_account,'debit',0,'credit',v_base_paid,
        'description','صرف سداد فاتورة شراء '||v_old.purchase_number,
        'cash_box_id',CASE WHEN v_payment_method='cash' THEN v_cash_box_id::text ELSE NULL END,
        'currency_code',v_base_currency,'exchange_rate',1) WHERE v_paid>0
    ) lines),
    v_base_currency,1,v_cash_box_id,v_cost_center_id,v_branch_id,v_party_id,
    'purchase-invoice-update:'||p_operation_id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل ترحيل القيد الجديد لفاتورة الشراء';
  END IF;
  v_journal_id:=(v_journal_result->>'entry_id')::uuid;
  v_journal_number:=NULLIF(v_journal_result->>'entry_number','')::integer;

  IF v_remaining>0 THEN
    INSERT INTO public.party_transactions(
      party_id,reference_id,reference_type,reference_number,amount,type,transaction_date,
      description,is_posted,posted_at,posted_by,company_id,created_at,updated_at
    ) VALUES(
      v_party_id,v_purchase_id,'purchase_invoice',v_old.purchase_number,round(v_remaining/v_rate,2),
      'credit',v_date,'فاتورة شراء معدلة رقم '||v_old.purchase_number,true,now(),v_actor,
      v_company_id,now(),now()
    );
  END IF;

  PERFORM set_config('app.party_ledger_net_invoice','true',true);
  UPDATE public.purchases SET
    date=v_date,due_date=v_due_date,subtotal=v_subtotal,discount_amount=v_discount,
    discount_percent=v_discount_percent,tax_amount=v_tax,tax_rate=v_tax_rate,total_amount=v_total,
    paid_amount=v_paid,remaining_amount=v_remaining,
    payment_status=CASE WHEN v_paid>=v_total-0.01 THEN 'paid' WHEN v_paid>0 THEN 'partial' ELSE 'unpaid' END,
    notes=NULLIF(v_header->>'notes',''),bonus_percent=v_bonus_percent,bonus_amount=v_bonus,
    period_id=v_period_id,cost_center_id=v_cost_center_id,
    original_subtotal=v_subtotal,original_tax_amount=v_tax,original_discount_amount=v_discount,
    original_bonus_amount=v_bonus,original_total_amount=v_total,original_currency_code=v_currency,
    base_currency_subtotal=v_base_subtotal,base_currency_tax_amount=v_base_tax,
    base_currency_discount_amount=v_base_discount,base_currency_bonus_amount=v_base_bonus,
    base_currency_total_amount=v_base_total,base_currency_paid_amount=v_base_paid,
    base_currency_remaining_amount=round(v_remaining/v_rate,2),
    journal_entry_id=v_journal_id,posted_at=now(),updated_at=now()
   WHERE id=v_purchase_id AND document_version=v_expected_version;
  PERFORM set_config('app.party_ledger_net_invoice','false',true);
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='STALE_DOCUMENT_VERSION: تغيرت الفاتورة أثناء التعديل';
  END IF;

  v_result:=jsonb_build_object(
    'success',true,'document_id',v_purchase_id,'document_number',v_old.purchase_number,
    'purchase_id',v_purchase_id,'purchase_number',v_old.purchase_number,
    'journal_entry_id',v_journal_id,'journal_entry_number',v_journal_number,
    'reversal_journal_entry_id',v_reversal_id,'document_version',v_expected_version+1,'duplicate',false
  );
  UPDATE public.offline_operation_inbox SET status='completed',result=v_result,completed_at=now()
   WHERE operation_id=p_operation_id;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.sync_return_create_core_v1(p_operation_id uuid, p_payload jsonb, p_return_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_profile record;
  v_header jsonb;
  v_item jsonb;
  v_uom record;
  v_company_id uuid;
  v_branch_id uuid;
  v_warehouse_id uuid;
  v_party_id uuid;
  v_source_id uuid;
  v_period_id uuid;
  v_cash_box_id uuid;
  v_date date;
  v_currency text;
  v_base_currency text;
  v_rate numeric;
  v_subtotal numeric := 0;
  v_discount numeric := 0;
  v_tax numeric := 0;
  v_bonus numeric := 0;
  v_total numeric := 0;
  v_return_id uuid;
  v_return_number text;
  v_line_id uuid;
  v_product_id uuid;
  v_source_item_id uuid;
  v_quantity numeric;
  v_unit_price numeric;
  v_line_discount numeric;
  v_line_tax numeric;
  v_line_total numeric;
  v_cost numeric;
  v_account_id uuid;
  v_return_account_id uuid;
  v_tax_account_id uuid;
  v_party_account_id uuid;
  v_cash_account_id uuid;
  v_journal_result jsonb;
  v_journal_id uuid;
  v_payload_hash text;
  v_existing record;
  v_result jsonb;
  v_details jsonb := '[]'::jsonb;
  v_net_base numeric;
  v_tax_base numeric;
  v_total_base numeric;
  v_credit_base numeric;
  v_party_type text;
  v_inventory_cost numeric := 0;
  v_inventory_account_id uuid;
  v_cogs_account_id uuid;
BEGIN
  PERFORM set_config('app.device_id', COALESCE(NULLIF(p_payload->>'device_id', ''), NULLIF(p_payload#>>'{_audit_context,device_id}', ''), ''), true);
  PERFORM set_config('app.operation_id', COALESCE(NULLIF(p_operation_id::text, ''), NULLIF(p_payload->>'operation_id', ''), ''), true);  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب تسجيل الدخول لمزامنة المرتجع';
  END IF;
  IF p_operation_id IS NULL OR p_payload IS NULL
     OR jsonb_typeof(p_payload) <> 'object'
     OR jsonb_typeof(p_payload->'header') <> 'object'
     OR jsonb_typeof(p_payload->'items') <> 'array'
     OR jsonb_array_length(p_payload->'items') = 0
     OR p_return_kind IS NULL OR p_return_kind NOT IN ('sales','purchase') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='بيانات المرتجع أو تفاصيله غير صالحة';
  END IF;

  v_header := p_payload->'header';
  v_payload_hash := md5(p_payload::text);
  PERFORM pg_advisory_xact_lock(
    hashtextextended('return-create:' || p_return_kind || ':' || p_operation_id::text, 0)
  );

  SELECT * INTO v_existing
  FROM public.offline_operation_inbox
  WHERE operation_id = p_operation_id
  FOR UPDATE;
  IF FOUND THEN
    IF v_existing.operation_type <> (p_return_kind || '_return.create')
       OR v_existing.payload_hash <> v_payload_hash THEN
      RAISE EXCEPTION USING ERRCODE='40001',
        MESSAGE='CONFLICT: معرّف العملية مستخدم مسبقاً ببيانات مختلفة';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result, '{duplicate}', 'true'::jsonb, true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='العملية قيد المعالجة؛ أعد المحاولة لاحقاً';
  END IF;

  v_company_id := NULLIF(v_header->>'company_id','')::uuid;
  v_branch_id := NULLIF(v_header->>'branch_id','')::uuid;
  v_warehouse_id := NULLIF(v_header->>'warehouse_id','')::uuid;
  v_party_id := NULLIF(v_header->>'party_id','')::uuid;
  v_source_id := CASE WHEN p_return_kind='sales'
    THEN NULLIF(v_header->>'original_invoice_id','')::uuid
    ELSE NULLIF(v_header->>'purchase_id','')::uuid END;
  v_period_id := NULLIF(v_header->>'period_id','')::uuid;
  v_cash_box_id := NULLIF(v_header->>'cash_box_id','')::uuid;
  v_date := COALESCE(NULLIF(v_header->>'return_date','')::date, current_date);
  v_currency := COALESCE(NULLIF(v_header->>'currency',''),
    (SELECT base_currency_code FROM public.company_settings WHERE company_id=v_company_id));
  v_rate := COALESCE(NULLIF(v_header->>'exchange_rate','')::numeric,1);
  v_bonus := COALESCE(NULLIF(v_header->>'bonus_amount','')::numeric,0);

  IF v_company_id IS NULL OR v_branch_id IS NULL OR v_warehouse_id IS NULL
     OR v_party_id IS NULL OR v_source_id IS NULL OR v_rate <= 0 OR v_bonus < 0
     OR NULLIF(v_header->>'created_by','')::uuid IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='حقول المرتجع أو هوية منشئه غير صالحة';
  END IF;

  SELECT up.company_id, up.role, up.user_type, up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='المستخدم غير مخول للعمل على هذه الشركة';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.company_branches b
    WHERE b.id=v_branch_id AND b.company_id=v_company_id AND COALESCE(b.is_active,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='الفرع غير نشط أو لا يتبع الشركة';
  END IF;
  IF lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_company_id AND ub.branch_id=v_branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='ليس للمستخدم صلاحية إنشاء مرتجع في هذا الفرع';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.warehouses w
    WHERE w.id=v_warehouse_id AND w.company_id=v_company_id
      AND (w.branch_id IS NULL OR w.branch_id=v_branch_id) AND COALESCE(w.is_active,true)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='المستودع غير صالح لهذا الفرع';
  END IF;

  IF p_return_kind='sales' THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.sales_invoices i
      WHERE i.id=v_source_id AND i.company_id=v_company_id
        AND i.party_id=v_party_id AND i.warehouse_id=v_warehouse_id
        AND i.status IN ('confirmed','completed','posted')
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='فاتورة البيع الأصلية غير صالحة أو لا تطابق العميل والمستودع';
    END IF;
    v_party_type := 'customer';
  ELSE
    IF NOT EXISTS (
      SELECT 1 FROM public.purchases p
      WHERE p.id=v_source_id AND p.company_id=v_company_id
        AND p.party_id=v_party_id AND p.warehouse_id=v_warehouse_id
        AND p.status IN ('confirmed','completed','posted')
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='فاتورة الشراء الأصلية غير صالحة أو لا تطابق المورد والمستودع';
    END IF;
    v_party_type := 'supplier';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.parties p
    WHERE p.id=v_party_id AND p.company_id=v_company_id AND COALESCE(p.is_active,false)
      AND (p.party_type=v_party_type OR v_party_type=ANY(COALESCE(p.roles,ARRAY[]::text[])))
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='الطرف المحدد غير صالح لنوع المرتجع';
  END IF;

  IF v_period_id IS NULL THEN
    SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
    WHERE fp.company_id=v_company_id AND COALESCE(fp.is_active,false)
      AND NOT COALESCE(fp.is_closed,false) AND v_date BETWEEN fp.start_date AND fp.end_date
    ORDER BY fp.period_number DESC LIMIT 1;
  END IF;
  IF v_period_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.fiscal_periods fp
    WHERE fp.id=v_period_id AND fp.company_id=v_company_id
      AND COALESCE(fp.is_active,false) AND NOT COALESCE(fp.is_closed,false)
      AND v_date BETWEEN fp.start_date AND fp.end_date
  ) THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='FISCAL_PERIOD_CLOSED: الفترة المالية مغلقة أو لا تشمل تاريخ المرتجع';
  END IF;
  IF v_cash_box_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cash_boxes cb
    WHERE cb.id=v_cash_box_id AND cb.company_id=v_company_id
      AND (cb.branch_id IS NULL OR cb.branch_id=v_branch_id)
      AND COALESCE(cb.is_active,false) AND NOT COALESCE(cb.is_closed,false)
      AND NOT COALESCE(cb.is_deleted,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='الصندوق المحدد غير صالح';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code)
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=v_company_id LIMIT 1;
  IF v_base_currency IS NULL OR btrim(v_base_currency)='' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Company base currency is not configured';
  END IF;
  IF v_currency IS NULL OR btrim(v_currency)='' THEN v_currency := v_base_currency; END IF;

  IF upper(v_currency)=upper(v_base_currency) THEN
    v_rate := 1;
  ELSIF v_rate=1 THEN
    IF p_return_kind='sales' THEN
      SELECT exchange_rate INTO v_rate FROM public.sales_invoices
      WHERE id=v_source_id AND company_id=v_company_id
        AND upper(COALESCE(currency,currency_code))=upper(v_currency);
    ELSE
      SELECT exchange_rate INTO v_rate FROM public.purchases
      WHERE id=v_source_id AND company_id=v_company_id AND upper(currency)=upper(v_currency);
    END IF;
    IF v_rate IS NULL OR v_rate<=0 THEN
      v_rate := private.resolve_company_exchange_rate(
        v_company_id,v_base_currency,v_currency,
        (v_date::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC',
        'SPOT'
      );
    END IF;
  END IF;

  -- Lock source lines in a deterministic order before calculating totals.
  FOR v_item IN
    SELECT value FROM jsonb_array_elements(p_payload->'items') ORDER BY value->>'source_item_id'
  LOOP
    v_quantity := COALESCE(NULLIF(v_item->>'quantity','')::numeric,0);
    v_unit_price := COALESCE(NULLIF(v_item->>'unit_price','')::numeric,0);
    v_line_discount := COALESCE(NULLIF(v_item->>'discount_amount','')::numeric,0);
    v_line_tax := COALESCE(NULLIF(v_item->>'tax_amount','')::numeric,0);
    v_line_total := COALESCE(NULLIF(v_item->>'total','')::numeric, v_quantity*v_unit_price-v_line_discount+v_line_tax);
    IF v_quantity<=0 OR v_unit_price<0 OR v_line_discount<0 OR v_line_tax<0
       OR v_line_discount>v_quantity*v_unit_price
       OR abs(v_line_total-(v_quantity*v_unit_price-v_line_discount+v_line_tax))>0.02 THEN
      RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='كمية أو سعر أو خصم أو ضريبة أحد أسطر المرتجع غير صالحة';
    END IF;
    v_product_id := NULLIF(v_item->>'product_id','')::uuid;
    v_source_item_id := NULLIF(v_item->>'source_item_id','')::uuid;
    IF v_product_id IS NOT NULL AND v_source_item_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='يجب ربط صنف المرتجع بسطر المستند الأصلي';
    END IF;
    v_subtotal := v_subtotal + v_quantity*v_unit_price;
    v_discount := v_discount + v_line_discount;
    v_tax := v_tax + v_line_tax;
  END LOOP;
  v_total := v_subtotal-v_discount+v_tax;
  IF v_total<=0 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='إجمالي المرتجع يجب أن يكون أكبر من صفر';
  END IF;

  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,created_by
  ) VALUES (
    p_operation_id,v_company_id,p_return_kind||'_return.create',v_payload_hash,'processing',v_actor
  );

  IF p_return_kind='sales' THEN
    INSERT INTO public.sales_returns(
      company_id,customer_id,invoice_id,original_invoice_id,return_number,date,return_date,
      subtotal,tax_amount,total,notes,created_by,bonus_amount,currency,exchange_rate,
      party_id,period_id,cash_box_id,warehouse_id,branch_id,discount_amount,total_amount,
      reason,status
    )
    SELECT v_company_id,p.customer_id,v_source_id,v_source_id,NULL,v_date,v_date,
      v_subtotal,v_tax,v_total,NULL,v_actor,v_bonus,v_currency,v_rate,
      v_party_id,v_period_id,v_cash_box_id,v_warehouse_id,v_branch_id,v_discount,v_total,
      NULLIF(v_header->>'reason',''),'completed'
    FROM public.parties p WHERE p.id=v_party_id
    RETURNING id,return_number INTO v_return_id,v_return_number;
  ELSE
    INSERT INTO public.purchase_returns(
      company_id,supplier_id,purchase_id,return_number,date,return_date,
      subtotal,tax_amount,total,notes,created_by,bonus_amount,currency,exchange_rate,
      party_id,period_id,cash_box_id,warehouse_id,branch_id,discount_amount,total_amount,
      reason,status
    )
    SELECT v_company_id,p.supplier_id,v_source_id,NULL,v_date,v_date,
      v_subtotal,v_tax,v_total,NULL,v_actor,v_bonus,v_currency,v_rate,
      v_party_id,v_period_id,v_cash_box_id,v_warehouse_id,v_branch_id,v_discount,v_total,
      NULLIF(v_header->>'reason',''),'completed'
    FROM public.parties p WHERE p.id=v_party_id
    RETURNING id,return_number INTO v_return_id,v_return_number;
  END IF;

  -- Keep source-row locks in the same order across concurrent multi-line returns.
  FOR v_item IN
    SELECT value
    FROM jsonb_array_elements(p_payload->'items')
    ORDER BY value->>'source_item_id'
  LOOP
    v_product_id := NULLIF(v_item->>'product_id','')::uuid;
    v_source_item_id := NULLIF(v_item->>'source_item_id','')::uuid;
    v_quantity := (v_item->>'quantity')::numeric;
    v_unit_price := COALESCE(NULLIF(v_item->>'unit_price','')::numeric,0);
    v_line_discount := COALESCE(NULLIF(v_item->>'discount_amount','')::numeric,0);
    v_line_tax := COALESCE(NULLIF(v_item->>'tax_amount','')::numeric,0);
    v_line_total := COALESCE(NULLIF(v_item->>'total','')::numeric,
      v_quantity*v_unit_price-v_line_discount+v_line_tax);

    SELECT * INTO v_uom
    FROM public.resolve_product_uom_snapshot(v_company_id,v_product_id,v_quantity,v_item);
    IF p_return_kind='sales' THEN
      INSERT INTO public.sales_return_items(
        return_id,product_id,source_item_id,product_name,quantity,unit_price,
        discount_amount,tax_amount,total,reason,created_at,
        selected_unit_id,selected_unit_name,selected_quantity,unit_factor_to_base
      ) VALUES (
        v_return_id,v_product_id,v_source_item_id,v_item->>'product_name',v_quantity,v_unit_price,
        v_line_discount,v_line_tax,v_line_total,NULLIF(v_item->>'reason',''),now(),
        v_uom.selected_unit_id,v_uom.selected_unit_name,v_uom.selected_quantity,v_uom.unit_factor_to_base
      ) RETURNING id,cost_per_unit_base INTO v_line_id,v_cost;
    ELSE
      INSERT INTO public.purchase_return_items(
        return_id,product_id,source_item_id,product_name,quantity,unit_price,
        discount_amount,tax_amount,total,reason,created_at,
        selected_unit_id,selected_unit_name,selected_quantity,unit_factor_to_base
      ) VALUES (
        v_return_id,v_product_id,v_source_item_id,v_item->>'product_name',v_quantity,v_unit_price,
        v_line_discount,v_line_tax,v_line_total,NULLIF(v_item->>'reason',''),now(),
        v_uom.selected_unit_id,v_uom.selected_unit_name,v_uom.selected_quantity,v_uom.unit_factor_to_base
      ) RETURNING id,cost_per_unit_base INTO v_line_id,v_cost;
    END IF;

    -- Cost is captured by the source-line guard in base currency.
    IF v_product_id IS NOT NULL THEN
      IF v_cost IS NULL OR v_cost < 0 THEN
        RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='التكلفة التاريخية لسطر المرتجع غير صالحة';
      END IF;
      v_inventory_cost := public.round_currency_amount(v_inventory_cost + (v_quantity * v_cost),v_base_currency);
    END IF;

    IF v_product_id IS NOT NULL THEN
      INSERT INTO public.stock_movements(
        company_id,product_id,warehouse_id,type,quantity,reference_id,reference_type,
        movement_number,unit_cost,unit_price,notes,created_by,period_id,
        branch_id,reference_line_id
      ) VALUES (
        v_company_id,v_product_id,v_warehouse_id,
        CASE WHEN p_return_kind='sales' THEN 'return_in' ELSE 'return_out' END,
        v_quantity,v_return_id,
        CASE WHEN p_return_kind='sales' THEN 'sales_return' ELSE 'purchase_return' END,
        'RET-'||replace(v_return_id::text,'-','')||'-'||replace(v_line_id::text,'-',''),
        COALESCE(v_cost,0),v_unit_price,
        'Return '||v_return_number,v_actor,
        v_period_id,v_branch_id,v_line_id
      );
    END IF;
  END LOOP;

  -- Build balanced base-currency journal lines. Cash movements exist only as journal details.
  SELECT id INTO v_return_account_id FROM public.chart_of_accounts
  WHERE company_id=v_company_id AND code=CASE WHEN p_return_kind='sales' THEN '4010' ELSE '5010' END
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  IF v_return_account_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب مردودات المبيعات/المشتريات غير مهيأ';
  END IF;

  -- Perpetual-inventory accounts are mandatory whenever returned stock has a cost.
  IF v_inventory_cost > 0 THEN
    SELECT id INTO v_inventory_account_id FROM public.chart_of_accounts
    WHERE company_id=v_company_id AND code='1200'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_inventory_account_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب المخزون 1200 غير مهيأ لمعالجة تكلفة المرتجع';
    END IF;
    IF p_return_kind='sales' THEN
      SELECT id INTO v_cogs_account_id FROM public.chart_of_accounts
      WHERE company_id=v_company_id AND code='5000'
        AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
      IF v_cogs_account_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب تكلفة المبيعات 5000 غير مهيأ';
      END IF;
    END IF;
  END IF;

  IF v_cash_box_id IS NOT NULL THEN
    SELECT account_id INTO v_cash_account_id FROM public.cash_boxes
    WHERE id=v_cash_box_id AND company_id=v_company_id;
    v_party_account_id := v_cash_account_id;
  ELSE
    SELECT CASE WHEN p_return_kind='sales' THEN customer_account_id ELSE supplier_account_id END
      INTO v_party_account_id FROM public.parties
    WHERE id=v_party_id AND company_id=v_company_id;
    IF v_party_account_id IS NULL THEN
      SELECT id INTO v_party_account_id FROM public.chart_of_accounts
      WHERE company_id=v_company_id
        AND code=CASE WHEN p_return_kind='sales' THEN '1300' ELSE '2100' END
        AND COALESCE(is_active,true) AND COALESCE(is_postable,true)
      LIMIT 1;
    END IF;
  END IF;
  IF v_party_account_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='تعذر تحديد الحساب المقابل للطرف أو الصندوق';
  END IF;

  v_total_base := public.round_currency_amount(v_total/v_rate,v_base_currency);
  v_tax_base := public.round_currency_amount(v_tax/v_rate,v_base_currency);
  -- Header total is already net of discount; do not deduct it a second time.
  v_net_base := v_total_base-v_tax_base;
  v_credit_base := v_total_base;

  IF p_return_kind='sales' THEN
    SELECT id INTO v_tax_account_id FROM public.chart_of_accounts
    WHERE company_id=v_company_id AND code='2140'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_net_base>0 THEN
      v_details := v_details || jsonb_build_array(jsonb_build_object(
        'account_id',v_return_account_id,'debit',v_net_base,'credit',0,
        'description','مرتجع مبيعات - '||v_return_number));
    END IF;
    IF v_tax_base>0 THEN
      IF v_tax_account_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب ضريبة المبيعات غير مهيأ';
      END IF;
      v_details := v_details || jsonb_build_array(jsonb_build_object(
        'account_id',v_tax_account_id,'debit',v_tax_base,'credit',0,
        'description','ضريبة مرتجع - '||v_return_number));
    END IF;
    IF v_inventory_cost > 0 THEN
      -- Reverse the original COGS at the exact historical base-currency cost.
      v_details := v_details || jsonb_build_array(
        jsonb_build_object(
          'account_id',v_inventory_account_id,'debit',v_inventory_cost,'credit',0,
          'description','إعادة المخزون وعكس تكلفة المبيعات - '||v_return_number),
        jsonb_build_object(
          'account_id',v_cogs_account_id,'debit',0,'credit',v_inventory_cost,
          'description','عكس تكلفة المبيعات - '||v_return_number));
    END IF;

    v_details := v_details || jsonb_build_array(jsonb_build_object(
      'account_id',v_party_account_id,'debit',0,'credit',v_credit_base,
      'party_id',CASE WHEN v_cash_box_id IS NULL THEN v_party_id::text ELSE NULL END,
      'party_type',CASE WHEN v_cash_box_id IS NULL THEN 'customer' ELSE NULL END,
      'cash_box_id',CASE WHEN v_cash_box_id IS NOT NULL THEN v_cash_box_id::text ELSE NULL END,
      'description','رد قيمة مرتجع المبيعات - '||v_return_number));
  ELSE
    -- A purchase return reverses the supplier liability and the historical
    -- inventory asset (plus recoverable input VAT), not a purchases-only contra line.
    IF v_inventory_cost > (v_total_base-v_tax_base) + 0.05 THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='تكلفة مخزون مرتجع المشتريات تتجاوز صافي قيمة المورد؛ يلزم تسوية المصدر';
    END IF;
    v_details := jsonb_build_array(jsonb_build_object(
      'account_id',v_party_account_id,'debit',v_total_base,'credit',0,
      'party_id',CASE WHEN v_cash_box_id IS NULL THEN v_party_id::text ELSE NULL END,
      'party_type',CASE WHEN v_cash_box_id IS NULL THEN 'supplier' ELSE NULL END,
      'cash_box_id',CASE WHEN v_cash_box_id IS NOT NULL THEN v_cash_box_id::text ELSE NULL END,
      'description','مرتجع مشتريات - '||v_return_number),
      jsonb_build_object(
      'account_id',v_inventory_account_id,'debit',0,'credit',v_inventory_cost,
      'description','تخفيض المخزون بسبب مرتجع مشتريات - '||v_return_number));
    IF (v_total_base-v_tax_base-v_inventory_cost) > 0.005 THEN
      v_details := v_details || jsonb_build_array(jsonb_build_object(
        'account_id',v_return_account_id,'debit',0,'credit',public.round_currency_amount(v_total_base-v_tax_base-v_inventory_cost,v_base_currency),
        'description','تسوية الجزء غير المخزني من مرتجع المشتريات - '||v_return_number));
    END IF;
    IF v_tax_base > 0 THEN
      SELECT id INTO v_tax_account_id FROM public.chart_of_accounts
      WHERE company_id=v_company_id AND code='2145'
        AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
      IF v_tax_account_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب ضريبة المدخلات 2145 غير مهيأ';
      END IF;
      v_details := v_details || jsonb_build_array(jsonb_build_object(
        'account_id',v_tax_account_id,'debit',0,'credit',v_tax_base,
        'description','عكس ضريبة المدخلات لمرتجع المشتريات - '||v_return_number));
    END IF;
  END IF;

  v_journal_result := public.post_journal_entry_v3(
    v_company_id,v_period_id,v_date,
    CASE WHEN p_return_kind='sales' THEN 'مرتجع مبيعات رقم ' ELSE 'مرتجع مشتريات رقم ' END||v_return_number,
    v_return_number,v_actor,'ADJUSTMENT',v_details,v_base_currency,1,
    v_cash_box_id,NULL,v_branch_id,v_party_id,
    p_return_kind||'-return:'||v_return_id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل ترحيل القيد المحاسبي للمرتجع';
  END IF;
  v_journal_id := (v_journal_result->>'entry_id')::uuid;
  -- Persist the exact posting link on the document header for later audited reversal.
  IF p_return_kind='sales' THEN
    UPDATE public.sales_returns SET journal_entry_id=v_journal_id WHERE id=v_return_id AND company_id=v_company_id;
  ELSE
    UPDATE public.purchase_returns SET journal_entry_id=v_journal_id WHERE id=v_return_id AND company_id=v_company_id;
  END IF;

  IF v_cash_box_id IS NULL THEN
    INSERT INTO public.party_transactions (
      party_id,reference_id,reference_type,reference_number,amount,type,
      transaction_date,description,is_posted,posted_at,posted_by,
      company_id,created_at,updated_at
    ) VALUES (
      v_party_id,v_return_id,p_return_kind||'_return',v_return_number,v_total_base,
      CASE WHEN p_return_kind='sales' THEN 'credit' ELSE 'debit' END,
      v_date,CASE WHEN p_return_kind='sales' THEN 'مرتجع مبيعات ' ELSE 'مرتجع مشتريات ' END||v_return_number,
      true,now(),v_actor,v_company_id,now(),now()
    );
  END IF;

  v_result := jsonb_build_object(
    'success',true,
    'return_id',v_return_id,
    'return_number',v_return_number,
    'journal_entry_id',v_journal_id,
    'document_id',v_return_id,
    'document_number',v_return_number,
    'duplicate',false
  );
  UPDATE public.offline_operation_inbox
  SET status='completed',result=v_result,completed_at=now()
  WHERE operation_id=p_operation_id;

  RETURN v_result;
END;
$function$;

COMMIT;
