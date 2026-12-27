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
     OR p_party_type IS NULL OR p_party_type NOT IN ('customer','supplier')
     OR nullif(trim(p_reason),'') IS NULL THEN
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