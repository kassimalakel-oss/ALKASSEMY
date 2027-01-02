begin;
create or replace function integration_private.api_company_set_webhook_endpoint_enabled(
 p_company_id uuid,p_endpoint_id uuid,p_enabled boolean
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid();v_endpoint integration_private.webhook_endpoints%rowtype;v_host text;
begin
 if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
 if not private.has_company_permission(p_company_id,'integrations','manage') then raise exception 'permission_denied' using errcode='42501'; end if;
 select * into v_endpoint from integration_private.webhook_endpoints
  where id=p_endpoint_id and company_id=p_company_id for update;
 if not found then raise exception 'webhook_endpoint_not_found'; end if;
 if p_enabled and v_endpoint.secret_ref_id is null then raise exception 'webhook_secret_required'; end if;
 if p_enabled and v_endpoint.direction='outbound' then
  v_host:=lower(split_part(regexp_replace(v_endpoint.endpoint_url,'^https://',''), '/',1));
  if not exists(select 1 from integration_private.webhook_allowed_hosts
    where company_id=p_company_id and hostname=v_host and is_active) then
    raise exception 'outbound_host_not_approved';
  end if;
  update integration_private.webhook_endpoints set is_enabled=true,verification_status='verified',
   updated_by=v_uid,updated_at=now() where id=p_endpoint_id;
 else
  update integration_private.webhook_endpoints set is_enabled=coalesce(p_enabled,false),
   verification_status=case when p_enabled then 'pending' else 'pending' end,
   updated_by=v_uid,updated_at=now() where id=p_endpoint_id;
 end if;
 return jsonb_build_object('enabled',coalesce(p_enabled,false),
  'verification_status',case when p_enabled and v_endpoint.direction='outbound' then 'verified' else 'pending' end);
end $$;

create or replace function integration_private.api_worker_record_inbound_event(
 p_endpoint_id uuid,p_event_key text,p_event_type text,p_payload jsonb,p_occurred_at timestamptz default now()
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_company uuid;v_integration uuid;v_event_id uuid;v_inserted boolean:=false;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception 'service_role_required' using errcode='42501';
 end if;
 select company_id,integration_id into v_company,v_integration
 from integration_private.webhook_endpoints where id=p_endpoint_id and direction='inbound'
  and is_enabled and verification_status in('pending','verified');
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
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception 'service_role_required' using errcode='42501';
 end if;
 with picked as (
  select d.id from integration_private.webhook_deliveries d
  join integration_private.webhook_endpoints e on e.id=d.endpoint_id and e.is_enabled
   and e.direction='outbound' and e.verification_status='verified' and e.secret_ref_id is not null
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
  'endpoint_url',e.endpoint_url,'event_type',ev.event_type,'event_key',ev.event_key,'payload',ev.payload,
  'approved_host',h.hostname) order by u.id),'[]'::jsonb) into v_rows
 from updated u join integration_private.webhook_endpoints e on e.id=u.endpoint_id
 join integration_private.events ev on ev.id=u.event_id
 join integration_private.webhook_allowed_hosts h on h.company_id=u.company_id
  and h.hostname=lower(split_part(regexp_replace(e.endpoint_url,'^https://',''), '/',1)) and h.is_active;
 return v_rows;
end $$;

create or replace function integration_private.api_worker_store_scheduler_secret(p_secret text)
returns boolean language plpgsql security definer set search_path=''
as $$
declare v_id uuid;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception 'service_role_required' using errcode='42501'; end if;
 if p_secret is null or length(p_secret)<100 or split_part(p_secret,'.',2)='' then raise exception 'invalid_service_role_jwt'; end if;
 select id into v_id from vault.secrets where name='integration-worker-service-role' limit 1;
 if v_id is null then
  perform vault.create_secret(p_secret,'integration-worker-service-role','Service-role JWT used only by the scheduled integration dispatcher',null);
 else
  perform vault.update_secret(v_id,p_secret,'integration-worker-service-role','Service-role JWT used only by the scheduled integration dispatcher',null);
 end if;
 return true;
end $$;

create or replace function integration_private.api_worker_schedule_cron()
returns bigint language plpgsql security definer set search_path=''
as $$
declare v_job_id bigint;v_command text;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception 'service_role_required' using errcode='42501'; end if;
 select jobid into v_job_id from cron.job where jobname='integration-webhook-dispatcher' limit 1;
 if v_job_id is not null then perform cron.unschedule(v_job_id); end if;
 v_command:=$cmd$
 select net.http_post(
  url := 'https://llrgiomzyryyswzxtfan.supabase.co/functions/v1/integration-dispatcher',
  headers := jsonb_build_object('Content-Type','application/json',
    'Authorization','Bearer '||(select decrypted_secret from vault.decrypted_secrets where name='integration-worker-service-role' limit 1)),
  body := '{"limit":20}'::jsonb,
  timeout_milliseconds := 15000
 );
 $cmd$;
 return cron.schedule('integration-webhook-dispatcher','* * * * *',v_command);
end $$;

create or replace function integration_private.api_authorize_worker_bootstrap(p_company_id uuid)
returns boolean language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null then raise exception 'authentication_required' using errcode='28000'; end if;
 if not private.has_company_permission(p_company_id,'integrations','manage') then raise exception 'permission_denied' using errcode='42501'; end if;
 return true;
end $$;

create or replace function public.integration_set_webhook_endpoint_enabled(p_company_id uuid,p_endpoint_id uuid,p_enabled boolean)
returns jsonb language sql security invoker set search_path='' as
$$ select integration_private.api_company_set_webhook_endpoint_enabled($1,$2,$3) $$;
create or replace function public.integration_authorize_worker_bootstrap(p_company_id uuid)
returns boolean language sql security invoker set search_path='' as
$$ select integration_private.api_authorize_worker_bootstrap($1) $$;
create or replace function public.integration_worker_store_scheduler_secret(p_secret text)
returns boolean language sql security invoker set search_path='' as
$$ select integration_private.api_worker_store_scheduler_secret($1) $$;
create or replace function public.integration_worker_schedule_cron()
returns bigint language sql security invoker set search_path='' as
$$ select integration_private.api_worker_schedule_cron() $$;

grant execute on function integration_private.api_company_set_webhook_endpoint_enabled(uuid,uuid,boolean) to authenticated;
grant execute on function integration_private.api_authorize_worker_bootstrap(uuid) to authenticated;
grant execute on function integration_private.api_worker_store_scheduler_secret(text) to service_role;
grant execute on function integration_private.api_worker_schedule_cron() to service_role;
revoke all on function public.integration_set_webhook_endpoint_enabled(uuid,uuid,boolean) from public,anon;
revoke all on function public.integration_authorize_worker_bootstrap(uuid) from public,anon;
revoke all on function public.integration_worker_store_scheduler_secret(text) from public,anon,authenticated;
revoke all on function public.integration_worker_schedule_cron() from public,anon,authenticated;
grant execute on function public.integration_set_webhook_endpoint_enabled(uuid,uuid,boolean) to authenticated;
grant execute on function public.integration_authorize_worker_bootstrap(uuid) to authenticated;
grant execute on function public.integration_worker_store_scheduler_secret(text) to service_role;
grant execute on function public.integration_worker_schedule_cron() to service_role;
commit;