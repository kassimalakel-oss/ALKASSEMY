-- Financial reporting contract: cash-flow activities reconcile to posted cash movement,
-- both sales-return sources expose the report columns, and posted journals remain balanced.
DO $$
DECLARE
  v_income_definition text;
  v_cash_flow_definition text;
  v_bad_cash_entries bigint;
  v_missing_columns bigint;
  v_unbalanced_entries bigint;
BEGIN
  IF to_regprocedure('public.get_cash_flow(uuid,date,date,uuid,uuid,uuid,uuid,text[])') IS NULL THEN
    RAISE EXCEPTION 'Financial reporting contract missing get_cash_flow RPC';
  END IF;

  SELECT pg_get_functiondef('public.get_income_statement(uuid,date,date,uuid,uuid,uuid,uuid,text[])'::regprocedure)
    INTO v_income_definition;
  IF position('reporting_base_amount_v1' in v_income_definition)=0
     OR position('base_currency_debit' in v_income_definition)=0
     OR position('je.period_id IS NULL' in v_income_definition)=0 THEN
    RAISE EXCEPTION 'Income statement must use base-currency snapshots and include legacy period-null movements';
  END IF;

  SELECT pg_get_functiondef('public.get_cash_flow(uuid,date,date,uuid,uuid,uuid,uuid,text[])'::regprocedure)
    INTO v_cash_flow_definition;
  IF position('reporting_base_amount_v1' in v_cash_flow_definition)=0
     OR position('opening_cash_balance' in v_cash_flow_definition)=0
     OR position('period_id IS NULL' in v_cash_flow_definition)=0
     OR position('is_deleted' in v_cash_flow_definition)=0
     OR position('cash_delta*(abs(p.debit_base)+abs(p.credit_base))/NULLIF(ec.counterpart_weight,0)' in v_cash_flow_definition)=0
     OR position('p.account_type=''asset'' AND p.code LIKE ''15%''' in v_cash_flow_definition)=0
     OR position('p.account_type=''equity'' OR (p.account_type=''liability'' AND p.code LIKE ''25%'')' in v_cash_flow_definition)=0 THEN
    RAISE EXCEPTION 'Cash flow RPC must reconcile base-currency movements and cumulative opening balances';
  END IF;

  WITH posted_lines AS (
    SELECT
      je.id AS entry_id,
      jd.account_id,
      coa.code,
      coa.type,
      COALESCE(jd.base_currency_debit,
               jd.debit / NULLIF(COALESCE(jd.exchange_rate, je.exchange_rate, 1), 0), 0) AS debit_base,
      COALESCE(jd.base_currency_credit,
               jd.credit / NULLIF(COALESCE(jd.exchange_rate, je.exchange_rate, 1), 0), 0) AS credit_base
    FROM public.journal_entries je
    JOIN public.journal_details jd ON jd.entry_id = je.id
    JOIN public.chart_of_accounts coa ON coa.id = jd.account_id
    WHERE je.is_posted = true
      AND COALESCE(je.is_deleted, false) = false
  ),
  cash_entries AS (
    SELECT
      entry_id,
      SUM(CASE WHEN code LIKE '11%' THEN debit_base - credit_base ELSE 0 END) AS cash_delta,
      SUM(CASE WHEN code NOT LIKE '11%'
               AND NOT (type = 'asset' AND code LIKE '15%')
               AND NOT (type = 'equity' OR (type = 'liability' AND code LIKE '25%'))
               THEN credit_base - debit_base ELSE 0 END) AS operating_cash_flow,
      SUM(CASE WHEN type = 'asset' AND code LIKE '15%'
               THEN credit_base - debit_base ELSE 0 END) AS investing_cash_flow,
      SUM(CASE WHEN type = 'equity' OR (type = 'liability' AND code LIKE '25%')
               THEN credit_base - debit_base ELSE 0 END) AS financing_cash_flow,
      SUM(CASE WHEN code NOT LIKE '11%' THEN debit_base + credit_base ELSE 0 END) AS counterpart_weight
    FROM posted_lines
    GROUP BY entry_id
  )
  SELECT COUNT(*)
  INTO v_bad_cash_entries
  FROM cash_entries
  WHERE ABS(cash_delta) > 0.01
    AND (
      counterpart_weight <= 0
      OR ABS(cash_delta - operating_cash_flow
                         - investing_cash_flow
                         - financing_cash_flow) > 0.01
    );

  IF v_bad_cash_entries > 0 THEN
    RAISE EXCEPTION 'Cash-flow activity reconciliation failed for % posted entries', v_bad_cash_entries;
  END IF;

  SELECT COUNT(*)
  INTO v_missing_columns
  FROM (
    VALUES
      ('sales_returns', 'return_date'),
      ('sales_returns', 'total_amount'),
      ('sales_returns', 'exchange_rate'),
      ('pos_returns', 'created_at'),
      ('pos_returns', 'total_amount'),
      ('pos_returns', 'exchange_rate'),
      ('pos_returns', 'is_posted')
  ) AS required(table_name, column_name)
  WHERE NOT EXISTS (
    SELECT 1
    FROM information_schema.columns c
    WHERE c.table_schema = 'public'
      AND c.table_name = required.table_name
      AND c.column_name = required.column_name
  );

  IF v_missing_columns > 0 THEN
    RAISE EXCEPTION 'Sales-return report schema is missing % required columns', v_missing_columns;
  END IF;

  SELECT COUNT(*)
  INTO v_unbalanced_entries
  FROM (
    SELECT je.id
    FROM public.journal_entries je
    JOIN public.journal_details jd ON jd.entry_id = je.id
    WHERE je.is_posted = true
      AND COALESCE(je.is_deleted, false) = false
    GROUP BY je.id
    HAVING ABS(
      SUM(COALESCE(jd.base_currency_debit, jd.debit / NULLIF(COALESCE(jd.exchange_rate, je.exchange_rate, 1), 0), 0))
      -
      SUM(COALESCE(jd.base_currency_credit, jd.credit / NULLIF(COALESCE(jd.exchange_rate, je.exchange_rate, 1), 0), 0))
    ) > 0.01
  ) unbalanced;

  IF v_unbalanced_entries > 0 THEN
    RAISE EXCEPTION 'Found % unbalanced posted journal entries', v_unbalanced_entries;
  END IF;
END;
$$;
