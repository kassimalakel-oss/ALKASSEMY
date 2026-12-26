CREATE OR REPLACE FUNCTION private.upsert_invoice_payment_projection_v1(
  p_operation_id uuid,p_payload jsonb,p_kind text,p_voucher_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','auth','extensions','storage','private','pg_temp'
SET row_security = off
AS $payment_projection$
DECLARE
  v_header jsonb := p_payload->'header';
  v_company_id uuid; v_branch_id uuid; v_party_id uuid;
  v_source_type text; v_source_id uuid; v_number text; v_date date;
  v_amount numeric; v_currency text; v_rate numeric; v_method text;
  v_customer_id uuid; v_supplier_id uuid; v_account_id uuid;
  v_reference text; v_bank_name text; v_notes text; v_created_by uuid;
  v_period_id uuid; v_cash_box_id uuid; v_cost_center_id uuid;
  v_journal_id uuid; v_status text; v_payment public.payments%rowtype;
BEGIN
  IF p_operation_id IS NULL OR p_voucher_id IS NULL OR p_kind NOT IN ('receipt','payment')
     OR jsonb_typeof(v_header)<>'object'
     OR NULLIF(v_header->>'created_by','')::uuid IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='هوية أو بيانات إسقاط الدفعة غير صالحة';
  END IF;
  IF p_kind='receipt' THEN
    SELECT company_id,branch_id,party_id,source_document_type,source_document_id,
      voucher_number,date,amount,currency,exchange_rate,payment_method,
      customer_id,NULL::uuid,account_id,reference_number,bank_name,notes,
      created_by,period_id,cash_box_id,cost_center_id,journal_entry_id,status
    INTO v_company_id,v_branch_id,v_party_id,v_source_type,v_source_id,
      v_number,v_date,v_amount,v_currency,v_rate,v_method,
      v_customer_id,v_supplier_id,v_account_id,v_reference,v_bank_name,v_notes,
      v_created_by,v_period_id,v_cash_box_id,v_cost_center_id,v_journal_id,v_status
    FROM public.receipt_vouchers WHERE id=p_voucher_id FOR UPDATE;
  ELSE
    SELECT company_id,branch_id,party_id,source_document_type,source_document_id,
      voucher_number,date,amount,currency,exchange_rate,payment_method,
      NULL::uuid,supplier_id,account_id,reference_number,bank_name,notes,
      created_by,period_id,cash_box_id,cost_center_id,journal_entry_id,status
    INTO v_company_id,v_branch_id,v_party_id,v_source_type,v_source_id,
      v_number,v_date,v_amount,v_currency,v_rate,v_method,
      v_customer_id,v_supplier_id,v_account_id,v_reference,v_bank_name,v_notes,
      v_created_by,v_period_id,v_cash_box_id,v_cost_center_id,v_journal_id,v_status
    FROM public.payment_vouchers WHERE id=p_voucher_id FOR UPDATE;
  END IF;
  IF NOT FOUND OR v_status IS DISTINCT FROM 'posted' OR v_journal_id IS NULL
    OR v_source_id IS NULL OR v_source_type NOT IN ('sales_invoice','purchase_invoice')
    OR v_company_id IS DISTINCT FROM NULLIF(v_header->>'company_id','')::uuid
    OR v_branch_id IS DISTINCT FROM NULLIF(v_header->>'branch_id','')::uuid
    OR v_party_id IS DISTINCT FROM NULLIF(v_header->>'party_id','')::uuid
    OR v_source_id IS DISTINCT FROM NULLIF(v_header->>'source_document_id','')::uuid
    OR v_source_type IS DISTINCT FROM NULLIF(v_header->>'source_document_type','')
    OR (p_kind='receipt' AND v_source_type<>'sales_invoice')
    OR (p_kind='payment' AND v_source_type<>'purchase_invoice') THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='السند المرحّل لا يطابق دفعة الفاتورة المطلوبة';
  END IF;
  INSERT INTO public.payments(
    company_id,payment_number,date,payment_date,amount,payment_type,payment_method,
    customer_id,supplier_id,invoice_id,purchase_id,account_id,reference,notes,
    created_by,bank_name,reference_number,party_id,period_id,currency_code,exchange_rate,
    original_amount,original_currency_code,cash_box_id,cost_center_id,branch_id,
    operation_id,voucher_kind,receipt_voucher_id,payment_voucher_id,journal_entry_id
  ) VALUES (
    v_company_id,v_number,v_date,v_date,v_amount,p_kind,v_method,
    v_customer_id,v_supplier_id,
    CASE WHEN p_kind='receipt' THEN v_source_id END,
    CASE WHEN p_kind='payment' THEN v_source_id END,
    v_account_id,v_reference,v_notes,v_created_by,v_bank_name,v_reference,
    v_party_id,v_period_id,v_currency,v_rate,
    COALESCE(NULLIF(v_header->>'original_amount','')::numeric,v_amount),
    COALESCE(NULLIF(v_header->>'original_currency_code',''),v_currency),
    v_cash_box_id,v_cost_center_id,v_branch_id,p_operation_id,p_kind,
    CASE WHEN p_kind='receipt' THEN p_voucher_id END,
    CASE WHEN p_kind='payment' THEN p_voucher_id END,v_journal_id
  ) ON CONFLICT (operation_id) DO NOTHING RETURNING * INTO v_payment;
  IF NOT FOUND THEN
    SELECT * INTO v_payment FROM public.payments WHERE operation_id=p_operation_id FOR UPDATE;
  END IF;
  IF NOT FOUND OR v_payment.voucher_kind IS DISTINCT FROM p_kind
    OR (p_kind='receipt' AND v_payment.receipt_voucher_id IS DISTINCT FROM p_voucher_id)
    OR (p_kind='payment' AND v_payment.payment_voucher_id IS DISTINCT FROM p_voucher_id) THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تعارض في إسقاط الدفعة المرتبط بعملية الترحيل';
  END IF;
  RETURN to_jsonb(v_payment);
END;
$payment_projection$;

REVOKE ALL ON FUNCTION private.upsert_invoice_payment_projection_v1(uuid,jsonb,text,uuid)
FROM PUBLIC,anon,authenticated;

ALTER TABLE public.payments
  ADD COLUMN IF NOT EXISTS operation_id uuid,
  ADD COLUMN IF NOT EXISTS voucher_kind text,
  ADD COLUMN IF NOT EXISTS receipt_voucher_id uuid,
  ADD COLUMN IF NOT EXISTS payment_voucher_id uuid,
  ADD COLUMN IF NOT EXISTS journal_entry_id uuid;

DO $payment_projection_constraints$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.payments'::regclass AND conname='payments_voucher_kind_check') THEN
    ALTER TABLE public.payments ADD CONSTRAINT payments_voucher_kind_check CHECK (voucher_kind IS NULL OR voucher_kind IN ('receipt','payment'));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.payments'::regclass AND conname='payments_voucher_link_consistency_check') THEN
    ALTER TABLE public.payments ADD CONSTRAINT payments_voucher_link_consistency_check CHECK (
      (voucher_kind IS NULL AND receipt_voucher_id IS NULL AND payment_voucher_id IS NULL)
      OR (voucher_kind='receipt' AND receipt_voucher_id IS NOT NULL AND payment_voucher_id IS NULL)
      OR (voucher_kind='payment' AND payment_voucher_id IS NOT NULL AND receipt_voucher_id IS NULL)
    );
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.payments'::regclass AND conname='payments_receipt_voucher_id_fkey') THEN
    ALTER TABLE public.payments ADD CONSTRAINT payments_receipt_voucher_id_fkey FOREIGN KEY (receipt_voucher_id) REFERENCES public.receipt_vouchers(id) ON DELETE RESTRICT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.payments'::regclass AND conname='payments_payment_voucher_id_fkey') THEN
    ALTER TABLE public.payments ADD CONSTRAINT payments_payment_voucher_id_fkey FOREIGN KEY (payment_voucher_id) REFERENCES public.payment_vouchers(id) ON DELETE RESTRICT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.payments'::regclass AND conname='payments_journal_entry_id_fkey') THEN
    ALTER TABLE public.payments ADD CONSTRAINT payments_journal_entry_id_fkey FOREIGN KEY (journal_entry_id) REFERENCES public.journal_entries(id) ON DELETE RESTRICT;
  END IF;
END;
$payment_projection_constraints$;

CREATE UNIQUE INDEX IF NOT EXISTS payments_operation_id_uidx ON public.payments(operation_id);
CREATE UNIQUE INDEX IF NOT EXISTS payments_receipt_voucher_id_uidx ON public.payments(receipt_voucher_id) WHERE receipt_voucher_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS payments_payment_voucher_id_uidx ON public.payments(payment_voucher_id) WHERE payment_voucher_id IS NOT NULL;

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
  v_currency := COALESCE(NULLIF(v_header->>'currency',''),'YER');
  v_rate := COALESCE(NULLIF(v_header->>'exchange_rate','')::numeric,1);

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
  v_rate := COALESCE(NULLIF(v_header->>'exchange_rate','')::numeric,1);
  v_currency := COALESCE(NULLIF(v_header->>'currency',''),'YER');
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


CREATE OR REPLACE FUNCTION public.post_voucher_header_core_v1(p_voucher_kind text, p_voucher_id uuid, p_actor uuid, p_override_cash_box_id uuid DEFAULT NULL::uuid, p_override_period_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
AS $function$
DECLARE
  v_company_id uuid;
  v_branch_id uuid;
  v_period_id uuid;
  v_cash_box_id uuid;
  v_cost_center_id uuid;
  v_party_id uuid;
  v_account_id uuid;
  v_journal_id uuid;
  v_existing_journal_id uuid;
  v_party_tx_count integer;
  v_party_tx_valid boolean;
  v_voucher_number text;
  v_party_name text;
  v_party_type text;
  v_currency text;
  v_base_currency text;
  v_payment_method text;
  v_status text;
  v_amount numeric;
  v_rate numeric;
  v_base_amount numeric;
  v_box_balance numeric;
  v_date date;
  v_description text;
  v_cash_account uuid;
  v_counter_account uuid;
  v_bank_account uuid;
  v_journal_result jsonb;
  v_details jsonb;
  v_profile record;
  v_period record;
  v_box record;
BEGIN
  IF p_voucher_kind NOT IN ('receipt','payment') OR p_voucher_id IS NULL OR p_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='نوع السند ومعرّفه والمستخدم مطلوبة';
  END IF;

  IF p_voucher_kind='receipt' THEN
    SELECT company_id,branch_id,period_id,cash_box_id,cost_center_id,party_id,
           account_id,voucher_number,party_name,currency,payment_method,status,
           amount,exchange_rate,date,notes,journal_entry_id
      INTO v_company_id,v_branch_id,v_period_id,v_cash_box_id,v_cost_center_id,v_party_id,
           v_account_id,v_voucher_number,v_party_name,v_currency,v_payment_method,v_status,
           v_amount,v_rate,v_date,v_description,v_existing_journal_id
    FROM public.receipt_vouchers WHERE id=p_voucher_id FOR UPDATE;
  ELSE
    SELECT company_id,branch_id,period_id,cash_box_id,cost_center_id,party_id,
           account_id,voucher_number,party_name,currency,payment_method,status,
           amount,exchange_rate,date,notes,journal_entry_id
      INTO v_company_id,v_branch_id,v_period_id,v_cash_box_id,v_cost_center_id,v_party_id,
           v_account_id,v_voucher_number,v_party_name,v_currency,v_payment_method,v_status,
           v_amount,v_rate,v_date,v_description,v_existing_journal_id
    FROM public.payment_vouchers WHERE id=p_voucher_id FOR UPDATE;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='السند غير موجود';
  END IF;
  v_cash_box_id := COALESCE(p_override_cash_box_id,v_cash_box_id);
  v_period_id := COALESCE(p_override_period_id,v_period_id);

  -- Authorize before returning an idempotent "already posted" result.
  SELECT company_id,role,user_type,is_active,default_cash_box_id
    INTO v_profile FROM public.user_profiles WHERE id=p_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='المستخدم غير مخول للعمل على هذه الشركة';
  END IF;
  IF p_actor IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='هوية مرحّل السند لا تطابق جلسة المستخدم';
  END IF;
  IF NOT private.has_company_permission(v_company_id,'payments','approve') THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='صلاحية اعتماد السندات غير ممنوحة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.company_branches b
    WHERE b.id=v_branch_id AND b.company_id=v_company_id AND COALESCE(b.is_active,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='الفرع غير نشط أو لا يتبع الشركة';
  END IF;
  IF NOT private.can_access_branch(v_company_id,v_branch_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='لا يمكن للمستخدم ترحيل سند في هذا الفرع';
  END IF;

  IF v_status='posted' THEN
    IF p_voucher_kind='receipt' THEN
      SELECT journal_entry_id INTO v_journal_id FROM public.receipt_vouchers WHERE id=p_voucher_id;
    ELSE
      SELECT journal_entry_id INTO v_journal_id FROM public.payment_vouchers WHERE id=p_voucher_id;
    END IF;
    IF v_journal_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='السند معلّم كمرحل دون ربط بالقيد المحاسبي';
    END IF;
    RETURN jsonb_build_object('success',true,'voucher_id',p_voucher_id,
      'voucher_number',v_voucher_number,'journal_entry_id',v_journal_id,'duplicate',true);
  END IF;
  IF v_existing_journal_id IS NOT NULL OR EXISTS (
    SELECT 1 FROM public.journal_entries je
    WHERE je.company_id=v_company_id AND je.reference=v_voucher_number
      AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: توجد آثار قيد سابقة لهذا السند؛ يلزم فحصه قبل إعادة الترحيل';
  END IF;
  IF v_status<>'draft' THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: لا يمكن ترحيل سند ليس مسودة';
  END IF;
  IF v_company_id IS NULL OR v_branch_id IS NULL OR v_amount<=0 OR v_rate<=0
     OR v_payment_method NOT IN ('cash','bank','bank_transfer','check','credit_card') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='بيانات السند أو المبلغ أو طريقة الدفع غير صالحة';
  END IF;

  SELECT company_id,role,user_type,is_active,default_cash_box_id
    INTO v_profile FROM public.user_profiles WHERE id=p_actor;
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
  IF NOT private.can_access_branch(v_company_id,v_branch_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='لا يمكن للمستخدم ترحيل سند في هذا الفرع';
  END IF;

  SELECT c.is_active,c.email,c.subscription_status,c.trial_ends_at
    INTO v_period FROM public.companies c WHERE c.id=v_company_id;
  IF NOT FOUND OR COALESCE(v_period.is_active,false)=false THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='الشركة غير موجودة أو غير نشطة';
  END IF;
  IF lower(COALESCE(v_period.email,'')) <> 'alakelalakel341@gmail.com'
     AND NOT EXISTS (
       SELECT 1 FROM public.company_subscriptions cs
       WHERE cs.company_id=v_company_id AND cs.status IN ('active','trial')
         AND (cs.end_date IS NULL OR cs.end_date>current_date)
     )
     AND NOT (v_period.subscription_status='trial' AND v_period.trial_ends_at>current_date) THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='SUBSCRIPTION_EXPIRED: اشتراك الشركة غير صالح';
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
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='FISCAL_PERIOD_CLOSED: الفترة المالية مغلقة أو لا تشمل تاريخ السند';
  END IF;

  IF v_cost_center_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cost_centers cc
    WHERE cc.id=v_cost_center_id AND cc.company_id=v_company_id
      AND COALESCE(cc.is_active,false) AND NOT COALESCE(cc.is_deleted,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='مركز التكلفة غير صالح';
  END IF;

  IF v_payment_method='cash' THEN
    v_cash_box_id := COALESCE(v_cash_box_id,v_profile.default_cash_box_id);
    IF v_cash_box_id IS NULL THEN
      SELECT cb.id INTO v_cash_box_id FROM public.cash_boxes cb
      WHERE cb.company_id=v_company_id AND COALESCE(cb.is_active,false)
        AND NOT COALESCE(cb.is_closed,false) AND NOT COALESCE(cb.is_deleted,false)
      ORDER BY COALESCE(cb.is_default,false) DESC,cb.created_at,id LIMIT 1;
    END IF;
    IF v_cash_box_id IS NOT NULL THEN
      SELECT id,account_id,base_currency_balance INTO v_box FROM public.cash_boxes cb
      WHERE cb.id=v_cash_box_id AND cb.company_id=v_company_id
        AND (cb.branch_id IS NULL OR cb.branch_id=v_branch_id)
        AND COALESCE(cb.is_active,false) AND NOT COALESCE(cb.is_closed,false)
        AND NOT COALESCE(cb.is_deleted,false) FOR UPDATE;
      IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='الصندوق المحدد غير صالح';
      END IF;
      v_cash_account := v_box.account_id;
      v_box_balance := v_box.base_currency_balance;
    END IF;
    IF v_cash_account IS NULL THEN
      SELECT id INTO v_cash_account FROM public.chart_of_accounts
      WHERE company_id=v_company_id AND code='1100'
        AND COALESCE(is_active,false) AND COALESCE(is_postable,false) LIMIT 1;
    END IF;
  ELSE
    v_cash_box_id := NULL;
    SELECT id INTO v_cash_account FROM public.chart_of_accounts
    WHERE company_id=v_company_id AND code='1110'
      AND COALESCE(is_active,false) AND COALESCE(is_postable,false) LIMIT 1;
  END IF;
  IF v_cash_account IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب الصندوق أو البنك غير مهيأ';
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
  v_base_amount := round(v_amount/v_rate,2);
  IF p_voucher_kind='payment' AND v_payment_method='cash'
     AND v_cash_box_id IS NOT NULL AND v_box_balance IS NOT NULL
     AND v_base_amount > v_box_balance THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='INSUFFICIENT_CASH: رصيد الصندوق لا يكفي لترحيل سند الصرف';
  END IF;

  IF v_party_id IS NOT NULL THEN
    SELECT CASE WHEN p.party_type='supplier' OR 'supplier'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
                THEN 'supplier' ELSE 'customer' END
      INTO v_party_type
    FROM public.parties p
    WHERE p.id=v_party_id AND p.company_id=v_company_id AND COALESCE(p.is_active,false);
    IF NOT FOUND THEN
      RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='الطرف غير صالح لهذه الشركة';
    END IF;
    IF p_voucher_kind='receipt' THEN
      SELECT id INTO v_counter_account FROM public.chart_of_accounts
      WHERE company_id=v_company_id AND code=CASE WHEN v_party_type='supplier' THEN '2100' ELSE '1300' END
        AND COALESCE(is_active,false) AND COALESCE(is_postable,false) LIMIT 1;
    ELSE
      SELECT id INTO v_counter_account FROM public.chart_of_accounts
      WHERE company_id=v_company_id AND code=CASE WHEN v_party_type='supplier' THEN '2100' ELSE '1300' END
        AND COALESCE(is_active,false) AND COALESCE(is_postable,false) LIMIT 1;
    END IF;
  ELSE
    v_party_type := NULL;
    v_counter_account := v_account_id;
  END IF;
  IF v_counter_account IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.chart_of_accounts a
    WHERE a.id=v_counter_account AND a.company_id=v_company_id
      AND COALESCE(a.is_active,false) AND COALESCE(a.is_postable,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='الحساب المقابل للسند غير مهيأ أو غير صالح';
  END IF;

  IF p_voucher_kind='receipt' THEN
    v_details := jsonb_build_array(
      jsonb_build_object('account_id',v_cash_account,'debit',v_base_amount,'credit',0,
        'description','قبض نقدي/بنكي - '||v_voucher_number,
        'cash_box_id',CASE WHEN v_payment_method='cash' THEN v_cash_box_id::text ELSE NULL END,
        'currency_code',v_base_currency,'exchange_rate',1),
      jsonb_build_object('account_id',v_counter_account,'debit',0,'credit',v_base_amount,
        'description','سند قبض - '||v_voucher_number,
        'party_id',v_party_id::text,'party_type',v_party_type,
        'currency_code',v_base_currency,'exchange_rate',1)
    );
  ELSE
    v_details := jsonb_build_array(
      jsonb_build_object('account_id',v_counter_account,'debit',v_base_amount,'credit',0,
        'description','سند صرف - '||v_voucher_number,
        'party_id',v_party_id::text,'party_type',v_party_type,
        'currency_code',v_base_currency,'exchange_rate',1),
      jsonb_build_object('account_id',v_cash_account,'debit',0,'credit',v_base_amount,
        'description','صرف نقدي/بنكي - '||v_voucher_number,
        'cash_box_id',CASE WHEN v_payment_method='cash' THEN v_cash_box_id::text ELSE NULL END,
        'currency_code',v_base_currency,'exchange_rate',1)
    );
  END IF;

  v_journal_result := public.post_journal_entry_v3(
    v_company_id,v_period_id,v_date,
    COALESCE(v_description,CASE WHEN p_voucher_kind='receipt' THEN 'سند قبض ' ELSE 'سند صرف ' END||v_voucher_number),
    v_voucher_number,p_actor,'MANUAL',v_details,v_base_currency,1,
    CASE WHEN v_payment_method='cash' THEN v_cash_box_id ELSE NULL END,
    v_cost_center_id,v_branch_id,v_party_id,
    'voucher-post:'||p_voucher_kind||':'||p_voucher_id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل إنشاء القيد المحاسبي للسند';
  END IF;
  v_journal_id := (v_journal_result->>'entry_id')::uuid;

  IF v_party_id IS NOT NULL THEN
    SELECT count(*),
      COALESCE(bool_and(
        pt.party_id=v_party_id AND pt.company_id=v_company_id
        AND pt.reference_number=v_voucher_number AND pt.amount=v_base_amount
        AND pt.type=CASE WHEN p_voucher_kind='receipt' THEN 'credit' ELSE 'debit' END
        AND COALESCE(pt.is_posted,false)
      ),false)
    INTO v_party_tx_count,v_party_tx_valid
    FROM public.party_transactions pt
    WHERE pt.reference_id=p_voucher_id
      AND pt.reference_type=p_voucher_kind||'_voucher';
    IF v_party_tx_count=0 THEN
      INSERT INTO public.party_transactions(
        party_id,reference_id,reference_type,reference_number,amount,type,
        transaction_date,description,is_posted,posted_at,posted_by,
        company_id,created_at,updated_at
      ) VALUES (
        v_party_id,p_voucher_id,p_voucher_kind||'_voucher',v_voucher_number,v_base_amount,
        CASE WHEN p_voucher_kind='receipt' THEN 'credit' ELSE 'debit' END,
        v_date,COALESCE(v_description,'سند '||v_voucher_number),true,now(),p_actor,
        v_company_id,now(),now()
      );
    ELSIF v_party_tx_count<>1 OR NOT v_party_tx_valid THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: توجد حركة طرف سابقة غير متطابقة لهذا السند';
    END IF;
  END IF;

  IF p_voucher_kind='receipt' THEN
    UPDATE public.receipt_vouchers SET status='posted',journal_entry_id=v_journal_id,
      cash_box_id=CASE WHEN v_payment_method='cash' THEN v_cash_box_id ELSE NULL END,
      period_id=v_period_id,updated_at=now()
    WHERE id=p_voucher_id AND company_id=v_company_id AND status='draft';
  ELSE
    UPDATE public.payment_vouchers SET status='posted',journal_entry_id=v_journal_id,
      cash_box_id=CASE WHEN v_payment_method='cash' THEN v_cash_box_id ELSE NULL END,
      period_id=v_period_id,updated_at=now()
    WHERE id=p_voucher_id AND company_id=v_company_id AND status='draft';
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='تغيرت حالة السند أثناء الترحيل؛ أعد المحاولة';
  END IF;

  RETURN jsonb_build_object('success',true,'voucher_id',p_voucher_id,
    'voucher_number',v_voucher_number,'journal_entry_id',v_journal_id,'duplicate',false);
END;
$function$;


CREATE OR REPLACE FUNCTION public.cancel_invoice_payment_v1(p_voucher_kind text, p_voucher_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_profile record;
  v_source_type text;
  v_source_id uuid;
  v_company_id uuid;
  v_branch_id uuid;
  v_party_id uuid;
  v_amount numeric;
  v_status text;
  v_cancel_operation_id uuid;
  v_total numeric;
  v_paid numeric;
  v_remaining numeric;
  v_result jsonb;
BEGIN
  IF p_voucher_kind='receipt' THEN
    SELECT source_document_type,source_document_id,company_id,party_id,amount,status,
           cancellation_operation_id,branch_id
      INTO v_source_type,v_source_id,v_company_id,v_party_id,v_amount,v_status,v_cancel_operation_id,v_branch_id
    FROM public.receipt_vouchers WHERE id=p_voucher_id;
  ELSIF p_voucher_kind='payment' THEN
    SELECT source_document_type,source_document_id,company_id,party_id,amount,status,
           cancellation_operation_id,branch_id
      INTO v_source_type,v_source_id,v_company_id,v_party_id,v_amount,v_status,v_cancel_operation_id,v_branch_id
    FROM public.payment_vouchers WHERE id=p_voucher_id;
  ELSE
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='نوع السند غير صالح';
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='السند غير موجود';
  END IF;
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب تسجيل الدخول لإلغاء دفعة الفاتورة';
  END IF;
  SELECT company_id,role,user_type,is_active INTO v_profile
  FROM public.user_profiles WHERE id=v_actor;
  IF NOT FOUND OR NOT COALESCE(v_profile.is_active,false)
     OR v_profile.company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='المستخدم غير مخول لإلغاء دفعة هذه الشركة';
  END IF;
  IF NOT private.can_access_branch(v_company_id,v_branch_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='لا يمكن للمستخدم العمل على فرع السند';
  END IF;
  IF v_source_id IS NULL THEN
    -- Keep the same app-facing cancellation RPC for both standalone and
    -- invoice-linked vouchers; the core performs its own permission checks.
    v_result := public.cancel_voucher_v1(p_voucher_kind,p_voucher_id,p_reason);
    IF COALESCE((v_result->>'success')::boolean,false) THEN
      UPDATE public.payment_transactions SET status='reversed',updated_at=now()
      WHERE payment_id IN (
        SELECT id FROM public.payments
        WHERE (p_voucher_kind='receipt' AND receipt_voucher_id=p_voucher_id)
           OR (p_voucher_kind='payment' AND payment_voucher_id=p_voucher_id)
      );
      DELETE FROM public.payments
      WHERE (p_voucher_kind='receipt' AND receipt_voucher_id=p_voucher_id)
         OR (p_voucher_kind='payment' AND payment_voucher_id=p_voucher_id);
    END IF;
    RETURN v_result;
  END IF;
  IF (p_voucher_kind='receipt' AND v_source_type<>'sales_invoice')
     OR (p_voucher_kind='payment' AND v_source_type<>'purchase_invoice') THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='نوع الفاتورة لا يطابق نوع السند';
  END IF;

  -- Lock the invoice before the voucher, matching the creation lock order.
  IF v_source_type='sales_invoice' THEN
    SELECT total_amount,paid_amount,remaining_amount INTO v_total,v_paid,v_remaining
    FROM public.sales_invoices WHERE id=v_source_id AND company_id=v_company_id FOR UPDATE;
  ELSE
    SELECT total_amount,paid_amount,remaining_amount INTO v_total,v_paid,v_remaining
    FROM public.purchases WHERE id=v_source_id AND company_id=v_company_id FOR UPDATE;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='الفاتورة المرتبطة بالسند غير موجودة';
  END IF;

  -- The underlying cancellation RPC performs authorization before idempotent replay.
  v_result := public.cancel_voucher_v1(p_voucher_kind,p_voucher_id,p_reason);
  IF COALESCE((v_result->>'success')::boolean,false)=false THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='تعذر عكس سند الدفعة';
  END IF;
  IF COALESCE((v_result->>'duplicate')::boolean,false)=false THEN
    v_paid := round(COALESCE(v_paid,0)-v_amount,2);
    IF v_paid < -0.009 THEN
      RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='مبلغ السند أكبر من المدفوع المسجل على الفاتورة';
    END IF;
    v_paid := GREATEST(v_paid,0);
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
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: تعذر تحديث رصيد الفاتورة بعد عكس السند';
    END IF;
  END IF;
  UPDATE public.payment_transactions SET status='reversed',updated_at=now()
  WHERE payment_id IN (
    SELECT id FROM public.payments
    WHERE (p_voucher_kind='receipt' AND receipt_voucher_id=p_voucher_id)
       OR (p_voucher_kind='payment' AND payment_voucher_id=p_voucher_id)
  );
  DELETE FROM public.payments
  WHERE (p_voucher_kind='receipt' AND receipt_voucher_id=p_voucher_id)
     OR (p_voucher_kind='payment' AND payment_voucher_id=p_voucher_id);
  RETURN v_result || jsonb_build_object(
    'source_document_type',v_source_type,
    'source_document_id',v_source_id,
    'invoice_balance_updated',true,
    'payment_projection_removed',true
  );
END;
$function$;


CREATE OR REPLACE FUNCTION public.post_journal_entry_v3(p_company_id uuid, p_period_id uuid, p_date date, p_description text, p_reference text, p_created_by uuid, p_entry_type text, p_details jsonb, p_currency_code text DEFAULT 'YER'::text, p_exchange_rate numeric DEFAULT 1.0, p_cash_box_id uuid DEFAULT NULL::uuid, p_cost_center_id uuid DEFAULT NULL::uuid, p_branch_id uuid DEFAULT NULL::uuid, p_party_id uuid DEFAULT NULL::uuid, p_idempotency_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
AS $function$
DECLARE
  v_actor_id uuid;
  v_profile record;
  v_existing_id uuid;
  v_existing_company_id uuid;
  v_existing_number integer;
  v_period_id uuid;
  v_period_count integer;
BEGIN
  v_actor_id := auth.uid();
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول لترحيل القيد';
  END IF;

  IF p_idempotency_key IS NULL OR btrim(p_idempotency_key) = '' THEN
    RAISE EXCEPTION 'idempotency_key مطلوب';
  END IF;

  IF p_date IS NULL THEN
    RAISE EXCEPTION 'تاريخ القيد مطلوب';
  END IF;

  SELECT company_id, role, user_type, is_active
    INTO v_profile
  FROM public.user_profiles
  WHERE id = v_actor_id;

  IF NOT FOUND OR COALESCE(v_profile.is_active, false) = false
     OR v_profile.company_id IS DISTINCT FROM p_company_id THEN
    RAISE EXCEPTION 'المستخدم غير مخول للعمل على هذه الشركة';
  END IF;

  IF p_created_by IS NOT NULL AND p_created_by <> v_actor_id THEN
    RAISE EXCEPTION 'هوية منشئ القيد لا تطابق المستخدم الحالي';
  END IF;

  IF p_branch_id IS NOT NULL AND NOT private.can_access_branch(p_company_id,p_branch_id) THEN
    RAISE EXCEPTION 'ليس للمستخدم صلاحية الترحيل في هذا الفرع';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('journal-v3:' || p_idempotency_key, 0)
  );

  SELECT id, company_id, entry_number
    INTO v_existing_id, v_existing_company_id, v_existing_number
  FROM public.journal_entries
  WHERE idempotency_key = p_idempotency_key
  LIMIT 1;

  IF v_existing_id IS NOT NULL THEN
    IF v_existing_company_id IS DISTINCT FROM p_company_id THEN
      RAISE EXCEPTION 'تم استخدام مفتاح العملية لشركة أخرى';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.journal_entries
      WHERE id = v_existing_id AND is_deleted = true
    ) THEN
      RAISE EXCEPTION 'مفتاح العملية مرتبط بقيد محذوف ولا يمكن إعادة استخدامه';
    END IF;

    RETURN jsonb_build_object(
      'success', true,
      'entry_id', v_existing_id,
      'entry_number', v_existing_number,
      'duplicate', true
    );
  END IF;

  -- A caller may omit the period, but it may never post without one.
  -- Resolve only a single active, non-deleted, open period for this company/date.
  IF p_period_id IS NULL THEN
    SELECT count(*), (array_agg(fp.id ORDER BY fp.start_date DESC))[1]
      INTO v_period_count, v_period_id
    FROM public.fiscal_periods fp
    WHERE fp.company_id = p_company_id
      AND COALESCE(fp.is_active, false) = true
      AND COALESCE(fp.is_closed, false) = false
      AND fp.deleted_at IS NULL
      AND fp.start_date <= p_date
      AND fp.end_date >= p_date;

    IF v_period_count <> 1 OR v_period_id IS NULL THEN
      RAISE EXCEPTION 'لا توجد فترة مالية مفتوحة وحيدة تغطي تاريخ القيد في الشركة المحددة';
    END IF;
  ELSE
    SELECT fp.id
      INTO v_period_id
    FROM public.fiscal_periods fp
    WHERE fp.id = p_period_id
      AND fp.company_id = p_company_id
      AND COALESCE(fp.is_active, false) = true
      AND COALESCE(fp.is_closed, false) = false
      AND fp.deleted_at IS NULL
      AND fp.start_date <= p_date
      AND fp.end_date >= p_date;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'الفترة المالية لا تتبع الشركة أو لا تغطي تاريخ القيد أو أنها مغلقة';
    END IF;
  END IF;

  RETURN public.post_journal_entry_v2(
    p_company_id,
    v_period_id,
    p_date,
    p_description,
    p_reference,
    v_actor_id,
    p_entry_type,
    p_details,
    p_currency_code,
    p_exchange_rate,
    p_cash_box_id,
    p_cost_center_id,
    p_branch_id,
    p_party_id,
    p_idempotency_key
  );
END;
$function$;

-- Keep internal SECURITY DEFINER helpers private. Only the two app-facing
-- payment RPCs are executable by authenticated sessions; anon and PUBLIC
-- must never inherit EXECUTE on these privileged functions.
REVOKE ALL ON FUNCTION public.sync_invoice_payment_create_v1(uuid,jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sync_invoice_payment_create_v1(uuid,jsonb)
  TO authenticated;

REVOKE ALL ON FUNCTION public.sync_voucher_create_core_v1(uuid,jsonb,text)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid)
  FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.cancel_invoice_payment_v1(text,uuid,text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_invoice_payment_v1(text,uuid,text)
  TO authenticated;

REVOKE ALL ON FUNCTION public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)
  FROM PUBLIC, anon, authenticated;
