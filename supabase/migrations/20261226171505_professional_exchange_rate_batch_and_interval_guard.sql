-- Professional FX safeguards: prevent zero/negative validity windows and
-- provide one atomic transaction for multi-currency rate refreshes.
ALTER TABLE public.company_exchange_rates
  ADD CONSTRAINT chk_company_exchange_rates_effective_interval
  CHECK (effective_to IS NULL OR effective_to > effective_from) NOT VALID;

ALTER TABLE public.exchange_rate_history
  ADD CONSTRAINT chk_exchange_rate_history_effective_interval
  CHECK (effective_to IS NULL OR effective_to > effective_from) NOT VALID;

CREATE OR REPLACE FUNCTION public.upsert_company_exchange_rates_batch(
  p_company_id uuid,
  p_rates jsonb,
  p_changed_by uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $$
DECLARE
  v_item jsonb;
  v_result jsonb;
  v_results jsonb := '[]'::jsonb;
  v_seen text[] := ARRAY[]::text[];
  v_pair_key text;
  v_count integer := 0;
  v_from_id uuid;
  v_to_id uuid;
  v_rate numeric;
  v_rate_type text;
BEGIN
  IF p_company_id IS NULL THEN
    RAISE EXCEPTION 'Company is required for exchange-rate batch';
  END IF;
  IF jsonb_typeof(p_rates) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'Rates payload must be a JSON array';
  END IF;
  IF jsonb_array_length(p_rates) < 1 OR jsonb_array_length(p_rates) > 100 THEN
    RAISE EXCEPTION 'Exchange-rate batch must contain between 1 and 100 quotes';
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_rates) AS item(value)
  LOOP
    v_from_id := NULLIF(v_item->>'from_currency_id', '')::uuid;
    v_to_id := NULLIF(v_item->>'to_currency_id', '')::uuid;
    v_rate := NULLIF(v_item->>'exchange_rate', '')::numeric;
    v_rate_type := COALESCE(NULLIF(upper(trim(v_item->>'rate_type')), ''), 'SPOT');

    IF v_from_id IS NULL OR v_to_id IS NULL OR v_rate IS NULL THEN
      RAISE EXCEPTION 'Each quote requires from_currency_id, to_currency_id and exchange_rate';
    END IF;
    v_pair_key := v_from_id::text || ':' || v_to_id::text || ':' || v_rate_type;
    IF v_pair_key = ANY(v_seen) THEN
      RAISE EXCEPTION 'Duplicate currency pair and rate type in one batch: %', v_pair_key;
    END IF;
    v_seen := array_append(v_seen, v_pair_key);

    v_result := public.upsert_company_exchange_rate(
      p_company_id,
      v_from_id,
      v_to_id,
      v_rate,
      v_rate_type,
      COALESCE(NULLIF(v_item->>'source', ''), 'MANUAL'),
      NULLIF(v_item->>'effective_from', '')::timestamptz,
      v_item->>'notes',
      p_changed_by
    );
    v_results := v_results || jsonb_build_array(v_result);
    v_count := v_count + 1;
  END LOOP;

  RETURN jsonb_build_object(
    'success', true,
    'updated', v_count,
    'rates', v_results
  );
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_company_exchange_rates_batch(uuid,jsonb,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_company_exchange_rates_batch(uuid,jsonb,uuid) TO authenticated, service_role;
