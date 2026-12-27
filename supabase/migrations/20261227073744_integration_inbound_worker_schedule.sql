create or replace function integration_private.api_schedule_inbound_worker()
returns bigint language plpgsql security definer set search_path=''
as $$
declare v_job bigint; v_token text; v_command text;
begin
 select jobid into v_job from cron.job where jobname='integration-inbound-worker';
 if v_job is not null then return v_job; end if;
 select decrypted_secret into v_token from vault.decrypted_secrets where name='integration-dispatcher-token' limit 1;
 if v_token is null then raise exception 'integration_worker_token_missing'; end if;
 v_command := $cmd$
 select net.http_post(url := 'https://llrgiomzyryyswzxtfan.supabase.co/functions/v1/integration-inbound-worker',
 headers := jsonb_build_object('Content-Type','application/json','x-integration-worker-token',(select decrypted_secret from vault.decrypted_secrets where name='integration-dispatcher-token' limit 1)),
 body := '{"limit":25}'::jsonb, timeout_milliseconds := 20000);
 $cmd$;
 return cron.schedule('integration-inbound-worker','* * * * *',v_command);
end;
$$;
revoke all on function integration_private.api_schedule_inbound_worker() from public,anon,authenticated;
select integration_private.api_schedule_inbound_worker() as inbound_cron_job_id;
