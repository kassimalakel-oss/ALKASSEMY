-- Income statement / cash-flow reporting contract.
-- Validates currency conversion semantics, scope filters, opening-period isolation,
-- reconciliation guardrails and RPC execution grants without touching business rows.
DO $contract$
DECLARE
 v_income text;
 v_cash text;
 v_helper numeric;
BEGIN
 IF abs(public.reporting_base_amount_v1(250,NULL,'USD','YER',2.5)-100)>0.0000001 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: exchange-rate conversion must divide by base-to-foreign rate';
 END IF;
 IF abs(public.reporting_base_amount_v1(250,91,'USD','YER',2.5)-91)>0.0000001 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: persisted base-currency snapshot must take precedence';
 END IF;
 IF abs(public.reporting_base_amount_v1(100,NULL,'YER','YER',2.5)-100)>0.0000001 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: base-currency amount must not be converted';
 END IF;

 SELECT pg_get_functiondef('public.get_income_statement(uuid,date,date,uuid,uuid,uuid,uuid,text[])'::regprocedure)
 INTO v_income;
 SELECT pg_get_functiondef('public.get_cash_flow(uuid,date,date,uuid,uuid,uuid,uuid,text[])'::regprocedure)
 INTO v_cash;

 IF position('reporting_base_amount_v1' in v_income)=0
  OR position('base_currency_debit' in v_income)=0
  OR position('base_currency_credit' in v_income)=0
  OR position('p_cash_box_id' in v_income)=0
  OR position('p_branch_id' in v_income)=0
  OR position('p_cost_center_id' in v_income)=0
  OR position('p_excluded_entry_types' in v_income)=0
  OR position('p_period_id' in v_income)=0
  OR position('je.date BETWEEN p_start_date AND p_end_date' in v_income)=0 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: income statement currency/date/scope contract incomplete';
 END IF;

 IF position('reporting_base_amount_v1' in v_cash)=0
  OR position('base_currency_debit' in v_cash)=0
  OR position('base_currency_credit' in v_cash)=0
  OR position('p_cash_box_id' in v_cash)=0
  OR position('p_branch_id' in v_cash)=0
  OR position('p_cost_center_id' in v_cash)=0
  OR position('p_excluded_entry_types' in v_cash)=0
  OR position('e.period_id=p_period_id OR e.period_id IS NULL' in v_cash)=0
  OR position('entry_date<p_start_date' in v_cash)=0
  OR position('CASH_FLOW_RECONCILIATION_FAILED' in v_cash)=0
  OR position('CASH_FLOW_BALANCE_ROLL_FORWARD_FAILED' in v_cash)=0
  OR position('CASH_FLOW_UNCLASSIFIED_ENTRY' in v_cash)=0 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: cash flow currency/scope/opening/reconciliation contract incomplete';
 END IF;

 IF has_function_privilege('anon',
   'public.get_income_statement(uuid,date,date,uuid,uuid,uuid,uuid,text[])'::regprocedure,'EXECUTE')
  OR has_function_privilege('anon',
   'public.get_cash_flow(uuid,date,date,uuid,uuid,uuid,uuid,text[])'::regprocedure,'EXECUTE') THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: anonymous role must not execute financial reporting RPCs';
 END IF;
 IF NOT has_function_privilege('authenticated',
   'public.get_income_statement(uuid,date,date,uuid,uuid,uuid,uuid,text[])'::regprocedure,'EXECUTE')
  OR NOT has_function_privilege('authenticated',
   'public.get_cash_flow(uuid,date,date,uuid,uuid,uuid,uuid,text[])'::regprocedure,'EXECUTE') THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: authenticated reporting grants are missing';
 END IF;

 IF position('ALTER TABLE' in upper(v_income||v_cash))>0
  OR position('UPDATE ' in upper(v_income||v_cash))>0
  OR position('INSERT ' in upper(v_income||v_cash))>0
  OR position('DELETE ' in upper(v_income||v_cash))>0 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: report functions must remain read-only';
 END IF;
END;
$contract$;
SELECT 'income statement and cash-flow reporting contract: PASS' AS result;
