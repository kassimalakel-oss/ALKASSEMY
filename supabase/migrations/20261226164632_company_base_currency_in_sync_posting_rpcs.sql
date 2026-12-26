CREATE OR REPLACE FUNCTION public.sync_invoice_payment_create_v1(p_operation_id uuid, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_header jsonb;
  v_kind text;
  v_source_type text;
  v_source_id uuid;
  v_company_id uuid;
  v_branch_id uuid;
  v_party_id uuid;
  v_amount numeric;
  v_currency text;
  v_rate numeric;
  v_paid numeric;
  v_remaining numeric;
  v_total numeric;
  v_invoice_currency text;
  v_invoice_rate numeric;
  v_invoice_party uuid;
  v_invoice_company uuid;
  v_invoice_branch uuid;
  v_invoice_status text;
  v_is_posted boolean;
  v_result jsonb;
  v_payment jsonb;
  v_voucher_id uuid;
  v_voucher_source_type text;
  v_voucher_source_id uuid;
  v_existing record;
  v_profile record;
BEGIN
  IF v_actor IS NULL OR p_operation_id IS NULL
     OR jsonb_typeof(p_payload) <> 'object'
     OR jsonb_typeof(p_payload->'header') <> 'object' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='بيانات دفعة الفاتورة غير صالحة أو المستخدم غير مسجل';
  END IF;
  v_header := p_payload->'header';
  v_source_type := NULLIF(v_header->>'source_document_type','');
  v_source_id := NULLIF(v_header->>'source_document_id','')::uuid;
  v_kind := CASE v_source_type
    WHEN 'sales_invoice' THEN 'receipt'
    WHEN 'purchase_invoice' THEN 'payment'
    ELSE NULL END;
  v_company_id := NULLIF(v_header->>'company_id','')::uuid;
  v_branch_id := NULLIF(v_header->>'branch_id','')::uuid;
  v_party_id := NULLIF(v_header->>'party_id','')::uuid;
  v_amount := COALESCE(NULLIF(v_header->>'amount','')::numeric,0);
  v_currency := COALESCE(NULLIF(v_header->>'currency',''),
    (SELECT base_currency_code FROM public.company_settings WHERE company_id=v_company_id));
  v_rate := COALESCE(NULLIF(v_header->>'exchange_rate','')::numeric,1);
  IF v_currency IS NULL OR btrim(v_currency)='' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Company base currency is not configured';
  END IF;
  IF upper(v_currency) = upper((SELECT base_currency_code FROM public.company_settings WHERE company_id=v_company_id)) THEN
    v_rate := 1;
  ELSIF v_rate = 1 THEN
    v_rate := private.resolve_company_exchange_rate(
      v_company_id,
      (SELECT base_currency_code FROM public.company_settings WHERE company_id=v_company_id),
      v_currency,
      (COALESCE(NULLIF(v_header->>'date','')::date,CURRENT_DATE)::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC',
      'SPOT'
    );
  END IF;

  IF v_kind IS NULL OR v_source_id IS NULL OR v_company_id IS NULL
     OR v_branch_id IS NULL OR v_party_id IS NULL
     OR v_amount <= 0 OR v_rate <= 0
     OR NULLIF(v_header->>'created_by','')::uuid IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='مرجع الفاتورة أو مبلغ الدفعة أو هوية المستخدم غير صالحة';
  END IF;
  IF COALESCE(v_header->>'payment_method','cash') NOT IN ('cash','bank','bank_transfer','check','credit_card') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='طريقة دفع الفاتورة غير مدعومة';
  END IF;

  SELECT company_id,role,user_type,is_active INTO v_profile
  FROM public.user_profiles WHERE id=v_actor;
  IF NOT FOUND OR NOT COALESCE(v_profile.is_active,false)
     OR v_profile.company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='المستخدم غير مخول لتسجيل دفعة لهذه الشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.company_branches b
    WHERE b.id=v_branch_id AND b.company_id=v_company_id AND COALESCE(b.is_active,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='فرع الفاتورة غير نشط أو لا يتبع الشركة';
  END IF;
  IF NOT private.has_company_permission(v_company_id,'payments','create') THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='صلاحية إنشاء الدفعات غير ممنوحة';
  END IF;
  IF NOT private.can_access_branch(v_company_id,v_branch_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='لا يمكن للمستخدم العمل على فرع الفاتورة';
  END IF;

  -- Serialize all installments against the invoice row before creating any ledger effect.
  IF v_source_type='sales_invoice' THEN
    SELECT company_id,branch_id,party_id,total_amount,paid_amount,remaining_amount,
           currency,exchange_rate,status,is_posted
      INTO v_invoice_company,v_invoice_branch,v_invoice_party,v_total,v_paid,v_remaining,
           v_invoice_currency,v_invoice_rate,v_invoice_status,v_is_posted
    FROM public.sales_invoices WHERE id=v_source_id FOR UPDATE;
  ELSE
    SELECT company_id,branch_id,party_id,total_amount,paid_amount,remaining_amount,
           currency,exchange_rate,status,is_posted
      INTO v_invoice_company,v_invoice_branch,v_invoice_party,v_total,v_paid,v_remaining,
           v_invoice_currency,v_invoice_rate,v_invoice_status,v_is_posted
    FROM public.purchases WHERE id=v_source_id FOR UPDATE;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='الفاتورة المرتبطة بالدفعة غير موجودة';
  END IF;
  v_paid := COALESCE(v_paid,0);
  v_remaining := COALESCE(v_remaining,v_total-v_paid);
  IF v_invoice_company IS DISTINCT FROM v_company_id
     OR v_invoice_branch IS DISTINCT FROM v_branch_id
     OR v_invoice_party IS DISTINCT FROM v_party_id
     OR v_invoice_currency IS DISTINCT FROM v_currency
     OR abs(COALESCE(v_invoice_rate,1)-v_rate)>0.000001
     OR COALESCE(v_is_posted,false)=false
     OR v_invoice_status NOT IN ('confirmed','completed','posted') THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='الفاتورة غير مرحلة أو بيانات الطرف/الفرع/العملة لا تطابق السند';
  END IF;
  -- Preserve idempotency even when the first request paid the invoice in full.
  -- Validate the operation identity before checking the now-reduced invoice balance.
  SELECT * INTO v_existing FROM public.offline_operation_inbox
  WHERE operation_id=p_operation_id FOR UPDATE;
  IF FOUND THEN
    IF v_existing.operation_type IS DISTINCT FROM v_kind||'_voucher.create'
       OR v_existing.payload_hash IS DISTINCT FROM md5(p_payload::text)
       OR v_existing.company_id IS DISTINCT FROM v_company_id
       OR v_existing.created_by IS DISTINCT FROM v_actor THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: معرّف دفعة الفاتورة مستخدم ببيانات مختلفة';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      v_result := public.sync_voucher_create_core_v1(p_operation_id,p_payload,v_kind);
      v_voucher_id := NULLIF(v_result->>'voucher_id','')::uuid;
      IF COALESCE((v_result->>'duplicate')::boolean,false)=false OR v_voucher_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: تعذر استعادة نتيجة دفعة الفاتورة المكررة';
      END IF;
      IF v_kind='receipt' THEN
        SELECT source_document_type,source_document_id INTO v_voucher_source_type,v_voucher_source_id
        FROM public.receipt_vouchers WHERE id=v_voucher_id;
      ELSE
        SELECT source_document_type,source_document_id INTO v_voucher_source_type,v_voucher_source_id
        FROM public.payment_vouchers WHERE id=v_voucher_id;
      END IF;
      IF v_voucher_source_type IS DISTINCT FROM v_source_type
         OR v_voucher_source_id IS DISTINCT FROM v_source_id THEN
        RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: عملية الدفعة مرتبطة بفاتورة أخرى';
      END IF;
      v_payment := private.upsert_invoice_payment_projection_v1(
        p_operation_id,p_payload,v_kind,v_voucher_id
      );
      RETURN v_result || jsonb_build_object(
        'source_document_type',v_source_type,
        'source_document_id',v_source_id,
        'invoice_balance_updated',true,
        'invoice_payment_status',CASE WHEN v_remaining<=0.009 THEN 'paid' WHEN v_paid>0 THEN 'partial' ELSE 'unpaid' END,
        'payment',v_payment
      );
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='عملية دفعة الفاتورة قيد المعالجة؛ أعد المحاولة';
  END IF;

  IF v_remaining <= 0.009 OR v_amount > v_remaining + 0.009 THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='مبلغ الدفعة يتجاوز الرصيد المتبقي للفاتورة';
  END IF;

  -- The shared voucher core creates the voucher, journal, cash movement and
  -- party transaction under the same PostgreSQL transaction.
  v_result := public.sync_voucher_create_core_v1(p_operation_id,p_payload,v_kind);
  v_voucher_id := NULLIF(v_result->>'voucher_id','')::uuid;
  IF COALESCE((v_result->>'success')::boolean,false)=false OR v_voucher_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='تعذر إنشاء سند الدفعة المرتبط بالفاتورة';
  END IF;

  IF v_kind='receipt' THEN
    SELECT source_document_type,source_document_id INTO v_voucher_source_type,v_voucher_source_id
    FROM public.receipt_vouchers WHERE id=v_voucher_id FOR UPDATE;
    IF v_voucher_source_id IS NOT NULL AND
       (v_voucher_source_type IS DISTINCT FROM v_source_type OR v_voucher_source_id IS DISTINCT FROM v_source_id) THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: سند القبض مرتبط بفاتورة أخرى';
    END IF;
    UPDATE public.receipt_vouchers
    SET source_document_type=v_source_type,source_document_id=v_source_id,updated_at=now()
    WHERE id=v_voucher_id;
  ELSE
    SELECT source_document_type,source_document_id INTO v_voucher_source_type,v_voucher_source_id
    FROM public.payment_vouchers WHERE id=v_voucher_id FOR UPDATE;
    IF v_voucher_source_id IS NOT NULL AND
       (v_voucher_source_type IS DISTINCT FROM v_source_type OR v_voucher_source_id IS DISTINCT FROM v_source_id) THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: سند الصرف مرتبط بفاتورة أخرى';
    END IF;
    UPDATE public.payment_vouchers
    SET source_document_type=v_source_type,source_document_id=v_source_id,updated_at=now()
    WHERE id=v_voucher_id;
  END IF;

  -- A replay has already committed both the voucher and this balance update.
  IF COALESCE((v_result->>'duplicate')::boolean,false)=false THEN
    v_paid := round(v_paid+v_amount,2);
    v_remaining := round(GREATEST(v_total-v_paid,0),2);
    IF v_source_type='sales_invoice' THEN
      UPDATE public.sales_invoices
      SET paid_amount=v_paid,remaining_amount=v_remaining,
          payment_status=CASE WHEN v_remaining<=0.009 THEN 'paid'
                              WHEN v_paid>0 THEN 'partial' ELSE 'unpaid' END,
          updated_at=now()
      WHERE id=v_source_id AND company_id=v_company_id;
    ELSE
      UPDATE public.purchases
      SET paid_amount=v_paid,remaining_amount=v_remaining,
          payment_status=CASE WHEN v_remaining<=0.009 THEN 'paid'
                              WHEN v_paid>0 THEN 'partial' ELSE 'unpaid' END,
          updated_at=now()
      WHERE id=v_source_id AND company_id=v_company_id;
    END IF;
    IF NOT FOUND THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: تعذر تحديث رصيد الفاتورة بعد ترحيل السند';
    END IF;
  END IF;

  v_payment := private.upsert_invoice_payment_projection_v1(
    p_operation_id,p_payload,v_kind,v_voucher_id
  );
  RETURN v_result || jsonb_build_object(
    'source_document_type',v_source_type,
    'source_document_id',v_source_id,
    'invoice_balance_updated',true,
    'invoice_payment_status',CASE WHEN v_remaining<=0.009 THEN 'paid' WHEN v_paid>0 THEN 'partial' ELSE 'unpaid' END,
    'payment',v_payment
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.sync_voucher_create_core_v1(p_operation_id uuid, p_payload jsonb, p_voucher_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_header jsonb;
  v_company_id uuid;
  v_branch_id uuid;
  v_party_id uuid;
  v_period_id uuid;
  v_cash_box_id uuid;
  v_cost_center_id uuid;
  v_account_id uuid;
  v_date date;
  v_amount numeric;
  v_rate numeric;
  v_currency text;
  v_payment_method text;
  v_party_type text;
  v_legacy_customer_id uuid;
  v_legacy_supplier_id uuid;
  v_party_name text;
  v_prefix text;
  v_next bigint;
  v_number text;
  v_voucher_id uuid;
  v_profile record;
  v_existing record;
  v_result jsonb;
  v_payload_hash text;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب تسجيل الدخول لإنشاء السند';
  END IF;
  IF p_operation_id IS NULL OR p_voucher_kind NOT IN ('receipt','payment')
     OR jsonb_typeof(p_payload)<>'object'
     OR jsonb_typeof(p_payload->'header')<>'object' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='بيانات السند غير صالحة';
  END IF;
  v_header := p_payload->'header';
  v_payload_hash := md5(p_payload::text);
  v_company_id := NULLIF(v_header->>'company_id','')::uuid;
  v_branch_id := NULLIF(v_header->>'branch_id','')::uuid;
  v_party_id := NULLIF(v_header->>'party_id','')::uuid;
  v_period_id := NULLIF(v_header->>'period_id','')::uuid;
  v_cash_box_id := NULLIF(v_header->>'cash_box_id','')::uuid;
  v_cost_center_id := NULLIF(v_header->>'cost_center_id','')::uuid;
  v_account_id := NULLIF(v_header->>'account_id','')::uuid;
  v_date := COALESCE(NULLIF(v_header->>'date','')::date,current_date);
  v_amount := COALESCE(NULLIF(v_header->>'amount','')::numeric,0);
  v_currency := COALESCE(NULLIF(v_header->>'currency',''),
    (SELECT base_currency_code FROM public.company_settings WHERE company_id=v_company_id));
  v_rate := COALESCE(NULLIF(v_header->>'exchange_rate','')::numeric,1);
  IF v_currency IS NULL OR btrim(v_currency)='' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Company base currency is not configured';
  END IF;
  IF upper(v_currency) = upper((SELECT base_currency_code FROM public.company_settings WHERE company_id=v_company_id)) THEN
    v_rate := 1;
  ELSIF v_rate = 1 THEN
    v_rate := private.resolve_company_exchange_rate(
      v_company_id,
      (SELECT base_currency_code FROM public.company_settings WHERE company_id=v_company_id),
      v_currency,
      (COALESCE(NULLIF(v_header->>'date','')::date,CURRENT_DATE)::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC',
      'SPOT'
    );
  END IF;
  v_payment_method := COALESCE(NULLIF(v_header->>'payment_method',''),'cash');
  v_party_name := NULLIF(v_header->>'party_name','');

  IF v_company_id IS NULL OR v_branch_id IS NULL OR v_amount<=0 OR v_rate<=0
     OR v_payment_method NOT IN ('cash','bank','bank_transfer','check','credit_card')
     OR NULLIF(v_header->>'created_by','')::uuid IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='حقول السند أو هوية منشئه غير صالحة';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(
    'voucher-create:'||p_voucher_kind||':'||p_operation_id::text,0));
  SELECT * INTO v_existing FROM public.offline_operation_inbox
  WHERE operation_id=p_operation_id FOR UPDATE;
  IF FOUND THEN
    IF v_existing.operation_type<>p_voucher_kind||'_voucher.create'
       OR v_existing.payload_hash IS DISTINCT FROM v_payload_hash
       OR v_existing.company_id IS DISTINCT FROM v_company_id
       OR v_existing.created_by IS DISTINCT FROM v_actor THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: معرّف عملية السند مستخدم ببيانات مختلفة';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result,'{duplicate}','true'::jsonb,true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='عملية إنشاء السند قيد المعالجة؛ أعد المحاولة';
  END IF;

  SELECT company_id,role,user_type,is_active INTO v_profile
  FROM public.user_profiles WHERE id=v_actor;
  IF NOT FOUND OR NOT COALESCE(v_profile.is_active,false)
     OR v_profile.company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='المستخدم غير مخول لإنشاء سند لهذه الشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.company_branches b WHERE b.id=v_branch_id
      AND b.company_id=v_company_id AND COALESCE(b.is_active,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='الفرع غير نشط أو لا يتبع الشركة';
  END IF;
  IF (p_voucher_kind='receipt' AND NOT private.has_company_permission(v_company_id,'receipt_vouchers','create'))
     OR (p_voucher_kind='payment' AND NOT private.has_company_permission(v_company_id,'payment_vouchers','create')) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='صلاحية إنشاء هذا النوع من السندات غير ممنوحة';
  END IF;
  IF NOT private.can_access_branch(v_company_id,v_branch_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='لا يمكن للمستخدم إنشاء سند في هذا الفرع';
  END IF;

  IF v_party_id IS NOT NULL THEN
    SELECT CASE WHEN p.party_type='supplier' OR 'supplier'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
                THEN 'supplier' ELSE 'customer' END,
           p.customer_id,p.supplier_id
      INTO v_party_type,v_legacy_customer_id,v_legacy_supplier_id
    FROM public.parties p
    WHERE p.id=v_party_id AND p.company_id=v_company_id AND COALESCE(p.is_active,false);
    IF NOT FOUND THEN
      RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='الطرف غير صالح لهذه الشركة';
    END IF;
  ELSE
    v_party_type := NULL;
    IF v_account_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='يجب تحديد حساب مقابل عندما لا يكون السند مرتبطاً بطرف';
    END IF;
  END IF;

  v_prefix := CASE WHEN p_voucher_kind='receipt' THEN 'RC' ELSE 'PV' END;
  PERFORM pg_advisory_xact_lock(hashtextextended(
    'voucher-number:'||p_voucher_kind||':'||v_company_id::text,0));
  IF p_voucher_kind='receipt' THEN
    SELECT COALESCE(max((substring(voucher_number from '^RC-([0-9]+)$'))::bigint),0)+1
      INTO v_next FROM public.receipt_vouchers
      WHERE company_id=v_company_id AND voucher_number ~ '^RC-[0-9]+$';
  ELSE
    SELECT COALESCE(max((substring(voucher_number from '^PV-([0-9]+)$'))::bigint),0)+1
      INTO v_next FROM public.payment_vouchers
      WHERE company_id=v_company_id AND voucher_number ~ '^PV-[0-9]+$';
  END IF;
  v_number := v_prefix||'-'||lpad(v_next::text,4,'0');

  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,created_by
  ) VALUES (
    p_operation_id,v_company_id,p_voucher_kind||'_voucher.create',
    v_payload_hash,'processing',v_actor
  );

  IF p_voucher_kind='receipt' THEN
    INSERT INTO public.receipt_vouchers(
      voucher_number,date,customer_id,customer_name,amount,payment_method,
      reference_number,bank_name,notes,account_id,status,created_by,company_id,
      created_at,updated_at,branch_id,party_id,party_name,currency,exchange_rate,
      cash_box_id,period_id,cost_center_id
    ) VALUES (
      v_number,v_date,
      CASE WHEN v_party_type='customer' THEN v_legacy_customer_id ELSE NULL END,
      CASE WHEN v_party_type='customer' THEN v_party_name ELSE NULL END,
      v_amount,v_payment_method,NULLIF(v_header->>'reference_number',''),
      NULLIF(v_header->>'bank_name',''),NULLIF(v_header->>'notes',''),
      v_account_id,'draft',v_actor,v_company_id,now(),now(),v_branch_id,
      v_party_id,v_party_name,v_currency,v_rate,
      CASE WHEN v_payment_method='cash' THEN v_cash_box_id ELSE NULL END,
      v_period_id,v_cost_center_id
    ) RETURNING id INTO v_voucher_id;
  ELSE
    INSERT INTO public.payment_vouchers(
      voucher_number,date,supplier_id,supplier_name,amount,payment_method,
      reference_number,bank_name,notes,account_id,status,created_by,company_id,
      created_at,updated_at,branch_id,party_id,party_name,currency,exchange_rate,
      cash_box_id,period_id,cost_center_id
    ) VALUES (
      v_number,v_date,
      CASE WHEN v_party_type='supplier' THEN v_legacy_supplier_id ELSE NULL END,
      CASE WHEN v_party_type='supplier' THEN v_party_name ELSE NULL END,
      v_amount,v_payment_method,NULLIF(v_header->>'reference_number',''),
      NULLIF(v_header->>'bank_name',''),NULLIF(v_header->>'notes',''),
      v_account_id,'draft',v_actor,v_company_id,now(),now(),v_branch_id,
      v_party_id,v_party_name,v_currency,v_rate,
      CASE WHEN v_payment_method='cash' THEN v_cash_box_id ELSE NULL END,
      v_period_id,v_cost_center_id
    ) RETURNING id INTO v_voucher_id;
  END IF;

  v_result := public.post_voucher_header_core_v1(p_voucher_kind,v_voucher_id,v_actor);
  v_result := v_result || jsonb_build_object('duplicate',false);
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

    -- Cost is captured by the source-line guard in base currency.
    IF v_product_id IS NOT NULL THEN
      IF v_cost IS NULL OR v_cost < 0 THEN
        RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='التكلفة التاريخية لسطر المرتجع غير صالحة';
      END IF;
      v_inventory_cost := round(v_inventory_cost + (v_quantity * v_cost), 2);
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
        'account_id',v_return_account_id,'debit',0,'credit',round(v_total_base-v_tax_base-v_inventory_cost,2),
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