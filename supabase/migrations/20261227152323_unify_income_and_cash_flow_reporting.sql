-- Unified income statement and cash-flow reports over canonical posted ledger snapshots.
-- Opening balances are cumulative by date; fiscal-period scope applies to period movements only.
-- This migration does not modify or reassign historical journal data.

CREATE OR REPLACE FUNCTION public.get_income_statement(
 p_company_id uuid,p_start_date date,p_end_date date,
 p_period_id uuid DEFAULT NULL,p_cash_box_id uuid DEFAULT NULL,
 p_branch_id uuid DEFAULT NULL,p_cost_center_id uuid DEFAULT NULL,
 p_excluded_entry_types text[] DEFAULT NULL
) RETURNS json
LANGUAGE plpgsql STABLE SECURITY INVOKER
SET search_path TO 'pg_catalog','public','auth','pg_temp'
AS $function$
DECLARE
 v_base text; v_revenue jsonb:='[]'::jsonb; v_expenses jsonb:='[]'::jsonb;
 v_taxes jsonb:='[]'::jsonb; v_total_revenue numeric:=0;
 v_total_expenses numeric:=0; v_total_taxes numeric:=0;
BEGIN
 IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date<p_start_date THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid income statement date range'; END IF;
 IF p_period_id IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM public.fiscal_periods fp
  WHERE fp.id=p_period_id AND fp.company_id=p_company_id AND fp.deleted_at IS NULL
 ) THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Fiscal period does not belong to company'; END IF;
 IF auth.uid() IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM public.user_profiles up WHERE up.id=auth.uid()
   AND up.company_id=p_company_id AND COALESCE(up.is_active,false)=true
 ) THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Not authorized for this company'; END IF;
 SELECT COALESCE(NULLIF(cs.base_currency_code,''),c.code) INTO v_base
 FROM public.company_settings cs LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
 WHERE cs.company_id=p_company_id ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
 IF v_base IS NULL OR btrim(v_base)='' THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Company base currency is not configured'; END IF;

 WITH eligible AS (
  SELECT ca.id account_id,ca.code account_code,ca.name account_name,ca.name_ar account_name_ar,
   lower(ca.type::text) account_type,
   public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,
    COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,
    COALESCE(jd.exchange_rate,je.exchange_rate)) debit_base,
   public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,
    COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,
    COALESCE(jd.exchange_rate,je.exchange_rate)) credit_base
  FROM public.journal_details jd
  JOIN public.journal_entries je ON je.id=jd.entry_id
  JOIN public.chart_of_accounts ca ON ca.id=jd.account_id
  WHERE je.company_id=p_company_id AND ca.company_id=p_company_id
   AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
   AND COALESCE(ca.is_active,true)=true AND COALESCE(ca.is_parent,false)=false
   AND (lower(ca.type::text) IN('revenue','expense') OR ca.code IN('2140','2145'))
   AND je.date BETWEEN p_start_date AND p_end_date
   AND (p_period_id IS NULL OR je.period_id=p_period_id OR je.period_id IS NULL)
   AND (p_cash_box_id IS NULL OR COALESCE(jd.cash_box_id,je.cash_box_id)=p_cash_box_id)
   AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
   AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
   AND (p_excluded_entry_types IS NULL OR je.entry_type IS NULL OR je.entry_type<>ALL(p_excluded_entry_types))
 ), normalized AS (
  SELECT *,CASE WHEN account_type='revenue' THEN credit_base-debit_base
   ELSE debit_base-credit_base END amount
  FROM eligible
 ), totals AS (
  SELECT account_id,account_code,account_name,account_name_ar,account_type,
   SUM(amount) amount FROM normalized GROUP BY account_id,account_code,account_name,account_name_ar,account_type
 )
 SELECT
  COALESCE(jsonb_agg(jsonb_build_object('account_id',account_id,'account_code',account_code,
   'account_name',account_name,'account_name_ar',account_name_ar,'balance',amount)
   ORDER BY account_code) FILTER(WHERE account_type='revenue' AND abs(amount)>0.0000001),'[]'::jsonb),
  COALESCE(jsonb_agg(jsonb_build_object('account_id',account_id,'account_code',account_code,
   'account_name',account_name,'account_name_ar',account_name_ar,'balance',amount)
   ORDER BY account_code) FILTER(WHERE account_type='expense' AND abs(amount)>0.0000001),'[]'::jsonb),
  COALESCE(jsonb_agg(jsonb_build_object('account_id',account_id,'account_code',account_code,
   'account_name',account_name,'account_name_ar',account_name_ar,'balance',abs(amount))
   ORDER BY account_code) FILTER(WHERE account_code IN('2140','2145') AND abs(amount)>0.0000001),'[]'::jsonb),
  COALESCE(SUM(amount) FILTER(WHERE account_type='revenue'),0),
  COALESCE(SUM(amount) FILTER(WHERE account_type='expense'),0),
  COALESCE(SUM(abs(amount)) FILTER(WHERE account_code IN('2140','2145')),0)
 INTO v_revenue,v_expenses,v_taxes,v_total_revenue,v_total_expenses,v_total_taxes
 FROM totals;
 RETURN jsonb_build_object('base_currency_code',v_base,'revenue',v_revenue,
  'expenses',v_expenses,'taxes',v_taxes,'total_revenue',v_total_revenue,
  'total_expenses',v_total_expenses,'net_income',v_total_revenue-v_total_expenses,
  'total_taxes',v_total_taxes,'net_income_before_tax',v_total_revenue-v_total_expenses+v_total_taxes,
  'net_income_after_tax',v_total_revenue-v_total_expenses,
  'start_date',p_start_date,'end_date',p_end_date)::json;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_cash_flow(
 p_company_id uuid,p_start_date date,p_end_date date,
 p_period_id uuid DEFAULT NULL,p_cash_box_id uuid DEFAULT NULL,
 p_branch_id uuid DEFAULT NULL,p_cost_center_id uuid DEFAULT NULL,
 p_excluded_entry_types text[] DEFAULT NULL
) RETURNS json
LANGUAGE plpgsql STABLE SECURITY INVOKER
SET search_path TO 'pg_catalog','public','auth','pg_temp'
AS $function$
DECLARE
 v_base text; v_opening numeric:=0; v_closing numeric:=0; v_net numeric:=0;
 v_operating numeric:=0; v_investing numeric:=0; v_financing numeric:=0;
 v_details jsonb:='[]'::jsonb; v_unclassified boolean:=false;
