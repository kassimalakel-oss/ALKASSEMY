-- Signature, implementation, and security contract for the overloaded reporting
-- and currency RPCs. Name-level overload counts alone are not sufficient.
DO $$
DECLARE
  v_convert_overloads integer;
  v_trial_overloads integer;
  v_convert_legacy text;
  v_convert_company text;
  v_trial_range text;
  v_trial_as_of text;
  v_convert_legacy_secdef boolean;
  v_convert_company_secdef boolean;
  v_trial_range_secdef boolean;
  v_trial_as_of_secdef boolean;
  v_convert_legacy_volatility "char";
  v_convert_company_volatility "char";
  v_trial_range_volatility "char";
  v_trial_as_of_volatility "char";
  v_trial_range_compact text;
  v_convert_legacy_compact text;
  v_convert_company_compact text;
BEGIN
  SELECT count(*) INTO v_convert_overloads
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'convert_currency'
    AND pg_get_function_identity_arguments(p.oid) IN (
      'p_amount numeric, p_from_currency_code text, p_to_currency_code text',
      'p_company_id uuid, p_amount numeric, p_from_currency_code text, p_to_currency_code text, p_effective_at timestamp with time zone'
    );

  IF v_convert_overloads <> 2 OR (
    SELECT count(*) FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'convert_currency'
  ) <> 2 THEN
    RAISE EXCEPTION 'Expected exactly the legacy 3-argument and company-scoped 5-argument convert_currency overloads; found % matching expected signatures', v_convert_overloads;
  END IF;

  SELECT pg_get_functiondef(p.oid), p.prosecdef, p.provolatile
  INTO v_convert_legacy, v_convert_legacy_secdef, v_convert_legacy_volatility
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'convert_currency'
    AND pg_get_function_identity_arguments(p.oid) =
      'p_amount numeric, p_from_currency_code text, p_to_currency_code text';

  SELECT pg_get_functiondef(p.oid), p.prosecdef, p.provolatile
  INTO v_convert_company, v_convert_company_secdef, v_convert_company_volatility
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'convert_currency'
    AND pg_get_function_identity_arguments(p.oid) =
      'p_company_id uuid, p_amount numeric, p_from_currency_code text, p_to_currency_code text, p_effective_at timestamp with time zone';

  IF v_convert_legacy IS NULL OR v_convert_company IS NULL THEN
    RAISE EXCEPTION 'A required convert_currency overload definition is missing';
  END IF;
  IF v_convert_legacy_secdef OR v_convert_company_secdef
     OR v_convert_legacy_volatility <> 's' OR v_convert_company_volatility <> 's' THEN
    RAISE EXCEPTION 'convert_currency overload security/volatility attributes drifted';
  END IF;
  v_convert_legacy_compact := regexp_replace(lower(v_convert_legacy), '[[:space:]]+', '', 'g');
  v_convert_company_compact := regexp_replace(lower(v_convert_company), '[[:space:]]+', '', 'g');
  IF position('round_currency_amount(p_amount,p_to_currency_code)' IN v_convert_legacy_compact) = 0
     OR position('company context is required' IN lower(v_convert_legacy)) = 0 THEN
    RAISE EXCEPTION 'Legacy convert_currency overload no longer enforces company context and target-currency rounding';
  END IF;
  IF position('get_company_exchange_rate' IN lower(v_convert_company)) = 0
     OR position('round_currency_amount(p_amount*v_rate,p_to_currency_code)' IN v_convert_company_compact) = 0 THEN
    RAISE EXCEPTION 'Company-scoped convert_currency overload no longer uses company rates and target-currency rounding';
  END IF;

  SELECT count(*) INTO v_trial_overloads
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'get_trial_balance'
    AND pg_get_function_identity_arguments(p.oid) IN (
      'p_company_id uuid, p_as_of_date date, p_period_id uuid, p_cash_box_id uuid, p_branch_id uuid, p_cost_center_id uuid',
      'p_company_id uuid, p_start_date date, p_end_date date'
    );

  IF v_trial_overloads <> 2 OR (
    SELECT count(*) FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'get_trial_balance'
  ) <> 2 THEN
    RAISE EXCEPTION 'Expected exactly the 6-argument as-of and 3-argument date-range get_trial_balance overloads; found % matching expected signatures', v_trial_overloads;
  END IF;

  SELECT pg_get_functiondef(p.oid), p.prosecdef, p.provolatile
  INTO v_trial_range, v_trial_range_secdef, v_trial_range_volatility
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'get_trial_balance'
    AND pg_get_function_identity_arguments(p.oid) =
      'p_company_id uuid, p_start_date date, p_end_date date';

  SELECT pg_get_functiondef(p.oid), p.prosecdef, p.provolatile
  INTO v_trial_as_of, v_trial_as_of_secdef, v_trial_as_of_volatility
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'get_trial_balance'
    AND pg_get_function_identity_arguments(p.oid) =
      'p_company_id uuid, p_as_of_date date, p_period_id uuid, p_cash_box_id uuid, p_branch_id uuid, p_cost_center_id uuid';

  IF v_trial_range IS NULL OR v_trial_as_of IS NULL THEN
    RAISE EXCEPTION 'A required get_trial_balance overload definition is missing';
  END IF;
  IF v_trial_range_secdef OR NOT v_trial_as_of_secdef
     OR v_trial_range_volatility <> 's' OR v_trial_as_of_volatility <> 'v' THEN
    RAISE EXCEPTION 'get_trial_balance overload security/volatility attributes drifted';
  END IF;
  IF position('public.get_trial_balance_report_v1(' IN lower(v_trial_as_of)) = 0
     OR position('p_as_of_date' IN lower(v_trial_as_of)) = 0 THEN
    RAISE EXCEPTION 'Six-argument get_trial_balance overload no longer delegates to the as-of reporting RPC';
  END IF;

  v_trial_range_compact := regexp_replace(lower(v_trial_range), '\s+', '', 'g');
  IF position('company base currency is not configured' IN lower(v_trial_range)) = 0
     OR position('reporting_base_amount_v1' IN lower(v_trial_range)) = 0
     OR position('coalesce(v_base,''yer'')' IN v_trial_range_compact) > 0 THEN
    RAISE EXCEPTION 'Three-argument get_trial_balance must require configured base currency and must not silently fall back to YER';
  END IF;

  RAISE NOTICE 'MIGRATION_OVERLOAD_SIGNATURE_AND_BODY_CONTRACT: PASS';
END;
$$;
