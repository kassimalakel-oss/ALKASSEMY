-- Record the currently deployed three-argument trial-balance definition as a
-- forward migration. The live catalog contains the strict base-currency guard,
-- while the last historical migration body retained in the ledger predates it.
-- This migration is intended for isolated forward-upgrade validation first;
-- it does not authorize applying migrations to production.

CREATE OR REPLACE FUNCTION public.get_trial_balance(
  p_company_id uuid,
  p_start_date date DEFAULT NULL,
  p_end_date date DEFAULT NULL
)
RETURNS TABLE(
  account_id uuid,
  account_code character varying,
  account_name character varying,
  account_name_ar character varying,
  account_type character varying,
  is_parent boolean,
  is_contra boolean,
  opening_debit numeric,
  opening_credit numeric,
  period_debit numeric,
  period_credit numeric,
  closing_debit numeric,
  closing_credit numeric
)
LANGUAGE plpgsql
STABLE
SET search_path = public, pg_temp
AS $$
DECLARE
  v_base text;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.user_profiles up
    WHERE up.id = auth.uid()
      AND up.company_id = p_company_id
      AND COALESCE(up.is_active, false) = true
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'Not authorized for this company';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code, ''), c.code)
  INTO v_base
  FROM public.company_settings cs
  LEFT JOIN public.currencies c ON c.id = cs.base_currency_id
  WHERE cs.company_id = p_company_id
  ORDER BY cs.updated_at DESC NULLS LAST
  LIMIT 1;

  IF v_base IS NULL OR btrim(v_base) = '' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Company base currency is not configured';
  END IF;

  RETURN QUERY
  WITH eligible AS (
    SELECT
      jd.account_id,
      je.date,
      public.reporting_base_amount_v1(
        jd.debit,
        jd.base_currency_debit,
        COALESCE(jd.currency_code, je.currency_code, je.currency),
        v_base,
        jd.exchange_rate
      ) AS db,
      public.reporting_base_amount_v1(
        jd.credit,
        jd.base_currency_credit,
        COALESCE(jd.currency_code, je.currency_code, je.currency),
        v_base,
        jd.exchange_rate
      ) AS cr
    FROM public.journal_details jd
    JOIN public.journal_entries je ON je.id = jd.entry_id
    WHERE je.company_id = p_company_id
      AND je.is_posted = true
      AND COALESCE(je.is_deleted, false) = false
      AND (p_end_date IS NULL OR je.date <= p_end_date)
  ),
  totals AS (
    SELECT
      e.account_id,
      COALESCE(SUM(e.db) FILTER (WHERE p_start_date IS NOT NULL AND e.date < p_start_date), 0) AS od,
      COALESCE(SUM(e.cr) FILTER (WHERE p_start_date IS NOT NULL AND e.date < p_start_date), 0) AS oc,
      COALESCE(SUM(e.db) FILTER (WHERE p_start_date IS NULL OR e.date >= p_start_date), 0) AS pd,
      COALESCE(SUM(e.cr) FILTER (WHERE p_start_date IS NULL OR e.date >= p_start_date), 0) AS pc
    FROM eligible e
    GROUP BY e.account_id
  )
  SELECT
    ca.id,
    ca.code::varchar,
    ca.name::varchar,
    ca.name_ar::varchar,
    ca.type::varchar,
    COALESCE(ca.is_parent, false),
    COALESCE(ca.is_contra, false),
    GREATEST(COALESCE(t.od, 0) - COALESCE(t.oc, 0), 0),
    GREATEST(COALESCE(t.oc, 0) - COALESCE(t.od, 0), 0),
    COALESCE(t.pd, 0),
    COALESCE(t.pc, 0),
    GREATEST(COALESCE(t.od, 0) - COALESCE(t.oc, 0) + COALESCE(t.pd, 0) - COALESCE(t.pc, 0), 0),
    GREATEST(-(COALESCE(t.od, 0) - COALESCE(t.oc, 0) + COALESCE(t.pd, 0) - COALESCE(t.pc, 0)), 0)
  FROM public.chart_of_accounts ca
  LEFT JOIN totals t ON t.account_id = ca.id
  WHERE ca.company_id = p_company_id
    AND COALESCE(ca.is_active, true) = true
    AND abs(COALESCE(t.od, 0) - COALESCE(t.oc, 0)) + COALESCE(t.pd, 0) + COALESCE(t.pc, 0) > 0.0000001
  ORDER BY ca.code;
END;
$$;
