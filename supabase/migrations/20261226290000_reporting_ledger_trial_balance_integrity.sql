-- Unified, company-scoped, base-currency reporting ledger.
CREATE OR REPLACE FUNCTION public.reporting_base_amount_v1(
 p_amount numeric,p_base_snapshot numeric,p_line_currency text,p_base_currency text,p_exchange_rate numeric
) RETURNS numeric LANGUAGE plpgsql IMMUTABLE SET search_path=public,pg_temp AS $f$
BEGIN
 IF p_base_snapshot IS NOT NULL THEN RETURN p_base_snapshot; END IF;
 IF p_amount IS NULL OR p_amount=0 THEN RETURN 0; END IF;
 IF COALESCE(NULLIF(p_line_currency,''),p_base_currency)=p_base_currency THEN RETURN p_amount; END IF;
 IF p_exchange_rate IS NULL OR p_exchange_rate<=0 THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='REPORT_CURRENCY_SNAPSHOT_MISSING: missing base snapshot and exchange rate';
 END IF;
 RETURN p_amount/p_exchange_rate;
END;$f$;
REVOKE ALL ON FUNCTION public.reporting_base_amount_v1(numeric,numeric,text,text,numeric) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.reporting_base_amount_v1(numeric,numeric,text,text,numeric) TO authenticated,service_role;

CREATE OR REPLACE FUNCTION public.get_account_ledger(
 p_account_id uuid,p_start_date date DEFAULT NULL,p_end_date date DEFAULT NULL,
 p_period_id uuid DEFAULT NULL,p_branch_id uuid DEFAULT NULL,p_cost_center_id uuid DEFAULT NULL
) RETURNS TABLE(date date,description text,reference text,debit numeric,credit numeric,
 running_balance numeric,entry_number integer,currency_code text,is_opening boolean)
LANGUAGE plpgsql STABLE SET search_path=public,pg_temp AS $f$
DECLARE v_company uuid; v_base text;
BEGIN
 IF p_start_date IS NOT NULL AND p_end_date IS NOT NULL AND p_end_date<p_start_date THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid account ledger date range';
 END IF;
 SELECT company_id INTO v_company FROM public.chart_of_accounts WHERE id=p_account_id;
 IF v_company IS NULL THEN RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='Account not found'; END IF;
 IF auth.uid() IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM public.user_profiles up WHERE up.id=auth.uid()
   AND up.company_id=v_company AND COALESCE(up.is_active,false)=true
 ) THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Not authorized for this company'; END IF;
 SELECT COALESCE(NULLIF(cs.base_currency_code,''),c.code,'YER') INTO v_base
 FROM public.company_settings cs LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
 WHERE cs.company_id=v_company ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
 v_base:=COALESCE(v_base,'YER');
 RETURN QUERY
 WITH eligible AS (
  SELECT je.id rid,je.date d,COALESCE(jd.description,je.description,'')::text descr,
   je.reference::text ref,
   public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate)) db,
   public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate)) cr,
   je.entry_number no,je.entry_type et,je.period_id pid
  FROM public.journal_details jd JOIN public.journal_entries je ON je.id=jd.entry_id
  WHERE jd.account_id=p_account_id AND je.company_id=v_company
   AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
   AND (p_end_date IS NULL OR je.date<=p_end_date)
   AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
   AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
 ), opening AS (
  SELECT COALESCE(SUM(db-cr),0)::numeric net FROM eligible
  WHERE p_start_date IS NOT NULL AND d<p_start_date
 ), period_rows AS (
  SELECT e.* FROM eligible e
  WHERE (p_start_date IS NULL OR e.d>=p_start_date)
    AND (p_period_id IS NULL OR e.pid=p_period_id OR e.pid IS NULL)
 ), rows AS (
  SELECT (p_start_date-1)::date sd,0 so,NULL::uuid rid,(p_start_date-1)::date dt,
   'الرصيد الافتتاحي'::text descr,NULL::text ref,GREATEST(o.net,0)::numeric db,
   GREATEST(-o.net,0)::numeric cr,o.net::numeric bal,0::integer no,v_base::text cur,true op
  FROM opening o WHERE p_start_date IS NOT NULL AND abs(o.net)>0.0000001
  UNION ALL
  SELECT p.d,1,p.rid,p.d,p.descr,p.ref,p.db,p.cr,
   o.net+SUM(p.db-p.cr) OVER(ORDER BY p.d,p.no,p.rid ROWS UNBOUNDED PRECEDING),
   p.no,v_base,(p.et='OPENING')
  FROM period_rows p CROSS JOIN opening o
 )
 SELECT dt,descr,ref,db,cr,bal,no,cur,op FROM rows ORDER BY sd,so,no,rid;
