CREATE OR REPLACE FUNCTION private.resolve_company_exchange_rate(
  p_company_id uuid,
  p_from_currency_code text,
  p_to_currency_code text,
  p_effective_at timestamptz DEFAULT now(),
  p_rate_type text DEFAULT 'SPOT'
)
RETURNS numeric
LANGUAGE plpgsql
STABLE
SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_from text := upper(btrim(p_from_currency_code));
  v_to text := upper(btrim(p_to_currency_code));
  v_type text := COALESCE(NULLIF(upper(btrim(p_rate_type)), ''), 'SPOT');
  v_at timestamptz := COALESCE(p_effective_at, now());
  v_from_id uuid;
  v_to_id uuid;
  v_base text;
  v_base_id uuid;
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
  SELECT id INTO v_from_id FROM public.currencies WHERE upper(code) = v_from AND is_active = true;
  SELECT id INTO v_to_id FROM public.currencies WHERE upper(code) = v_to AND is_active = true;
  IF v_from_id IS NULL OR v_to_id IS NULL THEN
    RAISE EXCEPTION 'Currency code is missing or inactive: % -> %', v_from, v_to;
  END IF;
  SELECT exchange_rate INTO v_rate FROM public.company_exchange_rates
   WHERE company_id = p_company_id AND from_currency_id = v_from_id AND to_currency_id = v_to_id
     AND upper(rate_type) = v_type AND effective_from <= v_at
     AND (effective_to IS NULL OR effective_to > v_at)
   ORDER BY effective_from DESC LIMIT 1;
  IF v_rate IS NOT NULL THEN
    IF v_rate <= 0 OR v_rate::text IN ('NaN','Infinity','-Infinity') THEN
      RAISE EXCEPTION 'Stored exchange rate is invalid for % -> %', v_from, v_to;
    END IF;
    RETURN v_rate;
  END IF;
  SELECT exchange_rate INTO v_rate FROM public.company_exchange_rates
   WHERE company_id = p_company_id AND from_currency_id = v_to_id AND to_currency_id = v_from_id
     AND upper(rate_type) = v_type AND effective_from <= v_at
     AND (effective_to IS NULL OR effective_to > v_at)
   ORDER BY effective_from DESC LIMIT 1;
  IF v_rate IS NOT NULL THEN
    IF v_rate <= 0 OR v_rate::text IN ('NaN','Infinity','-Infinity') THEN
      RAISE EXCEPTION 'Stored inverse exchange rate is invalid for % -> %', v_from, v_to;
    END IF;
    RETURN 1 / v_rate;
  END IF;
  SELECT upper(base_currency_code) INTO v_base FROM public.company_settings WHERE company_id = p_company_id;
  IF v_base IS NULL OR btrim(v_base) = '' THEN RAISE EXCEPTION 'Company base currency is not configured'; END IF;
  SELECT id INTO v_base_id FROM public.currencies WHERE upper(code) = v_base AND is_active = true;
  IF v_base_id IS NULL THEN RAISE EXCEPTION 'Company base currency % is missing or inactive', v_base; END IF;
  IF v_base = v_from THEN
    v_base_to_from := 1;
  ELSE
    SELECT exchange_rate INTO v_base_to_from FROM public.company_exchange_rates
     WHERE company_id = p_company_id AND from_currency_id = v_base_id AND to_currency_id = v_from_id
       AND upper(rate_type) = v_type AND effective_from <= v_at
       AND (effective_to IS NULL OR effective_to > v_at)
     ORDER BY effective_from DESC LIMIT 1;
    IF v_base_to_from IS NULL THEN
      SELECT exchange_rate INTO v_base_to_from FROM public.company_exchange_rates
       WHERE company_id = p_company_id AND from_currency_id = v_from_id AND to_currency_id = v_base_id
         AND upper(rate_type) = v_type AND effective_from <= v_at
         AND (effective_to IS NULL OR effective_to > v_at)
       ORDER BY effective_from DESC LIMIT 1;
      IF v_base_to_from IS NOT NULL THEN v_base_to_from := 1 / v_base_to_from; END IF;
    END IF;
  END IF;
  IF v_base = v_to THEN
    v_base_to_to := 1;
  ELSE
    SELECT exchange_rate INTO v_base_to_to FROM public.company_exchange_rates
     WHERE company_id = p_company_id AND from_currency_id = v_base_id AND to_currency_id = v_to_id
       AND upper(rate_type) = v_type AND effective_from <= v_at
       AND (effective_to IS NULL OR effective_to > v_at)
     ORDER BY effective_from DESC LIMIT 1;
    IF v_base_to_to IS NULL THEN
      SELECT exchange_rate INTO v_base_to_to FROM public.company_exchange_rates
       WHERE company_id = p_company_id AND from_currency_id = v_to_id AND to_currency_id = v_base_id
         AND upper(rate_type) = v_type AND effective_from <= v_at
         AND (effective_to IS NULL OR effective_to > v_at)
       ORDER BY effective_from DESC LIMIT 1;
      IF v_base_to_to IS NOT NULL THEN v_base_to_to := 1 / v_base_to_to; END IF;
    END IF;
  END IF;
  IF v_base_to_from IS NULL OR v_base_to_from <= 0 OR v_base_to_to IS NULL OR v_base_to_to <= 0
     OR v_base_to_from::text IN ('NaN','Infinity','-Infinity')
     OR v_base_to_to::text IN ('NaN','Infinity','-Infinity') THEN
    RAISE EXCEPTION 'No complete historical cross-rate path for company %: % -> % at % using %',
      p_company_id, v_from, v_to, v_at, v_type;
  END IF;
  v_rate := v_base_to_to / v_base_to_from;
  IF v_rate IS NULL OR v_rate <= 0 OR v_rate::text IN ('NaN','Infinity','-Infinity') THEN
    RAISE EXCEPTION 'Calculated cross-rate is invalid for % -> %', v_from, v_to;
  END IF;
  RETURN v_rate;
END;
$function$;
COMMENT ON FUNCTION private.resolve_company_exchange_rate(uuid,text,text,timestamptz,text)
IS 'Company-scoped FX resolver: direct quote, inverse quote, then cross-rate through company base currency. Rate means target units per one source unit; strictly effective-dated and never falls back to a current quote.';