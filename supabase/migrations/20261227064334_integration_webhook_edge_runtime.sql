begin;
create table if not exists integration_private.webhook_allowed_hosts(
 id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,
 hostname text not null,is_active boolean not null default true,
 approved_by uuid references auth.users(id) on delete set null,approved_at timestamptz not null default now(),
 created_at timestamptz not null default now(),unique(company_id,hostname));
alter table integration_private.webhook_allowed_hosts enable row level security;
revoke all on integration_private.webhook_allowed_hosts from public,anon,authenticated;

create or replace function integration_private.api_company_set_webhook_secret(p_company_id uuid,p_endpoint_id uuid,p_secret_value text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid();v_ref uuid;v_vault_id uuid;v_secret_key text;v_name text;
begin
 if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
 if not private.has_company_permission(p_company_id,'integrations','manage') then raise exception 'permission_denied' using errcode='42501'; end if;
 if p_secret_value is null or length(p_secret_value)<32 or length(p_secret_value)>20000 then raise exception 'webhook_secret_must_be_at_least_32_chars'; end if;
 if not exists(select 1 from integration_private.webhook_endpoints where id=p_endpoint_id and company_id=p_company_id) then raise exception 'webhook_endpoint_not_found'; end if;
 v_secret_key:='webhook_'||replace(p_endpoint_id::text,'-','');
 v_name:='integration-webhook:'||p_company_id::text||':'||p_endpoint_id::text;
 select id into v_ref from integration_private.secret_refs
 where integration_id=(select integration_id from integration_private.webhook_endpoints where id=p_endpoint_id) and secret_key=v_secret_key for update;
 if v_ref is null then
  v_vault_id:=vault.create_secret(p_secret_value,v_name,'HMAC secret for company webhook endpoint',null);
  insert into integration_private.secret_refs(integration_id,company_id,secret_key,vault_secret_id,created_by)
   select integration_id,company_id,v_secret_key,v_vault_id,v_uid from integration_private.webhook_endpoints
   where id=p_endpoint_id and integration_id is not null returning id into v_ref;
 else
  select vault_secret_id into v_vault_id from integration_private.secret_refs where id=v_ref;
  perform vault.update_secret(v_vault_id,p_secret_value,v_name,'HMAC secret for company webhook endpoint',null);
  update integration_private.secret_refs set secret_version=secret_version+1,updated_at=now(),created_by=v_uid where id=v_ref;
 end if;
 if v_ref is null then raise exception 'webhook_endpoint_requires_integration'; end if;
 update integration_private.webhook_endpoints set secret_ref_id=v_ref,verification_status='pending',is_enabled=false,updated_by=v_uid,updated_at=now()
 where id=p_endpoint_id and company_id=p_company_id;
 return jsonb_build_object('saved',true,'endpoint_id',p_endpoint_id);
end $$;

create or replace function integration_private.api_company_approve_webhook_host(p_company_id uuid,p_hostname text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid();v_host text;
begin
 if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
 if not private.has_company_permission(p_company_id,'integrations','manage') then raise exception 'permission_denied' using errcode='42501'; end if;
 v_host:=lower(trim(both '.' from btrim(p_hostname)));
 if length(v_host)<4 or length(v_host)>253 or v_host !~ '^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$'
  or v_host ~ '(^\.|\.$|\.\.|^[0-9.]+$)' or v_host in('localhost','localhost.localdomain')
  or v_host ~ '(^|\.)(local|internal|localhost|test|invalid)$' then raise exception 'invalid_or_non_public_hostname'; end if;
 insert into integration_private.webhook_allowed_hosts(company_id,hostname,approved_by)
 values(p_company_id,v_host,v_uid) on conflict(company_id,hostname) do update
 set is_active=true,approved_by=v_uid,approved_at=now();
 return jsonb_build_object('approved',true,'hostname',v_host);
end $$;

create or replace function integration_private.api_company_enqueue_webhook_event(p_company_id uuid,p_event_key text,p_event_type text,p_payload jsonb)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid();v_endpoint record;v_event_id uuid;v_added integer:=0;
begin
 if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
 if not private.has_company_permission(p_company_id,'integrations','manage') then raise exception 'permission_denied' using errcode='42501'; end if;
 if coalesce(length(p_event_key),0)<1 or length(p_event_key)>200 or coalesce(length(p_event_type),0)<1 or length(p_event_type)>160 then raise exception 'invalid_event_identity'; end if;
 if p_payload is null or jsonb_typeof(p_payload)<>'object' or length(p_payload::text)>524288 then raise exception 'invalid_event_payload'; end if;
 for v_endpoint in select e.* from integration_private.webhook_endpoints e
  where e.company_id=p_company_id and e.direction='outbound' and e.is_enabled and e.verification_status='verified'
   and e.secret_ref_id is not null and (p_event_type=any(e.subscribed_events) or '*'=any(e.subscribed_events))
  order by e.created_at
 loop
  insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload)
  values(p_company_id,v_endpoint.integration_id,'out:'||v_endpoint.id::text||':'||p_event_key,p_event_type,'erp',p_payload)
  on conflict(company_id,event_key) do nothing returning id into v_event_id;
  if v_event_id is null then select id into v_event_id from integration_private.events
   where company_id=p_company_id and event_key='out:'||v_endpoint.id::text||':'||p_event_key; end if;
  insert into integration_private.webhook_deliveries(company_id,endpoint_id,event_id,idempotency_key)
  values(p_company_id,v_endpoint.id,v_event_id,p_event_key) on conflict(endpoint_id,idempotency_key) do nothing;
  if found then v_added:=v_added+1; end if;
  v_event_id:=null;
 end loop;
 return jsonb_build_object('queued',v_added);
end $$;

create or replace function integration_private.api_worker_get_inbound_endpoint(p_endpoint_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_result jsonb;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception 'service_role_required' using errcode='42501'; end if;
 select jsonb_build_object('id',e.id,'company_id',e.company_id,'integration_id',e.integration_id,'is_enabled',e.is_enabled,
  'direction',e.direction,'verification_status',e.verification_status,'replay_window_seconds',e.replay_window_seconds,'secret',ds.decrypted_secret)
 into v_result from integration_private.webhook_endpoints e
 join integration_private.secret_refs sr on sr.id=e.secret_ref_id and sr.company_id=e.company_id
 join vault.decrypted_secrets ds on ds.id=sr.vault_secret_id where e.id=p_endpoint_id and e.direction='inbound';
 return v_result;
end $$;

create or replace function integration_private.api_worker_record_inbound_event(p_endpoint_id uuid,p_event_key text,p_event_type text,p_payload jsonb,p_occurred_at timestamptz default now())
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_company uuid;v_integration uuid;v_event_id uuid;v_inserted boolean:=false;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception 'service_role_required' using errcode='42501'; end if;
 select company_id,integration_id into v_company,v_integration from integration_private.webhook_endpoints
 where id=p_endpoint_id and direction='inbound' and is_enabled and verification_status in('pending','verified');
 if v_company is null or v_integration is null then raise exception 'webhook_endpoint_not_active'; end if;
 if length(p_event_key)<1 or length(p_event_key)>200 or length(p_event_type)<1 or length(p_event_type)>160
  or jsonb_typeof(p_payload)<>'object' or length(p_payload::text)>524288 then raise exception 'invalid_webhook_event'; end if;
 insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload,occurred_at)
 values(v_company,v_integration,'in:'||p_endpoint_id::text||':'||p_event_key,p_event_type,'webhook',p_payload,p_occurred_at)
 on conflict(company_id,event_key) do nothing returning id into v_event_id;
 v_inserted:=v_event_id is not null;
 update integration_private.webhook_endpoints set verification_status='verified',updated_at=now()
 where id=p_endpoint_id and verification_status='pending';
 return jsonb_build_object('accepted',true,'duplicate',not v_inserted,'event_id',v_event_id);
end $$;

create or replace function integration_private.api_worker_claim_deliveries(p_limit integer default 10)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_rows jsonb;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception 'service_role_required' using errcode='42501'; end if;
 with picked as (
  select d.id from integration_private.webhook_deliveries d
  join integration_private.webhook_endpoints e on e.id=d.endpoint_id and e.is_enabled and e.direction='outbound'
   and e.verification_status='verified' and e.secret_ref_id is not null
  join integration_private.webhook_allowed_hosts h on h.company_id=e.company_id and h.is_active
   and h.hostname=lower(split_part(regexp_replace(e.endpoint_url,'^https://',''), '/',1))
  where d.status in('queued','retrying') and (d.next_retry_at is null or d.next_retry_at<=now())
  order by d.created_at for update of d skip locked limit greatest(1,least(coalesce(p_limit,10),50))
 ), updated as (
  update integration_private.webhook_deliveries d set status='sending',attempt_count=d.attempt_count+1,updated_at=now()
  from picked p where d.id=p.id returning d.id,d.company_id,d.endpoint_id,d.event_id,d.idempotency_key,d.attempt_count,d.max_attempts
 )
 select coalesce(jsonb_agg(jsonb_build_object('delivery_id',u.id,'company_id',u.company_id,'endpoint_id',u.endpoint_id,
  'event_id',u.event_id,'idempotency_key',u.idempotency_key,'attempt_count',u.attempt_count,'max_attempts',u.max_attempts,
  'endpoint_url',e.endpoint_url,'event_type',ev.event_type,'event_key',ev.event_key,'payload',ev.payload,'approved_host',h.hostname) order by u.id),'[]'::jsonb)
 into v_rows from updated u join integration_private.webhook_endpoints e on e.id=u.endpoint_id
 join integration_private.events ev on ev.id=u.event_id
 join integration_private.webhook_allowed_hosts h on h.company_id=u.company_id
  and h.hostname=lower(split_part(regexp_replace(e.endpoint_url,'^https://',''), '/',1)) and h.is_active;
 return v_rows;
end $$;

create or replace function integration_private.api_worker_get_delivery_secret(p_delivery_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_result jsonb;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception 'service_role_required' using errcode='42501'; end if;
 select jsonb_build_object('secret',ds.decrypted_secret,'endpoint_id',e.id,'company_id',e.company_id,'endpoint_url',e.endpoint_url,'approved_host',h.hostname)
 into v_result from integration_private.webhook_deliveries d
 join integration_private.webhook_endpoints e on e.id=d.endpoint_id
 join integration_private.secret_refs sr on sr.id=e.secret_ref_id and sr.company_id=e.company_id
 join vault.decrypted_secrets ds on ds.id=sr.vault_secret_id
 left join integration_private.webhook_allowed_hosts h on h.company_id=e.company_id
  and h.hostname=lower(split_part(regexp_replace(e.endpoint_url,'^https://',''), '/',1)) and h.is_active
 where d.id=p_delivery_id and d.status='sending';
 return v_result;
end $$;

create or replace function integration_private.api_worker_finish_delivery(p_delivery_id uuid,p_success boolean,p_response_status integer default null,
 p_response_excerpt text default null,p_error_code text default null,p_error_message text default null)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_row integration_private.webhook_deliveries%rowtype;v_status text;v_delay integer;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception 'service_role_required' using errcode='42501'; end if;
 select * into v_row from integration_private.webhook_deliveries where id=p_delivery_id for update;
 if not found or v_row.status<>'sending' then raise exception 'delivery_not_claimed'; end if;
 if p_success then v_status:='delivered'; elsif v_row.attempt_count>=v_row.max_attempts then v_status:='dead_letter'; else v_status:='retrying'; end if;
 v_delay:=least(21600,(30 * (2 ^ least(v_row.attempt_count,9)))::integer);
 update integration_private.webhook_deliveries set status=v_status,response_status=p_response_status,
  response_excerpt=left(coalesce(p_response_excerpt,''),1000),last_error_code=p_error_code,last_error_message=left(coalesce(p_error_message,''),500),
  delivered_at=case when p_success then now() else null end,
  next_retry_at=case when v_status='retrying' then now()+make_interval(secs=>v_delay) else null end,updated_at=now()
 where id=p_delivery_id;
 return jsonb_build_object('status',v_status,'next_retry_seconds',case when v_status='retrying' then v_delay else null end);
end $$;

create or replace function public.integration_set_webhook_secret(p_company_id uuid,p_endpoint_id uuid,p_secret_value text)
returns jsonb language sql security invoker set search_path='' as $$ select integration_private.api_company_set_webhook_secret($1,$2,$3) $$;
create or replace function public.integration_approve_webhook_host(p_company_id uuid,p_hostname text)
returns jsonb language sql security invoker set search_path='' as $$ select integration_private.api_company_approve_webhook_host($1,$2) $$;
create or replace function public.integration_enqueue_webhook_event(p_company_id uuid,p_event_key text,p_event_type text,p_payload jsonb)
returns jsonb language sql security invoker set search_path='' as $$ select integration_private.api_company_enqueue_webhook_event($1,$2,$3,$4) $$;
create or replace function public.integration_worker_get_inbound_endpoint(p_endpoint_id uuid)
returns jsonb language sql security invoker set search_path='' as $$ select integration_private.api_worker_get_inbound_endpoint($1) $$;
create or replace function public.integration_worker_record_inbound_event(p_endpoint_id uuid,p_event_key text,p_event_type text,p_payload jsonb,p_occurred_at timestamptz default now())
returns jsonb language sql security invoker set search_path='' as $$ select integration_private.api_worker_record_inbound_event($1,$2,$3,$4,$5) $$;
create or replace function public.integration_worker_claim_deliveries(p_limit integer default 10)
returns jsonb language sql security invoker set search_path='' as $$ select integration_private.api_worker_claim_deliveries($1) $$;
create or replace function public.integration_worker_get_delivery_secret(p_delivery_id uuid)
returns jsonb language sql security invoker set search_path='' as $$ select integration_private.api_worker_get_delivery_secret($1) $$;
create or replace function public.integration_worker_finish_delivery(p_delivery_id uuid,p_success boolean,p_response_status integer default null,p_response_excerpt text default null,p_error_code text default null,p_error_message text default null)
returns jsonb language sql security invoker set search_path='' as $$ select integration_private.api_worker_finish_delivery($1,$2,$3,$4,$5,$6) $$;

grant usage on schema integration_private to authenticated,service_role;
grant execute on function integration_private.api_company_set_webhook_secret(uuid,uuid,text) to authenticated;
grant execute on function integration_private.api_company_approve_webhook_host(uuid,text) to authenticated;
grant execute on function integration_private.api_company_enqueue_webhook_event(uuid,text,text,jsonb) to authenticated;
grant execute on function integration_private.api_worker_get_inbound_endpoint(uuid) to service_role;
grant execute on function integration_private.api_worker_record_inbound_event(uuid,text,text,jsonb,timestamptz) to service_role;
grant execute on function integration_private.api_worker_claim_deliveries(integer) to service_role;
grant execute on function integration_private.api_worker_get_delivery_secret(uuid) to service_role;
grant execute on function integration_private.api_worker_finish_delivery(uuid,boolean,integer,text,text,text) to service_role;
revoke all on function public.integration_set_webhook_secret(uuid,uuid,text) from public,anon;
revoke all on function public.integration_approve_webhook_host(uuid,text) from public,anon;
revoke all on function public.integration_enqueue_webhook_event(uuid,text,text,jsonb) from public,anon;
revoke all on function public.integration_worker_get_inbound_endpoint(uuid) from public,anon,authenticated;
revoke all on function public.integration_worker_record_inbound_event(uuid,text,text,jsonb,timestamptz) from public,anon,authenticated;
revoke all on function public.integration_worker_claim_deliveries(integer) from public,anon,authenticated;
revoke all on function public.integration_worker_get_delivery_secret(uuid) from public,anon,authenticated;
revoke all on function public.integration_worker_finish_delivery(uuid,boolean,integer,text,text,text) from public,anon,authenticated;
grant execute on function public.integration_set_webhook_secret(uuid,uuid,text) to authenticated;
grant execute on function public.integration_approve_webhook_host(uuid,text) to authenticated;
grant execute on function public.integration_enqueue_webhook_event(uuid,text,text,jsonb) to authenticated;
grant execute on function public.integration_worker_get_inbound_endpoint(uuid) to service_role;
grant execute on function public.integration_worker_record_inbound_event(uuid,text,text,jsonb,timestamptz) to service_role;
grant execute on function public.integration_worker_claim_deliveries(integer) to service_role;
grant execute on function public.integration_worker_get_delivery_secret(uuid) to service_role;
grant execute on function public.integration_worker_finish_delivery(uuid,boolean,integer,text,text,text) to service_role;
commit;