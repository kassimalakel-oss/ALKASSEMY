DO $contract$
DECLARE v text;
BEGIN
 IF to_regprocedure('public.reporting_base_amount_v1(numeric,numeric,text,text,numeric)') IS NULL THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: base currency resolver missing';
 END IF;
 IF abs(public.reporting_base_amount_v1(100,NULL,'USD','YER',2)-50)>0.000001
  OR public.reporting_base_amount_v1(100,47,'USD','YER',2)<>47
  OR public.reporting_base_amount_v1(100,NULL,'YER','YER',NULL)<>100 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: currency conversion/snapshot precedence invalid';
 END IF;
 SELECT pg_get_functiondef('public.get_account_ledger(uuid,date,date,uuid,uuid,uuid)'::regprocedure) INTO v;
 IF position('running_balance' in v)=0 OR position('opening' in lower(v))=0
  OR position('is_deleted' in v)=0 OR position('reporting_base_amount_v1' in v)=0
  OR position('e.pid IS NULL' in v)=0 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: account ledger opening/base balance missing';
 END IF;
 SELECT pg_get_functiondef('public.get_account_ledger_report_v1(uuid,date,date,uuid,uuid,uuid,uuid)'::regprocedure) INTO v;
 IF position('p_party_id' in v)=0 OR position('e.pid IS NULL' in v)=0
  OR position('opening' in lower(v))=0 OR position('user_profiles' in v)=0 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: party-scoped account ledger opening contract missing';
 END IF;

 SELECT pg_get_functiondef('public.get_party_ledger(uuid,text,date,date,uuid,uuid,uuid)'::regprocedure) INTO v;
 IF position('الرصيد الافتتاحي' in v)=0 OR position('is_deleted' in v)=0
  OR position('reporting_base_amount_v1' in v)=0 OR position('user_profiles' in v)=0
  OR (position('e.pid IS NULL' in v)=0 AND position('e.period_id IS NULL' in v)=0) THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: party ledger opening/currency/company scope missing';
 END IF;
 SELECT pg_get_functiondef('public.get_trial_balance_report_v1(uuid,date,date,uuid,uuid,uuid,uuid,text[])'::regprocedure) INTO v;
 IF position('opening_debit' in v)=0 OR position('period_debit' in v)=0 OR position('closing_debit' in v)=0
  OR position('p_excluded_entry_types' in v)=0 OR position('is_deleted' in v)=0
  OR position('user_profiles' in v)=0 OR position('FROM eligible e GROUP BY e.account_id' in v)=0
  OR position('e.period_id=p_period_id' in v)=0 OR position('e.period_id IS NULL' in v)=0
  OR position('ca.is_contra' in v)=0 OR position('ca.normal_balance' in v)>0 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: trial balance period contract incomplete';
 END IF;
 SELECT pg_get_functiondef('public.get_trial_balance_by_period(uuid,uuid)'::regprocedure) INTO v;
 IF position('chart_of_accounts' in v)=0 OR position('from accounts' in lower(v))>0
  OR position('is_posted' in v)=0 OR position('is_deleted' in v)=0 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: period trial balance source/filter invalid';
 END IF;
 SELECT pg_get_functiondef('public.get_balance_sheet(uuid,date,uuid,uuid,uuid,uuid,text[])'::regprocedure) INTO v;
 IF position('filtered_entries' in v)=0 OR position('je.company_id=p_company_id' in v)=0
  OR position('p_excluded_entry_types' in v)=0 OR position('reporting_base_amount_v1' in v)=0
  OR position('user_profiles' in v)=0 OR position('ca.type IN(''asset'',''liability'',''equity'')' in v)=0
  OR position('EXISTS' in v)=0 OR position('v_period_start' in v)=0
  OR position('je.date>=v_period_start' in v)=0
  OR position('AND (p_period_id IS NULL OR je.period_id=p_period_id OR je.period_id IS NULL)' in v)=0
  OR position('Fiscal period does not belong to company' in v)=0
  OR position('ca.is_contra' in v)=0
  OR position('ca.normal_balance' in v)>0
  OR position('v_net' in v)=0 THEN
  RAISE EXCEPTION 'REPORTING_CONTRACT_FAILED: balance sheet filter/security contract incomplete';
 END IF;
END;$contract$;
SELECT 'reporting ledger and trial balance contract: PASS' AS result;
