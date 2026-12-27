create table if not exists integration_private.inbound_financial_documents (
 id uuid primary key default gen_random_uuid(), company_id uuid not null, integration_id uuid not null,
 source_event_id uuid not null unique references integration_private.events(id) on delete cascade,
 provider_key text not null,
 document_kind text not null check(document_kind in ('sales_invoice','purchase_invoice','sales_return','purchase_return','payment_voucher','receipt_voucher','unknown')),
 external_document_id text, payload jsonb not null check(jsonb_typeof(payload)='object'),
 status text not null default 'awaiting_mapping' check(status in ('awaiting_mapping','ready','rejected','posted')),
 mapping_version integer, local_document_id uuid, error_code text,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(), posted_at timestamptz,
 foreign key(integration_id,company_id) references integration_private.company_integrations(id,company_id) on delete cascade
);
create index if not exists inbound_financial_documents_company_status_idx on integration_private.inbound_financial_documents(company_id,status,created_at desc);
alter table integration_private.inbound_financial_documents enable row level security;
revoke all on integration_private.inbound_financial_documents from public,anon,authenticated;
create or replace function public.integration_worker_stage_financial_event(p_job_id uuid,p_lock_token uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare j integration_private.inbound_event_jobs%rowtype; e integration_private.events%rowtype; i integration_private.company_integrations%rowtype;
 d jsonb; k text; ext text; v_id uuid;
begin
 if coalesce(auth.role(),'') not in ('service_role','supabase_admin') then raise exception 'worker_only'; end if;
 select * into j from integration_private.inbound_event_jobs where id=p_job_id and status='processing' and lock_token=p_lock_token for update;
 if not found then raise exception 'job_lock_invalid'; end if;
 select * into i from integration_private.company_integrations where id=j.integration_id and company_id=j.company_id and is_enabled=true and status in ('connected','configured','degraded');
 if not found then raise exception 'integration_not_enabled_or_company_mismatch'; end if;
 select * into e from integration_private.events where id=j.event_id and integration_id=j.integration_id and company_id=j.company_id and source='webhook';
 if not found then raise exception 'inbound_event_not_found'; end if;
 d:=coalesce(e.payload->'data',e.payload->'object',e.payload);
 k:=case
  when j.event_type ~* 'sales.*invoice|invoice.*sales' then 'sales_invoice'
  when j.event_type ~* 'purchase.*invoice|invoice.*purchase' then 'purchase_invoice'
  when j.event_type ~* 'sales.*return|return.*sales' then 'sales_return'
  when j.event_type ~* 'purchase.*return|return.*purchase' then 'purchase_return'
  when j.event_type ~* 'payment.*voucher|voucher.*payment' then 'payment_voucher'
  when j.event_type ~* 'receipt.*voucher|voucher.*receipt' then 'receipt_voucher' else 'unknown' end;
 ext:=coalesce(nullif(d->>'external_document_id',''),nullif(d->>'document_id',''),nullif(d->>'external_id',''),nullif(d->>'id',''));
 insert into integration_private.inbound_financial_documents(company_id,integration_id,source_event_id,provider_key,document_kind,external_document_id,payload)
 values(j.company_id,j.integration_id,e.id,i.provider_key,k,ext,e.payload)
 on conflict(source_event_id) do update set updated_at=now() returning id into v_id;
 return jsonb_build_object('staged',true,'financial_document_id',v_id,'document_kind',k,'status','awaiting_mapping');
end;
$$;
revoke all on function public.integration_worker_stage_financial_event(uuid,uuid) from public,anon,authenticated;
grant execute on function public.integration_worker_stage_financial_event(uuid,uuid) to service_role;
