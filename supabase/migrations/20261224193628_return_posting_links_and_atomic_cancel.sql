-- Atomic offline return acceptance for sales and purchase returns.
-- Header, lines, stock ledger, journal and idempotency inbox commit or roll back together.
-- Deliberately does not modify RLS, policies, grants on existing tables, or table security.

BEGIN;

CREATE OR REPLACE FUNCTION public.sync_return_create_core_v1(
  p_operation_id uuid,
  p_payload jsonb,
  p_return_kind text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_profile record;
  v_header jsonb;
  v_item jsonb;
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
BEGIN
  IF v_actor IS NULL THEN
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
  v_currency := COALESCE(NULLIF(v_header->>'currency',''),'YER');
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

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=v_company_id LIMIT 1;
  v_base_currency := COALESCE(v_base_currency,'YER');
  IF v_currency=v_base_currency AND abs(v_rate-1)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='سعر صرف العملة الأساسية يجب أن يساوي واحداً';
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

    IF p_return_kind='sales' THEN
      INSERT INTO public.sales_return_items(
        return_id,product_id,source_item_id,product_name,quantity,unit_price,
        discount_amount,tax_amount,total,reason,created_at
      ) VALUES (
        v_return_id,v_product_id,v_source_item_id,v_item->>'product_name',v_quantity,v_unit_price,
        v_line_discount,v_line_tax,v_line_total,NULLIF(v_item->>'reason',''),now()
      ) RETURNING id,cost_per_unit_base INTO v_line_id,v_cost;
    ELSE
      INSERT INTO public.purchase_return_items(
        return_id,product_id,source_item_id,product_name,quantity,unit_price,
        discount_amount,tax_amount,total,reason,created_at
      ) VALUES (
        v_return_id,v_product_id,v_source_item_id,v_item->>'product_name',v_quantity,v_unit_price,
        v_line_discount,v_line_tax,v_line_total,NULLIF(v_item->>'reason',''),now()
      ) RETURNING id,cost_per_unit_base INTO v_line_id,v_cost;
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

  v_total_base := round(v_total/v_rate,2);
  v_tax_base := round(v_tax/v_rate,2);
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
    v_details := v_details || jsonb_build_array(jsonb_build_object(
      'account_id',v_party_account_id,'debit',0,'credit',v_credit_base,
      'party_id',CASE WHEN v_cash_box_id IS NULL THEN v_party_id::text ELSE NULL END,
      'party_type',CASE WHEN v_cash_box_id IS NULL THEN 'customer' ELSE NULL END,
      'cash_box_id',CASE WHEN v_cash_box_id IS NOT NULL THEN v_cash_box_id::text ELSE NULL END,
      'description','رد قيمة مرتجع المبيعات - '||v_return_number));
  ELSE
    v_details := jsonb_build_array(jsonb_build_object(
      'account_id',v_party_account_id,'debit',v_total_base,'credit',0,
      'party_id',CASE WHEN v_cash_box_id IS NULL THEN v_party_id::text ELSE NULL END,
      'party_type',CASE WHEN v_cash_box_id IS NULL THEN 'supplier' ELSE NULL END,
      'cash_box_id',CASE WHEN v_cash_box_id IS NOT NULL THEN v_cash_box_id::text ELSE NULL END,
      'description','مرتجع مشتريات - '||v_return_number),
      jsonb_build_object(
      'account_id',v_return_account_id,'debit',0,'credit',v_total_base,
      'description','مردودات مشتريات - '||v_return_number));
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

CREATE OR REPLACE FUNCTION public.sync_sales_return_create_v1(
  p_operation_id uuid, p_payload jsonb
) RETURNS jsonb
LANGUAGE sql SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
  SELECT public.sync_return_create_core_v1(p_operation_id,p_payload,'sales');
$function$;

CREATE OR REPLACE FUNCTION public.sync_purchase_return_create_v1(
  p_operation_id uuid, p_payload jsonb
) RETURNS jsonb
LANGUAGE sql SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
  SELECT public.sync_return_create_core_v1(p_operation_id,p_payload,'purchase');
$function$;

REVOKE ALL ON FUNCTION public.sync_return_create_core_v1(uuid,jsonb,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.sync_sales_return_create_v1(uuid,jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.sync_purchase_return_create_v1(uuid,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sync_sales_return_create_v1(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sync_purchase_return_create_v1(uuid,jsonb) TO authenticated;

COMMIT;


-- Keep the original and compensating journal links on each return header.
ALTER TABLE public.sales_returns
  ADD COLUMN IF NOT EXISTS journal_entry_id uuid REFERENCES public.journal_entries(id),
  ADD COLUMN IF NOT EXISTS cancellation_journal_entry_id uuid REFERENCES public.journal_entries(id),
  ADD COLUMN IF NOT EXISTS cancellation_operation_id uuid,
  ADD COLUMN IF NOT EXISTS cancelled_at timestamptz,
  ADD COLUMN IF NOT EXISTS cancelled_by uuid REFERENCES auth.users(id),
  ADD COLUMN IF NOT EXISTS cancellation_reason text;

ALTER TABLE public.purchase_returns
  ADD COLUMN IF NOT EXISTS journal_entry_id uuid REFERENCES public.journal_entries(id),
  ADD COLUMN IF NOT EXISTS cancellation_journal_entry_id uuid REFERENCES public.journal_entries(id),
  ADD COLUMN IF NOT EXISTS cancellation_operation_id uuid,
  ADD COLUMN IF NOT EXISTS cancelled_at timestamptz,
  ADD COLUMN IF NOT EXISTS cancelled_by uuid REFERENCES auth.users(id),
  ADD COLUMN IF NOT EXISTS cancellation_reason text;

CREATE UNIQUE INDEX IF NOT EXISTS sales_returns_journal_entry_id_uidx
  ON public.sales_returns(journal_entry_id) WHERE journal_entry_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS purchase_returns_journal_entry_id_uidx
  ON public.purchase_returns(journal_entry_id) WHERE journal_entry_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS sales_returns_cancellation_operation_id_uidx
  ON public.sales_returns(cancellation_operation_id) WHERE cancellation_operation_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS purchase_returns_cancellation_operation_id_uidx
  ON public.purchase_returns(cancellation_operation_id) WHERE cancellation_operation_id IS NOT NULL;

-- The create RPC is redefined from the tested implementation above, with one
-- additional header link write after the journal has been posted. All writes
-- remain in the same PostgreSQL transaction.

CREATE OR REPLACE FUNCTION public.cancel_return_v1(
  p_return_kind text,
  p_return_id uuid,
  p_reason text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_company_id uuid;
  v_branch_id uuid;
  v_return_number text;
  v_journal_id uuid;
  v_cancelled_at timestamptz;
  v_status text;
  v_cancel_operation_id uuid;
  v_existing_cancel_operation_id uuid;
  v_existing_cancellation_journal_id uuid;
  v_operation_hash text;
  v_payload_hash text;
  v_reason text;
  v_existing record;
  v_profile record;
  v_original record;
  v_period_id uuid;
  v_base_currency text;
  v_detail_count integer;
  v_base_debit numeric;
  v_base_credit numeric;
  v_details jsonb;
  v_journal_result jsonb;
  v_reversal_journal_id uuid;
  v_movement record;
  v_direction text;
  v_reversal_type text;
  v_result jsonb;
  v_party_tx_count integer;
  v_party_tx_amount numeric;
  v_party_tx_expected numeric;
  v_party_reversal_count integer;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب تسجيل الدخول لإلغاء المرتجع';
  END IF;
  IF p_return_kind IS NULL OR p_return_kind NOT IN ('sales','purchase') OR p_return_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='نوع المرتجع ومعرّفه مطلوبان';
  END IF;

  IF p_return_kind='sales' THEN
    SELECT company_id,branch_id,return_number,journal_entry_id,status,
           cancellation_operation_id,cancellation_journal_entry_id,cancelled_at
      INTO v_company_id,v_branch_id,v_return_number,v_journal_id,v_status,
           v_existing_cancel_operation_id,v_existing_cancellation_journal_id,v_cancelled_at
    FROM public.sales_returns WHERE id=p_return_id FOR UPDATE;
  ELSE
    SELECT company_id,branch_id,return_number,journal_entry_id,status,
           cancellation_operation_id,cancellation_journal_entry_id,cancelled_at
      INTO v_company_id,v_branch_id,v_return_number,v_journal_id,v_status,
           v_existing_cancel_operation_id,v_existing_cancellation_journal_id,v_cancelled_at
    FROM public.purchase_returns WHERE id=p_return_id FOR UPDATE;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='المرتجع غير موجود';
  END IF;
  IF v_journal_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='لا يوجد ربط بالقيد الأصلي؛ لا يمكن إلغاء المرتجع بأمان';
  END IF;

  v_reason := COALESCE(NULLIF(left(btrim(COALESCE(p_reason,'')),500),''),
    'إلغاء مرتجع '||COALESCE(v_return_number,p_return_id::text));
  v_operation_hash := md5('return-cancel:'||p_return_kind||':'||p_return_id::text);
  v_cancel_operation_id := (
    substr(v_operation_hash,1,8)||'-'||substr(v_operation_hash,9,4)||'-'||
    substr(v_operation_hash,13,4)||'-'||substr(v_operation_hash,17,4)||'-'||
    substr(v_operation_hash,21,12)
  )::uuid;
  v_payload_hash := md5(jsonb_build_object(
    'return_kind',p_return_kind,'return_id',p_return_id,'reason',v_reason
  )::text);

  PERFORM pg_advisory_xact_lock(
    hashtextextended('return-cancel:'||p_return_kind||':'||p_return_id::text,0)
  );

  SELECT * INTO v_existing FROM public.offline_operation_inbox
  WHERE operation_id=v_cancel_operation_id FOR UPDATE;
  IF FOUND THEN
    IF v_existing.company_id IS DISTINCT FROM v_company_id
       OR v_existing.operation_type <> p_return_kind||'_return.cancel'
       OR v_existing.payload_hash IS DISTINCT FROM v_payload_hash
       OR v_existing.created_by IS DISTINCT FROM v_actor THEN
      RAISE EXCEPTION USING ERRCODE='40001',
        MESSAGE='CONFLICT: عملية إلغاء المرتجع مرتبطة ببيانات أو مستخدم مختلف';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result,'{duplicate}','true'::jsonb,true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='عملية إلغاء المرتجع قيد المعالجة';
  END IF;

  IF v_status='cancelled' OR v_cancelled_at IS NOT NULL
     OR v_existing_cancel_operation_id IS NOT NULL
     OR v_existing_cancellation_journal_id IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='المرتجع ملغى مسبقاً دون عملية مطابقة';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='المستخدم غير مخول لإلغاء مرتجع هذه الشركة';
  END IF;
  IF v_branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_company_id
         AND ub.branch_id=v_branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='ليس للمستخدم صلاحية إلغاء المرتجعات في هذا الفرع';
  END IF;

  SELECT je.id,je.company_id,je.branch_id,je.period_id,je.cost_center_id,
         je.party_id,je.date,je.currency_code,je.exchange_rate,je.cash_box_id,
         je.is_posted,je.is_deleted
    INTO v_original FROM public.journal_entries je
  WHERE je.id=v_journal_id FOR UPDATE;
  IF NOT FOUND OR v_original.company_id IS DISTINCT FROM v_company_id
     OR COALESCE(v_original.is_posted,false)=false
     OR COALESCE(v_original.is_deleted,false)=true THEN
    RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='القيد الأصلي غير صالح أو غير مرحّل';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=v_company_id LIMIT 1;
  v_base_currency := COALESCE(v_base_currency,'YER');

  SELECT fp.id INTO v_period_id
  FROM public.fiscal_periods fp
  WHERE fp.company_id=v_company_id AND COALESCE(fp.is_active,false)
    AND NOT COALESCE(fp.is_closed,false)
    AND current_date BETWEEN fp.start_date AND fp.end_date
  ORDER BY fp.start_date DESC,fp.period_number DESC LIMIT 1 FOR UPDATE;
  IF v_period_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='لا توجد فترة مالية مفتوحة تشمل تاريخ الإلغاء';
  END IF;

  SELECT count(*),
    COALESCE(sum(COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))),0),
    COALESCE(sum(COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))),0)
  INTO v_detail_count,v_base_debit,v_base_credit
  FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
  IF v_detail_count=0 OR abs(v_base_debit-v_base_credit)>0.01 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='القيد الأصلي فارغ أو غير متوازن؛ أُلغي الإجراء دون تغيير';
  END IF;

  SELECT jsonb_agg(jsonb_build_object(
    'account_id',jd.account_id,
    'debit',COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1)),
    'credit',COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1)),
    'description','عكس: '||COALESCE(jd.description,'سطر قيد المرتجع'),
    'party_id',jd.party_id,'party_type',jd.party_type,
    'cash_box_id',jd.cash_box_id,'currency_code',v_base_currency,'exchange_rate',1
  ) ORDER BY jd.id)
  INTO v_details FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
  IF v_details IS NULL OR jsonb_array_length(v_details)=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='لا توجد تفاصيل للقيد الأصلي';
  END IF;

  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,created_by
  ) VALUES (
    v_cancel_operation_id,v_company_id,p_return_kind||'_return.cancel',
    v_payload_hash,'processing',v_actor
  );

  v_journal_result := public.post_journal_entry_v3(
    v_company_id,v_period_id,current_date,
    'إلغاء مرتجع '||COALESCE(v_return_number,p_return_id::text),
    'CANCEL-RETURN-'||replace(p_return_id::text,'-',''),
    v_actor,'REVERSAL',v_details,v_base_currency,1,
    v_original.cash_box_id,v_original.cost_center_id,v_original.branch_id,
    v_original.party_id,'return-cancel:'||p_return_kind||':'||p_return_id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل إنشاء القيد العكسي للمرتجع';
  END IF;
  v_reversal_journal_id := (v_journal_result->>'entry_id')::uuid;

  FOR v_movement IN
    SELECT sm.* FROM public.stock_movements sm
    WHERE sm.company_id=v_company_id
      AND sm.reference_id=p_return_id
      AND sm.reference_type=CASE WHEN p_return_kind='sales' THEN 'sales_return' ELSE 'purchase_return' END
    ORDER BY sm.product_id,sm.warehouse_id,sm.id
    FOR UPDATE
  LOOP
    SELECT mtd.direction INTO v_direction
    FROM public.movement_type_direction mtd WHERE mtd.type=v_movement.type;
    IF v_direction IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='22023',
        MESSAGE='تعذر تحديد اتجاه حركة مخزون المرتجع؛ أُلغي الإجراء بالكامل';
    END IF;
    v_reversal_type := CASE WHEN v_direction='in' THEN 'reversal_out' ELSE 'reversal_in' END;
    IF NOT EXISTS (
      SELECT 1 FROM public.movement_type_direction mtd
      WHERE mtd.type=v_reversal_type
        AND mtd.direction=CASE WHEN v_direction='in' THEN 'out' ELSE 'in' END
    ) THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='نوع حركة المخزون العكسية غير مهيأ';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.stock_movements r
      WHERE r.reverses_movement_id=v_movement.id
    ) THEN
      RAISE EXCEPTION USING ERRCODE='40001',
        MESSAGE='CONFLICT: توجد حركة عكسية سابقة لأحد أسطر المرتجع';
    END IF;
    INSERT INTO public.stock_movements(
      company_id,product_id,warehouse_id,type,quantity,reference_id,reference_type,
      movement_number,unit_cost,unit_price,notes,created_by,period_id,
      branch_id,reference_line_id,batch_id,reverses_movement_id,created_at
    ) VALUES (
      v_movement.company_id,v_movement.product_id,v_movement.warehouse_id,
      v_reversal_type,v_movement.quantity,p_return_id,
      CASE WHEN p_return_kind='sales' THEN 'sales_return_cancellation' ELSE 'purchase_return_cancellation' END,
      'REV-RET-'||replace(v_movement.id::text,'-',''),
      v_movement.unit_cost,v_movement.unit_price,
      'عكس حركة مرتجع '||COALESCE(v_return_number,p_return_id::text),
      v_actor,v_period_id,v_movement.branch_id,
      v_movement.reference_line_id,v_movement.batch_id,v_movement.id,now()
    );
  END LOOP;

  IF p_return_kind='sales' THEN
    UPDATE public.sales_returns SET status='cancelled',
      cancellation_operation_id=v_cancel_operation_id,
      cancellation_journal_entry_id=v_reversal_journal_id,
      cancelled_at=now(),cancelled_by=v_actor,cancellation_reason=v_reason,
      updated_at=now()
    WHERE id=p_return_id AND company_id=v_company_id
      AND cancellation_operation_id IS NULL;
  ELSE
    UPDATE public.purchase_returns SET status='cancelled',
      cancellation_operation_id=v_cancel_operation_id,
      cancellation_journal_entry_id=v_reversal_journal_id,
      cancelled_at=now(),cancelled_by=v_actor,cancellation_reason=v_reason,
      updated_at=now()
    WHERE id=p_return_id AND company_id=v_company_id
      AND cancellation_operation_id IS NULL;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='تغيرت حالة المرتجع أثناء الإلغاء؛ أعد المحاولة';
  END IF;

  IF v_original.cash_box_id IS NULL AND v_original.party_id IS NOT NULL THEN
    SELECT count(*),min(pt.amount)
      INTO v_party_tx_count,v_party_tx_amount
    FROM public.party_transactions pt
    WHERE pt.party_id=v_original.party_id AND pt.company_id=v_company_id
      AND pt.reference_id=p_return_id AND pt.reference_type=p_return_kind||'_return'
      AND pt.reference_number=v_return_number
      AND pt.type=CASE WHEN p_return_kind='sales' THEN 'credit' ELSE 'debit' END
      AND COALESCE(pt.is_posted,false);
    IF v_party_tx_count>1 THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='توجد حركات طرف مكررة للمرتجع؛ تعذر عكس كشف الطرف بأمان';
    ELSIF v_party_tx_count=1 THEN
      SELECT COALESCE(sum(
        CASE WHEN p_return_kind='sales'
          THEN COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))
          ELSE COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))
        END
      ),0)
      INTO v_party_tx_expected
      FROM public.journal_details jd
      WHERE jd.entry_id=v_original.id AND jd.party_id=v_original.party_id;
      IF abs(v_party_tx_amount-v_party_tx_expected)>0.01 THEN
        RAISE EXCEPTION USING ERRCODE='23514',
          MESSAGE='حركة الطرف الأصلية لا تطابق مبلغ الطرف في القيد؛ تعذر الإلغاء بأمان';
      END IF;
      SELECT count(*) INTO v_party_reversal_count
      FROM public.party_transactions pt
      WHERE pt.party_id=v_original.party_id AND pt.company_id=v_company_id
        AND pt.reference_id=p_return_id AND pt.reference_type=p_return_kind||'_return'
        AND pt.reference_number='CANCEL-'||v_return_number
        AND pt.amount=v_party_tx_amount
        AND pt.type=CASE WHEN p_return_kind='sales' THEN 'debit' ELSE 'credit' END
        AND COALESCE(pt.is_posted,false);
      IF v_party_reversal_count=0 THEN
        INSERT INTO public.party_transactions (
          party_id,reference_id,reference_type,reference_number,amount,type,
          transaction_date,description,is_posted,posted_at,posted_by,
          company_id,created_at,updated_at
        ) VALUES (
          v_original.party_id,p_return_id,p_return_kind||'_return',
          'CANCEL-'||v_return_number,v_party_tx_amount,
          CASE WHEN p_return_kind='sales' THEN 'debit' ELSE 'credit' END,
          current_date,'عكس مرتجع '||v_return_number,true,now(),v_actor,
          v_company_id,now(),now()
        );
      ELSIF v_party_reversal_count<>1 THEN
        RAISE EXCEPTION USING ERRCODE='40001',
          MESSAGE='CONFLICT: حركة عكس كشف الطرف غير متطابقة';
      END IF;
    END IF;
  END IF;

  v_result := jsonb_build_object(
    'success',true,'return_kind',p_return_kind,'return_id',p_return_id,
    'return_number',v_return_number,'original_journal_entry_id',v_original.id,
    'cancellation_journal_entry_id',v_reversal_journal_id,
    'cancellation_operation_id',v_cancel_operation_id,'duplicate',false
  );
  UPDATE public.offline_operation_inbox SET status='completed',
    result=v_result,completed_at=now()
  WHERE operation_id=v_cancel_operation_id;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.cancel_return_v1(text,uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.cancel_return_v1(text,uuid,text) TO authenticated;



-- A cancelled return no longer consumes the source invoice/purchase quantity.
-- Keep the same row-locking and historical-cost guards while excluding cancelled headers.
CREATE OR REPLACE FUNCTION public.guard_sales_return_source_line()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_invoice_id uuid;
  v_company_id uuid;
  v_source_invoice_id uuid;
  v_source_product_id uuid;
  v_source_quantity numeric;
  v_cost numeric;
  v_cost_currency text;
  v_base_currency text;
  v_already_returned numeric;
BEGIN
  IF NEW.product_id IS NULL THEN
    NEW.cost_per_unit_base := NULL;
    RETURN NEW;
  END IF;

  IF NEW.source_item_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'يجب ربط سطر مرتجع المبيعات بسطر الفاتورة الأصلي لحماية الكمية والتكلفة';
  END IF;

  SELECT sr.original_invoice_id, sr.company_id
    INTO v_invoice_id, v_company_id
  FROM public.sales_returns sr
  WHERE sr.id = NEW.return_id
  FOR UPDATE;

  IF v_invoice_id IS NULL OR v_company_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23503',
      MESSAGE = 'الفاتورة الأصلية أو الشركة المرتبطة بمرتجع المبيعات غير موجودة';
  END IF;

  SELECT si.invoice_id, si.product_id, COALESCE(si.quantity, 0),
         si.cost_per_unit_base, si.cost_currency_code, inv.base_currency_code
    INTO v_source_invoice_id, v_source_product_id, v_source_quantity,
         v_cost, v_cost_currency, v_base_currency
  FROM public.sales_invoice_items si
  JOIN public.sales_invoices inv ON inv.id = si.invoice_id
  WHERE si.id = NEW.source_item_id
    AND inv.company_id = v_company_id
  FOR UPDATE OF si;

  IF NOT FOUND OR v_source_invoice_id IS DISTINCT FROM v_invoice_id
     OR v_source_product_id IS DISTINCT FROM NEW.product_id THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'سطر المصدر لا ينتمي إلى فاتورة المبيعات أو الصنف المحدد';
  END IF;

  IF v_cost IS NULL OR v_cost < 0
     OR COALESCE(v_cost_currency, '') <> COALESCE(v_base_currency, 'YER') THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'لا توجد تكلفة شراء تاريخية صالحة بالعملة الأساسية لسطر الفاتورة';
  END IF;

  SELECT COALESCE(SUM(ri.quantity), 0)
    INTO v_already_returned
  FROM public.sales_return_items ri
  JOIN public.sales_returns rh ON rh.id = ri.return_id
  WHERE ri.source_item_id = NEW.source_item_id
    AND ri.id IS DISTINCT FROM NEW.id
    AND rh.company_id = v_company_id
    AND COALESCE(rh.status, '') <> 'cancelled';

  IF NEW.quantity IS NULL OR NEW.quantity <= 0
     OR v_already_returned + NEW.quantity > v_source_quantity THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = format(
        'كمية المرتجع تتجاوز الكمية المتبقية في سطر الفاتورة. الأصل=%s، المرتجع السابق=%s، المطلوب=%s',
        v_source_quantity, v_already_returned, NEW.quantity
      );
  END IF;

  NEW.cost_per_unit_base := v_cost;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.guard_purchase_return_source_line()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_purchase_id uuid;
  v_company_id uuid;
  v_source_purchase_id uuid;
  v_source_product_id uuid;
  v_source_quantity numeric;
  v_source_unit_price numeric;
  v_exchange_rate numeric;
  v_cost numeric;
  v_already_returned numeric;
BEGIN
  IF NEW.product_id IS NULL THEN
    NEW.cost_per_unit_base := NULL;
    RETURN NEW;
  END IF;

  IF NEW.source_item_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'يجب ربط سطر مرتجع المشتريات بسطر الشراء الأصلي لحماية الكمية والتكلفة';
  END IF;

  SELECT pr.purchase_id, pr.company_id
    INTO v_purchase_id, v_company_id
  FROM public.purchase_returns pr
  WHERE pr.id = NEW.return_id
  FOR UPDATE;

  IF v_purchase_id IS NULL OR v_company_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23503',
      MESSAGE = 'مستند الشراء الأصلي أو الشركة المرتبطة بمرتجع المشتريات غير موجودة';
  END IF;

  SELECT pi.purchase_id, pi.product_id, COALESCE(pi.quantity, 0),
         pi.unit_price, p.exchange_rate
    INTO v_source_purchase_id, v_source_product_id, v_source_quantity,
         v_source_unit_price, v_exchange_rate
  FROM public.purchase_items pi
  JOIN public.purchases p ON p.id = pi.purchase_id
  WHERE pi.id = NEW.source_item_id
    AND p.company_id = v_company_id
  FOR UPDATE OF pi;

  IF NOT FOUND OR v_source_purchase_id IS DISTINCT FROM v_purchase_id
     OR v_source_product_id IS DISTINCT FROM NEW.product_id THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'سطر المصدر لا ينتمي إلى مستند الشراء أو الصنف المحدد';
  END IF;

  IF v_source_unit_price IS NULL OR v_source_unit_price < 0
     OR v_exchange_rate IS NULL OR v_exchange_rate <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'لا يمكن اشتقاق تكلفة شراء تاريخية صحيحة بالعملة الأساسية';
  END IF;

  v_cost := v_source_unit_price / v_exchange_rate;

  SELECT COALESCE(SUM(ri.quantity), 0)
    INTO v_already_returned
  FROM public.purchase_return_items ri
  JOIN public.purchase_returns rh ON rh.id = ri.return_id
  WHERE ri.source_item_id = NEW.source_item_id
    AND ri.id IS DISTINCT FROM NEW.id
    AND rh.company_id = v_company_id
    AND COALESCE(rh.status, '') <> 'cancelled';

  IF NEW.quantity IS NULL OR NEW.quantity <= 0
     OR v_already_returned + NEW.quantity > v_source_quantity THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = format(
        'كمية المرتجع تتجاوز الكمية المتبقية في سطر الشراء. الأصل=%s، المرتجع السابق=%s، المطلوب=%s',
        v_source_quantity, v_already_returned, NEW.quantity
      );
  END IF;

  NEW.cost_per_unit_base := v_cost;
  RETURN NEW;
END;
$$;


