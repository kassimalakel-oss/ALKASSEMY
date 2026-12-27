-- Contract test for inbound master adapters, party projection, financial staging and deduplication.
-- Run in a disposable test database or SQL session; all fixture writes are rolled back.
begin;
set local request.jwt.claim.role = 'service_role';

do $$
declare
 c uuid; i uuid; ev uuid; ev2 uuid; j record; out jsonb; staged jsonb;
 k text; ext text; code text; nm text; n integer:=0;
begin
 select id into c from public.companies order by created_at desc limit 1;
 if c is null then raise exception 'integration_contract_requires_company_fixture'; end if;

 insert into integration_private.company_integrations(
  company_id,provider_key,display_name,environment,status,is_enabled,config_json
 ) values(c,'generic_webhook','Inbound contract fixture','sandbox','connected',true,'{}'::jsonb)
 returning id into i;

 foreach k in array array['customer.upsert','supplier.upsert','product.upsert'] loop
  ext:='contract-'||replace(k,'.','-')||'-'||gen_random_uuid()::text;
  code:='CONTRACT-'||substr(gen_random_uuid()::text,1,12);
  nm:='Inbound Contract '||k;
  insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload,occurred_at)
  values(c,i,'contract-'||gen_random_uuid()::text,k,'webhook',
   jsonb_build_object('data',jsonb_build_object('external_id',ext,'code',code,'name',nm,'phone','+00000000')),now())
  returning id into ev;
  perform public.integration_worker_claim_inbound_jobs(25);
  select id,lock_token into j from integration_private.inbound_event_jobs where event_id=ev;
  if j.id is null then raise exception 'master_job_not_claimed:%',k; end if;
  out:=public.integration_worker_apply_master_event(j.id,j.lock_token);
  if coalesce((out->>'supported')::boolean,false) is not true then
   raise exception 'master_adapter_failed:%:%',k,out;
  end if;
  if k='customer.upsert' and not exists(
   select 1 from public.parties where company_id=c and customer_id=(out->>'local_id')::uuid
    and ('customer'=any(roles) or party_type='customer')) then raise exception 'customer_party_projection_missing'; end if;
  if k='supplier.upsert' and not exists(
   select 1 from public.parties where company_id=c and supplier_id=(out->>'local_id')::uuid
    and ('supplier'=any(roles) or party_type='supplier')) then raise exception 'supplier_party_projection_missing'; end if;
  if public.integration_worker_finish_inbound_job(j.id,j.lock_token,'processed',null,null,out) is not true then
   raise exception 'master_job_finish_failed:%',k;
  end if;
  n:=n+1;
 end loop;
 if n<>3 then raise exception 'master_entity_count_mismatch'; end if;

 ext:='contract-purchase-'||gen_random_uuid()::text;
 insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload,occurred_at)
 values(c,i,'financial-contract-'||gen_random_uuid()::text,'purchases.invoice.posted','webhook',
  jsonb_build_object('data',jsonb_build_object('external_document_id',ext,'date','2026-12-27','currency','YER','items',jsonb_build_array())),now())
 returning id into ev;
 perform public.integration_worker_claim_inbound_jobs(25);
 select id,lock_token into j from integration_private.inbound_event_jobs where event_id=ev;
 staged:=public.integration_worker_stage_financial_event(j.id,j.lock_token);
 if coalesce((staged->>'staged')::boolean,false) is not true
   or staged->>'document_kind'<>'purchase_invoice' then raise exception 'financial_document_not_staged'; end if;
 if public.integration_worker_finish_inbound_job(j.id,j.lock_token,'processed',null,null,staged) is not true then
  raise exception 'financial_job_finish_failed';
 end if;

 insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload,occurred_at)
 values(c,i,'financial-contract-duplicate-'||gen_random_uuid()::text,'purchases.invoice.posted','webhook',
  jsonb_build_object('data',jsonb_build_object('external_document_id',ext,'date','2026-12-27','currency','YER','items',jsonb_build_array())),now())
 returning id into ev2;
 perform public.integration_worker_claim_inbound_jobs(25);
 select id,lock_token into j from integration_private.inbound_event_jobs where event_id=ev2;
 staged:=public.integration_worker_stage_financial_event(j.id,j.lock_token);
 if coalesce((staged->>'duplicate')::boolean,false) is not true then
  raise exception 'financial_external_document_duplicate_not_detected';
 end if;
 if public.integration_worker_finish_inbound_job(j.id,j.lock_token,'processed',null,null,staged) is not true then
  raise exception 'duplicate_financial_job_finish_failed';
 end if;
end $$;
rollback;
