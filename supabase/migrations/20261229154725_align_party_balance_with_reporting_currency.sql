CREATE OR REPLACE FUNCTION public.rpc_get_party_balance(
  p_company_id uuid,
  p_party_id uuid,
  p_party_type text,
  p_as_of_date date,
  p_period_id uuid DEFAULT NULL,
  p_cash_box_id uuid DEFAULT NULL,
  p_branch_id uuid DEFAULT NULL,
  p_cost_center_id uuid DEFAULT NULL
)
RETURNS numeric
LANGUAGE plpgsql
STABLE
SET search_path TO pg_catalog, public, auth, extensions, private, pg_temp
AS $function$
DECLARE
  v_balance numeric;
  v_party_company uuid;
  v_roles text[];
  v_base text;
BEGIN
  IF p_party_type IS NULL OR p_party_type NOT IN ('customer','supplier') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Party type must be customer or supplier';
  END IF;
  IF p_company_id IS NULL OR p_party_id IS NULL OR p_as_of_date IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22004', MESSAGE='Company, party and as-of date are required';
  END IF;

  SELECT p.company_id, COALESCE(p.roles, ARRAY[]::text[])
    INTO v_party_company, v_roles
  FROM public.parties p WHERE p.id = p_party_id;
  IF NOT FOUND OR v_party_company IS DISTINCT FROM p_company_id THEN
    RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='Party does not belong to the requested company';
  END IF;
  IF NOT (p_party_type = ANY(v_roles)) THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='Party does not have the requested accounting role';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''), c.code, 'YER')
    INTO v_base
  FROM public.company_settings cs
  LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
  WHERE cs.company_id=p_company_id
  ORDER BY cs.updated_at DESC NULLS LAST
  LIMIT 1;
  v_base := COALESCE(v_base,'YER');

  SELECT COALESCE(SUM(
    CASE WHEN p_party_type='customer'
      THEN public.reporting_base_amount_v1(
        jd.debit,jd.base_currency_debit,
        COALESCE(jd.currency_code,je.currency_code,je.currency),
        v_base,COALESCE(jd.exchange_rate,je.exchange_rate)
      ) - public.reporting_base_amount_v1(
        jd.credit,jd.base_currency_credit,
        COALESCE(jd.currency_code,je.currency_code,je.currency),
        v_base,COALESCE(jd.exchange_rate,je.exchange_rate)
      )
      ELSE public.reporting_base_amount_v1(
        jd.credit,jd.base_currency_credit,
        COALESCE(jd.currency_code,je.currency_code,je.currency),
        v_base,COALESCE(jd.exchange_rate,je.exchange_rate)
      ) - public.reporting_base_amount_v1(
        jd.debit,jd.base_currency_debit,
        COALESCE(jd.currency_code,je.currency_code,je.currency),
        v_base,COALESCE(jd.exchange_rate,je.exchange_rate)
      )
    END
  ),0)
  INTO v_balance
  FROM public.journal_details jd
  JOIN public.journal_entries je ON je.id=jd.entry_id
  WHERE je.company_id=p_company_id
    AND jd.party_id=p_party_id
    AND jd.party_type=p_party_type
    AND je.is_posted=true
    AND je.is_deleted=false
    AND je.date<=p_as_of_date
    AND (p_period_id IS NULL OR je.period_id=p_period_id)
    AND (p_cash_box_id IS NULL OR je.cash_box_id=p_cash_box_id)
    AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
    AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id);

  RETURN ROUND(v_balance,2);
END;
$function$;
