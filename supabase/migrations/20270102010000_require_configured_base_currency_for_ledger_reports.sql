-- Require an explicitly configured company base currency for ledger reports.
-- This forward migration changes function definitions only; it does not update data or RLS.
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
 SELECT COALESCE(NULLIF(BTRIM(cs.base_currency_code), ''), NULLIF(BTRIM(c.code), '')) INTO v_base
 FROM public.company_settings cs LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
 WHERE cs.company_id=v_company ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
 IF v_base IS NULL OR BTRIM(v_base) = '' THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='Company base currency is not configured';
  END IF;
  v_base := UPPER(BTRIM(v_base));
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
  p_party_id uuid,
  p_party_type text,
  p_start_date date DEFAULT NULL,
  p_end_date date DEFAULT NULL,
  p_period_id uuid DEFAULT NULL,
  p_branch_id uuid DEFAULT NULL,
  p_cost_center_id uuid DEFAULT NULL
)
RETURNS TABLE(
  id uuid, entry_id uuid, date date, description text, reference text,
  entry_type text, debit numeric, credit numeric, currency_code text,
  exchange_rate numeric, is_opening boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO pg_catalog, public, auth, private, pg_temp
AS $function$
DECLARE
  v_company uuid;
  v_base text;
  v_roles text[];
BEGIN
  IF p_party_id IS NULL OR p_party_type IS NULL
     OR p_party_type NOT IN ('customer','supplier','employee') THEN
    RAISE EXCEPTION USING ERRCODE='22023',
      MESSAGE='Party and a valid customer, supplier or employee role are required';
  END IF;
  IF p_start_date IS NOT NULL AND p_end_date IS NOT NULL AND p_end_date < p_start_date THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Invalid party ledger date range';
  END IF;
  SELECT p.company_id, COALESCE(p.roles, ARRAY[]::text[])
    INTO v_company, v_roles
  FROM public.parties p WHERE p.id = p_party_id;
  IF v_company IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='Party not found';
  END IF;
  IF NOT (p_party_type = ANY(v_roles)) THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='Party does not have the requested ledger role';
  END IF;
  IF auth.uid() IS NOT NULL AND NOT EXISTS(
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=auth.uid() AND up.company_id=v_company AND COALESCE(up.is_active,false)=true
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Not authorized for this company';
  END IF;
  SELECT COALESCE(NULLIF(BTRIM(cs.base_currency_code), ''), NULLIF(BTRIM(c.code), ''))
    INTO v_base
  FROM public.company_settings cs
  LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
  WHERE cs.company_id=v_company
  ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
  IF v_base IS NULL OR BTRIM(v_base) = '' THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='Company base currency is not configured';
  END IF;
  v_base := UPPER(BTRIM(v_base));

  RETURN QUERY
  WITH eligible AS (
    SELECT
      jd.id AS line_id, je.id AS journal_id, je.date AS journal_date,
      COALESCE(jd.description,je.description,'')::text AS line_description,
      je.reference::text AS journal_reference, je.entry_type::text AS journal_type,
      public.reporting_base_amount_v1(
        jd.debit,jd.base_currency_debit,
        COALESCE(jd.currency_code,je.currency_code,je.currency),
        v_base,COALESCE(jd.exchange_rate,je.exchange_rate)
      ) AS base_debit,
      public.reporting_base_amount_v1(
        jd.credit,jd.base_currency_credit,
        COALESCE(jd.currency_code,je.currency_code,je.currency),
        v_base,COALESCE(jd.exchange_rate,je.exchange_rate)
      ) AS base_credit,
      je.entry_number,je.period_id
    FROM public.journal_details jd
    JOIN public.journal_entries je ON je.id=jd.entry_id
    WHERE jd.party_id=p_party_id AND jd.party_type=p_party_type
      AND je.company_id=v_company AND je.is_posted=true
      AND COALESCE(je.is_deleted,false)=false
      AND (p_end_date IS NULL OR je.date<=p_end_date)
      AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
      AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id)
  ),
  opening AS (
    SELECT COALESCE(SUM(
      CASE WHEN p_party_type='customer' THEN base_debit-base_credit
           ELSE base_credit-base_debit END
    ),0)::numeric AS net
    FROM eligible WHERE p_start_date IS NOT NULL AND journal_date<p_start_date
  ),
  period_rows AS (
    SELECT e.* FROM eligible e
    WHERE (p_start_date IS NULL OR e.journal_date>=p_start_date)
      AND (p_period_id IS NULL OR e.period_id=p_period_id OR e.period_id IS NULL)
  ),
  rows AS (
    SELECT NULL::uuid AS line_id,NULL::uuid AS journal_id,
      (p_start_date-1)::date AS row_date,'الرصيد الافتتاحي'::text AS row_description,
      NULL::text AS row_reference,'OPENING'::text AS row_type,
      CASE WHEN p_party_type='customer' THEN GREATEST(o.net,0)
           ELSE GREATEST(-o.net,0) END::numeric AS row_debit,
      CASE WHEN p_party_type='customer' THEN GREATEST(-o.net,0)
           ELSE GREATEST(o.net,0) END::numeric AS row_credit,
      v_base::text AS row_currency,1::numeric AS row_rate,true AS opening_flag,
      (p_start_date-1)::date AS sort_date,0 AS sort_order,0::integer AS sort_number
    FROM opening o WHERE p_start_date IS NOT NULL AND abs(o.net)>0.0000001
    UNION ALL
    SELECT e.line_id,e.journal_id,e.journal_date,e.line_description,e.journal_reference,
      e.journal_type,e.base_debit,e.base_credit,v_base,1::numeric,
      (e.journal_type='OPENING'),e.journal_date,1,e.entry_number
    FROM period_rows e
  )
  SELECT r.line_id,r.journal_id,r.row_date,r.row_description,r.row_reference,
    r.row_type,r.row_debit,r.row_credit,r.row_currency,r.row_rate,r.opening_flag
  FROM rows r ORDER BY r.sort_date,r.sort_order,r.sort_number,r.line_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_party_balance(
  p_company_id uuid,p_party_id uuid,p_party_type text,p_as_of_date date,
  p_period_id uuid DEFAULT NULL,p_cash_box_id uuid DEFAULT NULL,
  p_branch_id uuid DEFAULT NULL,p_cost_center_id uuid DEFAULT NULL
)
RETURNS numeric
LANGUAGE plpgsql STABLE
SET search_path TO pg_catalog, public, auth, extensions, private, pg_temp
AS $function$
DECLARE
  v_balance numeric;
  v_party_company uuid;
  v_roles text[];
  v_base text;
BEGIN
  IF p_party_type IS NULL OR p_party_type NOT IN ('customer','supplier') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Party type must be customer or supplier';
  END IF;
  IF p_company_id IS NULL OR p_party_id IS NULL OR p_as_of_date IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22004', MESSAGE='Company, party and as-of date are required';
  END IF;
  SELECT p.company_id,COALESCE(p.roles,ARRAY[]::text[]) INTO v_party_company,v_roles
  FROM public.parties p WHERE p.id=p_party_id;
  IF NOT FOUND OR v_party_company IS DISTINCT FROM p_company_id THEN
    RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='Party does not belong to the requested company';
  END IF;
  IF NOT (p_party_type=ANY(v_roles)) THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='Party does not have the requested accounting role';
  END IF;
  SELECT COALESCE(NULLIF(BTRIM(cs.base_currency_code), ''), NULLIF(BTRIM(c.code), '')) INTO v_base
  FROM public.company_settings cs LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
  WHERE cs.company_id=p_company_id ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
  IF v_base IS NULL OR BTRIM(v_base) = '' THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='Company base currency is not configured';
  END IF;
  v_base := UPPER(BTRIM(v_base));

  SELECT COALESCE(SUM(
    CASE WHEN p_party_type='customer'
      THEN public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate))
         - public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate))
      ELSE public.reporting_base_amount_v1(jd.credit,jd.base_currency_credit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate))
         - public.reporting_base_amount_v1(jd.debit,jd.base_currency_debit,COALESCE(jd.currency_code,je.currency_code,je.currency),v_base,COALESCE(jd.exchange_rate,je.exchange_rate))
    END
  ),0)
  INTO v_balance
  FROM public.journal_details jd JOIN public.journal_entries je ON je.id=jd.entry_id
  WHERE je.company_id=p_company_id AND jd.party_id=p_party_id
    AND jd.party_type=p_party_type AND je.is_posted=true AND je.is_deleted=false
    AND je.date<=p_as_of_date
    AND (p_period_id IS NULL OR je.period_id=p_period_id)
    AND (p_cash_box_id IS NULL OR je.cash_box_id=p_cash_box_id)
    AND (p_branch_id IS NULL OR je.branch_id=p_branch_id)
    AND (p_cost_center_id IS NULL OR je.cost_center_id=p_cost_center_id);
  RETURN ROUND(v_balance,2);
END;
$function$;