END;$f$;

CREATE OR REPLACE FUNCTION public.get_party_ledger(
 p_party_id uuid,p_party_type text,p_start_date date DEFAULT NULL,p_end_date date DEFAULT NULL,
 p_period_id uuid DEFAULT NULL,p_branch_id uuid DEFAULT NULL,p_cost_center_id uuid DEFAULT NULL
) RETURNS TABLE(id uuid,entry_id uuid,date date,description text,reference text,entry_type text,
 debit numeric,credit numeric,currency_code text,exchange_rate numeric,is_opening boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $f$
DECLARE v_company uuid; v_base text;
BEGIN
 IF p_start_date IS NOT NULL AND p_end_date IS NOT NULL AND p_end_date<p_start_date THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid party ledger date range';
 END IF;
 SELECT company_id INTO v_company FROM public.parties WHERE parties.id=p_party_id;
 IF v_company IS NULL THEN RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='Party not found'; END IF;
 IF auth.uid() IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM public.user_profiles up WHERE up.id=auth.uid()
   AND up.company_id=v_company AND COALESCE(up.is_active,false)=true
 ) THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Not authorized for this company'; END IF;
 SELECT COALESCE(NULLIF(cs.base_currency_code,''),c.code,'YER') INTO v_base
 FROM public.company_settings cs LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
 WHERE cs.company_id=v_company ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
 v_base:=COALESCE(v_base,'YER');
 RETURN QUERY
 WITH eligible AS (
  SELECT jd.id lid,je.id jid,je.date d,COALESCE(jd.description,je.description,'')::text descr,
   je.reference::text ref,je.entry_type::text et,
   public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate)) db,
   public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate)) cr,
   je.entry_number no,je.period_id pid
  FROM public.journal_details jd JOIN public.journal_entries je ON je.id=jd.entry_id
  WHERE jd.party_id=p_party_id AND jd.party_type=p_party_type AND je.company_id=v_company
   AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
   AND (p_end_date IS NULL OR je.date<=p_end_date)
   AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
   AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
 ), opening AS (
  SELECT COALESCE(SUM(db-cr),0)::numeric net FROM eligible
  WHERE p_start_date IS NOT NULL AND d<p_start_date
 ), period_rows AS (
  SELECT e.* FROM eligible e
  WHERE (p_start_date IS NULL OR e.d>=p_start_date)
    AND (p_period_id IS NULL OR e.pid=p_period_id OR e.pid IS NULL)
 ), rows AS (
  SELECT NULL::uuid lid,NULL::uuid jid,(p_start_date-1)::date dt,
   'الرصيد الافتتاحي'::text descr,NULL::text ref,'OPENING'::text et,
   GREATEST(o.net,0)::numeric db,GREATEST(-o.net,0)::numeric cr,
   v_base::text cur,1::numeric rate,true op,(p_start_date-1)::date sd,0 so,0::integer no
  FROM opening o WHERE p_start_date IS NOT NULL AND abs(o.net)>0.0000001
  UNION ALL
  SELECT e.lid,e.jid,e.d,e.descr,e.ref,e.et,e.db,e.cr,v_base,1::numeric,
   (e.et='OPENING'),e.d,1,e.no FROM period_rows e
 )
 SELECT lid,jid,dt,descr,ref,et,db,cr,cur,rate,op FROM rows ORDER BY sd,so,no,lid;
