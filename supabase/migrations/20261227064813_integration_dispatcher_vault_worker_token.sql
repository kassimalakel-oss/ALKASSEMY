begin;
drop function if exists public.integration_worker_store_scheduler_secret(text);
drop function if exists integration_private.api_worker_store_scheduler_secret(text);

create or replace function integration_private.api_worker_get_scheduler_token()
returns text language plpgsql security definer set search_path=''
as $$
declare v_token text;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception 'service_role_required' using errcode='42501';
 end if;
 select decrypted_secret into v_token from vault.decrypted_secrets
  where name='integration-dispatcher-token' limit 1;
 return v_token;
end $$;

create or replace function integration_private.api_worker_schedule_cron()
returns bigint language plpgsql security definer set search_path=''
as $$
declare v_job_id bigint;v_command text;v_token text;v_secret_id uuid;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception 'service_role_required' using errcode='42501';
 end if;
 select decrypted_secret into v_token from vault.decrypted_secrets
  where name='integration-dispatcher-token' limit 1;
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
  body := '{"limit":20}'::jsonb,
  timeout_milliseconds := 15000
 );
 $cmd$;
 return cron.schedule('integration-webhook-dispatcher','* * * * *',v_command);
end $$;

create or replace function public.integration_worker_get_scheduler_token()
returns text language sql security invoker set search_path=''
as $$ select integration_private.api_worker_get_scheduler_token() $$;

revoke all on function public.integration_worker_get_scheduler_token() from public,anon,authenticated;
grant execute on function integration_private.api_worker_get_scheduler_token() to service_role;
grant execute on function public.integration_worker_get_scheduler_token() to service_role;
commit;