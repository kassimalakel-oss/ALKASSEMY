
begin;

create schema if not exists integration_private;
revoke all on schema integration_private from public, anon, authenticated;

create table if not exists integration_private.provider_catalog (
  provider_key text primary key,
  category text not null check (category in ('accounting','banking','payments','tax','storage','messaging','shipping','commerce','generic')),
  display_name text not null,
  display_name_ar text not null,
  auth_type text not null default 'none' check (auth_type in ('none','api_key','oauth2','basic','hmac','certificate','custom')),
  api_base_url text,
  docs_url text,
  capabilities text[] not null default '{}',
  supported_regions text[] not null default '{}',
  config_schema jsonb not null default '{}'::jsonb,
  catalog_version integer not null default 1 check (catalog_version > 0),
  is_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (api_base_url is null or api_base_url ~ '^https://'),
  check (docs_url is null or docs_url ~ '^https://')
);

insert into integration_private.provider_catalog
(provider_key,category,display_name,display_name_ar,auth_type,capabilities,config_schema)
values
('generic_rest','generic','Generic REST API','واجهة REST عامة','api_key',array['outbound_request','inbound_event'], '{"version":1,"fields":[]}'::jsonb),
('generic_oauth2','generic','Generic OAuth 2.0','OAuth 2.0 عام','oauth2',array['oauth_authorization','token_refresh','outbound_request'], '{"version":1,"fields":[]}'::jsonb),
('generic_webhook','generic','Generic Webhook','Webhook عام','hmac',array['inbound_event','outbound_event','delivery_retry'], '{"version":1,"fields":[]}'::jsonb)
on conflict (provider_key) do nothing;

create table if not exists integration_private.company_integrations (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  provider_key text not null references integration_private.provider_catalog(provider_key),
  display_name text not null,
  environment text not null default 'sandbox' check (environment in ('sandbox','production')),
  status text not null default 'draft' check (status in ('draft','pending_credentials','configured','connected','degraded','disabled','error')),
  is_enabled boolean not null default false,
  config_json jsonb not null default '{}'::jsonb check (jsonb_typeof(config_json)='object'),
  config_version integer not null default 1 check (config_version > 0),
  health_status text not null default 'unknown' check (health_status in ('unknown','healthy','degraded','unhealthy')),
  last_checked_at timestamptz,
  last_synced_at timestamptz,
  last_error_code text,
  last_error_message text,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(company_id, provider_key, environment),
  unique(id, company_id)
);

create index if not exists company_integrations_company_idx
  on integration_private.company_integrations(company_id, updated_at desc);

create table if not exists integration_private.secret_refs (
  id uuid primary key default gen_random_uuid(),
  integration_id uuid not null,
  company_id uuid not null,
  secret_key text not null check (secret_key ~ '^[a-z][a-z0-9_.-]{1,79}$'),
  vault_secret_id uuid not null,
  secret_version integer not null default 1,
  created_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now(),
  foreign key (integration_id,company_id)
    references integration_private.company_integrations(id,company_id) on delete cascade,
  unique(integration_id,secret_key)
);

create table if not exists integration_private.sync_runs (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  integration_id uuid not null,
  operation text not null,
  status text not null default 'queued' check (status in ('queued','running','succeeded','failed','retrying','dead_letter','cancelled')),
  idempotency_key text not null,
  correlation_id uuid not null default gen_random_uuid(),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  max_attempts integer not null default 8 check (max_attempts between 1 and 20),
  next_retry_at timestamptz,
  started_at timestamptz,
  finished_at timestamptz,
  request_summary jsonb not null default '{}'::jsonb,
  result_summary jsonb not null default '{}'::jsonb,
  error_code text,
  error_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (integration_id,company_id)
    references integration_private.company_integrations(id,company_id) on delete cascade,
  unique(company_id,integration_id,idempotency_key)
);

create index if not exists integration_sync_queue_idx
  on integration_private.sync_runs(status,next_retry_at,created_at)
  where status in ('queued','retrying');

create table if not exists integration_private.events (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  integration_id uuid,
  event_key text not null,
  event_type text not null,
  source text not null default 'erp',
  payload jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null default now(),
  processed_at timestamptz,
  correlation_id uuid not null default gen_random_uuid(),
  created_at timestamptz not null default now(),
  foreign key (integration_id,company_id)
    references integration_private.company_integrations(id,company_id) on delete cascade,
  unique(company_id,event_key)
);

create index if not exists integration_events_company_idx
  on integration_private.events(company_id,created_at desc);

create table if not exists integration_private.logs (
  id bigint generated always as identity primary key,
  company_id uuid not null references public.companies(id) on delete cascade,
  integration_id uuid,
  sync_run_id uuid references integration_private.sync_runs(id) on delete set null,
  level text not null check (level in ('debug','info','warning','error')),
  event_code text not null,
  message text not null,
  details jsonb not null default '{}'::jsonb,
  correlation_id uuid,
  created_at timestamptz not null default now(),
  foreign key (integration_id,company_id)
    references integration_private.company_integrations(id,company_id) on delete cascade
);

