
begin;

alter function public.list_integration_providers(text) set schema integration_private;
alter function integration_private.list_integration_providers(text) rename to api_list_integration_providers;
alter function public.list_company_integrations(uuid) set schema integration_private;
alter function integration_private.list_company_integrations(uuid) rename to api_list_company_integrations;
alter function public.upsert_company_integration(uuid,text,text,text,jsonb,uuid) set schema integration_private;
alter function integration_private.upsert_company_integration(uuid,text,text,text,jsonb,uuid) rename to api_upsert_company_integration;
alter function public.set_company_integration_secret(uuid,uuid,text,text) set schema integration_private;
alter function integration_private.set_company_integration_secret(uuid,uuid,text,text) rename to api_set_company_integration_secret;
alter function public.set_company_integration_enabled(uuid,uuid,boolean) set schema integration_private;
alter function integration_private.set_company_integration_enabled(uuid,uuid,boolean) rename to api_set_company_integration_enabled;
alter function public.create_company_webhook_endpoint(uuid,text,text,text,uuid,text[]) set schema integration_private;
alter function integration_private.create_company_webhook_endpoint(uuid,text,text,text,uuid,text[]) rename to api_create_company_webhook_endpoint;

create or replace function integration_private.api_upsert_company_integration(
  p_company_id uuid,p_provider_key text,p_display_name text,
  p_environment text default 'sandbox',p_config jsonb default '{}'::jsonb,
  p_integration_id uuid default null
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare v_uid uuid := auth.uid(); v_id uuid;
begin
  if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
  if not private.has_company_permission(p_company_id,'integrations','manage') then
    raise exception 'permission_denied' using errcode='42501';
  end if;
  if p_environment not in ('sandbox','production') then raise exception 'invalid_environment'; end if;
  if p_config is null or jsonb_typeof(p_config)<>'object' then raise exception 'config_must_be_object'; end if;
  if p_config::text ~* '"[^"]*(secret|token|password|api.?key|private.?key|certificate|credential)[^"]*"[[:space:]]*:' then
    raise exception 'sensitive_values_must_use_vault';
  end if;
  if not exists(select 1 from integration_private.provider_catalog where provider_key=p_provider_key and is_enabled) then
    raise exception 'provider_not_available';
  end if;
  if p_integration_id is null then
    insert into integration_private.company_integrations
      (company_id,provider_key,display_name,environment,config_json,created_by,updated_by,status)
    values
      (p_company_id,p_provider_key,coalesce(nullif(btrim(p_display_name),''),p_provider_key),
       p_environment,p_config,v_uid,v_uid,'draft')
    on conflict(company_id,provider_key,environment) do update
      set display_name=excluded.display_name,config_json=excluded.config_json,
          config_version=integration_private.company_integrations.config_version+1,
          updated_by=v_uid,updated_at=now()
    returning id into v_id;
  else
    update integration_private.company_integrations
      set display_name=coalesce(nullif(btrim(p_display_name),''),display_name),
          config_json=p_config,config_version=config_version+1,
          updated_by=v_uid,updated_at=now()
      where id=p_integration_id and company_id=p_company_id
      returning id into v_id;
    if v_id is null then raise exception 'integration_not_found'; end if;
  end if;
  return v_id;
end $$;

create function public.list_integration_providers(p_category text default null)
returns jsonb language sql security invoker set search_path=''
as $$ select integration_private.api_list_integration_providers(p_category) $$;
create function public.list_company_integrations(p_company_id uuid)
returns jsonb language sql security invoker set search_path=''
as $$ select integration_private.api_list_company_integrations(p_company_id) $$;
create function public.upsert_company_integration(
 p_company_id uuid,p_provider_key text,p_display_name text,
 p_environment text default 'sandbox',p_config jsonb default '{}'::jsonb,p_integration_id uuid default null
) returns uuid language sql security invoker set search_path=''
as $$ select integration_private.api_upsert_company_integration($1,$2,$3,$4,$5,$6) $$;
create function public.set_company_integration_secret(p_company_id uuid,p_integration_id uuid,p_secret_key text,p_secret_value text)
returns jsonb language sql security invoker set search_path=''
as $$ select integration_private.api_set_company_integration_secret($1,$2,$3,$4) $$;
create function public.set_company_integration_enabled(p_company_id uuid,p_integration_id uuid,p_enabled boolean)
returns boolean language sql security invoker set search_path=''
as $$ select integration_private.api_set_company_integration_enabled($1,$2,$3) $$;
create function public.create_company_webhook_endpoint(
 p_company_id uuid,p_name text,p_direction text,p_endpoint_url text,
 p_integration_id uuid default null,p_subscribed_events text[] default '{}'
) returns uuid language sql security invoker set search_path=''
as $$ select integration_private.api_create_company_webhook_endpoint($1,$2,$3,$4,$5,$6) $$;

grant usage on schema integration_private to authenticated;
grant execute on function integration_private.api_list_integration_providers(text) to authenticated;
grant execute on function integration_private.api_list_company_integrations(uuid) to authenticated;
grant execute on function integration_private.api_upsert_company_integration(uuid,text,text,text,jsonb,uuid) to authenticated;
grant execute on function integration_private.api_set_company_integration_secret(uuid,uuid,text,text) to authenticated;
grant execute on function integration_private.api_set_company_integration_enabled(uuid,uuid,boolean) to authenticated;
grant execute on function integration_private.api_create_company_webhook_endpoint(uuid,text,text,text,uuid,text[]) to authenticated;

revoke all on function public.list_integration_providers(text) from public,anon;
revoke all on function public.list_company_integrations(uuid) from public,anon;
revoke all on function public.upsert_company_integration(uuid,text,text,text,jsonb,uuid) from public,anon;
revoke all on function public.set_company_integration_secret(uuid,uuid,text,text) from public,anon;
revoke all on function public.set_company_integration_enabled(uuid,uuid,boolean) from public,anon;
revoke all on function public.create_company_webhook_endpoint(uuid,text,text,text,uuid,text[]) from public,anon;
grant execute on function public.list_integration_providers(text) to authenticated;
grant execute on function public.list_company_integrations(uuid) to authenticated;
grant execute on function public.upsert_company_integration(uuid,text,text,text,jsonb,uuid) to authenticated;
grant execute on function public.set_company_integration_secret(uuid,uuid,text,text) to authenticated;
grant execute on function public.set_company_integration_enabled(uuid,uuid,boolean) to authenticated;
grant execute on function public.create_company_webhook_endpoint(uuid,text,text,text,uuid,text[]) to authenticated;

commit;
