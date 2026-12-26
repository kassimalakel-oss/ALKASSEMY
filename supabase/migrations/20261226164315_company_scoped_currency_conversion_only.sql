CREATE OR REPLACE FUNCTION public.convert_currency(
  p_company_id uuid,
  p_amount numeric,
  p_from_currency_code text,
  p_to_currency_code text,
  p_effective_at timestamptz DEFAULT now()
)
RETURNS numeric
LANGUAGE plpgsql
STABLE
SET search_path = pg_catalog, public, auth, private, pg_temp
AS $$
DECLARE
  v_base_code text;
  v_base_to_from numeric;
  v_base_to_to numeric;
  v_cross_rate numeric;
BEGIN
  IF p_company_id IS NULL OR p_amount IS NULL OR p_from_currency_code IS NULL OR p_to_currency_code IS NULL THEN
    RAISE EXCEPTION 'Company, amount and currency codes are required';
  END IF;
  IF p_from_currency_code = p_to_currency_code THEN RETURN round(p_amount, 2); END IF;

  SELECT base_currency_code INTO v_base_code
  FROM public.company_settings WHERE company_id = p_company_id;
  IF v_base_code IS NULL OR btrim(v_base_code) = '' THEN
    RAISE EXCEPTION 'Company base currency is not configured';
  END IF;

  v_base_to_from := private.resolve_company_exchange_rate(
    p_company_id, v_base_code, p_from_currency_code, p_effective_at, 'SPOT');
  v_base_to_to := private.resolve_company_exchange_rate(
    p_company_id, v_base_code, p_to_currency_code, p_effective_at, 'SPOT');

  v_cross_rate := v_base_to_to / v_base_to_from;
  IF v_cross_rate IS NULL OR v_cross_rate <= 0 OR v_cross_rate::text IN ('NaN','Infinity','-Infinity') THEN
    RAISE EXCEPTION 'Unable to calculate company-scoped cross-currency rate';
  END IF;
  RETURN round(p_amount * v_cross_rate, 2);
END;
$$;

CREATE OR REPLACE FUNCTION public.convert_currency(
  p_amount numeric,
  p_from_currency_code text,
  p_to_currency_code text
)
RETURNS numeric
LANGUAGE plpgsql
STABLE
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF p_from_currency_code IS NULL OR p_to_currency_code IS NULL OR p_amount IS NULL THEN
    RAISE EXCEPTION 'Amount and currency codes are required';
  END IF;
  IF upper(p_from_currency_code) = upper(p_to_currency_code) THEN
    RETURN round(p_amount, 2);
  END IF;
  RAISE EXCEPTION 'Company context is required for currency conversion; use convert_currency(company_id, amount, from, to, effective_at)';
END;
$$;

REVOKE ALL ON FUNCTION public.convert_currency(numeric,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.convert_currency(numeric,text,text) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.convert_currency(uuid,numeric,text,text,timestamptz) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.convert_currency(uuid,numeric,text,text,timestamptz) TO authenticated, service_role;
