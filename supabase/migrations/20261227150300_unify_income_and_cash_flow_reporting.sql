-- Unified, base-currency income statement and cash-flow RPCs.
-- Opening balances are cumulative by date; fiscal-period filters apply only to period movements.

CREATE OR REPLACE FUNCTION public.get_income_statement(
  p_company_id uuid,
  p_start_date date,
  p_end_date date,
  p_period_id uuid DEFAULT NULL,
  p_cash_box_id uuid DEFAULT NULL,
  p_branch_id uuid DEFAULT NULL,
  p_cost_center_id uuid DEFAULT NULL,
  p_excluded_entry_types text[] DEFAULT NULL
) RETURNS json
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_base text;
  v_revenue jsonb := '[]'::jsonb;
  v_expenses jsonb := '[]'::jsonb;
  v_total_revenue numeric := 0;
  v_total_expenses numeric := 0;
BEGIN
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date < p_start_date THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Invalid income statement date range';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''), c.code, 'YER')
    INTO v_base
  FROM public.company_settings cs
  LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
  WHERE cs.company_id=p_company_id
  ORDER BY cs.updated_at DESC NULLS LAST
  LIMIT 1;
  v_base := COALESCE(v_base,'YER');

  WITH movements AS (
    SELECT
      ca.id AS account_id,
      ca.code::text AS account_code,
      ca.name::text AS account_name,
      ca.name_ar::text AS account_name_ar,
      lower(ca.type::text) AS account_type,
      SUM(public.reporting_base_amount_v1(
        jd.debit, jd.base_currency_debit,
        COALESCE(jd.currency_code,je.currency_code,je.currency),
        v_base, COALESCE(jd.exchange_rate,je.exchange_rate)
      )) AS debit_base,
      SUM(public.reporting_base_amount_v1(
        jd.credit, jd.base_currency_credit,
        COALESCE(jd.currency_code,je.currency_code,je.currency),
        v_base, COALESCE(jd.exchange_rate,je.exchange_rate)
      )) AS credit_base
    FROM public.chart_of_accounts ca
    JOIN public.journal_details jd ON jd.account_id=ca.id
    JOIN public.journal_entries je ON je.id=jd.entry_id
    WHERE ca.company_id=p_company_id
      AND COALESCE(ca.is_active,true)=true
      AND COALESCE(ca.is_parent,false)=false
      AND lower(ca.type::text) IN ('revenue','expense')
      AND je.company_id=p_company_id
      AND je.is_posted=true
      AND COALESCE(je.is_deleted,false)=false
      AND je.date BETWEEN p_start_date AND p_end_date
      AND (p_period_id IS NULL OR je.period_id=p_period_id OR je.period_id IS NULL)
      AND (p_cash_box_id IS NULL OR COALESCE(jd.cash_box_id,je.cash_box_id)=p_cash_box_id)
      AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
      AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
      AND (p_excluded_entry_types IS NULL OR je.entry_type IS NULL
           OR NOT (je.entry_type=ANY(p_excluded_entry_types)))
    GROUP BY ca.id,ca.code,ca.name,ca.name_ar,ca.type
  ),
  normalized AS (
    SELECT *,
      CASE WHEN account_type='revenue' THEN credit_base-debit_base
           ELSE debit_base-credit_base END AS amount
    FROM movements
  )
  SELECT
    COALESCE(jsonb_agg(jsonb_build_object(
      'account_id',account_id,
      'account_code',account_code,
      'account_name',account_name,
      'account_name_ar',account_name_ar,
      'balance',amount
    ) ORDER BY account_code) FILTER (WHERE account_type='revenue'),'[]'::jsonb),
    COALESCE(SUM(amount) FILTER (WHERE account_type='revenue'),0),
    COALESCE(jsonb_agg(jsonb_build_object(
      'account_id',account_id,
      'account_code',account_code,
      'account_name',account_name,
      'account_name_ar',account_name_ar,
      'balance',amount
    ) ORDER BY account_code) FILTER (WHERE account_type='expense'),'[]'::jsonb),
    COALESCE(SUM(amount) FILTER (WHERE account_type='expense'),0)
  INTO v_revenue,v_total_revenue,v_expenses,v_total_expenses
  FROM normalized
  WHERE abs(amount)>0.0000001;

  RETURN json_build_object(
    'base_currency_code',v_base,
    'revenue',v_revenue,
    'expenses',v_expenses,
    'total_revenue',v_total_revenue,
    'total_expenses',v_total_expenses,
    'net_income',v_total_revenue-v_total_expenses
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_cash_flow(
  p_company_id uuid,
  p_start_date date,
  p_end_date date,
  p_period_id uuid DEFAULT NULL,
  p_cash_box_id uuid DEFAULT NULL,
  p_branch_id uuid DEFAULT NULL,
  p_cost_center_id uuid DEFAULT NULL,
  p_excluded_entry_types text[] DEFAULT NULL
) RETURNS json
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_base text;
  v_opening numeric := 0;
  v_closing numeric := 0;
  v_operating numeric := 0;
  v_investing numeric := 0;
  v_financing numeric := 0;
  v_details jsonb := '[]'::jsonb;
BEGIN
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date < p_start_date THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Invalid cash flow date range';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''), c.code, 'YER')
    INTO v_base
  FROM public.company_settings cs
  LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
  WHERE cs.company_id=p_company_id
  ORDER BY cs.updated_at DESC NULLS LAST
  LIMIT 1;
  v_base := COALESCE(v_base,'YER');

  WITH eligible AS (
    SELECT
      je.id AS entry_id,
      je.date AS entry_date,
      je.period_id,
      jd.account_id,
      ca.code::text AS account_code,
      ca.name::text AS account_name,
      ca.name_ar::text AS account_name_ar,
      lower(ca.type::text) AS account_type,
      public.reporting_base_amount_v1(
        jd.debit,jd.base_currency_debit,
        COALESCE(jd.currency_code,je.currency_code,je.currency),
        v_base,COALESCE(jd.exchange_rate,je.exchange_rate)
      ) AS debit_base,
      public.reporting_base_amount_v1(
        jd.credit,jd.base_currency_credit,
        COALESCE(jd.currency_code,je.currency_code,je.currency),
        v_base,COALESCE(jd.exchange_rate,je.exchange_rate)
      ) AS credit_base
    FROM public.journal_entries je
    JOIN public.journal_details jd ON jd.entry_id=je.id
    JOIN public.chart_of_accounts ca ON ca.id=jd.account_id
    WHERE je.company_id=p_company_id
      AND ca.company_id=p_company_id
      AND je.is_posted=true
      AND COALESCE(je.is_deleted,false)=false
      AND je.date<=p_end_date
      AND (p_cash_box_id IS NULL OR COALESCE(jd.cash_box_id,je.cash_box_id)=p_cash_box_id)
      AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
      AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
      AND (p_excluded_entry_types IS NULL OR je.entry_type IS NULL
           OR NOT (je.entry_type=ANY(p_excluded_entry_types)))
  ),
  cash_balances AS (
    SELECT
      COALESCE(SUM(debit_base-credit_base) FILTER (WHERE entry_date<p_start_date),0) AS opening_balance,
      COALESCE(SUM(debit_base-credit_base),0) AS closing_balance
    FROM eligible
    WHERE account_type='asset' AND account_code LIKE '11%'
  ),
  period_lines AS (
    SELECT e.*
    FROM eligible e
    WHERE e.entry_date BETWEEN p_start_date AND p_end_date
      AND (p_period_id IS NULL OR e.period_id=p_period_id OR e.period_id IS NULL)
  ),
  entry_cash AS (
    SELECT entry_id,SUM(debit_base-credit_base) AS cash_delta
    FROM period_lines
    WHERE account_type='asset' AND account_code LIKE '11%'
    GROUP BY entry_id
  ),
  counterpart_lines AS (
    SELECT
      entry_id,account_id,account_code,account_name,account_name_ar,account_type,
      CASE
        WHEN account_type='asset' AND account_code LIKE '15%' THEN 'investing'
        WHEN account_type='equity' OR (account_type='liability' AND account_code LIKE '25%') THEN 'financing'
        ELSE 'operating'
      END AS category,
      SUM(abs(debit_base)+abs(credit_base)) AS weight
    FROM period_lines
    WHERE NOT (account_type='asset' AND account_code LIKE '11%')
    GROUP BY entry_id,account_id,account_code,account_name,account_name_ar,account_type
  ),
  entry_weights AS (
    SELECT entry_id,SUM(weight) AS total_weight
    FROM counterpart_lines
    GROUP BY entry_id
  ),
  allocations AS (
    SELECT
      c.category,c.account_id,c.account_code,c.account_name,c.account_name_ar,
      ec.cash_delta*c.weight/w.total_weight AS amount
    FROM counterpart_lines c
    JOIN entry_cash ec ON ec.entry_id=c.entry_id
    JOIN entry_weights w ON w.entry_id=c.entry_id
    WHERE w.total_weight>0
  ),
  unallocated AS (
    SELECT
      'operating'::text AS category,
      NULL::uuid AS account_id,
      'UNCLASSIFIED'::text AS account_code,
      'Unclassified cash movement'::text AS account_name,
      'Unclassified cash movement'::text AS account_name_ar,
      ec.cash_delta AS amount
    FROM entry_cash ec
    LEFT JOIN entry_weights w ON w.entry_id=ec.entry_id
    WHERE COALESCE(w.total_weight,0)<=0
      AND abs(ec.cash_delta)>0.0000001
  ),
  all_allocations AS (
    SELECT * FROM allocations
    UNION ALL
    SELECT * FROM unallocated
  ),
  totals AS (
    SELECT
      COALESCE(SUM(amount) FILTER (WHERE category='operating'),0) AS operating,
      COALESCE(SUM(amount) FILTER (WHERE category='investing'),0) AS investing,
      COALESCE(SUM(amount) FILTER (WHERE category='financing'),0) AS financing
    FROM all_allocations
  ),
  detail_rows AS (
    SELECT category,account_id,account_code,account_name,account_name_ar,SUM(amount) AS amount
    FROM all_allocations
    GROUP BY category,account_id,account_code,account_name,account_name_ar
  )
  SELECT
    cb.opening_balance,
    cb.closing_balance,
    t.operating,
    t.investing,
    t.financing,
    COALESCE(jsonb_agg(jsonb_build_object(
      'category',d.category,
      'account_id',d.account_id,
      'account_code',d.account_code,
      'account_name',d.account_name,
      'account_name_ar',d.account_name_ar,
      'amount',d.amount
    ) ORDER BY d.category,d.account_code) FILTER (WHERE d.account_code IS NOT NULL),'[]'::jsonb)
  INTO v_opening,v_closing,v_operating,v_investing,v_financing,v_details
  FROM cash_balances cb
  CROSS JOIN totals t
  LEFT JOIN detail_rows d ON true
  GROUP BY cb.opening_balance,cb.closing_balance,t.operating,t.investing,t.financing;

  RETURN json_build_object(
    'base_currency_code',v_base,
    'operating_cash_flow',v_operating,
    'investing_cash_flow',v_investing,
    'financing_cash_flow',v_financing,
    'net_cash_flow',v_operating+v_investing+v_financing,
    'opening_cash_balance',v_opening,
    'closing_cash_balance',v_closing,
    'details',v_details
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_income_statement(uuid,date,date,uuid,uuid,uuid,uuid,text[]) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_income_statement(uuid,date,date,uuid,uuid,uuid,uuid,text[]) TO authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_cash_flow(uuid,date,date,uuid,uuid,uuid,uuid,text[]) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_cash_flow(uuid,date,date,uuid,uuid,uuid,uuid,text[]) TO authenticated,service_role;
