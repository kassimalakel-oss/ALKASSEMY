-- Qualify account_id in aggregate CTEs to avoid PL/pgSQL output-variable ambiguity.
CREATE OR REPLACE FUNCTION public.get_trial_balance_report_v1(
 p_company_id uuid,p_start_date date DEFAULT NULL,p_end_date date DEFAULT NULL,
 p_period_id uuid DEFAULT NULL,p_cash_box_id uuid DEFAULT NULL,p_branch_id uuid DEFAULT NULL,
 p_cost_center_id uuid DEFAULT NULL,p_excluded_entry_types text[] DEFAULT NULL
) RETURNS TABLE(account_id uuid,account_code text,account_name text,account_name_ar text,
 account_type text,normal_balance text,is_parent boolean,is_contra boolean,
 opening_debit numeric,opening_credit numeric,period_debit numeric,period_credit numeric,
 closing_debit numeric,closing_credit numeric,closing_balance numeric)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $f$
DECLARE v_base text;
BEGIN
 IF p_start_date IS NOT NULL AND p_end_date IS NOT NULL AND p_end_date<p_start_date THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid trial balance date range';
 END IF;
 IF auth.uid() IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM public.user_profiles up WHERE up.id=auth.uid()
   AND up.company_id=p_company_id AND COALESCE(up.is_active,false)=true
 ) THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Not authorized for this company'; END IF;
 SELECT COALESCE(NULLIF(cs.base_currency_code,''),c.code,'YER') INTO v_base
 FROM public.company_settings cs LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
 WHERE cs.company_id=p_company_id ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
 v_base:=COALESCE(v_base,'YER');
 RETURN QUERY
 WITH eligible AS (
  SELECT jd.account_id,je.date,
   public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate) db,
   public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate) cr
  FROM public.journal_details jd JOIN public.journal_entries je ON je.id=jd.entry_id
  WHERE je.company_id=p_company_id AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
   AND (p_end_date IS NULL OR je.date<=p_end_date)
   AND (p_period_id IS NULL OR je.period_id=p_period_id)
   AND (p_cash_box_id IS NULL OR COALESCE(jd.cash_box_id,je.cash_box_id)=p_cash_box_id)
   AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
   AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
   AND (p_excluded_entry_types IS NULL OR je.entry_type<>ALL(p_excluded_entry_types))
 ), totals AS (
  SELECT e.account_id,
   COALESCE(SUM(e.db) FILTER(WHERE p_start_date IS NOT NULL AND e.date<p_start_date),0) odg,
   COALESCE(SUM(e.cr) FILTER(WHERE p_start_date IS NOT NULL AND e.date<p_start_date),0) ocg,
   COALESCE(SUM(e.db) FILTER(WHERE p_start_date IS NULL OR e.date>=p_start_date),0) pd,
   COALESCE(SUM(e.cr) FILTER(WHERE p_start_date IS NULL OR e.date>=p_start_date),0) pc
  FROM eligible e GROUP BY e.account_id
 ), balances AS (
  SELECT ca.id,ca.code::text code,ca.name::text name,ca.name_ar::text name_ar,ca.type::text typ,
   COALESCE(NULLIF(ca.normal_balance,''),CASE WHEN ca.type IN('liability','equity','revenue') THEN 'credit' ELSE 'debit' END)::text normal,
   COALESCE(ca.is_parent,false) parent,COALESCE(ca.is_contra,false) contra,
   COALESCE(t.odg,0)-COALESCE(t.ocg,0) opening_net,COALESCE(t.pd,0) pd,COALESCE(t.pc,0) pc
  FROM public.chart_of_accounts ca LEFT JOIN totals t ON t.account_id=ca.id
  WHERE ca.company_id=p_company_id AND COALESCE(ca.is_active,true)=true AND COALESCE(ca.is_parent,false)=false
 )
 SELECT b.id,b.code,b.name,b.name_ar,b.typ,b.normal,b.parent,b.contra,
  GREATEST(b.opening_net,0),GREATEST(-b.opening_net,0),b.pd,b.pc,
  GREATEST(b.opening_net+b.pd-b.pc,0),GREATEST(-(b.opening_net+b.pd-b.pc),0),
  b.opening_net+b.pd-b.pc
 FROM balances b WHERE abs(b.opening_net)+b.pd+b.pc>0.0000001 ORDER BY b.code;
END;$f$;

CREATE OR REPLACE FUNCTION public.get_trial_balance(
 p_company_id uuid,p_start_date date DEFAULT NULL,p_end_date date DEFAULT NULL
) RETURNS TABLE(account_id uuid,account_code character varying,account_name character varying,
 account_name_ar character varying,account_type character varying,is_parent boolean,is_contra boolean,
 opening_debit numeric,opening_credit numeric,period_debit numeric,period_credit numeric,
 closing_debit numeric,closing_credit numeric)
LANGUAGE plpgsql STABLE SET search_path=public,pg_temp AS $f$
DECLARE v_base text;
BEGIN
 IF auth.uid() IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM public.user_profiles up WHERE up.id=auth.uid()
   AND up.company_id=p_company_id AND COALESCE(up.is_active,false)=true
 ) THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Not authorized for this company'; END IF;
 SELECT COALESCE(NULLIF(cs.base_currency_code,''),c.code,'YER') INTO v_base
 FROM public.company_settings cs LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
 WHERE cs.company_id=p_company_id ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
 v_base:=COALESCE(v_base,'YER');
 RETURN QUERY
 WITH eligible AS (
  SELECT jd.account_id,je.date,
   public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate) db,
   public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate) cr
  FROM public.journal_details jd JOIN public.journal_entries je ON je.id=jd.entry_id
  WHERE je.company_id=p_company_id AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
   AND (p_end_date IS NULL OR je.date<=p_end_date)
 ), totals AS (
  SELECT e.account_id,
   COALESCE(SUM(e.db) FILTER(WHERE p_start_date IS NOT NULL AND e.date<p_start_date),0) od,
   COALESCE(SUM(e.cr) FILTER(WHERE p_start_date IS NOT NULL AND e.date<p_start_date),0) oc,
   COALESCE(SUM(e.db) FILTER(WHERE p_start_date IS NULL OR e.date>=p_start_date),0) pd,
   COALESCE(SUM(e.cr) FILTER(WHERE p_start_date IS NULL OR e.date>=p_start_date),0) pc
  FROM eligible e GROUP BY e.account_id
 )
 SELECT ca.id,ca.code::varchar,ca.name::varchar,ca.name_ar::varchar,ca.type::varchar,
  COALESCE(ca.is_parent,false),COALESCE(ca.is_contra,false),
  GREATEST(COALESCE(t.od,0)-COALESCE(t.oc,0),0),GREATEST(COALESCE(t.oc,0)-COALESCE(t.od,0),0),
  COALESCE(t.pd,0),COALESCE(t.pc,0),
  GREATEST(COALESCE(t.od,0)-COALESCE(t.oc,0)+COALESCE(t.pd,0)-COALESCE(t.pc,0),0),
  GREATEST(-(COALESCE(t.od,0)-COALESCE(t.oc,0)+COALESCE(t.pd,0)-COALESCE(t.pc,0)),0)
 FROM public.chart_of_accounts ca LEFT JOIN totals t ON t.account_id=ca.id
 WHERE ca.company_id=p_company_id AND COALESCE(ca.is_active,true)=true
  AND abs(COALESCE(t.od,0)-COALESCE(t.oc,0))+COALESCE(t.pd,0)+COALESCE(t.pc,0)>0.0000001
 ORDER BY ca.code;
END;$f$;
