-- Keep the PostgREST entry point SECURITY INVOKER while isolating the
-- narrowly-scoped RLS-bypassing atomic write in the non-exposed private schema.
-- Existing RLS policies remain untouched.

CREATE OR REPLACE FUNCTION private.post_party_opening_balance_core_v1(
  p_company_id uuid,
  p_party_id uuid,
  p_party_type text,
  p_period_id uuid,
  p_amount numeric,
  p_opening_account_id uuid,
  p_currency_code text,
  p_exchange_rate numeric,
  p_transaction_date date,
  p_description text,
  p_idempotency_key text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, private, pg_temp
AS $core$
DECLARE
  v_actor_id uuid;
  v_party record;
  v_party_account_id uuid;
  v_transaction_type text;
  v_existing record;
  v_journal_result jsonb;
  v_entry_id uuid;
  v_entry_number integer;
  v_transaction_id uuid;
  v_details jsonb;
BEGIN
  v_actor_id := auth.uid();
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول لتسجيل الرصيد الافتتاحي';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.user_profiles up
    WHERE up.id = v_actor_id
      AND up.company_id = p_company_id
      AND COALESCE(up.is_active, false) = true
  ) THEN
    RAISE EXCEPTION 'المستخدم غير نشط أو لا يتبع الشركة المحددة';
  END IF;

  IF p_party_type IS NULL OR p_party_type NOT IN ('customer', 'supplier') THEN
    RAISE EXCEPTION 'نوع الجهة غير صالح';
  END IF;
  IF p_amount IS NULL OR p_amount = 0 THEN
    RAISE EXCEPTION 'قيمة الرصيد الافتتاحي يجب ألا تساوي صفرًا';
  END IF;
  IF p_transaction_date IS NULL THEN
    RAISE EXCEPTION 'تاريخ الرصيد الافتتاحي مطلوب';
  END IF;
  IF p_idempotency_key IS NULL OR btrim(p_idempotency_key) = '' THEN
    RAISE EXCEPTION 'مفتاح منع التكرار مطلوب';
  END IF;
  IF p_currency_code IS NULL OR btrim(p_currency_code) = ''
     OR p_exchange_rate IS NULL OR p_exchange_rate <= 0 THEN
    RAISE EXCEPTION 'العملة أو سعر الصرف غير صالح';
  END IF;

  IF NOT private.has_company_permission(p_company_id, 'parties', 'create') THEN
    RAISE EXCEPTION 'ليس للمستخدم صلاحية تسجيل رصيد افتتاحي لجهة';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('party-opening-v1:' || p_company_id::text || ':' || p_idempotency_key, 0)
  );

  SELECT pt.id, pt.amount, pt.type, pt.journal_entry_id
    INTO v_existing
  FROM public.party_transactions pt
  WHERE pt.company_id = p_company_id
    AND pt.idempotency_key = p_idempotency_key
  LIMIT 1;

  IF FOUND THEN
    v_transaction_type := CASE
      WHEN p_party_type = 'customer' AND p_amount > 0 THEN 'debit'
      WHEN p_party_type = 'customer' THEN 'credit'
      WHEN p_amount > 0 THEN 'credit'
      ELSE 'debit'
    END;
    IF v_existing.amount IS DISTINCT FROM abs(p_amount)
       OR v_existing.type IS DISTINCT FROM v_transaction_type THEN
      RAISE EXCEPTION 'مفتاح العملية مستخدم برصيد مختلف؛ لا يمكن تكرار الرصيد الافتتاحي';
    END IF;
    RETURN jsonb_build_object(
      'success', true,
      'duplicate', true,
      'transaction_id', v_existing.id,
      'entry_id', v_existing.journal_entry_id
    );
  END IF;

  SELECT p.company_id, p.customer_account_id, p.supplier_account_id, p.full_name
    INTO v_party
  FROM public.parties p
  WHERE p.id = p_party_id
  FOR UPDATE;

  IF NOT FOUND OR v_party.company_id IS DISTINCT FROM p_company_id THEN
    RAISE EXCEPTION 'الجهة غير موجودة أو لا تتبع الشركة المحددة';
  END IF;

  v_party_account_id := CASE
    WHEN p_party_type = 'customer' THEN v_party.customer_account_id
    ELSE v_party.supplier_account_id
  END;

  IF v_party_account_id IS NULL THEN
    RAISE EXCEPTION 'الحساب الفرعي للجهة غير مربوط';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.chart_of_accounts a
    WHERE a.id = v_party_account_id AND a.company_id = p_company_id
  ) OR NOT EXISTS (
    SELECT 1 FROM public.chart_of_accounts a
    WHERE a.id = p_opening_account_id
      AND a.company_id = p_company_id
      AND a.code = '3199'
      AND COALESCE(a.is_active, true) = true
  ) THEN
    RAISE EXCEPTION 'حساب الجهة أو حساب الأرصدة الافتتاحية لا يتبع الشركة';
  END IF;

  v_transaction_type := CASE
    WHEN p_party_type = 'customer' AND p_amount > 0 THEN 'debit'
    WHEN p_party_type = 'customer' THEN 'credit'
    WHEN p_amount > 0 THEN 'credit'
    ELSE 'debit'
  END;

  v_details := jsonb_build_array(
    jsonb_build_object(
      'account_id', v_party_account_id,
      'debit', CASE
        WHEN (p_party_type = 'customer' AND p_amount > 0)
          OR (p_party_type = 'supplier' AND p_amount < 0)
        THEN abs(p_amount) ELSE 0 END,
      'credit', CASE
        WHEN (p_party_type = 'customer' AND p_amount < 0)
          OR (p_party_type = 'supplier' AND p_amount > 0)
        THEN abs(p_amount) ELSE 0 END,
      'description', p_description,
      'party_id', p_party_id,
      'party_type', p_party_type
    ),
    jsonb_build_object(
      'account_id', p_opening_account_id,
      'debit', CASE
        WHEN (p_party_type = 'customer' AND p_amount < 0)
          OR (p_party_type = 'supplier' AND p_amount > 0)
        THEN abs(p_amount) ELSE 0 END,
      'credit', CASE
        WHEN (p_party_type = 'customer' AND p_amount > 0)
          OR (p_party_type = 'supplier' AND p_amount < 0)
        THEN abs(p_amount) ELSE 0 END,
      'description', 'طرف عكسي - ' || p_description
    )
  );

  v_journal_result := public.post_journal_entry_v3(
    p_company_id,
    p_period_id,
    p_transaction_date,
    p_description,
    'OPENING-' || upper(p_party_type) || '-' || p_party_id::text,
    v_actor_id,
    'OPENING_BALANCE',
    v_details,
    upper(p_currency_code),
    p_exchange_rate,
    NULL,
    NULL,
    NULL,
    p_party_id,
    p_idempotency_key
  );

  IF COALESCE((v_journal_result->>'success')::boolean, false) = false THEN
    RAISE EXCEPTION 'فشل ترحيل قيد الرصيد الافتتاحي: %', v_journal_result;
  END IF;

  v_entry_id := NULLIF(v_journal_result->>'entry_id', '')::uuid;
  v_entry_number := NULLIF(v_journal_result->>'entry_number', '')::integer;
  IF v_entry_id IS NULL THEN
    RAISE EXCEPTION 'لم يُرجع ترحيل القيد معرف القيد';
  END IF;

  INSERT INTO public.party_transactions (
    party_id, reference_id, reference_type, reference_number,
    amount, type, transaction_date, description,
    is_posted, posted_at, posted_by, company_id,
    journal_entry_id, idempotency_key, created_at, updated_at
  ) VALUES (
    p_party_id, p_party_id, 'opening_balance',
    'OB-' || upper(p_party_type) || '-' || p_party_id::text,
    abs(p_amount), v_transaction_type, p_transaction_date, p_description,
    true, now(), v_actor_id, p_company_id,
    v_entry_id, p_idempotency_key, now(), now()
  )
  RETURNING id INTO v_transaction_id;

  RETURN jsonb_build_object(
    'success', true,
    'duplicate', false,
    'transaction_id', v_transaction_id,
    'entry_id', v_entry_id,
    'entry_number', v_entry_number
  );
