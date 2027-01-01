-- Remove the remaining YER assumptions from tenant base-currency lookups,
-- journal reversals and legacy invoice payload defaults.
DO $$
DECLARE
  v_row record;
  v_definition text;
  v_original text;
BEGIN
  FOR v_row IN
    SELECT p.oid
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public'
      AND pg_get_functiondef(p.oid) ILIKE '%YER%'
  LOOP
    v_definition := pg_get_functiondef(v_row.oid);
    v_original := v_definition;

    v_definition := replace(v_definition,
      $q$COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')$q$,
      $q$COALESCE(NULLIF(cs.base_currency_code,''),cur.code)$q$);
    v_definition := replace(v_definition,
      $q$COALESCE(NULLIF(cs.base_currency_code, ''), cur.code, 'YER')$q$,
      $q$COALESCE(NULLIF(cs.base_currency_code, ''), cur.code)$q$);
    v_definition := replace(v_definition,
      $q$COALESCE(NULLIF(cs.base_currency_code,''),c.code,'YER')$q$,
      $q$COALESCE(NULLIF(cs.base_currency_code,''),c.code)$q$);
    v_definition := replace(v_definition,
      $q$COALESCE(NULLIF(cs.base_currency_code, ''), c.code, 'YER')$q$,
      $q$COALESCE(NULLIF(cs.base_currency_code, ''), c.code)$q$);
    v_definition := replace(v_definition,
      $q$COALESCE(jd.currency_code,'YER')$q$,
      $q$COALESCE(jd.currency_code,v_base_currency)$q$);
    v_definition := replace(v_definition,
      $q$COALESCE(jd.currency_code, 'YER')$q$,
      $q$COALESCE(jd.currency_code,v_base_currency)$q$);

    -- A missing base currency is a configuration error, never a YER fallback.
    v_definition := replace(v_definition,
      $q$v_base:=COALESCE(v_base,'YER');$q$,
      $q$IF v_base IS NULL OR btrim(v_base) = '' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Company base currency is not configured';
  END IF;$q$);

    -- Missing transaction currency means the company's own base currency.
    v_definition := replace(v_definition,
      $q$COALESCE(NULLIF(v_header->>'currency',''),'YER')$q$,
      $q$COALESCE(NULLIF(v_header->>'currency',''),(SELECT cs.base_currency_code FROM public.company_settings cs WHERE cs.company_id=v_company_id))$q$);
    v_definition := replace(v_definition,
      $q$COALESCE(NULLIF(p_payload->'header'->>'currency', ''), 'YER')$q$,
      $q$COALESCE(NULLIF(p_payload->'header'->>'currency', ''), (SELECT cs.base_currency_code FROM public.company_settings cs WHERE cs.company_id=v_company_id))$q$);

    IF v_definition <> v_original THEN EXECUTE v_definition; END IF;
  END LOOP;
END;
$$;
