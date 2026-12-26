CREATE OR REPLACE FUNCTION public.upsert_company_exchange_rate(
  p_company_id uuid, p_from_currency_id uuid, p_to_currency_id uuid,
  p_exchange_rate numeric, p_rate_type text DEFAULT 'SPOT',
  p_source text DEFAULT 'MANUAL', p_effective_from timestamptz DEFAULT now(),
  p_notes text DEFAULT NULL, p_changed_by uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $$
DECLARE
  v_now timestamptz := COALESCE(p_effective_from, now());
  v_old_rate numeric;
  v_old_effective_from timestamptz;
  v_actor uuid := COALESCE(auth.uid(), p_changed_by);
  v_row public.company_exchange_rates%ROWTYPE;
  v_from_code text;
  v_to_code text;
  v_type text := COALESCE(NULLIF(trim(p_rate_type), ''), 'SPOT');
BEGIN
  IF p_company_id IS NULL OR p_from_currency_id IS NULL OR p_to_currency_id IS NULL THEN
    RAISE EXCEPTION 'Company and currency IDs are required';
  END IF;
  IF p_from_currency_id = p_to_currency_id THEN
    RAISE EXCEPTION 'Cannot create an exchange rate for the same currency';
  END IF;
  IF p_exchange_rate IS NULL OR p_exchange_rate <= 0 OR p_exchange_rate::text IN ('NaN','Infinity','-Infinity') THEN
    RAISE EXCEPTION 'Exchange rate must be finite and greater than zero';
  END IF;
  IF v_type NOT IN ('SPOT','BUY','SELL','AVERAGE','MANUAL','CLOSING') THEN
    RAISE EXCEPTION 'Unsupported exchange rate type';
  END IF;

  SELECT code INTO STRICT v_from_code FROM public.currencies WHERE id = p_from_currency_id AND is_active = true;
  SELECT code INTO STRICT v_to_code FROM public.currencies WHERE id = p_to_currency_id AND is_active = true;
  PERFORM 1 FROM public.companies WHERE id = p_company_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Company not found'; END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_company_id::text || ':' || p_from_currency_id::text || ':' ||
    p_to_currency_id::text || ':' || v_type, 0));

  SELECT exchange_rate, effective_from INTO v_old_rate, v_old_effective_from
  FROM public.company_exchange_rates
  WHERE company_id = p_company_id AND from_currency_id = p_from_currency_id
    AND to_currency_id = p_to_currency_id AND rate_type = v_type AND is_current = true
  ORDER BY effective_from DESC LIMIT 1 FOR UPDATE;

  IF v_old_effective_from IS NOT NULL AND v_now <= v_old_effective_from THEN
    RAISE EXCEPTION 'A new rate must start after the currently active rate';
  END IF;

  UPDATE public.company_exchange_rates
  SET is_current = false, effective_to = v_now, updated_at = now()
  WHERE company_id = p_company_id AND from_currency_id = p_from_currency_id
    AND to_currency_id = p_to_currency_id AND rate_type = v_type AND is_current = true;

  UPDATE public.exchange_rate_history
  SET is_current = false, effective_to = v_now
  WHERE company_id = p_company_id AND from_currency_id = p_from_currency_id
    AND to_currency_id = p_to_currency_id AND rate_type = v_type AND is_current = true;

  INSERT INTO public.company_exchange_rates(
    company_id, from_currency_id, to_currency_id, exchange_rate, rate_type,
    source, effective_from, effective_to, is_current, notes, created_by, created_at, updated_at
  ) VALUES (
    p_company_id, p_from_currency_id, p_to_currency_id, p_exchange_rate, v_type,
    COALESCE(NULLIF(trim(p_source), ''), 'MANUAL'), v_now, NULL, true,
    p_notes, v_actor, now(), now()
  ) RETURNING * INTO v_row;

  INSERT INTO public.exchange_rate_history(
    currency_code, base_currency_code, rate, source, company_id,
    from_currency_id, to_currency_id, rate_type, effective_from, effective_to,
    is_current, change_type, changed_by, exchange_rate_id, old_rate, change_reason
  ) VALUES (
    v_to_code, v_from_code, p_exchange_rate,
    COALESCE(NULLIF(trim(p_source), ''), 'MANUAL'), p_company_id,
    p_from_currency_id, p_to_currency_id, v_type, v_now, NULL, true,
    CASE WHEN v_old_rate IS NULL THEN 'CREATE' ELSE 'UPDATE' END,
    v_actor, v_row.id, v_old_rate, p_notes
  );

  RETURN jsonb_build_object(
    'id', v_row.id, 'company_id', v_row.company_id,
    'from_currency_id', v_row.from_currency_id, 'to_currency_id', v_row.to_currency_id,
    'exchange_rate', v_row.exchange_rate, 'rate_type', v_row.rate_type,
    'source', v_row.source, 'effective_from', v_row.effective_from,
    'effective_to', v_row.effective_to, 'is_current', v_row.is_current,
    'notes', v_row.notes, 'created_by', v_row.created_by,
    'created_at', v_row.created_at, 'updated_at', v_row.updated_at,
    'from_currency_code', v_from_code, 'to_currency_code', v_to_code
  );
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_company_exchange_rate(uuid,uuid,uuid,numeric,text,text,timestamptz,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_company_exchange_rate(uuid,uuid,uuid,numeric,text,text,timestamptz,text,uuid) TO authenticated, service_role;
