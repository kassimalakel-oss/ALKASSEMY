create table if not exists integration_private.inbound_event_jobs (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  integration_id uuid not null,
  event_id uuid not null unique references integration_private.events(id) on delete cascade,
  provider_key text not null,
  event_type text not null,
  status text not null default 'pending' check (status in ('pending','processing','processed','ignored','retry','dead_letter')),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  max_attempts integer not null default 8 check (max_attempts between 1 and 20),
  next_retry_at timestamptz not null default now(),
  locked_at timestamptz,
  lock_token uuid,
  last_error_code text,
  last_error_message text,
  result_summary jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  processed_at timestamptz
);
create index if not exists inbound_event_jobs_claim_idx on integration_private.inbound_event_jobs(status,next_retry_at,created_at);
create index if not exists inbound_event_jobs_company_idx on integration_private.inbound_event_jobs(company_id,created_at desc);
alter table integration_private.inbound_event_jobs enable row level security;
revoke all on integration_private.inbound_event_jobs from public,anon,authenticated;

create or replace function integration_private.enqueue_inbound_event_job()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_provider text;
begin
  if new.source <> 'webhook' then return new; end if;
  select ci.provider_key into v_provider from integration_private.company_integrations ci
  where ci.id=new.integration_id and ci.company_id=new.company_id;
  if v_provider is null then
    insert into integration_private.inbound_event_jobs(company_id,integration_id,event_id,provider_key,event_type,status,last_error_code,last_error_message)
    values(new.company_id,new.integration_id,new.id,'unknown',new.event_type,'dead_letter','integration_not_found','Integration ownership could not be verified')
    on conflict(event_id) do nothing;
  else
    insert into integration_private.inbound_event_jobs(company_id,integration_id,event_id,provider_key,event_type)
    values(new.company_id,new.integration_id,new.id,v_provider,new.event_type)
    on conflict(event_id) do nothing;
  end if;
  return new;
end;
$$;
revoke all on function integration_private.enqueue_inbound_event_job() from public,anon,authenticated;
drop trigger if exists trg_integration_inbound_job on integration_private.events;
create trigger trg_integration_inbound_job after insert on integration_private.events
for each row execute function integration_private.enqueue_inbound_event_job();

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
    return next (select jsonb_build_object(
      'job_id',j.id,'lock_token',j.lock_token,'company_id',j.company_id,
      'integration_id',j.integration_id,'provider_key',j.provider_key,'event_type',j.event_type,
      'attempt_count',j.attempt_count,'event_id',e.id,'event_key',e.event_key,
      'payload',e.payload,'occurred_at',e.occurred_at)
      from integration_private.inbound_event_jobs j
      join integration_private.events e on e.id=j.event_id where j.id=v_job.id);
  end loop;
end;
$$;
revoke all on function public.integration_worker_claim_inbound_jobs(integer) from public,anon,authenticated;
grant execute on function public.integration_worker_claim_inbound_jobs(integer) to service_role;

create or replace function public.integration_worker_finish_inbound_job(
 p_job_id uuid,p_lock_token uuid,p_status text,p_error_code text default null,
 p_error_message text default null,p_result jsonb default '{}'::jsonb
) returns boolean language plpgsql security definer set search_path=''
as $$
declare v_job integration_private.inbound_event_jobs%rowtype;
begin
 if coalesce(auth.role(),'') not in ('service_role','supabase_admin') then raise exception 'worker_only'; end if;
 if p_status not in ('processed','ignored','retry','dead_letter') then raise exception 'invalid_job_status'; end if;
 select * into v_job from integration_private.inbound_event_jobs
 where id=p_job_id and status='processing' and lock_token=p_lock_token for update;
 if not found then return false; end if;
 if p_status='retry' and v_job.attempt_count>=v_job.max_attempts then p_status:='dead_letter'; end if;
 update integration_private.inbound_event_jobs set status=p_status,
  next_retry_at=case when p_status='retry' then now()+make_interval(secs=>least(3600,power(2,least(attempt_count,10))::integer*15)) else next_retry_at end,
  locked_at=null,lock_token=null,last_error_code=left(p_error_code,100),last_error_message=left(p_error_message,1000),
  result_summary=case when jsonb_typeof(p_result)='object' then p_result else '{}'::jsonb end,
  processed_at=case when p_status in ('processed','ignored','dead_letter') then now() else null end,updated_at=now()
 where id=p_job_id;
 if p_status in ('processed','ignored','dead_letter') then update integration_private.events set processed_at=now() where id=v_job.event_id; end if;
 insert into integration_private.logs(company_id,integration_id,level,event_code,message,details)
 values(v_job.company_id,v_job.integration_id,case when p_status in ('processed','ignored') then 'info' else 'warning' end,
  'inbound.'||p_status,coalesce(p_error_message,'Inbound event job '||p_status),
  jsonb_build_object('job_id',p_job_id,'event_id',v_job.event_id,'event_type',v_job.event_type,'error_code',p_error_code));
 return true;
end;
$$;
revoke all on function public.integration_worker_finish_inbound_job(uuid,uuid,text,text,text,jsonb) from public,anon,authenticated;
grant execute on function public.integration_worker_finish_inbound_job(uuid,uuid,text,text,text,jsonb) to service_role;
