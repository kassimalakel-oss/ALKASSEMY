ALTER TABLE public.companies
  ALTER COLUMN currency_code SET DEFAULT 'YER';

ALTER TABLE public.company_settings
  ALTER COLUMN country SET DEFAULT 'YE',
  ALTER COLUMN timezone SET DEFAULT 'Asia/Aden',
  ALTER COLUMN vat_rate SET DEFAULT 5.00;

-- company_settings.base_currency_id is authoritative for existing companies.
UPDATE public.company_settings cs
SET base_currency_code = cur.code,
    base_currency_name = cur.name_ar,
    base_currency_symbol = cur.symbol,
    updated_at = now()
FROM public.currencies cur
WHERE cur.id = cs.base_currency_id
  AND (
    cs.base_currency_code IS DISTINCT FROM cur.code
    OR cs.base_currency_name IS DISTINCT FROM cur.name_ar
    OR cs.base_currency_symbol IS DISTINCT FROM cur.symbol
  );

UPDATE public.companies c
SET currency_code = cur.code,
    updated_at = now()
FROM public.company_settings cs
JOIN public.currencies cur ON cur.id = cs.base_currency_id
WHERE cs.company_id = c.id
  AND c.currency_code IS DISTINCT FROM cur.code;

-- Initialize every new company with an explicit company-scoped base currency.
CREATE OR REPLACE FUNCTION private.initialize_company_currency_settings()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'private', 'pg_temp'
SET row_security TO 'off'
AS $function$
DECLARE
  v_currency public.currencies%ROWTYPE;
  v_code text;
BEGIN
  v_code := COALESCE(NULLIF(upper(btrim(NEW.currency_code)), ''), 'YER');

  SELECT *
  INTO v_currency
  FROM public.currencies
  WHERE code = v_code
    AND COALESCE(is_active, true)
  LIMIT 1;

  IF NOT FOUND THEN
    SELECT *
    INTO v_currency
    FROM public.currencies
    WHERE code = 'YER'
      AND COALESCE(is_active, true)
    LIMIT 1;
    v_code := 'YER';
  END IF;

  IF v_currency.id IS NULL THEN
    RAISE EXCEPTION 'Default company currency % is not configured', v_code;
  END IF;

  INSERT INTO public.company_settings (
    company_id,
    company_name,
    base_currency_id,
    base_currency_code,
    base_currency_name,
    base_currency_symbol,
    language,
    timezone,
    country,
    vat_rate,
    created_at,
    updated_at
  )
  VALUES (
    NEW.id,
    NEW.name,
    v_currency.id,
    v_currency.code,
    v_currency.name_ar,
    v_currency.symbol,
    'ar',
    'Asia/Aden',
    'YE',
    5.00,
    now(),
    now()
  )
  ON CONFLICT (company_id) DO NOTHING;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.initialize_company_currency_settings() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_initialize_company_currency_settings ON public.companies;
CREATE TRIGGER trg_initialize_company_currency_settings
AFTER INSERT ON public.companies
FOR EACH ROW
EXECUTE FUNCTION private.initialize_company_currency_settings();

-- Prevent changing the accounting base currency after financial activity.
CREATE OR REPLACE FUNCTION public.update_company_settings(
  p_company_name text,
  p_tax_number text,
  p_vat_number text,
  p_address text,
  p_phone text,
  p_email text,
  p_website text,
  p_base_currency_code text,
  p_language text,
  p_country text,
  p_vat_rate numeric
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
AS $function$
DECLARE
  v_company_id uuid;
  v_currency_id uuid;
  v_currency_code text;
  v_currency_name text;
  v_currency_symbol text;
  v_current_currency_code text;
BEGIN
  SELECT up.company_id
  INTO v_company_id
  FROM public.user_profiles up
  WHERE up.id = (SELECT auth.uid())
    AND COALESCE(up.is_active, false);

  IF NOT FOUND OR NOT (
    private.has_company_permission(v_company_id, 'settings', 'update')
    OR private.has_company_permission(v_company_id, 'settings', 'manage_company')
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'Company settings update permission required';
  END IF;

  SELECT c.currency_code
  INTO v_current_currency_code
  FROM public.companies c
  WHERE c.id = v_company_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'Company not found';
  END IF;

  SELECT COALESCE(cur.code, NULLIF(cs.base_currency_code, ''), v_current_currency_code)
  INTO v_current_currency_code
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id = cs.base_currency_id
  WHERE cs.company_id = v_company_id;

  SELECT cur.id, cur.code, cur.name_ar, cur.symbol
  INTO v_currency_id, v_currency_code, v_currency_name, v_currency_symbol
  FROM public.currencies cur
  WHERE cur.code = upper(btrim(p_base_currency_code))
    AND COALESCE(cur.is_active, true)
  LIMIT 1;

  IF v_currency_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Base currency is invalid';
  END IF;

  IF v_current_currency_code IS DISTINCT FROM v_currency_code AND (
    EXISTS (SELECT 1 FROM public.journal_entries x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.ledger_entries x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.sales_invoices x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.purchases x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.invoices x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.payments x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.payment_vouchers x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.receipt_vouchers x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.cash_box_transactions x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.opening_stock x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.pos_transactions x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.pos_returns x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.sales_returns x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.purchase_returns x WHERE x.company_id = v_company_id)
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '55000',
      MESSAGE = 'Base currency cannot be changed after financial activity. Use the controlled currency-conversion workflow.';
  END IF;

  UPDATE public.companies
  SET currency_code = v_currency_code,
      updated_at = now()
  WHERE id = v_company_id;

  INSERT INTO public.company_settings (
    company_id, company_name, tax_number, vat_number, address, phone, email, website,
    base_currency_id, base_currency_code, base_currency_name, base_currency_symbol,
    language, country, vat_rate, updated_at, created_at
  )
  VALUES (
    v_company_id, p_company_name, p_tax_number, p_vat_number, p_address, p_phone,
    p_email, p_website, v_currency_id, v_currency_code, v_currency_name,
    v_currency_symbol, p_language, p_country, p_vat_rate, now(), now()
  )
  ON CONFLICT (company_id) DO UPDATE SET
    company_name = EXCLUDED.company_name,
    tax_number = EXCLUDED.tax_number,
    vat_number = EXCLUDED.vat_number,
    address = EXCLUDED.address,
    phone = EXCLUDED.phone,
    email = EXCLUDED.email,
    website = EXCLUDED.website,
    base_currency_id = EXCLUDED.base_currency_id,
    base_currency_code = EXCLUDED.base_currency_code,
    base_currency_name = EXCLUDED.base_currency_name,
    base_currency_symbol = EXCLUDED.base_currency_symbol,
    language = EXCLUDED.language,
    country = EXCLUDED.country,
    vat_rate = EXCLUDED.vat_rate,
    updated_at = now();

  RETURN true;
END;
$function$;
