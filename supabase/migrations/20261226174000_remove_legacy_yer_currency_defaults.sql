-- A company-selected base currency is mandatory. Legacy YER defaults are
-- not valid substitutes for a missing tenant currency.
DO $$
DECLARE
  v_row record;
  v_definition text;
  v_original text;
BEGIN
  FOR v_row IN
    SELECT p.oid
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND (
        pg_get_functiondef(p.oid) ILIKE '%COALESCE(NULLIF(cs.base_currency_code%'
        OR pg_get_functiondef(p.oid) ILIKE '%COALESCE(jd.currency_code,%YER%'
      )
  LOOP
    v_definition := pg_get_functiondef(v_row.oid);
    v_original := v_definition;
    v_definition := replace(v_definition,
      'COALESCE(NULLIF(cs.base_currency_code,''),cur.code,''YER'')',
      'COALESCE(NULLIF(cs.base_currency_code,''),cur.code)');
    v_definition := replace(v_definition,
      'COALESCE(NULLIF(cs.base_currency_code, ''''), cur.code, ''YER'')',
      'COALESCE(NULLIF(cs.base_currency_code, ''''), cur.code)');
    v_definition := replace(v_definition,
      'COALESCE(NULLIF(cs.base_currency_code,''),c.code,''YER'')',
      'COALESCE(NULLIF(cs.base_currency_code,''),c.code)');
    v_definition := replace(v_definition,
      'COALESCE(NULLIF(cs.base_currency_code, ''''), c.code, ''YER'')',
      'COALESCE(NULLIF(cs.base_currency_code, ''''), c.code)');
    v_definition := replace(v_definition,
      'COALESCE(jd.currency_code,''YER'')',
      'COALESCE(jd.currency_code,v_base_currency)');
    IF v_definition <> v_original THEN EXECUTE v_definition; END IF;
  END LOOP;
END;
$$;

DO $$
DECLARE
  v_oid regprocedure;
  v_definition text;
BEGIN
  v_oid := to_regprocedure('public.create_company_with_owner(text,text,text,text)');
  IF v_oid IS NULL THEN RAISE EXCEPTION 'create_company_with_owner signature not found'; END IF;
  v_definition := pg_get_functiondef(v_oid);
  v_definition := replace(
    v_definition,
    'p_base_currency_code text DEFAULT NULL::text',
    'p_base_currency_code text'
  );
  v_definition := replace(
    v_definition,
    'COALESCE(p_base_currency_code, ''YER'')',
    'p_base_currency_code'
  );
  v_definition := replace(
    v_definition,
    'COALESCE(p_base_currency_code,''YER'')',
    'p_base_currency_code'
  );
  IF position('p_base_currency_code text DEFAULT ''YER''' in v_definition) > 0 OR
     position('COALESCE(p_base_currency_code' in v_definition) > 0 THEN
    RAISE EXCEPTION 'Company registration still has a default base currency';
  END IF;
  EXECUTE v_definition;
END;
$$;

DO $$
DECLARE
  v_oid regprocedure;
  v_definition text;
  v_original text;
BEGIN
  v_oid := to_regprocedure('public.create_default_company_entities(uuid,uuid)');
  IF v_oid IS NOT NULL THEN
    v_definition := pg_get_functiondef(v_oid);
    v_original := v_definition;
    v_definition := replace(v_definition,
      'COALESCE(currency_code, ''YER'')',
      'currency_code');
    v_definition := replace(v_definition,
      'IF v_currency_code IS NULL THEN',
      'IF v_currency_code IS NULL OR btrim(v_currency_code) = '''' THEN');
    IF v_definition <> v_original THEN EXECUTE v_definition; END IF;
  END IF;

  v_oid := to_regprocedure('public.sync_purchase_invoice_create_v1(uuid,jsonb)');
  v_definition := pg_get_functiondef(v_oid);
  v_original := v_definition;
  v_definition := replace(v_definition,
    'COALESCE(NULLIF(p_payload->''header''->>''currency'', ''''), ''YER'')',
    'COALESCE(NULLIF(p_payload->''header''->>''currency'', ''''), (SELECT cs.base_currency_code FROM public.company_settings cs WHERE cs.company_id=v_company_id))');
  IF v_definition <> v_original THEN EXECUTE v_definition; END IF;

  v_oid := to_regprocedure('public.sync_purchase_invoice_update_internal_v1(uuid,jsonb)');
  v_definition := pg_get_functiondef(v_oid);
  v_original := v_definition;
  v_definition := replace(v_definition,
    'COALESCE(NULLIF(v_header->>''currency'',''''),''YER'')',
    'COALESCE(NULLIF(v_header->>''currency'',''''),(SELECT cs.base_currency_code FROM public.company_settings cs WHERE cs.company_id=v_company_id))');
  IF v_definition <> v_original THEN EXECUTE v_definition; END IF;

  v_oid := to_regprocedure('public.sync_sales_invoice_create_v1(uuid,jsonb)');
  v_definition := pg_get_functiondef(v_oid);
  v_original := v_definition;
  v_definition := replace(v_definition,
    'COALESCE(NULLIF(p_payload->''header''->>''currency'', ''''), ''YER'')',
    'COALESCE(NULLIF(p_payload->''header''->>''currency'', ''''), (SELECT cs.base_currency_code FROM public.company_settings cs WHERE cs.company_id=v_company_id))');
  IF v_definition <> v_original THEN EXECUTE v_definition; END IF;
END;
$$;
