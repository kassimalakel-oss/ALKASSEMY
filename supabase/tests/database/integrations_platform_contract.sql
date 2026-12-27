-- Structural security contract for the integration platform.
-- Run with the database integration test suite against a migrated database.
do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from information_schema.tables
  where table_schema='integration_private'
    and table_name in ('provider_catalog','company_integrations','secret_refs','sync_runs',
      'events','logs','webhook_endpoints','webhook_deliveries');
  if v_count <> 8 then
    raise exception 'expected 8 integration platform tables, found %',v_count;
  end if;

  if exists (
    select 1 from information_schema.role_table_grants
    where table_schema='integration_private' and grantee in ('anon','authenticated')
  ) then
    raise exception 'integration private tables have direct client grants';
  end if;

  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public'
      and p.proname in ('list_integration_providers','list_company_integrations',
        'upsert_company_integration','set_company_integration_secret',
        'set_company_integration_enabled','create_company_webhook_endpoint')
      and p.prosecdef
  ) then
    raise exception 'public integration RPC wrappers must not be SECURITY DEFINER';
  end if;

  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public'
      and p.proname in ('list_integration_providers','list_company_integrations',
        'upsert_company_integration','set_company_integration_secret',
        'set_company_integration_enabled','create_company_webhook_endpoint')
      and has_function_privilege('anon',p.oid,'EXECUTE')
  ) then
    raise exception 'anonymous role can execute an integration RPC';
  end if;

  if not exists(select 1 from integration_private.provider_catalog where provider_key='generic_rest')
     or not exists(select 1 from integration_private.provider_catalog where provider_key='generic_oauth2')
     or not exists(select 1 from integration_private.provider_catalog where provider_key='generic_webhook') then
    raise exception 'generic provider catalog seed is incomplete';
  end if;

  if not exists(select 1 from public.permissions where module='integrations' and action='view')
     or not exists(select 1 from public.permissions where module='integrations' and action='manage')
     or not exists(select 1 from public.permissions where module='integrations' and action='test') then
    raise exception 'integration permission catalog is incomplete';
  end if;
end $$;
