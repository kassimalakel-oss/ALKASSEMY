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
  SELECT COALESCE(NULLIF(cs.base_currency_code,''), c.code, 'YER')
    INTO v_base
  FROM public.company_settings cs
  LEFT JOIN public.currencies c ON c.id=cs.base_currency_id
  WHERE cs.company_id=v_company
  ORDER BY cs.updated_at DESC NULLS LAST LIMIT 1;
  v_base := COALESCE(v_base,'YER');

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
