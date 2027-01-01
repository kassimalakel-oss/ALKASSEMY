-- Forward recovery of three production migration effects whose original SQL files are absent.
-- Function bodies were reconstructed from the verified live catalog; these are not claimed
-- to be the original historical migration bodies.
BEGIN;

CREATE OR REPLACE FUNCTION integration_private.api_schedule_inbound_worker()
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_job bigint; v_token text; v_command text;
begin
 select jobid into v_job from cron.job where jobname='integration-inbound-worker';
 if v_job is not null then return v_job; end if;
 select decrypted_secret into v_token from vault.decrypted_secrets where name='integration-dispatcher-token' limit 1;
 if v_token is null then raise exception 'integration_worker_token_missing'; end if;
 v_command := $cmd$
 select net.http_post(
  url := 'https://llrgiomzyryyswzxtfan.supabase.co/functions/v1/integration-inbound-worker',
  headers := jsonb_build_object('Content-Type','application/json',
   'x-integration-worker-token',(select decrypted_secret from vault.decrypted_secrets where name='integration-dispatcher-token' limit 1)),
  body := '{"limit":25}'::jsonb, timeout_milliseconds := 20000);
 $cmd$;
 return cron.schedule('integration-inbound-worker','* * * * *',v_command);
end;
$function$;

CREATE OR REPLACE FUNCTION integration_private.api_worker_claim_deliveries(p_limit integer DEFAULT 10)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_rows jsonb;
begin
 update integration_private.webhook_deliveries
 set status='retrying',next_retry_at=now(),last_error_code='worker_lease_expired',
  last_error_message='A previous dispatcher invocation did not complete this delivery',
  updated_at=now()
 where status='sending' and updated_at < now()-interval '15 minutes';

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
 join integration_private.events ev on ev.id=u.event_id join integration_private.webhook_allowed_hosts h
  on h.company_id=u.company_id and h.hostname=lower(split_part(regexp_replace(e.endpoint_url,'^https://',''), '/',1)) and h.is_active;
 return v_rows;
end $function$;