create index if not exists integration_logs_company_idx
  on integration_private.logs(company_id,created_at desc);

create table if not exists integration_private.webhook_endpoints (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  integration_id uuid,
  name text not null,
  direction text not null check (direction in ('inbound','outbound')),
  endpoint_url text,
  secret_ref_id uuid references integration_private.secret_refs(id) on delete restrict,
  subscribed_events text[] not null default '{}',
  is_enabled boolean not null default false,
  verification_status text not null default 'pending' check (verification_status in ('pending','verified','rejected')),
  replay_window_seconds integer not null default 300 check (replay_window_seconds between 30 and 900),
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (integration_id,company_id)
    references integration_private.company_integrations(id,company_id) on delete cascade,
  check ((direction='inbound' and endpoint_url is null) or
         (direction='outbound' and endpoint_url ~ '^https://'))
);

create index if not exists integration_webhooks_company_idx
  on integration_private.webhook_endpoints(company_id,created_at desc);

create table if not exists integration_private.webhook_deliveries (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  endpoint_id uuid not null references integration_private.webhook_endpoints(id) on delete cascade,
  event_id uuid references integration_private.events(id) on delete set null,
  idempotency_key text not null,
  status text not null default 'queued' check (status in ('queued','sending','delivered','retrying','failed','dead_letter')),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  max_attempts integer not null default 8 check (max_attempts between 1 and 20),
  next_retry_at timestamptz,
  response_status integer,
  response_excerpt text,
  last_error_code text,
  last_error_message text,
  delivered_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(endpoint_id,idempotency_key)
);

create index if not exists webhook_delivery_queue_idx
  on integration_private.webhook_deliveries(status,next_retry_at,created_at)
  where status in ('queued','retrying');

-- These tables live outside exposed schemas. No client table grants are issued.
alter table integration_private.provider_catalog enable row level security;
alter table integration_private.company_integrations enable row level security;
alter table integration_private.secret_refs enable row level security;
alter table integration_private.sync_runs enable row level security;
alter table integration_private.events enable row level security;
alter table integration_private.logs enable row level security;
alter table integration_private.webhook_endpoints enable row level security;
alter table integration_private.webhook_deliveries enable row level security;

revoke all on all tables in schema integration_private from public, anon, authenticated;
revoke all on all sequences in schema integration_private from public, anon, authenticated;
grant usage on schema integration_private to postgres, service_role;

insert into public.permissions(module,action,name,name_ar,is_active)
values
('integrations','view','integrations.view','عرض التكاملات',true),
('integrations','manage','integrations.manage','إدارة التكاملات',true),
('integrations','test','integrations.test','اختبار اتصالات التكاملات',true)
on conflict (module,action) do update
set name=excluded.name,name_ar=excluded.name_ar,is_active=true;

create or replace function public.list_integration_providers(p_category text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'provider_key',pc.provider_key,'category',pc.category,
      'display_name',pc.display_name,'display_name_ar',pc.display_name_ar,
      'auth_type',pc.auth_type,'capabilities',pc.capabilities,
      'supported_regions',pc.supported_regions,'config_schema',pc.config_schema,
      'catalog_version',pc.catalog_version
    ) order by pc.category,pc.display_name)
    from integration_private.provider_catalog pc
    where pc.is_enabled and (p_category is null or pc.category=p_category)
  ),'[]'::jsonb);
end $$;

create or replace function public.list_company_integrations(p_company_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
  if not private.has_company_permission(p_company_id,'integrations','view') then
    raise exception 'permission_denied' using errcode='42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id',ci.id,'company_id',ci.company_id,'provider_key',ci.provider_key,
      'display_name',ci.display_name,'environment',ci.environment,'status',ci.status,
      'is_enabled',ci.is_enabled,'config_json',ci.config_json,
      'config_version',ci.config_version,'health_status',ci.health_status,
      'last_checked_at',ci.last_checked_at,'last_synced_at',ci.last_synced_at,
      'last_error_code',ci.last_error_code,'last_error_message',ci.last_error_message,
      'created_at',ci.created_at,'updated_at',ci.updated_at,
      'configured_secret_keys',coalesce((select jsonb_agg(sr.secret_key order by sr.secret_key)
        from integration_private.secret_refs sr where sr.integration_id=ci.id),'[]'::jsonb)
    ) order by ci.updated_at desc)
    from integration_private.company_integrations ci
    where ci.company_id=p_company_id
  ),'[]'::jsonb);
end $$;

