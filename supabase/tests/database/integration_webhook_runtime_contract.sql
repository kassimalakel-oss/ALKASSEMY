-- Integration webhook runtime contract. All inserted test rows and Vault secrets roll back.
begin;
do $$
declare
 v_company uuid; v_integration uuid:=gen_random_uuid(); v_in_secret uuid; v_out_secret uuid;
 v_in_endpoint uuid:=gen_random_uuid(); v_out_endpoint uuid:=gen_random_uuid();
 v_event uuid; v_delivery uuid:=gen_random_uuid(); v_endpoint jsonb; v_first jsonb;
 v_duplicate jsonb; v_claim jsonb; v_credential jsonb; v_finish jsonb;
begin
 select id into v_company from public.companies order by created_at limit 1;
 if v_company is null then raise exception 'test_company_required'; end if;
 insert into integration_private.company_integrations(id,company_id,provider_key,display_name,environment,status)
 values(v_integration,v_company,'generic_webhook','Runtime contract test','sandbox','configured');
 v_in_secret:=vault.create_secret('test-inbound-webhook-secret-with-32-characters-minimum','test-inbound-secret-'||v_in_endpoint::text,'rollback test',null);
 insert into integration_private.secret_refs(integration_id,company_id,secret_key,vault_secret_id)
 values(v_integration,v_company,'test_in_'||replace(v_in_endpoint::text,'-',''),v_in_secret);
 insert into integration_private.webhook_endpoints(id,company_id,integration_id,name,direction,secret_ref_id,is_enabled,verification_status)
 values(v_in_endpoint,v_company,v_integration,'Inbound contract test','inbound',
  (select id from integration_private.secret_refs where integration_id=v_integration and secret_key='test_in_'||replace(v_in_endpoint::text,'-','')),true,'pending');
 perform set_config('request.jwt.claim.role','service_role',true);
 v_endpoint:=integration_private.api_worker_get_inbound_endpoint(v_in_endpoint);
 if v_endpoint->>'secret'<>'test-inbound-webhook-secret-with-32-characters-minimum' then raise exception 'vault_secret_read_failed'; end if;
 v_first:=integration_private.api_worker_record_inbound_event(v_in_endpoint,'provider-event-1','test.created','{"value":1}'::jsonb,now());
 v_duplicate:=integration_private.api_worker_record_inbound_event(v_in_endpoint,'provider-event-1','test.created','{"value":1}'::jsonb,now());
 if coalesce((v_first->>'duplicate')::boolean,true) then raise exception 'first_event_not_inserted'; end if;
 if not coalesce((v_duplicate->>'duplicate')::boolean,false) then raise exception 'duplicate_event_not_detected'; end if;
 if not exists(select 1 from integration_private.webhook_endpoints where id=v_in_endpoint and verification_status='verified') then raise exception 'inbound_endpoint_not_verified'; end if;
 v_out_secret:=vault.create_secret('test-outbound-webhook-secret-with-32-characters-minimum','test-outbound-secret-'||v_out_endpoint::text,'rollback test',null);
 insert into integration_private.secret_refs(integration_id,company_id,secret_key,vault_secret_id)
 values(v_integration,v_company,'test_out_'||replace(v_out_endpoint::text,'-',''),v_out_secret);
 insert into integration_private.webhook_allowed_hosts(company_id,hostname) values(v_company,'example.com');
 insert into integration_private.webhook_endpoints(id,company_id,integration_id,name,direction,endpoint_url,secret_ref_id,subscribed_events,is_enabled,verification_status)
 values(v_out_endpoint,v_company,v_integration,'Outbound contract test','outbound','https://example.com/hooks',
  (select id from integration_private.secret_refs where integration_id=v_integration and secret_key='test_out_'||replace(v_out_endpoint::text,'-','')),
  array['test.created'],true,'verified');
 insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload)
 values(v_company,v_integration,'test-out:'||v_out_endpoint::text,'test.created','erp','{"safe":true}'::jsonb) returning id into v_event;
 insert into integration_private.webhook_deliveries(id,company_id,endpoint_id,event_id,idempotency_key)
 values(v_delivery,v_company,v_out_endpoint,v_event,'contract-delivery-1');
 v_claim:=integration_private.api_worker_claim_deliveries(10);
 if not (v_claim::text like '%'||v_delivery::text||'%') then raise exception 'outbound_delivery_not_claimed'; end if;
 v_credential:=integration_private.api_worker_get_delivery_secret(v_delivery);
 if v_credential->>'secret'<>'test-outbound-webhook-secret-with-32-characters-minimum' then raise exception 'outbound_vault_secret_read_failed'; end if;
 v_finish:=integration_private.api_worker_finish_delivery(v_delivery,false,503,'','test_failure','contract test');
 if v_finish->>'status'<>'retrying' then raise exception 'retry_state_not_applied'; end if;
