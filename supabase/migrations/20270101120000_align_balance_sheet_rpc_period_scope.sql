-- Keep balance-sheet account balances cumulative, but scope current net income to
-- the selected fiscal period (including legacy period-null entries).
-- Reject a period belonging to another company instead of silently falling back.
-- Exercised by the isolated PostgreSQL reporting-contract integration suite.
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
 SELECT COALESCE(NULLIF(BTRIM(cs.base_currency_code), ''), NULLIF(BTRIM(c.code), '')) INTO v_base
 FROM public.company_settings cs LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
 WHERE cs.company_id=p_company_id ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
 IF v_base IS NULL OR BTRIM(v_base) = '' THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='Company base currency is not configured';
  END IF;
  v_base := UPPER(BTRIM(v_base));
 IF p_period_id IS NOT NULL THEN
  SELECT start_date INTO v_period_start FROM public.fiscal_periods
  WHERE id=p_period_id AND company_id=p_company_id AND deleted_at IS NULL LIMIT 1;
  IF NOT FOUND THEN
   RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Fiscal period does not belong to company';
  END IF;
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
  AND COALESCE(ca.is_active,true)=true AND COALESCE(ca.is_parent,false)=false
  AND je.company_id=p_company_id AND je.is_posted=true AND COALESCE(je.is_deleted,false)=false
  AND je.date>=v_period_start AND (p_as_of_date IS NULL OR je.date<=p_as_of_date)
  AND (p_period_id IS NULL OR je.period_id=p_period_id OR je.period_id IS NULL)
  AND (p_cash_box_id IS NULL OR COALESCE(jd.cash_box_id,je.cash_box_id)=p_cash_box_id)
  AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
  AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
  AND (p_excluded_entry_types IS NULL OR je.entry_type IS NULL OR je.entry_type<>ALL(p_excluded_entry_types));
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
    CASE WHEN (
     CASE WHEN COALESCE(ca.is_contra,false) THEN
      CASE WHEN ca.type IN('liability','equity','revenue') THEN 'debit' ELSE 'credit' END
     ELSE CASE WHEN ca.type IN('liability','equity','revenue') THEN 'credit' ELSE 'debit' END
     END
    )='credit' THEN f.cr-f.db ELSE f.db-f.cr END
   ),0) balance
  FROM public.chart_of_accounts ca LEFT JOIN filtered_entries f ON f.account_id=ca.id
  WHERE ca.company_id=p_company_id AND ca.type IN('asset','liability','equity')
   AND COALESCE(ca.is_parent,false)=false
  GROUP BY ca.id,ca.code,ca.name,ca.name_ar,ca.type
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

REVOKE ALL ON FUNCTION public.get_balance_sheet(uuid,date,uuid,uuid,uuid,uuid,text[]) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_balance_sheet(uuid,date,uuid,uuid,uuid,uuid,text[]) TO authenticated,service_role;
