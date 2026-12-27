begin;
create or replace function integration_private.api_worker_schedule_cron()
returns bigint language plpgsql security definer set search_path=''
as $$
declare v_job_id bigint;v_command text;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception 'service_role_required' using errcode='42501'; end if;
 select jobid into v_job_id from cron.job where jobname='integration-webhook-dispatcher' limit 1;
 if v_job_id is not null then return v_job_id; end if;
 v_command:=$cmd$
 select net.http_post(
  url := 'https://llrgiomzyryyswzxtfan.supabase.co/functions/v1/integration-dispatcher',
  headers := jsonb_build_object('Content-Type','application/json',
   'Authorization','Bearer '||(select decrypted_secret from vault.decrypted_secrets where name='integration-worker-service-role' limit 1)),
  body := '{"limit":20}'::jsonb,timeout_milliseconds := 15000);
 $cmd$;
 return cron.schedule('integration-webhook-dispatcher','* * * * *',v_command);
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
commit;