end $$;
rollback;
do $$
begin
 if exists(select 1 from information_schema.role_table_grants where table_schema='integration_private' and grantee in('anon','authenticated')) then raise exception 'private_integration_tables_are_granted_to_clients'; end if;
 if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'integration_worker_%' and has_function_privilege('authenticated',p.oid,'EXECUTE')) then raise exception 'authenticated_can_execute_worker_rpc'; end if;
 if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'integration_worker_%' and not has_function_privilege('service_role',p.oid,'EXECUTE')) then raise exception 'service_role_missing_worker_rpc'; end if;
 if not exists(select 1 from cron.job where jobname='integration-webhook-dispatcher') then raise notice 'dispatcher cron is bootstrapped by the first integrations-screen visit from a manager'; end if;
end $$;
select 'integration_webhook_runtime_contract_passed' as result;

-- Company-scoped endpoint activation and outbound event idempotency.
begin;
do $$
declare
 v_company uuid;
 v_user uuid;
 v_integration uuid:=gen_random_uuid();v_endpoint uuid:=gen_random_uuid();
 v_vault uuid;v_ref uuid;v_first jsonb;v_second jsonb;v_count integer;
begin
 select id into v_company from public.companies order by created_at limit 1;
 select id into v_user from public.user_profiles where company_id=v_company and is_active order by created_at limit 1;
 if v_company is null or v_user is null then raise exception 'test_company_and_user_required'; end if;
 perform set_config('request.jwt.claim.sub',v_user::text,true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 if not private.has_company_permission(v_company,'integrations','manage') then raise exception 'test_user_missing_manage_permission'; end if;
 insert into integration_private.company_integrations(id,company_id,provider_key,display_name,environment,status)
 values(v_integration,v_company,'generic_webhook','Outbound enqueue contract','sandbox','configured');
 v_vault:=vault.create_secret('enqueue-contract-webhook-secret-minimum-32-chars','enqueue-contract-'||v_endpoint::text,'rollback test',null);
 insert into integration_private.secret_refs(integration_id,company_id,secret_key,vault_secret_id)
 values(v_integration,v_company,'enqueue_'||replace(v_endpoint::text,'-',''),v_vault) returning id into v_ref;
 insert into integration_private.webhook_allowed_hosts(company_id,hostname,approved_by)
 values(v_company,'example.com',v_user);
 insert into integration_private.webhook_endpoints(id,company_id,integration_id,name,direction,endpoint_url,secret_ref_id,subscribed_events)
 values(v_endpoint,v_company,v_integration,'Enqueue test','outbound','https://example.com/webhook',v_ref,array['invoice.created']);
 perform integration_private.api_company_set_webhook_endpoint_enabled(v_company,v_endpoint,true);
 v_first:=integration_private.api_company_enqueue_webhook_event(v_company,'invoice-contract-001','invoice.created','{"invoice_id":"test-1"}'::jsonb);
 v_second:=integration_private.api_company_enqueue_webhook_event(v_company,'invoice-contract-001','invoice.created','{"invoice_id":"test-1"}'::jsonb);
 if (v_first->>'queued')::integer<>1 then raise exception 'first_enqueue_failed'; end if;
 if (v_second->>'queued')::integer<>0 then raise exception 'idempotent_enqueue_failed'; end if;
 select count(*) into v_count from integration_private.webhook_deliveries
 where endpoint_id=v_endpoint and idempotency_key='invoice-contract-001';
 if v_count<>1 then raise exception 'duplicate_delivery_created'; end if;
end $$;
rollback;

do $$
begin
 if (select count(*) from vault.secrets where name='integration-dispatcher-token')<>1 then
  raise exception 'dispatcher_vault_token_missing';
 end if;
 if not exists(select 1 from cron.job where jobname='integration-webhook-dispatcher' and active) then
  raise exception 'dispatcher_cron_not_active';
 end if;
 if exists(select 1 from vault.secrets where name='integration-worker-service-role') then
  raise exception 'service_role_key_must_not_be_copied_to_vault';
 end if;
end $$;