END;
$core$;

REVOKE ALL ON FUNCTION private.post_party_opening_balance_core_v1(
  uuid, uuid, text, uuid, numeric, uuid, text, numeric, date, text, text
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.post_party_opening_balance_core_v1(
  uuid, uuid, text, uuid, numeric, uuid, text, numeric, date, text, text
) TO authenticated;

CREATE OR REPLACE FUNCTION public.post_party_opening_balance_v1(
  p_company_id uuid,
  p_party_id uuid,
  p_party_type text,
  p_period_id uuid,
  p_amount numeric,
  p_opening_account_id uuid,
  p_currency_code text,
  p_exchange_rate numeric,
  p_transaction_date date,
  p_description text,
  p_idempotency_key text
)
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path = pg_catalog, public, private, pg_temp
AS $wrapper$
  SELECT private.post_party_opening_balance_core_v1(
    p_company_id, p_party_id, p_party_type, p_period_id, p_amount,
    p_opening_account_id, p_currency_code, p_exchange_rate,
    p_transaction_date, p_description, p_idempotency_key
  );
$wrapper$;

REVOKE ALL ON FUNCTION public.post_party_opening_balance_v1(
  uuid, uuid, text, uuid, numeric, uuid, text, numeric, date, text, text
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.post_party_opening_balance_v1(
  uuid, uuid, text, uuid, numeric, uuid, text, numeric, date, text, text
) TO authenticated;