create or replace function public.upsert_company_integration(
  p_company_id uuid,p_provider_key text,p_display_name text,
  p_environment text default 'sandbox',p_config jsonb default '{}'::jsonb,
  p_integration_id uuid default null
) returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare v_uid uuid := auth.uid(); v_id uuid;
begin
  if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
  if not private.has_company_permission(p_company_id,'integrations','manage') then
    raise exception 'permission_denied' using errcode='42501';
  end if;
  if p_environment not in ('sandbox','production') then raise exception 'invalid_environment'; end if;
  if p_config is null or jsonb_typeof(p_config)<>'object' then raise exception 'config_must_be_object'; end if;
  if p_config::text ~* '"[^"]*(secret|token|password|api.?key|private.?key|certificate|credential)[^"]*"\\s*:' then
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

create or replace function public.set_company_integration_secret(
  p_company_id uuid,p_integration_id uuid,p_secret_key text,p_secret_value text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_uid uuid := auth.uid(); v_ref uuid; v_vault_id uuid; v_name text;
begin
  if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
  if not private.has_company_permission(p_company_id,'integrations','manage') then
    raise exception 'permission_denied' using errcode='42501';
  end if;
  if p_secret_value is null or length(p_secret_value)<1 or length(p_secret_value)>20000 then
    raise exception 'invalid_secret_value';
  end if;
  if p_secret_key !~ '^[a-z][a-z0-9_.-]{1,79}$' then raise exception 'invalid_secret_key'; end if;
  if not exists(select 1 from integration_private.company_integrations
    where id=p_integration_id and company_id=p_company_id) then
    raise exception 'integration_not_found';
  end if;
  v_name := 'integration:'||p_company_id::text||':'||p_integration_id::text||':'||p_secret_key;
  select id into v_ref from integration_private.secret_refs
    where integration_id=p_integration_id and secret_key=p_secret_key for update;
  if v_ref is null then
    v_vault_id := vault.create_secret(p_secret_value,v_name,'Company integration credential; write-only reference',null);
    insert into integration_private.secret_refs(integration_id,company_id,secret_key,vault_secret_id,created_by)
      values(p_integration_id,p_company_id,p_secret_key,v_vault_id,v_uid)
      returning id into v_ref;
  else
    select vault_secret_id into v_vault_id from integration_private.secret_refs where id=v_ref;
    perform vault.update_secret(v_vault_id,p_secret_value,v_name,'Company integration credential; write-only reference',null);
    update integration_private.secret_refs set secret_version=secret_version+1,updated_at=now(),created_by=v_uid where id=v_ref;
  end if;
  update integration_private.company_integrations
    set status='pending_credentials',health_status='unknown',is_enabled=false,
        updated_by=v_uid,updated_at=now()
    where id=p_integration_id and company_id=p_company_id;
  return jsonb_build_object('saved',true,'secret_key',p_secret_key,'secret_ref_id',v_ref);
end $$;

create or replace function public.set_company_integration_enabled(
  p_company_id uuid,p_integration_id uuid,p_enabled boolean
) returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
  if not private.has_company_permission(p_company_id,'integrations','manage') then
    raise exception 'permission_denied' using errcode='42501';
  end if;
  update integration_private.company_integrations
    set is_enabled=coalesce(p_enabled,false),
        status=case when coalesce(p_enabled,false) then 'configured' else 'disabled' end,
        updated_by=v_uid,updated_at=now()
    where id=p_integration_id and company_id=p_company_id;
  if not found then raise exception 'integration_not_found'; end if;
  return true;
end $$;

create or replace function public.create_company_webhook_endpoint(
  p_company_id uuid,p_name text,p_direction text,p_endpoint_url text,
  p_integration_id uuid default null,p_subscribed_events text[] default '{}'
) returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare v_uid uuid := auth.uid(); v_id uuid;
begin
  if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
  if not private.has_company_permission(p_company_id,'integrations','manage') then
    raise exception 'permission_denied' using errcode='42501';
  end if;
  if p_direction not in ('inbound','outbound') then raise exception 'invalid_webhook_direction'; end if;
  if p_direction='outbound' and (p_endpoint_url is null or p_endpoint_url !~ '^https://') then
    raise exception 'webhook_https_required';
  end if;
  if p_direction='inbound' and p_endpoint_url is not null then raise exception 'inbound_url_is_platform_managed'; end if;
  if p_integration_id is not null and not exists(
    select 1 from integration_private.company_integrations where id=p_integration_id and company_id=p_company_id
  ) then raise exception 'integration_not_found'; end if;
  insert into integration_private.webhook_endpoints
    (company_id,integration_id,name,direction,endpoint_url,subscribed_events,created_by,updated_by)
  values(p_company_id,p_integration_id,btrim(p_name),p_direction,p_endpoint_url,
    coalesce(p_subscribed_events,'{}'),v_uid,v_uid)
  returning id into v_id;
  return v_id;
end $$;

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
