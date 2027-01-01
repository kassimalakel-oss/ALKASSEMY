begin;
create or replace function integration_private.api_worker_claim_deliveries(p_limit integer default 10)
returns jsonb language plpgsql security definer set search_path=''
as $$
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
end $$;
commit;