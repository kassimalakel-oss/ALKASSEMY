-- Unify party dimension on receivable/payable journal detail lines and voucher posting.
CREATE OR REPLACE FUNCTION private.enforce_journal_party_dimension()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','private','pg_temp'
AS $function$
DECLARE
  v_company_id uuid;
  v_header_party_id uuid;
  v_party_id uuid;
  v_party_company uuid;
  v_customer_account uuid;
  v_supplier_account uuid;
  v_party_type text;
  v_roles text[];
  v_account_code text;
  v_expected_type text;
BEGIN
  SELECT je.company_id,je.party_id
    INTO v_company_id,v_header_party_id
  FROM public.journal_entries je
  WHERE je.id=NEW.entry_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='سطر القيد لا يرتبط برأس قيد صالح';
  END IF;

  v_party_id := COALESCE(NEW.party_id,v_header_party_id);
  IF v_party_id IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT p.company_id,p.party_type,p.roles,p.customer_account_id,p.supplier_account_id
    INTO v_party_company,v_party_type,v_roles,v_customer_account,v_supplier_account
  FROM public.parties p
  WHERE p.id=v_party_id;

  IF NOT FOUND OR v_party_company IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='party_id في سطر القيد لا يتبع الشركة نفسها';
  END IF;

  SELECT a.code INTO v_account_code
  FROM public.chart_of_accounts a
  WHERE a.id=NEW.account_id AND a.company_id=v_company_id;

  IF v_account_code IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='حساب سطر القيد غير موجود في الشركة';
  END IF;

  IF NEW.account_id=v_customer_account THEN
    v_expected_type := 'customer';
  ELSIF NEW.account_id=v_supplier_account THEN
    v_expected_type := 'supplier';
  ELSIF v_customer_account IS NULL
        AND v_account_code='1300'
        AND (v_party_type='customer' OR 'customer'=ANY(COALESCE(v_roles,ARRAY[]::text[]))) THEN
    v_expected_type := 'customer';
  ELSIF v_supplier_account IS NULL
        AND v_account_code='2100'
        AND (v_party_type='supplier' OR 'supplier'=ANY(COALESCE(v_roles,ARRAY[]::text[]))) THEN
    v_expected_type := 'supplier';
  END IF;

  -- Only receivable/payable control accounts inherit the journal header party.
  -- Cash, revenue, inventory and expense lines remain unassigned.
  IF v_expected_type IS NOT NULL THEN
    IF NEW.party_id IS NOT NULL
       AND v_header_party_id IS NOT NULL
       AND NEW.party_id IS DISTINCT FROM v_header_party_id THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='party_id في حساب الذمم لا يطابق الطرف المحدد برأس القيد';
    END IF;
    IF NEW.party_id IS NULL THEN
      NEW.party_id := v_party_id;
    END IF;
    IF NEW.party_type IS NULL THEN
      NEW.party_type := v_expected_type;
    ELSIF NEW.party_type IS DISTINCT FROM v_expected_type THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='party_type لا يطابق حساب الذمم المرتبط بسطر القيد';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_journal_detail_party_dimension
  ON public.journal_details;
CREATE TRIGGER trg_journal_detail_party_dimension
BEFORE INSERT OR UPDATE OF entry_id,account_id,party_id,party_type
ON public.journal_details
FOR EACH ROW
EXECUTE FUNCTION private.enforce_journal_party_dimension();

REVOKE ALL ON FUNCTION private.enforce_journal_party_dimension() FROM PUBLIC,anon,authenticated;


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

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code)
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=v_company_id LIMIT 1;
  IF v_base_currency IS NULL OR btrim(v_base_currency) = '' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Company base currency is not configured';
  END IF;
  IF v_currency=v_base_currency AND abs(v_rate-1)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='سعر صرف العملة الأساسية يجب أن يساوي واحداً';
  END IF;
  v_base_amount := public.round_currency_amount(v_amount/v_rate,v_base_currency);
  IF p_voucher_kind='payment' AND v_payment_method='cash'
     AND v_cash_box_id IS NOT NULL AND v_box_balance IS NOT NULL
     AND v_base_amount > v_box_balance THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='INSUFFICIENT_CASH: رصيد الصندوق لا يكفي لترحيل سند الصرف';
  END IF;

  IF v_party_id IS NOT NULL THEN
    -- Voucher kind determines the subledger role. A party may be both a
    -- customer and supplier; do not infer the role from party_type precedence.
    v_party_type := CASE WHEN p_voucher_kind='receipt' THEN 'customer' ELSE 'supplier' END;
    IF NOT EXISTS (
      SELECT 1
      FROM public.parties p
      WHERE p.id=v_party_id
        AND p.company_id=v_company_id
        AND COALESCE(p.is_active,false)
        AND (
          (v_party_type='customer' AND (
            p.party_type='customer'
            OR 'customer'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
            OR p.customer_id IS NOT NULL
          ))
          OR
          (v_party_type='supplier' AND (
            p.party_type='supplier'
            OR 'supplier'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
            OR p.supplier_id IS NOT NULL
          ))
        )
    ) THEN
      RAISE EXCEPTION USING ERRCODE='22023',
        MESSAGE=CASE WHEN v_party_type='customer'
          THEN 'سند القبض يتطلب عميلاً صالحاً للشركة'
          ELSE 'سند الصرف يتطلب مورداً صالحاً للشركة' END;
    END IF;

    SELECT CASE
      WHEN v_party_type='customer' THEN COALESCE(
        p.customer_account_id,
        (SELECT a.id FROM public.chart_of_accounts a
         WHERE a.company_id=v_company_id AND a.code='1300'
           AND COALESCE(a.is_active,false) AND COALESCE(a.is_postable,false)
         LIMIT 1)
      )
      ELSE COALESCE(
        p.supplier_account_id,
        (SELECT a.id FROM public.chart_of_accounts a
         WHERE a.company_id=v_company_id AND a.code='2100'
           AND COALESCE(a.is_active,false) AND COALESCE(a.is_postable,false)
         LIMIT 1)
      )
    END
    INTO v_counter_account
    FROM public.parties p
    WHERE p.id=v_party_id AND p.company_id=v_company_id;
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
$function$

