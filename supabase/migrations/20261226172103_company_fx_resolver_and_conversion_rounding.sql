-- One database-owned resolver for direct, inverse and base-currency cross quotes.
CREATE OR REPLACE FUNCTION public.get_company_exchange_rate(
  p_company_id uuid,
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
  v_from text := upper(trim(p_from_currency_code));
  v_to text := upper(trim(p_to_currency_code));
  v_type text := COALESCE(NULLIF(upper(trim(p_rate_type)), ''), 'SPOT');
  v_at timestamptz := COALESCE(p_effective_at, now());
  v_from_id uuid;
  v_to_id uuid;
  v_base_code text;
  v_rate numeric;
  v_base_to_from numeric;
  v_base_to_to numeric;
BEGIN
  IF p_company_id IS NULL OR v_from IS NULL OR v_to IS NULL OR v_from = '' OR v_to = '' THEN
    RAISE EXCEPTION 'Company and both currency codes are required';
  END IF;
  IF v_type NOT IN ('SPOT','BUY','SELL','AVERAGE','MANUAL','CLOSING') THEN
    RAISE EXCEPTION 'Unsupported exchange-rate type: %', v_type;
  END IF;
  IF v_from = v_to THEN RETURN 1; END IF;

  SELECT id INTO v_from_id FROM public.currencies
  WHERE upper(code) = v_from AND is_active = true;
  SELECT id INTO v_to_id FROM public.currencies
  WHERE upper(code) = v_to AND is_active = true;
  IF v_from_id IS NULL OR v_to_id IS NULL THEN
    RAISE EXCEPTION 'Currency code is missing or inactive: % -> %', v_from, v_to;
  END IF;

  -- Prefer the explicitly maintained quote for this pair.
  SELECT exchange_rate INTO v_rate
  FROM public.company_exchange_rates
  WHERE company_id = p_company_id
    AND from_currency_id = v_from_id
    AND to_currency_id = v_to_id
    AND rate_type = v_type
    AND effective_from <= v_at
    AND (effective_to IS NULL OR effective_to > v_at)
  ORDER BY effective_from DESC
  LIMIT 1;
  IF v_rate IS NOT NULL THEN RETURN v_rate; END IF;

  -- An inverse quote is valid only as its exact reciprocal.
  SELECT exchange_rate INTO v_rate
  FROM public.company_exchange_rates
  WHERE company_id = p_company_id
    AND from_currency_id = v_to_id
    AND to_currency_id = v_from_id
    AND rate_type = v_type
    AND effective_from <= v_at
    AND (effective_to IS NULL OR effective_to > v_at)
  ORDER BY effective_from DESC
  LIMIT 1;
  IF v_rate IS NOT NULL THEN RETURN 1 / v_rate; END IF;

  -- Otherwise derive a cross quote through this tenant's configured base currency.
  SELECT base_currency_code INTO v_base_code
  FROM public.company_settings
  WHERE company_id = p_company_id;
  IF v_base_code IS NULL OR btrim(v_base_code) = '' THEN
    RAISE EXCEPTION 'Company base currency is not configured';
  END IF;
  IF upper(v_base_code) = v_from THEN
    v_base_to_from := 1;
  ELSE
    BEGIN
      v_base_to_from := private.resolve_company_exchange_rate(
        p_company_id, upper(v_base_code), v_from, v_at, v_type
      );
    EXCEPTION WHEN raise_exception THEN
      RETURN NULL;
    END;
  END IF;
  IF upper(v_base_code) = v_to THEN
    v_base_to_to := 1;
  ELSE
    BEGIN
      v_base_to_to := private.resolve_company_exchange_rate(
        p_company_id, upper(v_base_code), v_to, v_at, v_type
      );
    EXCEPTION WHEN raise_exception THEN
      RETURN NULL;
    END;
  END IF;

  IF v_base_to_from IS NULL OR v_base_to_from <= 0 OR
     v_base_to_to IS NULL OR v_base_to_to <= 0 THEN
    RETURN NULL;
  END IF;
  v_rate := v_base_to_to / v_base_to_from;
  IF v_rate IS NULL OR v_rate <= 0 OR v_rate::text IN ('NaN','Infinity','-Infinity') THEN
    RETURN NULL;
  END IF;
  RETURN v_rate;
END;
$$;

REVOKE ALL ON FUNCTION public.get_company_exchange_rate(uuid,text,text,timestamptz,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_company_exchange_rate(uuid,text,text,timestamptz,text) TO authenticated, service_role;

-- The legacy five-argument conversion remains SPOT-compatible but now shares
-- the exact same resolver and rounds to the target currency's configured scale.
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
  v_decimal_places integer;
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
  SELECT decimal_places INTO v_decimal_places
  FROM public.currencies
  WHERE upper(code) = upper(p_to_currency_code) AND is_active = true;
  RETURN round(p_amount * v_rate, COALESCE(v_decimal_places, 2));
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
  v_decimal_places integer;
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
  SELECT decimal_places INTO v_decimal_places
  FROM public.currencies
  WHERE upper(code) = upper(p_to_currency_code) AND is_active = true;
  RETURN round(p_amount * v_rate, COALESCE(v_decimal_places, 2));
END;
$$;

REVOKE ALL ON FUNCTION public.convert_currency_with_rate_type(uuid,numeric,text,text,timestamptz,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.convert_currency_with_rate_type(uuid,numeric,text,text,timestamptz,text) TO authenticated, service_role;
