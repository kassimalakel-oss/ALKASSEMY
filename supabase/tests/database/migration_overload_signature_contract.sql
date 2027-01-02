DO $$
DECLARE
  v_convert_overloads integer;
  v_trial_overloads integer;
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

  RAISE NOTICE 'MIGRATION_OVERLOAD_SIGNATURE_CONTRACT: PASS';
END;
$$;