END;$f$;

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
  SELECT account_id,
   COALESCE(SUM(db) FILTER(WHERE p_start_date IS NOT NULL AND date<p_start_date),0) odg,
   COALESCE(SUM(cr) FILTER(WHERE p_start_date IS NOT NULL AND date<p_start_date),0) ocg,
   COALESCE(SUM(db) FILTER(WHERE p_start_date IS NULL OR date>=p_start_date),0) pd,
   COALESCE(SUM(cr) FILTER(WHERE p_start_date IS NULL OR date>=p_start_date),0) pc
  FROM eligible GROUP BY account_id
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
REVOKE ALL ON FUNCTION public.get_trial_balance_report_v1(uuid,date,date,uuid,uuid,uuid,uuid,text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_trial_balance_report_v1(uuid,date,date,uuid,uuid,uuid,uuid,text[]) TO authenticated,service_role;

CREATE OR REPLACE FUNCTION public.get_trial_balance(
 p_company_id uuid,p_as_of_date date DEFAULT NULL,p_period_id uuid DEFAULT NULL,
 p_cash_box_id uuid DEFAULT NULL,p_branch_id uuid DEFAULT NULL,p_cost_center_id uuid DEFAULT NULL
) RETURNS TABLE(account_id uuid,account_code character varying,account_name character varying,
 account_name_ar character varying,account_type character varying,total_debit numeric,total_credit numeric,balance numeric)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $f$
BEGIN
 IF auth.uid() IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM public.user_profiles up WHERE up.id=auth.uid()
   AND up.company_id=p_company_id AND COALESCE(up.is_active,false)=true
 ) THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Not authorized for this company'; END IF;
 RETURN QUERY
 SELECT r.account_id,r.account_code::varchar,r.account_name::varchar,r.account_name_ar::varchar,
  r.account_type::varchar,r.period_debit,r.period_credit,
  CASE WHEN r.normal_balance='credit' THEN -r.closing_balance ELSE r.closing_balance END
 FROM public.get_trial_balance_report_v1(
  p_company_id,NULL,p_as_of_date,p_period_id,p_cash_box_id,p_branch_id,p_cost_center_id,NULL
 ) r;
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
  SELECT account_id,
   COALESCE(SUM(db) FILTER(WHERE p_start_date IS NOT NULL AND date<p_start_date),0) od,
   COALESCE(SUM(cr) FILTER(WHERE p_start_date IS NOT NULL AND date<p_start_date),0) oc,
   COALESCE(SUM(db) FILTER(WHERE p_start_date IS NULL OR date>=p_start_date),0) pd,
   COALESCE(SUM(cr) FILTER(WHERE p_start_date IS NULL OR date>=p_start_date),0) pc
  FROM eligible GROUP BY account_id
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

CREATE OR REPLACE FUNCTION public.get_trial_balance_by_period(p_company_id uuid,p_period_id uuid)
RETURNS TABLE(account_id uuid,account_code text,account_name text,account_type text,normal_balance text,
 total_debit numeric,total_credit numeric,balance numeric)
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
 WITH totals AS (
  SELECT jd.account_id,
   SUM(public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate)) db,
   SUM(public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate)) cr
  FROM public.journal_details jd JOIN public.journal_entries je ON je.id=jd.entry_id
  WHERE je.company_id=p_company_id AND je.period_id=p_period_id AND je.is_posted=true
   AND COALESCE(je.is_deleted,false)=false GROUP BY jd.account_id
 )
 SELECT ca.id,ca.code::text,ca.name_ar::text,ca.type::text,
  COALESCE(NULLIF(ca.normal_balance,''),CASE WHEN ca.type IN('liability','equity','revenue') THEN 'credit' ELSE 'debit' END)::text,
  COALESCE(t.db,0),COALESCE(t.cr,0),
  CASE WHEN COALESCE(NULLIF(ca.normal_balance,''),CASE WHEN ca.type IN('liability','equity','revenue') THEN 'credit' ELSE 'debit' END)='credit'
   THEN COALESCE(t.cr,0)-COALESCE(t.db,0) ELSE COALESCE(t.db,0)-COALESCE(t.cr,0) END
 FROM public.chart_of_accounts ca LEFT JOIN totals t ON t.account_id=ca.id
 WHERE ca.company_id=p_company_id AND COALESCE(ca.is_active,true)=true
  AND COALESCE(t.db,0)+COALESCE(t.cr,0)>0.0000001 ORDER BY ca.code;
