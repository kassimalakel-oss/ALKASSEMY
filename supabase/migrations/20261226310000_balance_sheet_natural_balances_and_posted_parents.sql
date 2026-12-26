-- Respect account type and contra status in financial statements.
-- Keep any account that actually carries journal lines visible, even if marked parent.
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
  WHERE ca.company_id=p_company_id AND COALESCE(ca.is_active,true)=true
   AND (COALESCE(ca.is_parent,false)=false OR EXISTS(SELECT 1 FROM totals posted WHERE posted.account_id=ca.id))
 )
 SELECT b.id,b.code,b.name,b.name_ar,b.typ,b.normal,b.parent,b.contra,
  GREATEST(b.opening_net,0),GREATEST(-b.opening_net,0),b.pd,b.pc,
  GREATEST(b.opening_net+b.pd-b.pc,0),GREATEST(-(b.opening_net+b.pd-b.pc),0),
  b.opening_net+b.pd-b.pc
 FROM balances b WHERE abs(b.opening_net)+b.pd+b.pc>0.0000001 ORDER BY b.code;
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
   public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate)
   -public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate)
  WHEN ca.type='expense' THEN
   public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate)
   -public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate)
  ELSE 0 END),0) INTO v_net
 FROM public.chart_of_accounts ca JOIN public.journal_details jd ON jd.account_id=ca.id
 JOIN public.journal_entries je ON je.id=jd.entry_id
 WHERE ca.company_id=p_company_id AND ca.type IN('revenue','expense')
  AND je.company_id=p_company_id AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
  AND je.date>=v_period_start AND (p_as_of_date IS NULL OR je.date<=p_as_of_date)
  AND (p_period_id IS NULL OR je.period_id=p_period_id)
  AND (p_cash_box_id IS NULL OR COALESCE(jd.cash_box_id,je.cash_box_id)=p_cash_box_id)
  AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
  AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
  AND (p_excluded_entry_types IS NULL OR je.entry_type<>ALL(p_excluded_entry_types));
 WITH filtered_entries AS (
  SELECT jd.account_id,
   public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate) db,
   public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,jd.exchange_rate) cr
  FROM public.journal_details jd JOIN public.journal_entries je ON je.id=jd.entry_id
  WHERE je.company_id=p_company_id AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
   AND (p_as_of_date IS NULL OR je.date<=p_as_of_date)
   AND (p_period_id IS NULL OR je.period_id=p_period_id)
   AND (p_cash_box_id IS NULL OR COALESCE(jd.cash_box_id,je.cash_box_id)=p_cash_box_id)
   AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
   AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
   AND (p_excluded_entry_types IS NULL OR je.entry_type<>ALL(p_excluded_entry_types))
 ), account_balances AS (
  SELECT ca.id account_id,ca.code account_code,ca.name account_name,ca.name_ar account_name_ar,
   ca.type account_type,COALESCE(SUM(f.db),0) total_debit,COALESCE(SUM(f.cr),0) total_credit,
   COALESCE(SUM(
    (CASE WHEN COALESCE(ca.is_contra,false) THEN -1 ELSE 1 END) *
    CASE WHEN ca.type IN('liability','equity') THEN f.cr-f.db ELSE f.db-f.cr END
   ),0) balance
  FROM public.chart_of_accounts ca LEFT JOIN filtered_entries f ON f.account_id=ca.id
  WHERE ca.company_id=p_company_id AND ca.type IN('asset','liability','equity')
   AND (COALESCE(ca.is_parent,false)=false OR EXISTS(
     SELECT 1 FROM filtered_entries posted WHERE posted.account_id=ca.id
   ))
  GROUP BY ca.id,ca.code,ca.name,ca.name_ar,ca.type,ca.is_contra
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