CREATE OR REPLACE FUNCTION integration_private.api_worker_finish_delivery(p_delivery_id uuid, p_success boolean, p_response_status integer DEFAULT NULL::integer, p_response_excerpt text DEFAULT NULL::text, p_error_code text DEFAULT NULL::text, p_error_message text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_row integration_private.webhook_deliveries%rowtype;v_status text;v_delay integer;
begin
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
end $function$;

CREATE OR REPLACE FUNCTION integration_private.api_worker_get_delivery_secret(p_delivery_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_result jsonb;
begin
 select jsonb_build_object('secret',ds.decrypted_secret,'endpoint_id',e.id,'company_id',e.company_id,'endpoint_url',e.endpoint_url,'approved_host',h.hostname)
 into v_result from integration_private.webhook_deliveries d
 join integration_private.webhook_endpoints e on e.id=d.endpoint_id
 join integration_private.secret_refs sr on sr.id=e.secret_ref_id and sr.company_id=e.company_id
 join vault.decrypted_secrets ds on ds.id=sr.vault_secret_id
 left join integration_private.webhook_allowed_hosts h on h.company_id=e.company_id
  and h.hostname=lower(split_part(regexp_replace(e.endpoint_url,'^https://',''), '/',1)) and h.is_active
 where d.id=p_delivery_id and d.status='sending';
 return v_result;
end $function$;

CREATE OR REPLACE FUNCTION integration_private.api_worker_get_inbound_endpoint(p_endpoint_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_result jsonb;
begin
 select jsonb_build_object('id',e.id,'company_id',e.company_id,'integration_id',e.integration_id,'is_enabled',e.is_enabled,
  'direction',e.direction,'verification_status',e.verification_status,'replay_window_seconds',e.replay_window_seconds,'secret',ds.decrypted_secret)
 into v_result from integration_private.webhook_endpoints e
 join integration_private.secret_refs sr on sr.id=e.secret_ref_id and sr.company_id=e.company_id
 join vault.decrypted_secrets ds on ds.id=sr.vault_secret_id where e.id=p_endpoint_id and e.direction='inbound';
 return v_result;
end $function$;

CREATE OR REPLACE FUNCTION integration_private.api_worker_get_scheduler_token()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_token text;
begin
 select decrypted_secret into v_token from vault.decrypted_secrets
 where name='integration-dispatcher-token' limit 1;
 return v_token;
end $function$;

CREATE OR REPLACE FUNCTION integration_private.api_worker_record_inbound_event(p_endpoint_id uuid, p_event_key text, p_event_type text, p_payload jsonb, p_occurred_at timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_company uuid;v_integration uuid;v_event_id uuid;v_inserted boolean:=false;
begin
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
end $function$;

CREATE OR REPLACE FUNCTION integration_private.api_worker_schedule_cron()
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_job_id bigint;v_command text;v_token text;v_secret_id uuid;
begin
 select decrypted_secret into v_token from vault.decrypted_secrets where name='integration-dispatcher-token' limit 1;
 if v_token is null then
  v_token:=encode(gen_random_bytes(32),'hex');
  v_secret_id:=vault.create_secret(v_token,'integration-dispatcher-token',
   'Private random bearer token for pg_cron to invoke the integration dispatcher',null);
 end if;
 select jobid into v_job_id from cron.job where jobname='integration-webhook-dispatcher' limit 1;
 if v_job_id is not null then return v_job_id; end if;
 v_command:=$cmd$
 select net.http_post(
  url := 'https://llrgiomzyryyswzxtfan.supabase.co/functions/v1/integration-dispatcher',
  headers := jsonb_build_object('Content-Type','application/json',
   'x-integration-worker-token',(select decrypted_secret from vault.decrypted_secrets where name='integration-dispatcher-token' limit 1)),
  body := '{"limit":20}'::jsonb,timeout_milliseconds := 15000);
 $cmd$;
 return cron.schedule('integration-webhook-dispatcher','* * * * *',v_command);
end $function$;

CREATE OR REPLACE FUNCTION public.integration_worker_get_scheduler_token()
 RETURNS text
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select integration_private.api_worker_get_scheduler_token() $function$;

-- Retire the superseded service-role-JWT scheduler secret interface.
DROP FUNCTION IF EXISTS public.integration_worker_store_scheduler_secret(text);
DROP FUNCTION IF EXISTS integration_private.api_worker_store_scheduler_secret(text);

-- Scheduler bootstrap is owner-only; the worker execution endpoints are service-role-only.
REVOKE ALL ON FUNCTION integration_private.api_schedule_inbound_worker() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION integration_private.api_schedule_inbound_worker() TO postgres;

REVOKE ALL ON FUNCTION integration_private.api_worker_schedule_cron() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION integration_private.api_worker_schedule_cron() TO service_role;
REVOKE ALL ON FUNCTION integration_private.api_worker_get_scheduler_token() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION integration_private.api_worker_get_scheduler_token() TO service_role;
REVOKE ALL ON FUNCTION integration_private.api_worker_record_inbound_event(uuid,text,text,jsonb,timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION integration_private.api_worker_record_inbound_event(uuid,text,text,jsonb,timestamptz) TO service_role;
REVOKE ALL ON FUNCTION integration_private.api_worker_claim_deliveries(integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION integration_private.api_worker_claim_deliveries(integer) TO service_role;
REVOKE ALL ON FUNCTION integration_private.api_worker_finish_delivery(uuid,boolean,integer,text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION integration_private.api_worker_finish_delivery(uuid,boolean,integer,text,text,text) TO service_role;
REVOKE ALL ON FUNCTION integration_private.api_worker_get_delivery_secret(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION integration_private.api_worker_get_delivery_secret(uuid) TO service_role;
REVOKE ALL ON FUNCTION integration_private.api_worker_get_inbound_endpoint(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION integration_private.api_worker_get_inbound_endpoint(uuid) TO service_role;
REVOKE ALL ON FUNCTION public.integration_worker_get_scheduler_token() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.integration_worker_get_scheduler_token() TO service_role;

-- Reassert authenticated and service-role access to the idempotent journal RPC.
REVOKE ALL ON FUNCTION public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text) TO authenticated, service_role;
COMMIT;