END;$f$;

CREATE OR REPLACE FUNCTION public.get_balance_sheet(
 p_company_id uuid,p_as_of_date date DEFAULT NULL,p_period_id uuid DEFAULT NULL,
 p_cash_box_id uuid DEFAULT NULL,p_branch_id uuid DEFAULT NULL,p_cost_center_id uuid DEFAULT NULL,
 p_excluded_entry_types text[] DEFAULT NULL
) RETURNS json LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $f$
DECLARE v_base text; v_period_start date; v_net numeric:=0; v_result json;
BEGIN
 IF auth.uid() IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM public.user_profiles up WHERE up.id=auth.uid()
   AND up.company_id=p_company_id AND COALESCE(up.is_active,false)=true
 ) THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Not authorized for this company'; END IF;
 SELECT COALESCE(NULLIF(cs.base_currency_code,''),c.code,'YER') INTO v_base
 FROM public.company_settings cs LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
 WHERE cs.company_id=p_company_id ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
 v_base:=COALESCE(v_base,'YER');
 IF p_period_id IS NOT NULL THEN
  SELECT start_date INTO v_period_start FROM public.fiscal_periods
  WHERE id=p_period_id AND company_id=p_company_id AND deleted_at IS NULL LIMIT 1;
 ELSE
  SELECT start_date INTO v_period_start FROM public.fiscal_periods
  WHERE company_id=p_company_id AND p_as_of_date BETWEEN start_date AND end_date AND deleted_at IS NULL
  ORDER BY start_date DESC LIMIT 1;
 END IF;
 v_period_start:=COALESCE(v_period_start,date_trunc('year',COALESCE(p_as_of_date,current_date))::date);
 SELECT COALESCE(SUM(CASE
  WHEN ca.type='revenue' THEN
   public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate))
   -public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate))
  WHEN ca.type='expense' THEN
   public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate))
   -public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate))
  ELSE 0 END),0) INTO v_net
 FROM public.chart_of_accounts ca JOIN public.journal_details jd ON jd.account_id=ca.id
 JOIN public.journal_entries je ON je.id=jd.entry_id
 WHERE ca.company_id=p_company_id AND ca.type IN('revenue','expense')
  AND je.company_id=p_company_id AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
  AND je.date>=v_period_start AND (p_as_of_date IS NULL OR je.date<=p_as_of_date)
  AND (p_cash_box_id IS NULL OR COALESCE(jd.cash_box_id,je.cash_box_id)=p_cash_box_id)
  AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
  AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
  AND (p_excluded_entry_types IS NULL OR je.entry_type<>ALL(p_excluded_entry_types));
 WITH filtered_entries AS (
  SELECT jd.account_id,
   public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate)) db,
   public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate)) cr
  FROM public.journal_details jd JOIN public.journal_entries je ON je.id=jd.entry_id
  WHERE je.company_id=p_company_id AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
   AND (p_as_of_date IS NULL OR je.date<=p_as_of_date)
   AND (p_cash_box_id IS NULL OR COALESCE(jd.cash_box_id,je.cash_box_id)=p_cash_box_id)
   AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
   AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
   AND (p_excluded_entry_types IS NULL OR je.entry_type<>ALL(p_excluded_entry_types))
 ), account_balances AS (
  SELECT ca.id account_id,ca.code account_code,ca.name account_name,ca.name_ar account_name_ar,
   ca.type account_type,COALESCE(SUM(f.db),0) total_debit,COALESCE(SUM(f.cr),0) total_credit,
   COALESCE(SUM(
    (CASE WHEN COALESCE(ca.is_contra,false) THEN -1 ELSE 1 END) *
    CASE WHEN COALESCE(NULLIF(ca.normal_balance,''),CASE WHEN ca.type IN('liability','equity','revenue') THEN 'credit' ELSE 'debit' END)='credit'
     THEN f.cr-f.db ELSE f.db-f.cr END
   ),0) balance
  FROM public.chart_of_accounts ca LEFT JOIN filtered_entries f ON f.account_id=ca.id
  WHERE ca.company_id=p_company_id AND ca.type IN('asset','liability','equity')
   AND COALESCE(ca.is_parent,false)=false
  GROUP BY ca.id,ca.code,ca.name,ca.name_ar,ca.type,ca.normal_balance
  HAVING COALESCE(SUM(f.db),0)<>0 OR COALESCE(SUM(f.cr),0)<>0
 )
 SELECT json_build_object(
  'base_currency_code',v_base,
  'assets',COALESCE((SELECT json_agg(row_to_json(a) ORDER BY a.account_code) FROM account_balances a WHERE account_type='asset'),'[]'::json),
  'liabilities',COALESCE((SELECT json_agg(row_to_json(l) ORDER BY l.account_code) FROM account_balances l WHERE account_type='liability'),'[]'::json),
  'equity',COALESCE((SELECT json_agg(row_to_json(e) ORDER BY e.account_code) FROM(
    SELECT * FROM account_balances WHERE account_type='equity'
    UNION ALL SELECT NULL::uuid,'NET'::text,'صافي ربح الفترة'::text,'صافي ربح الفترة'::text,'equity'::text,0::numeric,0::numeric,v_net
    WHERE abs(v_net)>0.0000001
  )e),'[]'::json),
  'total_assets',COALESCE((SELECT SUM(balance) FROM account_balances WHERE account_type='asset'),0),
  'total_liabilities',COALESCE((SELECT SUM(balance) FROM account_balances WHERE account_type='liability'),0),
  'total_equity',COALESCE((SELECT SUM(balance) FROM account_balances WHERE account_type='equity'),0)+v_net
 ) INTO v_result;
 RETURN v_result;
