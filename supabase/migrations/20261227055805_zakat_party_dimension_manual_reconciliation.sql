-- Auditable, user-confirmed allocation of legacy receivable/payable journal lines.
CREATE TABLE IF NOT EXISTS zakat_private.party_dimension_reconciliation_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE RESTRICT,
  journal_detail_id uuid NOT NULL REFERENCES public.journal_details(id) ON DELETE RESTRICT,
  journal_entry_id uuid NOT NULL REFERENCES public.journal_entries(id) ON DELETE RESTRICT,
  account_id uuid NOT NULL REFERENCES public.chart_of_accounts(id) ON DELETE RESTRICT,
  previous_party_id uuid REFERENCES public.parties(id) ON DELETE RESTRICT,
  assigned_party_id uuid NOT NULL REFERENCES public.parties(id) ON DELETE RESTRICT,
  party_type text NOT NULL CHECK (party_type IN ('customer','supplier')),
  reason text NOT NULL CHECK (length(trim(reason))>0),
  assigned_by uuid,
  assigned_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_zakat_party_reconciliation_company_date
  ON zakat_private.party_dimension_reconciliation_log(company_id,assigned_at DESC);

CREATE OR REPLACE FUNCTION public.get_company_zakat_unassigned_party_lines(p_company_id uuid, p_as_of date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'zakat_private', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid:=auth.uid();
  v_result jsonb;
  v_base_currency text;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Authentication required';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM public.user_profiles up
    WHERE up.id=v_actor AND up.company_id=p_company_id AND coalesce(up.is_active,false))
    AND NOT private.is_platform_admin() THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Company access denied';
  END IF;
  IF NOT private.has_company_permission(p_company_id,'zakat','view')
     AND NOT private.has_company_permission(p_company_id,'zakat','manage') THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Missing zakat.view permission';
  END IF;
  IF p_as_of IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='As-of date is required';
  END IF;
  SELECT upper(currency_code) INTO v_base_currency
  FROM public.companies WHERE id=p_company_id;
  IF v_base_currency IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='Company base currency is missing';
  END IF;

  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'detail_id',x.detail_id,'journal_entry_id',x.journal_entry_id,
    'entry_number',x.entry_number,'date',x.date,'reference',x.reference,
    'description',x.description,'account_id',x.account_id,
    'account_code',x.account_code,'account_name',x.account_name,
    'debit_base',x.debit_base,'credit_base',x.credit_base,
    'party_role',x.party_role,'eligible_parties',x.eligible_parties
  ) ORDER BY x.date,x.entry_number,x.detail_id),'[]'::jsonb)
  INTO v_result
  FROM (
    SELECT jd.id detail_id,je.id journal_entry_id,je.entry_number,je.date,
      je.reference,coalesce(jd.description,je.description,'') description,
      a.id account_id,a.code account_code,a.name account_name,
      CASE
        WHEN jd.base_currency_debit IS NOT NULL THEN jd.base_currency_debit
        WHEN coalesce(jd.debit,0)=0 THEN 0
        WHEN upper(coalesce(jd.currency_code,je.currency_code,je.currency,v_base_currency))=v_base_currency THEN jd.debit
        WHEN coalesce(jd.exchange_rate,je.exchange_rate)>0 THEN jd.debit*coalesce(jd.exchange_rate,je.exchange_rate)
        ELSE NULL
      END debit_base,
      CASE
        WHEN jd.base_currency_credit IS NOT NULL THEN jd.base_currency_credit
        WHEN coalesce(jd.credit,0)=0 THEN 0
        WHEN upper(coalesce(jd.currency_code,je.currency_code,je.currency,v_base_currency))=v_base_currency THEN jd.credit
        WHEN coalesce(jd.exchange_rate,je.exchange_rate)>0 THEN jd.credit*coalesce(jd.exchange_rate,je.exchange_rate)
        ELSE NULL
      END credit_base,
      CASE WHEN a.code='1300' THEN 'customer'
           WHEN a.code='2100' THEN 'supplier'
           WHEN EXISTS(SELECT 1 FROM public.parties p WHERE p.company_id=p_company_id AND p.customer_account_id=a.id)
             AND NOT EXISTS(SELECT 1 FROM public.parties p WHERE p.company_id=p_company_id AND p.supplier_account_id=a.id)
             THEN 'customer'
           WHEN EXISTS(SELECT 1 FROM public.parties p WHERE p.company_id=p_company_id AND p.supplier_account_id=a.id)
             AND NOT EXISTS(SELECT 1 FROM public.parties p WHERE p.company_id=p_company_id AND p.customer_account_id=a.id)
             THEN 'supplier'
           ELSE 'either' END party_role,
      coalesce((
        SELECT jsonb_agg(jsonb_build_object(
          'party_id',eligible.party_id,'party_name',eligible.party_name,'party_type',eligible.party_type
        ) ORDER BY eligible.party_name,eligible.party_type)
        FROM (
          SELECT p.id party_id,
            coalesce(p.full_name,p.company_name,concat_ws(' ',p.first_name,p.last_name),'Unidentified party') party_name,
            'customer'::text party_type
          FROM public.parties p
          WHERE p.company_id=p_company_id AND coalesce(p.is_active,false)
            AND (p.party_type='customer' OR 'customer'=ANY(coalesce(p.roles,ARRAY[]::text[])) OR p.customer_id IS NOT NULL)
            AND (a.code='1300' OR (a.code NOT IN ('1300','2100') AND p.customer_account_id=a.id))
          UNION ALL
          SELECT p.id,
            coalesce(p.full_name,p.company_name,concat_ws(' ',p.first_name,p.last_name),'Unidentified party'),
            'supplier'::text
          FROM public.parties p
          WHERE p.company_id=p_company_id AND coalesce(p.is_active,false)
            AND (p.party_type='supplier' OR 'supplier'=ANY(coalesce(p.roles,ARRAY[]::text[])) OR p.supplier_id IS NOT NULL)
            AND (a.code='2100' OR (a.code NOT IN ('1300','2100') AND p.supplier_account_id=a.id))
        ) eligible
      ),'[]'::jsonb) eligible_parties
    FROM public.journal_details jd
    JOIN public.journal_entries je ON je.id=jd.entry_id
    JOIN public.chart_of_accounts a ON a.id=jd.account_id
    WHERE je.company_id=p_company_id AND je.is_posted=true
      AND NOT coalesce(je.is_deleted,false) AND je.date<=p_as_of
      AND jd.party_id IS NULL
      AND (
        a.code IN ('1300','2100')
        OR a.id IN (
          SELECT p.customer_account_id FROM public.parties p
          WHERE p.company_id=p_company_id AND p.customer_account_id IS NOT NULL
          UNION
          SELECT p.supplier_account_id FROM public.parties p
          WHERE p.company_id=p_company_id AND p.supplier_account_id IS NOT NULL
        )
      )
      AND (
        coalesce(jd.debit,0)<>0 OR coalesce(jd.credit,0)<>0
      )
  ) x;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.assign_company_zakat_journal_party(p_company_id uuid, p_journal_detail_id uuid, p_party_id uuid, p_party_type text, p_reason text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'zakat_private', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid:=auth.uid();
  v_detail public.journal_details%ROWTYPE;
  v_entry public.journal_entries%ROWTYPE;
  v_account public.chart_of_accounts%ROWTYPE;
  v_party public.parties%ROWTYPE;
  v_role_valid boolean:=false;
BEGIN
  IF v_actor IS NULL OR p_company_id IS NULL OR p_journal_detail_id IS NULL OR p_party_id IS NULL
     OR p_party_type NOT IN ('customer','supplier') OR nullif(trim(p_reason),'') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Journal line, party, party type and reconciliation reason are required';
  END IF;
  IF length(trim(p_reason))>1000 THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Reconciliation reason must not exceed 1000 characters';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM public.user_profiles up
    WHERE up.id=v_actor AND up.company_id=p_company_id AND coalesce(up.is_active,false))
    AND NOT private.is_platform_admin() THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Company access denied';
  END IF;
  IF NOT private.has_company_permission(p_company_id,'zakat','manage') THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Missing zakat.manage permission';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('zakat-party-line:'||p_journal_detail_id::text,0));
  SELECT * INTO v_detail FROM public.journal_details
  WHERE id=p_journal_detail_id FOR UPDATE;
  IF NOT FOUND OR v_detail.party_id IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='Journal line is missing or already assigned to a party';
  END IF;
  SELECT * INTO v_entry FROM public.journal_entries
  WHERE id=v_detail.entry_id FOR UPDATE;
  IF NOT FOUND OR v_entry.company_id IS DISTINCT FROM p_company_id
     OR v_entry.is_posted IS DISTINCT FROM true OR coalesce(v_entry.is_deleted,false) THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Only posted, active journal lines in this company can be reconciled';
  END IF;
  SELECT * INTO v_account FROM public.chart_of_accounts
  WHERE id=v_detail.account_id AND company_id=p_company_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Journal line account is not part of this company';
  END IF;
  SELECT * INTO v_party FROM public.parties
  WHERE id=p_party_id AND company_id=p_company_id AND coalesce(is_active,false);
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Selected party is not active in this company';
  END IF;

  IF p_party_type='customer' THEN
    v_role_valid :=
      (v_account.code='1300' AND
        (v_party.party_type='customer' OR 'customer'=ANY(coalesce(v_party.roles,ARRAY[]::text[])) OR v_party.customer_id IS NOT NULL))
      OR (v_account.code NOT IN ('1300','2100') AND v_party.customer_account_id=v_account.id
        AND (v_party.party_type='customer' OR 'customer'=ANY(coalesce(v_party.roles,ARRAY[]::text[])) OR v_party.customer_id IS NOT NULL));
  ELSE
    v_role_valid :=
      (v_account.code='2100' AND
        (v_party.party_type='supplier' OR 'supplier'=ANY(coalesce(v_party.roles,ARRAY[]::text[])) OR v_party.supplier_id IS NOT NULL))
      OR (v_account.code NOT IN ('1300','2100') AND v_party.supplier_account_id=v_account.id
        AND (v_party.party_type='supplier' OR 'supplier'=ANY(coalesce(v_party.roles,ARRAY[]::text[])) OR v_party.supplier_id IS NOT NULL));
  END IF;
  IF NOT coalesce(v_role_valid,false) THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Selected party role does not match the receivable/payable control account';
  END IF;

  UPDATE public.journal_details
  SET party_id=p_party_id,party_type=p_party_type
  WHERE id=p_journal_detail_id AND party_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='Journal line changed while reconciling party dimension';
  END IF;

  INSERT INTO zakat_private.party_dimension_reconciliation_log(
    company_id,journal_detail_id,journal_entry_id,account_id,previous_party_id,
    assigned_party_id,party_type,reason,assigned_by
  ) VALUES (
    p_company_id,v_detail.id,v_entry.id,v_account.id,v_detail.party_id,
    p_party_id,p_party_type,trim(p_reason),v_actor
  );
  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_company_zakat_unassigned_party_lines(uuid,date) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.assign_company_zakat_journal_party(uuid,uuid,uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_company_zakat_unassigned_party_lines(uuid,date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.assign_company_zakat_journal_party(uuid,uuid,uuid,text,text) TO authenticated;
REVOKE ALL ON ALL TABLES IN SCHEMA zakat_private FROM PUBLIC,anon,authenticated;