BEGIN
 IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date<p_start_date THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid cash-flow date range'; END IF;
 IF p_period_id IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM public.fiscal_periods fp
  WHERE fp.id=p_period_id AND fp.company_id=p_company_id AND fp.deleted_at IS NULL
 ) THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Fiscal period does not belong to company'; END IF;
 IF auth.uid() IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM public.user_profiles up WHERE up.id=auth.uid()
   AND up.company_id=p_company_id AND COALESCE(up.is_active,false)=true
 ) THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Not authorized for this company'; END IF;
 SELECT COALESCE(NULLIF(cs.base_currency_code,''),c.code) INTO v_base
 FROM public.company_settings cs LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
 WHERE cs.company_id=p_company_id ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
 IF v_base IS NULL OR btrim(v_base)='' THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Company base currency is not configured'; END IF;

 WITH eligible AS (
  SELECT jd.account_id,ca.code,ca.name,ca.name_ar,lower(ca.type::text) account_type,
   je.id entry_id,je.date entry_date,je.period_id,
   public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,
    COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,
    COALESCE(jd.exchange_rate,je.exchange_rate)) debit_base,
   public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,
    COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,
    COALESCE(jd.exchange_rate,je.exchange_rate)) credit_base
  FROM public.journal_details jd JOIN public.journal_entries je ON je.id=jd.entry_id
  JOIN public.chart_of_accounts ca ON ca.id=jd.account_id
  WHERE je.company_id=p_company_id AND ca.company_id=p_company_id
   AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
   AND COALESCE(ca.is_active,true)=true AND COALESCE(ca.is_parent,false)=false
   AND je.date<=p_end_date
   AND (p_cash_box_id IS NULL OR COALESCE(jd.cash_box_id,je.cash_box_id)=p_cash_box_id)
   AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
   AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
   AND (p_excluded_entry_types IS NULL OR je.entry_type IS NULL OR je.entry_type<>ALL(p_excluded_entry_types))
 ), opening AS (
  SELECT COALESCE(SUM(debit_base-credit_base),0) amount
  FROM eligible WHERE account_type='asset' AND code LIKE '11%' AND entry_date<p_start_date
 ), period_lines AS (
  SELECT e.* FROM eligible e WHERE e.entry_date BETWEEN p_start_date AND p_end_date
   AND (p_period_id IS NULL OR e.period_id=p_period_id OR e.period_id IS NULL)
 ), entry_cash AS (
  SELECT entry_id,
   COALESCE(SUM(debit_base-credit_base) FILTER(WHERE account_type='asset' AND code LIKE '11%'),0) cash_delta,
   COALESCE(SUM(abs(debit_base)+abs(credit_base)) FILTER(WHERE NOT(account_type='asset' AND code LIKE '11%')),0) counterpart_weight
  FROM period_lines GROUP BY entry_id
 ), allocated AS (
  SELECT p.account_id,p.code,p.name,p.name_ar,
   CASE WHEN p.account_type='asset' AND p.code LIKE '15%' THEN 'investing'
    WHEN p.account_type='equity' OR (p.account_type='liability' AND p.code LIKE '25%') THEN 'financing'
    ELSE 'operating' END category,
   ec.cash_delta*(abs(p.debit_base)+abs(p.credit_base))/NULLIF(ec.counterpart_weight,0) amount
  FROM period_lines p JOIN entry_cash ec ON ec.entry_id=p.entry_id
  WHERE NOT(p.account_type='asset' AND p.code LIKE '11%')
   AND abs(ec.cash_delta)>0.0000001 AND ec.counterpart_weight>0
 ), totals AS (
  SELECT COALESCE(SUM(amount) FILTER(WHERE category='operating'),0) operating,
   COALESCE(SUM(amount) FILTER(WHERE category='investing'),0) investing,
   COALESCE(SUM(amount) FILTER(WHERE category='financing'),0) financing,
   COALESCE(jsonb_agg(jsonb_build_object('category',category,'account_id',account_id,
    'account_code',code,'account_name',name,'account_name_ar',name_ar,'amount',amount)
    ORDER BY category,code) FILTER(WHERE abs(amount)>0.0000001),'[]'::jsonb) details
  FROM allocated
 ), cash_delta AS (
  SELECT COALESCE(SUM(cash_delta),0) amount,
   COALESCE(bool_or(abs(cash_delta)>0.0000001 AND counterpart_weight<=0),false) invalid
  FROM entry_cash
 )
 SELECT opening.amount,opening.amount+cash_delta.amount,cash_delta.amount,
  totals.operating,totals.investing,totals.financing,totals.details,cash_delta.invalid
 INTO v_opening,v_closing,v_net,v_operating,v_investing,v_financing,v_details,v_unclassified
 FROM opening CROSS JOIN cash_delta CROSS JOIN totals;

 IF v_unclassified THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='CASH_FLOW_UNCLASSIFIED_ENTRY: cash movement has no counterpart lines'; END IF;
 IF abs(v_net-(v_operating+v_investing+v_financing))>0.01 THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='CASH_FLOW_RECONCILIATION_FAILED'; END IF;
 IF abs(v_closing-v_opening-v_net)>0.01 THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='CASH_FLOW_BALANCE_ROLL_FORWARD_FAILED'; END IF;
 RETURN jsonb_build_object('base_currency_code',v_base,
  'operating_cash_flow',v_operating,'investing_cash_flow',v_investing,
  'financing_cash_flow',v_financing,'net_cash_flow',v_net,
  'opening_cash_balance',v_opening,'closing_cash_balance',v_closing,
  'details',v_details,'start_date',p_start_date,'end_date',p_end_date)::json;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_income_statement(uuid,date,date,uuid,uuid,uuid,uuid,text[]) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_income_statement(uuid,date,date,uuid,uuid,uuid,uuid,text[]) TO authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_cash_flow(uuid,date,date,uuid,uuid,uuid,uuid,text[]) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_cash_flow(uuid,date,date,uuid,uuid,uuid,uuid,text[]) TO authenticated,service_role;
