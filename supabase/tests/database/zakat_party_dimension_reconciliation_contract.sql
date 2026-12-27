-- Contract for audited manual repair of legacy receivable/payable party dimensions.
DO $test$
DECLARE
 v_source text;
 v_company uuid;
 v_actor uuid;
 v_lines jsonb;
BEGIN
 IF NOT EXISTS (
   SELECT 1 FROM information_schema.tables
   WHERE table_schema='zakat_private' AND table_name='party_dimension_reconciliation_log'
 ) THEN
   RAISE EXCEPTION 'Missing private party-dimension reconciliation audit table';
 END IF;
 IF has_schema_privilege('anon','zakat_private','USAGE')
    OR has_schema_privilege('authenticated','zakat_private','USAGE')
    OR EXISTS (
      SELECT 1 FROM information_schema.role_table_grants
      WHERE table_schema='zakat_private' AND grantee IN ('anon','authenticated')
    ) THEN
   RAISE EXCEPTION 'Zakat private reconciliation data must not be directly accessible';
 END IF;

 v_source:=pg_get_functiondef('public.get_company_zakat_unassigned_party_lines(uuid,date)'::regprocedure);
 IF position('auth.uid()' in v_source)=0
    OR position('has_company_permission' in v_source)=0
    OR position('eligible_parties' in v_source)=0
    OR position('journal_details' in v_source)=0 THEN
   RAISE EXCEPTION 'Unassigned party line listing must be company-scoped and permission-checked';
 END IF;

 v_source:=pg_get_functiondef('public.assign_company_zakat_journal_party(uuid,uuid,uuid,text,text)'::regprocedure);
 IF position('auth.uid()' in v_source)=0
    OR position('manage' in v_source)=0
    OR position('party_id=p_party_id' in v_source)=0
    OR position('party_type=p_party_type' in v_source)=0
    OR position('p_party_type IS NULL' in v_source)=0
    OR position('party_dimension_reconciliation_log' in v_source)=0 THEN
   RAISE EXCEPTION 'Party assignment must be authorized, dimension-only and audited';
 END IF;

 IF has_function_privilege('anon','public.get_company_zakat_unassigned_party_lines(uuid,date)','EXECUTE')
    OR has_function_privilege('anon','public.assign_company_zakat_journal_party(uuid,uuid,uuid,text,text)','EXECUTE') THEN
   RAISE EXCEPTION 'Anonymous role must not execute party reconciliation RPCs';
 END IF;

 SELECT up.id,up.company_id INTO v_actor,v_company
 FROM public.user_profiles up
 JOIN public.companies co ON co.id=up.company_id AND nullif(co.currency_code,'') IS NOT NULL
 WHERE coalesce(up.is_active,false)
   AND (lower(coalesce(up.role,'')) IN ('admin','owner')
     OR lower(coalesce(up.user_type,'')) IN ('admin','owner'))
 ORDER BY up.created_at LIMIT 1;
 IF v_actor IS NOT NULL THEN
   PERFORM set_config('request.jwt.claim.sub',v_actor::text,true);
   v_lines:=public.get_company_zakat_unassigned_party_lines(v_company,current_date);
   IF jsonb_typeof(v_lines)<>'array' THEN
     RAISE EXCEPTION 'Unassigned party line RPC must return an array';
   END IF;
 END IF;
END;
$test$;
