create unique index if not exists inbound_financial_documents_external_identity_uq
 on integration_private.inbound_financial_documents(integration_id,document_kind,external_document_id)
 where external_document_id is not null and external_document_id<>'';

create or replace function public.integration_worker_stage_financial_event(p_job_id uuid,p_lock_token uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 j integration_private.inbound_event_jobs%rowtype;
 e integration_private.events%rowtype;
 i integration_private.company_integrations%rowtype;
 d jsonb; k text; ext text; v_id uuid; v_duplicate boolean:=false;
begin
 if coalesce(auth.role(),'') not in ('service_role','supabase_admin') then raise exception 'worker_only'; end if;
 select * into j from integration_private.inbound_event_jobs
 where id=p_job_id and status='processing' and lock_token=p_lock_token for update;
 if not found then raise exception 'job_lock_invalid'; end if;
 select * into i from integration_private.company_integrations
 where id=j.integration_id and company_id=j.company_id and is_enabled=true
  and status in ('connected','configured','degraded');
 if not found then raise exception 'integration_not_enabled_or_company_mismatch'; end if;
 select * into e from integration_private.events
 where id=j.event_id and integration_id=j.integration_id and company_id=j.company_id and source='webhook';
 if not found then raise exception 'inbound_event_not_found'; end if;
 d:=coalesce(e.payload->'data',e.payload->'object',e.payload);
 if jsonb_typeof(d)<>'object' then raise exception 'normalized_financial_object_required'; end if;
 k:=case
  when j.event_type ~* 'sales.*invoice|invoice.*sales' then 'sales_invoice'
  when j.event_type ~* 'purchase.*invoice|invoice.*purchase' then 'purchase_invoice'
  when j.event_type ~* 'sales.*return|return.*sales' then 'sales_return'
  when j.event_type ~* 'purchase.*return|return.*purchase' then 'purchase_return'
  when j.event_type ~* 'payment.*voucher|voucher.*payment' then 'payment_voucher'
  when j.event_type ~* 'receipt.*voucher|voucher.*receipt' then 'receipt_voucher'
  else 'unknown' end;
 ext:=coalesce(nullif(d->>'external_document_id',''),nullif(d->>'document_id',''),nullif(d->>'external_id',''),nullif(d->>'id',''));
 insert into integration_private.inbound_financial_documents(
  company_id,integration_id,source_event_id,provider_key,document_kind,external_document_id,payload
 ) values(j.company_id,j.integration_id,e.id,i.provider_key,k,ext,e.payload)
 on conflict do nothing returning id into v_id;
 if v_id is null then
  v_duplicate:=true;
  select id into v_id from integration_private.inbound_financial_documents
   where source_event_id=e.id
    or (integration_id=i.id and document_kind=k and external_document_id=ext)
   order by created_at limit 1;
 end if;
 if v_id is null then raise exception 'financial_document_stage_conflict_unresolved'; end if;
 return jsonb_build_object('staged',true,'duplicate',v_duplicate,'financial_document_id',v_id,
  'document_kind',k,'status','awaiting_mapping');
end;
$$;
revoke all on function public.integration_worker_stage_financial_event(uuid,uuid) from public,anon,authenticated;
grant execute on function public.integration_worker_stage_financial_event(uuid,uuid) to service_role;

create or replace function public.integration_list_financial_inbox(p_company_id uuid)
returns setof jsonb language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null then raise exception 'authentication_required' using errcode='28000'; end if;
 if not private.has_company_permission(p_company_id,'integrations','manage') then
  raise exception 'permission_denied' using errcode='42501';
 end if;
 return query
 select jsonb_build_object(
  'id',d.id,'integration_id',d.integration_id,'provider_key',d.provider_key,
  'document_kind',d.document_kind,'external_document_id',d.external_document_id,
  'status',d.status,'error_code',d.error_code,'created_at',d.created_at,
  'document_date',coalesce(d.payload->'data'->>'date',d.payload->'object'->>'date',d.payload->>'date'),
  'currency',coalesce(d.payload->'data'->>'currency',d.payload->'object'->>'currency',d.payload->>'currency'),
  'line_count',case when jsonb_typeof(coalesce(d.payload->'data'->'items',d.payload->'object'->'items',d.payload->'items'))='array'
    then jsonb_array_length(coalesce(d.payload->'data'->'items',d.payload->'object'->'items',d.payload->'items')) else 0 end
 )
 from integration_private.inbound_financial_documents d
 where d.company_id=p_company_id
 order by d.created_at desc limit 200;
end;
$$;
revoke all on function public.integration_list_financial_inbox(uuid) from public,anon;
grant execute on function public.integration_list_financial_inbox(uuid) to authenticated;

create or replace function public.integration_get_financial_import_profile(p_company_id uuid,p_integration_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_profile integration_private.financial_import_profiles%rowtype;
begin
 if auth.uid() is null then raise exception 'authentication_required' using errcode='28000'; end if;
 if not private.has_company_permission(p_company_id,'integrations','manage') then
  raise exception 'permission_denied' using errcode='42501';
 end if;
 select * into v_profile from integration_private.financial_import_profiles
 where company_id=p_company_id and integration_id=p_integration_id;
 if not found then return null; end if;
 return jsonb_build_object('id',v_profile.id,'company_id',v_profile.company_id,
  'integration_id',v_profile.integration_id,'default_branch_id',v_profile.default_branch_id,
  'default_warehouse_id',v_profile.default_warehouse_id,'default_period_id',v_profile.default_period_id,
  'default_cash_box_id',v_profile.default_cash_box_id,'default_cost_center_id',v_profile.default_cost_center_id,
  'is_enabled',v_profile.is_enabled,'mapping_version',v_profile.mapping_version);
end;
$$;
revoke all on function public.integration_get_financial_import_profile(uuid,uuid) from public,anon;
grant execute on function public.integration_get_financial_import_profile(uuid,uuid) to authenticated;

revoke all on function public.integration_import_financial_document(uuid) from service_role;
