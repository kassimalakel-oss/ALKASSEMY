-- Currency rounding is part of the accounting contract, not presentation.
CREATE OR REPLACE FUNCTION public.round_currency_amount(
  p_amount numeric,
  p_currency_code text
)
RETURNS numeric
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
  v_places integer;
  v_method text;
  v_allow_fraction boolean;
  v_scale integer;
  v_factor numeric;
  v_scaled numeric;
  v_lower numeric;
  v_fraction numeric;
  v_rounded numeric;
  v_sign numeric := CASE WHEN p_amount < 0 THEN -1 ELSE 1 END;
BEGIN
  IF p_amount IS NULL OR p_currency_code IS NULL OR btrim(p_currency_code) = '' THEN
    RAISE EXCEPTION 'Amount and currency code are required for rounding';
  END IF;

  SELECT decimal_places, rounding_method, allow_fraction
    INTO v_places, v_method, v_allow_fraction
  FROM public.currencies
  WHERE upper(code) = upper(trim(p_currency_code)) AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Currency is missing or inactive: %', p_currency_code;
  END IF;

  v_scale := CASE WHEN COALESCE(v_allow_fraction, true)
    THEN greatest(0, least(COALESCE(v_places, 2), 9))
    ELSE 0 END;
  v_factor := power(10::numeric, v_scale);
  v_scaled := abs(p_amount) * v_factor;
  v_lower := trunc(v_scaled);
  v_fraction := v_scaled - v_lower;

  CASE upper(COALESCE(NULLIF(trim(v_method), ''), 'HALF_UP'))
    WHEN 'HALF_UP' THEN
      v_rounded := round(v_scaled);
    WHEN 'HALF_DOWN' THEN
      v_rounded := CASE WHEN v_fraction > 0.5 THEN v_lower + 1 ELSE v_lower END;
    WHEN 'HALF_EVEN' THEN
      IF v_fraction > 0.5 THEN
        v_rounded := v_lower + 1;
      ELSIF v_fraction < 0.5 THEN
        v_rounded := v_lower;
      ELSE
        v_rounded := CASE WHEN mod(v_lower, 2) = 0 THEN v_lower ELSE v_lower + 1 END;
      END IF;
    ELSE
      v_rounded := round(v_scaled);
  END CASE;

  RETURN v_sign * v_rounded / v_factor;
END;
$$;

REVOKE ALL ON FUNCTION public.round_currency_amount(numeric,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.round_currency_amount(numeric,text) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.convert_currency(
  p_amount numeric,
  p_from_currency_code text,
  p_to_currency_code text
)
RETURNS numeric
LANGUAGE plpgsql
STABLE
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $$
BEGIN
  IF p_from_currency_code IS NULL OR p_to_currency_code IS NULL OR p_amount IS NULL THEN
    RAISE EXCEPTION 'Amount and currency codes are required';
  END IF;
  IF upper(p_from_currency_code) = upper(p_to_currency_code) THEN
    RETURN public.round_currency_amount(p_amount, p_to_currency_code);
  END IF;
  RAISE EXCEPTION 'Company context is required for currency conversion; use convert_currency(company_id, amount, from, to, effective_at)';
END;
$$;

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
SECURITY INVOKER
SET search_path = pg_catalog, public, auth, private, extensions, pg_temp
AS $$
DECLARE
  v_rate numeric;
BEGIN
  IF p_company_id IS NULL OR p_amount IS NULL OR
     p_from_currency_code IS NULL OR p_to_currency_code IS NULL THEN
    RAISE EXCEPTION 'Company, amount and currency codes are required';
  END IF;
  v_rate := public.get_company_exchange_rate(
    p_company_id, p_from_currency_code, p_to_currency_code,
    p_effective_at, 'SPOT'
  );
  IF v_rate IS NULL THEN
    RAISE EXCEPTION 'No valid company exchange rate for % -> % at %',
      p_from_currency_code, p_to_currency_code, p_effective_at;
  END IF;
  RETURN public.round_currency_amount(p_amount * v_rate, p_to_currency_code);
END;
$$;

CREATE OR REPLACE FUNCTION public.convert_currency_with_rate_type(
  p_company_id uuid,
  p_amount numeric,
  p_from_currency_code text,
  p_to_currency_code text,
  p_effective_at timestamptz DEFAULT now(),
  p_rate_type text DEFAULT 'SPOT'
)
RETURNS numeric
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public, auth, private, extensions, pg_temp
AS $$
DECLARE
  v_rate numeric;
BEGIN
  IF p_company_id IS NULL OR p_amount IS NULL OR
     p_from_currency_code IS NULL OR p_to_currency_code IS NULL THEN
    RAISE EXCEPTION 'Company, amount and currency codes are required';
  END IF;
  v_rate := public.get_company_exchange_rate(
    p_company_id, p_from_currency_code, p_to_currency_code,
    p_effective_at, p_rate_type
  );
  IF v_rate IS NULL THEN
    RAISE EXCEPTION 'No valid company exchange rate for % -> % at % using %',
      p_from_currency_code, p_to_currency_code, p_effective_at, p_rate_type;
  END IF;
  RETURN public.round_currency_amount(p_amount * v_rate, p_to_currency_code);
END;
$$;
