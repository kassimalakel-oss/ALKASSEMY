CREATE OR REPLACE FUNCTION public.get_account_ledger_report_v1(
 p_account_id uuid,p_start_date date DEFAULT NULL,p_end_date date DEFAULT NULL,
 p_period_id uuid DEFAULT NULL,p_branch_id uuid DEFAULT NULL,p_cost_center_id uuid DEFAULT NULL,
 p_party_id uuid DEFAULT NULL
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
  WHERE jd.account_id=p_account_id AND je.company_id=v_company AND je.is_posted=true
   AND COALESCE(je.is_deleted,false)=false AND (p_end_date IS NULL OR je.date<=p_end_date)
   AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
   AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
   AND (p_party_id IS NULL OR jd.party_id=p_party_id)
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
REVOKE ALL ON FUNCTION public.get_account_ledger_report_v1(uuid,date,date,uuid,uuid,uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_account_ledger_report_v1(uuid,date,date,uuid,uuid,uuid,uuid) TO authenticated,service_role;
