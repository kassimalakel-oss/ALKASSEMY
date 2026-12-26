-- Eliminate the remaining Saudi defaults in Yemen-first company workflows.
ALTER TABLE public.employees
  ALTER COLUMN salary_currency SET DEFAULT 'YER';
ALTER TABLE public.payment_transactions
  ALTER COLUMN currency_code SET DEFAULT 'YER';

-- Keep the cashbox's company/base currency metadata aligned without changing
-- its own denomination (a cashbox may intentionally hold a foreign currency).
UPDATE public.cash_boxes cb
SET company_currency_code = COALESCE(cur.code, NULLIF(cs.base_currency_code, ''), c.currency_code, 'YER'),
    updated_at = now()
FROM public.companies c
LEFT JOIN public.company_settings cs ON cs.company_id = c.id
LEFT JOIN public.currencies cur ON cur.id = cs.base_currency_id
WHERE cb.company_id = c.id
  AND cb.company_currency_code IS DISTINCT FROM
      COALESCE(cur.code, NULLIF(cs.base_currency_code, ''), c.currency_code, 'YER');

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

  v_current_currency_code := COALESCE((
    SELECT COALESCE(cur.code, NULLIF(cs.base_currency_code, ''), v_current_currency_code)
    FROM public.company_settings cs
    LEFT JOIN public.currencies cur ON cur.id = cs.base_currency_id
    WHERE cs.company_id = v_company_id
  ), v_current_currency_code);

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
    OR EXISTS (SELECT 1 FROM public.account_balances x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.party_transactions x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.stock_movements x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.cash_box_closings x WHERE x.company_id = v_company_id)
    OR EXISTS (SELECT 1 FROM public.products x WHERE x.company_id = v_company_id)
    OR EXISTS (
      SELECT 1 FROM public.cash_boxes x
      WHERE x.company_id = v_company_id
        AND (COALESCE(x.opening_balance, 0) <> 0
          OR COALESCE(x.base_currency_balance, 0) <> 0)
    )
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '55000',
      MESSAGE = 'Base currency cannot be changed after financial or valuation data exists. Use the controlled currency-conversion workflow.';
  END IF;

  UPDATE public.companies
  SET currency_code = v_currency_code,
      updated_at = now()
  WHERE id = v_company_id;

  -- Update only the default head-office denomination when it followed the old
  -- base currency. Preserve branches and cashboxes configured as foreign.
  UPDATE public.company_branches
  SET currency_code = v_currency_code,
      updated_at = now()
  WHERE company_id = v_company_id
    AND is_headquarters = true
    AND (currency_code IS NULL OR currency_code = v_current_currency_code);

  UPDATE public.cash_boxes
  SET company_currency_code = v_currency_code,
      currency_code = CASE
        WHEN is_default = true
          AND (currency_code IS NULL OR currency_code = v_current_currency_code)
        THEN v_currency_code
        ELSE currency_code
      END,
      updated_at = now()
  WHERE company_id = v_company_id;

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
