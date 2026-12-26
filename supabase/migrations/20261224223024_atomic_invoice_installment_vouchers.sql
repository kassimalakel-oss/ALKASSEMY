-- Atomic linkage between invoice installments and receipt/payment vouchers.
-- Invoice balance, voucher journal, cash movement and party ledger commit together.
BEGIN;

ALTER TABLE public.receipt_vouchers
  ADD COLUMN IF NOT EXISTS source_document_type text,
  ADD COLUMN IF NOT EXISTS source_document_id uuid;
ALTER TABLE public.payment_vouchers
  ADD COLUMN IF NOT EXISTS source_document_type text,
  ADD COLUMN IF NOT EXISTS source_document_id uuid;

ALTER TABLE public.receipt_vouchers
  DROP CONSTRAINT IF EXISTS receipt_vouchers_source_document_type_check;
ALTER TABLE public.receipt_vouchers
  ADD CONSTRAINT receipt_vouchers_source_document_type_check
  CHECK (source_document_type IS NULL OR source_document_type = 'sales_invoice');
ALTER TABLE public.payment_vouchers
  DROP CONSTRAINT IF EXISTS payment_vouchers_source_document_type_check;
ALTER TABLE public.payment_vouchers
  ADD CONSTRAINT payment_vouchers_source_document_type_check
  CHECK (source_document_type IS NULL OR source_document_type = 'purchase_invoice');

CREATE INDEX IF NOT EXISTS receipt_vouchers_source_document_idx
  ON public.receipt_vouchers(source_document_type, source_document_id)
  WHERE source_document_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS payment_vouchers_source_document_idx
  ON public.payment_vouchers(source_document_type, source_document_id)
  WHERE source_document_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.sync_invoice_payment_create_v1(
  p_operation_id uuid,
  p_payload jsonb
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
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
  IF lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_company_id AND ub.branch_id=v_branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='ليس للمستخدم صلاحية تسجيل دفعة في هذا الفرع';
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
      RETURN v_result || jsonb_build_object(
        'source_document_type',v_source_type,
        'source_document_id',v_source_id,
        'invoice_balance_updated',true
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

  RETURN v_result || jsonb_build_object(
    'source_document_type',v_source_type,
    'source_document_id',v_source_id,
    'invoice_balance_updated',true
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.cancel_invoice_payment_v1(
  p_voucher_kind text,
  p_voucher_id uuid,
  p_reason text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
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
  IF lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_company_id AND ub.branch_id=v_branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='ليس للمستخدم صلاحية العمل على فرع الفاتورة';
  END IF;
  IF v_source_id IS NULL THEN
    -- Keep the same app-facing cancellation RPC for both standalone and
    -- invoice-linked vouchers; the core performs its own permission checks.
    RETURN public.cancel_voucher_v1(p_voucher_kind,p_voucher_id,p_reason);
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
  RETURN v_result || jsonb_build_object(
    'source_document_type',v_source_type,
    'source_document_id',v_source_id,
    'invoice_balance_updated',true
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_invoice_payment_create_v1(uuid,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.sync_invoice_payment_create_v1(uuid,jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.cancel_invoice_payment_v1(text,uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.cancel_invoice_payment_v1(text,uuid,text) TO authenticated;

COMMIT;
