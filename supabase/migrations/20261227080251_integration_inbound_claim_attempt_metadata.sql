create or replace function public.integration_worker_claim_inbound_jobs(p_limit integer default 25)
returns setof jsonb language plpgsql security definer set search_path=''
as $$
declare v_job record; v_token uuid;
begin
 if coalesce(auth.role(),'') not in ('service_role','supabase_admin') then raise exception 'worker_only'; end if;
 for v_job in
  select j.id from integration_private.inbound_event_jobs j
  where (j.status in ('pending','retry') and j.next_retry_at<=now())
     or (j.status='processing' and j.locked_at < now()-interval '10 minutes')
  order by j.created_at for update skip locked
  limit greatest(1,least(coalesce(p_limit,25),100))
 loop
  v_token:=gen_random_uuid();
  update integration_private.inbound_event_jobs
  set status='processing',attempt_count=attempt_count+1,locked_at=now(),lock_token=v_token,updated_at=now()
  where id=v_job.id;
  return next (
   select jsonb_build_object(
    'job_id',j.id,'lock_token',j.lock_token,'company_id',j.company_id,
    'integration_id',j.integration_id,'provider_key',j.provider_key,
    'event_type',j.event_type,'attempt_count',j.attempt_count,'max_attempts',j.max_attempts,
    'event_id',e.id,'event_key',e.event_key,'payload',e.payload,'occurred_at',e.occurred_at
   )
   from integration_private.inbound_event_jobs j
   join integration_private.events e on e.id=j.event_id where j.id=v_job.id
  );
 end loop;
end;
$$;
revoke all on function public.integration_worker_claim_inbound_jobs(integer) from public,anon,authenticated;
grant execute on function public.integration_worker_claim_inbound_jobs(integer) to service_role;
