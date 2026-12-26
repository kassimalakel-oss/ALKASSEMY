-- Atomic receipt/payment voucher posting, idempotent creation, and audited reversal.
BEGIN;

ALTER TABLE public.receipt_vouchers
  ADD COLUMN IF NOT EXISTS cancellation_operation_id uuid,
  ADD COLUMN IF NOT EXISTS cancellation_journal_entry_id uuid,
  ADD COLUMN IF NOT EXISTS cancelled_at timestamptz,
  ADD COLUMN IF NOT EXISTS cancelled_by uuid,
  ADD COLUMN IF NOT EXISTS cancellation_reason text;

ALTER TABLE public.payment_vouchers
  ADD COLUMN IF NOT EXISTS cancellation_operation_id uuid,
  ADD COLUMN IF NOT EXISTS cancellation_journal_entry_id uuid,
  ADD COLUMN IF NOT EXISTS cancelled_at timestamptz,
  ADD COLUMN IF NOT EXISTS cancelled_by uuid,
  ADD COLUMN IF NOT EXISTS cancellation_reason text;

CREATE UNIQUE INDEX IF NOT EXISTS receipt_vouchers_cancellation_operation_uidx
  ON public.receipt_vouchers(cancellation_operation_id)
  WHERE cancellation_operation_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS payment_vouchers_cancellation_operation_uidx
  ON public.payment_vouchers(cancellation_operation_id)
  WHERE cancellation_operation_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.post_voucher_header_core_v1(
  p_voucher_kind text,
  p_voucher_id uuid,
  p_actor uuid,
  p_override_cash_box_id uuid DEFAULT NULL,
  p_override_period_id uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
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
       WHERE ub.user_id=p_actor AND ub.company_id=v_company_id AND ub.branch_id=v_branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='ليس للمستخدم صلاحية ترحيل السند في هذا الفرع';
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
  IF lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=p_actor AND ub.company_id=v_company_id AND ub.branch_id=v_branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='ليس للمستخدم صلاحية ترحيل السند في هذا الفرع';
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

CREATE OR REPLACE FUNCTION public.sync_voucher_create_core_v1(
  p_operation_id uuid,p_payload jsonb,p_voucher_kind text
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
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
  IF lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub WHERE ub.user_id=v_actor
        AND ub.company_id=v_company_id AND ub.branch_id=v_branch_id
        AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='ليس للمستخدم صلاحية إنشاء سند في هذا الفرع';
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

CREATE OR REPLACE FUNCTION public.sync_receipt_voucher_create_v1(
  p_operation_id uuid,p_payload jsonb
) RETURNS jsonb LANGUAGE sql SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$ SELECT public.sync_voucher_create_core_v1(p_operation_id,p_payload,'receipt'); $function$;

CREATE OR REPLACE FUNCTION public.sync_payment_voucher_create_v1(
  p_operation_id uuid,p_payload jsonb
) RETURNS jsonb LANGUAGE sql SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$ SELECT public.sync_voucher_create_core_v1(p_operation_id,p_payload,'payment'); $function$;

CREATE OR REPLACE FUNCTION public.post_voucher_v1(
  p_voucher_kind text,p_voucher_id uuid,p_operation_id uuid,
  p_cash_box_id uuid DEFAULT NULL,p_period_id uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_company_id uuid;
  v_hash text;
  v_existing record;
  v_result jsonb;
BEGIN
  IF v_actor IS NULL OR p_operation_id IS NULL OR p_voucher_id IS NULL
     OR p_voucher_kind NOT IN ('receipt','payment') THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='بيانات ترحيل السند أو جلسة المستخدم غير صالحة';
  END IF;
  IF p_voucher_kind='receipt' THEN
    SELECT company_id INTO v_company_id FROM public.receipt_vouchers WHERE id=p_voucher_id;
  ELSE
    SELECT company_id INTO v_company_id FROM public.payment_vouchers WHERE id=p_voucher_id;
  END IF;
  IF v_company_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='السند غير موجود';
  END IF;
  v_hash := md5(jsonb_build_object('kind',p_voucher_kind,'voucher_id',p_voucher_id,'cash_box_id',p_cash_box_id,'period_id',p_period_id)::text);
  PERFORM pg_advisory_xact_lock(hashtextextended('voucher-post-operation:'||p_operation_id::text,0));
  SELECT * INTO v_existing FROM public.offline_operation_inbox WHERE operation_id=p_operation_id FOR UPDATE;
  IF FOUND THEN
    IF v_existing.operation_type<>p_voucher_kind||'_voucher.post'
       OR v_existing.company_id IS DISTINCT FROM v_company_id
       OR v_existing.created_by IS DISTINCT FROM v_actor
       OR v_existing.payload_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: معرّف عملية الترحيل مستخدم ببيانات مختلفة';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result,'{duplicate}','true'::jsonb,true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='عملية ترحيل السند قيد المعالجة';
  END IF;
  INSERT INTO public.offline_operation_inbox(operation_id,company_id,operation_type,payload_hash,status,created_by)
  VALUES(p_operation_id,v_company_id,p_voucher_kind||'_voucher.post',v_hash,'processing',v_actor);
  v_result := public.post_voucher_header_core_v1(p_voucher_kind,p_voucher_id,v_actor,p_cash_box_id,p_period_id);
  UPDATE public.offline_operation_inbox SET status='completed',result=v_result,completed_at=now()
  WHERE operation_id=p_operation_id;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.cancel_voucher_v1(
  p_voucher_kind text,p_voucher_id uuid,p_reason text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_company_id uuid;
  v_branch_id uuid;
  v_status text;
  v_voucher_number text;
  v_party_id uuid;
  v_amount numeric;
  v_rate numeric;
  v_base_amount numeric;
  v_journal_id uuid;
  v_cancel_operation_id uuid;
  v_hash text;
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
  v_party_tx_count integer;
  v_party_tx_valid boolean;
  v_party_original_count integer;
  v_party_original_amount numeric;
  v_party_original_valid boolean;
  v_journal_party_amount numeric;
  v_result jsonb;
BEGIN
  IF v_actor IS NULL OR p_voucher_kind NOT IN ('receipt','payment') OR p_voucher_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='نوع السند ومعرّفه وجلسة المستخدم مطلوبة للإلغاء';
  END IF;
  IF p_voucher_kind='receipt' THEN
    SELECT company_id,branch_id,status,voucher_number,party_id,amount,exchange_rate,journal_entry_id,
           cancellation_operation_id,cancellation_journal_entry_id
      INTO v_company_id,v_branch_id,v_status,v_voucher_number,v_party_id,v_amount,v_rate,v_journal_id,
           v_cancel_operation_id,v_reversal_journal_id
    FROM public.receipt_vouchers WHERE id=p_voucher_id FOR UPDATE;
  ELSE
    SELECT company_id,branch_id,status,voucher_number,party_id,amount,exchange_rate,journal_entry_id,
           cancellation_operation_id,cancellation_journal_entry_id
      INTO v_company_id,v_branch_id,v_status,v_voucher_number,v_party_id,v_amount,v_rate,v_journal_id,
           v_cancel_operation_id,v_reversal_journal_id
    FROM public.payment_vouchers WHERE id=p_voucher_id FOR UPDATE;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='السند غير موجود';
  END IF;
  IF v_amount IS NULL OR v_amount<=0 OR v_rate IS NULL OR v_rate<=0 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='مبلغ السند أو سعر صرفه غير صالح للإلغاء';
  END IF;
  v_base_amount := round(v_amount/v_rate,2);

  v_reason := COALESCE(NULLIF(left(btrim(COALESCE(p_reason,'')),500),''),
    'إلغاء سند '||COALESCE(v_voucher_number,p_voucher_id::text));
  v_hash := md5('voucher-cancel:'||p_voucher_kind||':'||p_voucher_id::text);
  v_cancel_operation_id := (
    substr(v_hash,1,8)||'-'||substr(v_hash,9,4)||'-'||substr(v_hash,13,4)||'-'||
    substr(v_hash,17,4)||'-'||substr(v_hash,21,12)
  )::uuid;
  v_hash := md5(jsonb_build_object('kind',p_voucher_kind,'voucher_id',p_voucher_id,'reason',v_reason)::text);

  PERFORM pg_advisory_xact_lock(hashtextextended(
    'voucher-cancel:'||p_voucher_kind||':'||p_voucher_id::text,0));
  SELECT * INTO v_existing FROM public.offline_operation_inbox
  WHERE operation_id=v_cancel_operation_id FOR UPDATE;
  IF FOUND THEN
    IF v_existing.company_id IS DISTINCT FROM v_company_id
       OR v_existing.operation_type<>p_voucher_kind||'_voucher.cancel'
       OR v_existing.payload_hash IS DISTINCT FROM v_hash
       OR v_existing.created_by IS DISTINCT FROM v_actor THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: عملية إلغاء السند مرتبطة ببيانات أو مستخدم مختلف';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result,'{duplicate}','true'::jsonb,true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='عملية إلغاء السند قيد المعالجة';
  END IF;

  IF v_status='cancelled' THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: السند ملغى مسبقاً دون عملية إلغاء مطابقة';
  END IF;
  IF v_status='draft' AND (v_journal_id IS NOT NULL OR EXISTS (
    SELECT 1 FROM public.journal_entries je
    WHERE je.company_id=v_company_id AND je.reference=v_voucher_number
      AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
  )) THEN
    RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='المسودة مرتبطة بآثار قيد؛ لا يمكن إلغاؤها كمسودة';
  END IF;
  SELECT company_id,role,user_type,is_active INTO v_profile
  FROM public.user_profiles WHERE id=v_actor;
  IF NOT FOUND OR NOT COALESCE(v_profile.is_active,false)
     OR v_profile.company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='المستخدم غير مخول لإلغاء سند هذه الشركة';
  END IF;
  IF v_branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub WHERE ub.user_id=v_actor
        AND ub.company_id=v_company_id AND ub.branch_id=v_branch_id
        AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='ليس للمستخدم صلاحية إلغاء السند في هذا الفرع';
  END IF;

  INSERT INTO public.offline_operation_inbox(operation_id,company_id,operation_type,payload_hash,status,created_by)
  VALUES(v_cancel_operation_id,v_company_id,p_voucher_kind||'_voucher.cancel',v_hash,'processing',v_actor);

  IF v_status='posted' THEN
    IF v_journal_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='لا يوجد قيد أصلي مرتبط بالسند؛ لا يمكن إلغاؤه بأمان';
    END IF;
    SELECT id,company_id,branch_id,period_id,cost_center_id,party_id,cash_box_id,is_posted,is_deleted
      INTO v_original FROM public.journal_entries WHERE id=v_journal_id FOR UPDATE;
    IF NOT FOUND OR v_original.company_id IS DISTINCT FROM v_company_id
       OR NOT COALESCE(v_original.is_posted,false) OR COALESCE(v_original.is_deleted,false) THEN
      RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='القيد الأصلي للسند غير صالح أو غير مرحّل';
    END IF;

    SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
      INTO v_base_currency
    FROM public.company_settings cs
    LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
    WHERE cs.company_id=v_company_id LIMIT 1;
    v_base_currency := COALESCE(v_base_currency,'YER');

    SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
    WHERE fp.company_id=v_company_id AND COALESCE(fp.is_active,false)
      AND NOT COALESCE(fp.is_closed,false) AND current_date BETWEEN fp.start_date AND fp.end_date
    ORDER BY fp.start_date DESC,fp.period_number DESC LIMIT 1 FOR UPDATE;
    IF v_period_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='لا توجد فترة مالية مفتوحة تشمل تاريخ الإلغاء';
    END IF;

    SELECT count(*),
      COALESCE(sum(COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))),0),
      COALESCE(sum(COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))),0)
      INTO v_detail_count,v_base_debit,v_base_credit
    FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
    IF v_detail_count=0 OR abs(v_base_debit-v_base_credit)>0.01 THEN
      RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='القيد الأصلي فارغ أو غير متوازن؛ أُلغي الإجراء دون تغيير';
    END IF;

    SELECT jsonb_agg(jsonb_build_object(
      'account_id',jd.account_id,
      'debit',COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1)),
      'credit',COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1)),
      'description','عكس: '||COALESCE(jd.description,'سطر قيد السند'),
      'party_id',jd.party_id,'party_type',jd.party_type,
      'cash_box_id',jd.cash_box_id,'currency_code',v_base_currency,'exchange_rate',1
    ) ORDER BY jd.id) INTO v_details
    FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
    IF v_details IS NULL OR jsonb_array_length(v_details)=0 THEN
      RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='لا توجد تفاصيل للقيد الأصلي';
    END IF;

    v_journal_result := public.post_journal_entry_v3(
      v_company_id,v_period_id,current_date,'إلغاء سند '||v_voucher_number,
      'CANCEL-VOUCHER-'||replace(p_voucher_id::text,'-',''),v_actor,'REVERSAL',
      v_details,v_base_currency,1,v_original.cash_box_id,v_original.cost_center_id,
      v_original.branch_id,v_original.party_id,
      'voucher-cancel:'||p_voucher_kind||':'||p_voucher_id::text
    );
    IF COALESCE((v_journal_result->>'success')::boolean,false)=false
       OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل إنشاء القيد العكسي للسند';
    END IF;
    v_reversal_journal_id := (v_journal_result->>'entry_id')::uuid;

    IF v_party_id IS NOT NULL THEN
      -- Use the posted original party movement as the authoritative base-currency
      -- amount. Voucher exchange_rate may be normalized by legacy triggers or
      -- client updates after posting, so recalculating from the header can make
      -- the reversal differ from the original accounting movement.
      SELECT count(*),min(pt.amount),
        COALESCE(bool_and(
          pt.party_id=v_party_id AND pt.company_id=v_company_id
          AND pt.type=CASE WHEN p_voucher_kind='receipt' THEN 'credit' ELSE 'debit' END
          AND COALESCE(pt.is_posted,false)
        ),false)
      INTO v_party_original_count,v_party_original_amount,v_party_original_valid
      FROM public.party_transactions pt
      WHERE pt.party_id=v_party_id AND pt.reference_id=p_voucher_id
        AND pt.reference_type=p_voucher_kind||'_voucher'
        AND pt.reference_number=v_voucher_number;
      IF v_party_original_count<>1 OR NOT v_party_original_valid
         OR v_party_original_amount IS NULL OR v_party_original_amount<=0 THEN
        RAISE EXCEPTION USING ERRCODE='23514',
          MESSAGE='الحركة الأصلية للطرف مفقودة أو غير متطابقة؛ تعذر تحديد مبلغ الإلغاء بأمان';
      END IF;

      SELECT COALESCE(sum(
        CASE WHEN p_voucher_kind='receipt'
          THEN COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))
          ELSE COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))
        END
      ),0)
      INTO v_journal_party_amount
      FROM public.journal_details jd
      WHERE jd.entry_id=v_original.id AND jd.party_id=v_party_id;
      IF abs(v_journal_party_amount-v_party_original_amount)>0.01 THEN
        RAISE EXCEPTION USING ERRCODE='23514',
          MESSAGE='مبلغ حركة الطرف الأصلية لا يطابق مبلغ الطرف في القيد؛ تعذر الإلغاء بأمان';
      END IF;
      v_base_amount := v_party_original_amount;

      SELECT count(*),
        COALESCE(bool_and(
          pt.party_id=v_party_id AND pt.company_id=v_company_id
          AND pt.amount=v_base_amount
          AND pt.type=CASE WHEN p_voucher_kind='receipt' THEN 'debit' ELSE 'credit' END
          AND COALESCE(pt.is_posted,false)
        ),false)
      INTO v_party_tx_count,v_party_tx_valid
      FROM public.party_transactions pt
      WHERE pt.party_id=v_party_id AND pt.reference_id=p_voucher_id
        AND pt.reference_type=p_voucher_kind||'_voucher'
        AND pt.reference_number='CANCEL-'||v_voucher_number;
      IF v_party_tx_count=0 THEN
        INSERT INTO public.party_transactions(
          party_id,reference_id,reference_type,reference_number,amount,type,
          transaction_date,description,is_posted,posted_at,posted_by,
          company_id,created_at,updated_at
        ) VALUES (
          v_party_id,p_voucher_id,p_voucher_kind||'_voucher',
          'CANCEL-'||v_voucher_number,v_base_amount,
          CASE WHEN p_voucher_kind='receipt' THEN 'debit' ELSE 'credit' END,
          current_date,'عكس سند '||v_voucher_number,true,now(),v_actor,
          v_company_id,now(),now()
        );
      ELSIF v_party_tx_count<>1 OR NOT v_party_tx_valid THEN
        RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: توجد حركة عكسية سابقة غير متطابقة';
      END IF;
    END IF;
  ELSIF v_status<>'draft' THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: حالة السند لا تسمح بالإلغاء';
  END IF;

  IF p_voucher_kind='receipt' THEN
    UPDATE public.receipt_vouchers SET status='cancelled',
      cancellation_operation_id=v_cancel_operation_id,
      cancellation_journal_entry_id=v_reversal_journal_id,
      cancelled_at=now(),cancelled_by=v_actor,cancellation_reason=v_reason,updated_at=now()
    WHERE id=p_voucher_id AND company_id=v_company_id AND status=v_status;
  ELSE
    UPDATE public.payment_vouchers SET status='cancelled',
      cancellation_operation_id=v_cancel_operation_id,
      cancellation_journal_entry_id=v_reversal_journal_id,
      cancelled_at=now(),cancelled_by=v_actor,cancellation_reason=v_reason,updated_at=now()
    WHERE id=p_voucher_id AND company_id=v_company_id AND status=v_status;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='تغيرت حالة السند أثناء الإلغاء؛ أعد المحاولة';
  END IF;

  -- Voucher status synchronization triggers may rewrite linked party movement
  -- amounts from the foreign-currency header. Re-assert the validated base
  -- amount after the header transition, within this same transaction.
  IF v_status='posted' AND v_party_id IS NOT NULL THEN
    UPDATE public.party_transactions
    SET amount=v_base_amount,updated_at=now()
    WHERE party_id=v_party_id AND company_id=v_company_id
      AND reference_id=p_voucher_id
      AND reference_type=p_voucher_kind||'_voucher'
      AND reference_number='CANCEL-'||v_voucher_number
      AND type=CASE WHEN p_voucher_kind='receipt' THEN 'debit' ELSE 'credit' END
      AND COALESCE(is_posted,false);
    IF NOT FOUND OR (
      SELECT count(*) FROM public.party_transactions
      WHERE party_id=v_party_id AND company_id=v_company_id
        AND reference_id=p_voucher_id
        AND reference_type=p_voucher_kind||'_voucher'
        AND reference_number='CANCEL-'||v_voucher_number
        AND type=CASE WHEN p_voucher_kind='receipt' THEN 'debit' ELSE 'credit' END
        AND COALESCE(is_posted,false)
        AND abs(amount-v_base_amount)>0.01
    )>0 THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='تعذر تثبيت مبلغ حركة الطرف العكسية بالعملة الأساسية بعد تحديث حالة السند';
    END IF;
  END IF;

  v_result := jsonb_build_object('success',true,'voucher_kind',p_voucher_kind,
    'voucher_id',p_voucher_id,'voucher_number',v_voucher_number,
    'original_journal_entry_id',v_journal_id,
    'cancellation_journal_entry_id',v_reversal_journal_id,
    'cancellation_operation_id',v_cancel_operation_id,'duplicate',false);
  UPDATE public.offline_operation_inbox SET status='completed',result=v_result,completed_at=now()
  WHERE operation_id=v_cancel_operation_id;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.sync_voucher_create_core_v1(uuid,jsonb,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.sync_receipt_voucher_create_v1(uuid,jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.sync_payment_voucher_create_v1(uuid,jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.post_voucher_v1(text,uuid,uuid,uuid,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.cancel_voucher_v1(text,uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.sync_receipt_voucher_create_v1(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sync_payment_voucher_create_v1(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.post_voucher_v1(text,uuid,uuid,uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_voucher_v1(text,uuid,text) TO authenticated;

COMMIT;
