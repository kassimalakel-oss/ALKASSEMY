-- Zakat security and schema contract checks. Safe to execute repeatedly.
do $$
declare v_count integer;
begin
 if not exists(select 1 from pg_namespace where nspname='zakat_private') then
  raise exception 'Missing private Zakat schema';
 end if;
 if has_schema_privilege('anon','zakat_private','USAGE')
    or has_schema_privilege('authenticated','zakat_private','USAGE') then
  raise exception 'Private Zakat schema is exposed to client roles';
 end if;
 if exists(select 1 from information_schema.role_table_grants
   where table_schema='zakat_private' and grantee in ('anon','authenticated')) then
  raise exception 'Private Zakat tables have direct client grants';
 end if;
 if exists(select 1 from pg_policies where schemaname='zakat_private') then
  raise exception 'Unexpected RLS policies exist in private Zakat schema';
 end if;
 select count(*) into v_count from public.permissions
 where module='zakat' and action in ('view','manage','review','approve');
 if v_count<>4 then raise exception 'Expected four Zakat permission records, found %',v_count; end if;
 if has_function_privilege('anon','public.get_company_zakat_profiles(uuid)','EXECUTE')
    or has_function_privilege('anon','public.create_company_zakat_profile(jsonb)','EXECUTE')
    or has_function_privilege('anon','public.create_company_zakat_calculation(jsonb,jsonb)','EXECUTE')
    or has_function_privilege('anon','public.review_company_zakat_profile(uuid,uuid,text,text)','EXECUTE')
    or has_function_privilege('anon','public.review_company_zakat_calculation(uuid,uuid,text)','EXECUTE')
    or has_function_privilege('anon','public.approve_company_zakat_calculation(uuid,uuid,text)','EXECUTE') then
  raise exception 'Anonymous role has access to a Zakat RPC';
 end if;
 if not has_function_privilege('authenticated','public.get_company_zakat_profiles(uuid)','EXECUTE')
    or not has_function_privilege('authenticated','public.create_company_zakat_profile(jsonb)','EXECUTE')
    or not has_function_privilege('authenticated','public.create_company_zakat_calculation(jsonb,jsonb)','EXECUTE') then
  raise exception 'Authenticated role is missing required Zakat RPC grants';
 end if;
 select count(*) into v_count from zakat_private.company_zakat_profiles;
 if v_count<>0 then raise exception 'Unexpected Zakat profile seed data: %',v_count; end if;
 select count(*) into v_count from zakat_private.calculations;
 if v_count<>0 then raise exception 'Unexpected Zakat calculation seed data: %',v_count; end if;
end;
$$;