END;$f$;
REVOKE ALL ON FUNCTION public.get_trial_balance_report_v1(uuid,date,date,uuid,uuid,uuid,uuid,text[]) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_balance_sheet(uuid,date,uuid,uuid,uuid,uuid,text[]) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_party_ledger(uuid,text,date,date,uuid,uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_trial_balance_report_v1(uuid,date,date,uuid,uuid,uuid,uuid,text[]) TO authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_balance_sheet(uuid,date,uuid,uuid,uuid,uuid,text[]) TO authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_party_ledger(uuid,text,date,date,uuid,uuid,uuid) TO authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_account_ledger(uuid,date,date,uuid,uuid,uuid) TO authenticated,service_role;

REVOKE ALL ON FUNCTION public.get_account_ledger(uuid,date,date,uuid,uuid,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.get_trial_balance(uuid,date,uuid,uuid,uuid,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.get_trial_balance(uuid,date,date) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.get_trial_balance_by_period(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_account_ledger(uuid,date,date,uuid,uuid,uuid) TO authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_trial_balance(uuid,date,uuid,uuid,uuid,uuid) TO authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_trial_balance(uuid,date,date) TO authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_trial_balance_by_period(uuid,uuid) TO authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_trial_balance_report_v1(uuid,date,date,uuid,uuid,uuid,uuid,text[]) FROM anon;
REVOKE ALL ON FUNCTION public.get_balance_sheet(uuid,date,uuid,uuid,uuid,uuid,text[]) FROM anon;
REVOKE ALL ON FUNCTION public.get_party_ledger(uuid,text,date,date,uuid,uuid,uuid) FROM anon;
