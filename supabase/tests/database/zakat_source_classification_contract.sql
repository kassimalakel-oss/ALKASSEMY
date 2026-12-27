-- Zakat live-source classification security and schema contract.
do $$
declare v_count integer; v_source text; v_audit jsonb; v_company uuid;
begin
 if not exists(select 1 from pg_namespace where nspname='zakat_private') then
  raise exception 'Missing private Zakat schema';
 end if;
 if has_schema_privilege('anon','zakat_private','USAGE')
  or has_schema_privilege('authenticated','zakat_private','USAGE') then
  raise exception 'Client roles must not access private Zakat schema directly';
 end if;
 if exists(select 1 from information_schema.role_table_grants
  where table_schema='zakat_private' and grantee in ('anon','authenticated')) then
  raise exception 'Private Zakat tables must not have direct client grants';
 end if;
 if exists(select 1 from pg_policies where schemaname='zakat_private') then
  raise exception 'Unexpected direct RLS policies exist in the private Zakat schema';
 end if;
 if not exists(select 1 from information_schema.tables
  where table_schema='zakat_private' and table_name='source_classifications') then
  raise exception 'Missing per-profile Zakat source classification table';
 end if;
 if not exists(select 1 from pg_constraint
  where conname='source_classifications_profile_source_unique') then
  raise exception 'Missing unique profile/source classification constraint';
 end if;
 if has_function_privilege('authenticated','public.create_company_zakat_calculation(jsonb,jsonb)','EXECUTE') then
  raise exception 'Legacy client-supplied Zakat calculation RPC must be disabled';
 end if;
 if has_function_privilege('anon','public.get_company_zakat_source_catalog(uuid,uuid,date)','EXECUTE')
  or has_function_privilege('anon','public.save_company_zakat_source_classifications(uuid,uuid,jsonb)','EXECUTE')
  or has_function_privilege('anon','public.get_company_zakat_source_snapshot(uuid,uuid,date)','EXECUTE')
  or has_function_privilege('anon','public.create_company_zakat_calculation_from_sources(uuid,uuid,date,date,date,numeric,boolean)','EXECUTE') then
  raise exception 'Anonymous role must not execute Zakat source RPCs';
 end if;
 if not has_function_privilege('authenticated','public.get_company_zakat_source_catalog(uuid,uuid,date)','EXECUTE')
  or not has_function_privilege('authenticated','public.save_company_zakat_source_classifications(uuid,uuid,jsonb)','EXECUTE')
  or not has_function_privilege('authenticated','public.get_company_zakat_source_snapshot(uuid,uuid,date)','EXECUTE')
  or not has_function_privilege('authenticated','public.create_company_zakat_calculation_from_sources(uuid,uuid,date,date,date,numeric,boolean)','EXECUTE') then
  raise exception 'Authenticated role is missing a Zakat source RPC grant';
 end if;
 if not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='zakat_private' and p.proname='inventory_position_as_of') then
  raise exception 'Missing as-of inventory valuation helper';
 end if;
 if not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='zakat_private' and p.proname='party_dimension_audit') then
  raise exception 'Missing party-dimension audit helper';
 end if;
 if has_function_privilege('authenticated','zakat_private.party_dimension_audit(uuid,date)','EXECUTE')
  or has_function_privilege('anon','zakat_private.party_dimension_audit(uuid,date)','EXECUTE') then
  raise exception 'Private party-dimension audit must not be executable by client roles';
 end if;
 v_source:=pg_get_functiondef('public.get_company_zakat_source_snapshot(uuid,uuid,date)'::regprocedure);
 if position('party_dimension_audit' in v_source)=0
  or position('has_unassigned_open_balance' in v_source)=0 then
  raise exception 'Zakat source snapshot must gate calculations on unassigned open party balances';
 end if;
 select id into v_company from public.companies order by id limit 1;
 if v_company is not null then
  v_audit:=zakat_private.party_dimension_audit(v_company,current_date);
  if jsonb_typeof(v_audit)<>'object'
   or not (v_audit ? 'has_unassigned_open_balance')
   or not (v_audit ? 'accounts') then
   raise exception 'Party-dimension audit returned an invalid contract';
  end if;
 end if;
 select count(*) into v_count from zakat_private.company_zakat_profiles
 where framework_key like '\_\_%' escape '\';
 if v_count>0 then raise exception 'Smoke-test Zakat profiles were not cleaned up'; end if;
end;
$$;
