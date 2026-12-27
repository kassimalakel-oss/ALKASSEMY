alter table integration_private.inbound_financial_documents
 add column if not exists result_json jsonb not null default '{}'::jsonb;

create table if not exists integration_private.financial_import_profiles (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null,
 integration_id uuid not null,
 default_branch_id uuid not null references public.company_branches(id),
 default_warehouse_id uuid not null references public.warehouses(id),
 default_period_id uuid references public.fiscal_periods(id),
 default_cash_box_id uuid references public.cash_boxes(id),
 default_cost_center_id uuid references public.cost_centers(id),
 is_enabled boolean not null default false,
 mapping_version integer not null default 1,
 created_by uuid references auth.users(id),
 updated_by uuid references auth.users(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(integration_id),
 foreign key(integration_id,company_id)
  references integration_private.company_integrations(id,company_id) on delete cascade
);
alter table integration_private.financial_import_profiles enable row level security;
revoke all on integration_private.financial_import_profiles from public,anon,authenticated;

create or replace function public.integration_save_financial_import_profile(
 p_company_id uuid,p_integration_id uuid,p_branch_id uuid,p_warehouse_id uuid,
 p_period_id uuid default null,p_cash_box_id uuid default null,p_cost_center_id uuid default null,
 p_enabled boolean default false
) returns uuid
language plpgsql security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid(); v_id uuid;
begin
 if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
 if not private.has_company_permission(p_company_id,'integrations','manage') then
  raise exception 'permission_denied' using errcode='42501';
 end if;
 if not exists(select 1 from integration_private.company_integrations ci
   where ci.id=p_integration_id and ci.company_id=p_company_id and ci.is_enabled=true
     and ci.status in ('connected','configured','degraded')) then
  raise exception 'integration_not_enabled';
 end if;
 if not exists(select 1 from public.company_branches b
   where b.id=p_branch_id and b.company_id=p_company_id and coalesce(b.is_active,false)) then
  raise exception 'invalid_default_branch';
 end if;
 if not exists(select 1 from public.warehouses w
   where w.id=p_warehouse_id and w.company_id=p_company_id and coalesce(w.is_active,false)
     and (w.branch_id is null or w.branch_id=p_branch_id)) then
  raise exception 'invalid_default_warehouse';
 end if;
 if p_period_id is not null and not exists(select 1 from public.fiscal_periods fp
   where fp.id=p_period_id and fp.company_id=p_company_id and coalesce(fp.is_active,false)
     and not coalesce(fp.is_closed,false)) then raise exception 'invalid_default_period'; end if;
 if p_cash_box_id is not null and not exists(select 1 from public.cash_boxes cb
   where cb.id=p_cash_box_id and cb.company_id=p_company_id
    and (cb.branch_id is null or cb.branch_id=p_branch_id)
    and coalesce(cb.is_active,false) and not coalesce(cb.is_closed,false)
    and not coalesce(cb.is_deleted,false)) then raise exception 'invalid_default_cash_box'; end if;
 if p_cost_center_id is not null and not exists(select 1 from public.cost_centers cc
   where cc.id=p_cost_center_id and cc.company_id=p_company_id
    and coalesce(cc.is_active,false) and not coalesce(cc.is_deleted,false)) then
  raise exception 'invalid_default_cost_center'; end if;
 insert into integration_private.financial_import_profiles(
  company_id,integration_id,default_branch_id,default_warehouse_id,default_period_id,
  default_cash_box_id,default_cost_center_id,is_enabled,mapping_version,created_by,updated_by
 ) values(p_company_id,p_integration_id,p_branch_id,p_warehouse_id,p_period_id,
  p_cash_box_id,p_cost_center_id,p_enabled,1,v_uid,v_uid)
 on conflict(integration_id) do update set
  default_branch_id=excluded.default_branch_id,default_warehouse_id=excluded.default_warehouse_id,
  default_period_id=excluded.default_period_id,default_cash_box_id=excluded.default_cash_box_id,
  default_cost_center_id=excluded.default_cost_center_id,is_enabled=excluded.is_enabled,
  mapping_version=integration_private.financial_import_profiles.mapping_version+1,
  updated_by=v_uid,updated_at=now()
 returning id into v_id;
 return v_id;
end;
$$;
revoke all on function public.integration_save_financial_import_profile(uuid,uuid,uuid,uuid,uuid,uuid,uuid,boolean) from public,anon;
grant execute on function public.integration_save_financial_import_profile(uuid,uuid,uuid,uuid,uuid,uuid,uuid,boolean) to authenticated;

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
  'line_count',jsonb_array_length(coalesce(d.payload->'data'->'items',d.payload->'object'->'items','[]'::jsonb))
 )
 from integration_private.inbound_financial_documents d
 where d.company_id=p_company_id
 order by d.created_at desc limit 200;
end;
$$;
revoke all on function public.integration_list_financial_inbox(uuid) from public,anon;
grant execute on function public.integration_list_financial_inbox(uuid) to authenticated;

create or replace function public.integration_import_financial_document(p_document_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_uid uuid:=auth.uid();
 d integration_private.inbound_financial_documents%rowtype;
 ci integration_private.company_integrations%rowtype;
 cfg integration_private.financial_import_profiles%rowtype;
 v_data jsonb; v_items_in jsonb; v_items jsonb:='[]'::jsonb; v_item jsonb;
 v_ext text; v_supplier_id uuid; v_party_id uuid; v_product_id uuid; v_product_name text;
 v_date date; v_due date; v_currency text; v_base_currency text; v_rate numeric;
 v_subtotal numeric:=0; v_line_discount numeric:=0; v_line_tax numeric:=0;
 v_discount_percent numeric:=0; v_header_discount numeric:=0; v_discount numeric:=0;
 v_bonus_percent numeric:=0; v_bonus numeric:=0; v_after_discount numeric:=0;
 v_tax_rate numeric:=0; v_taxable_ratio numeric:=0; v_tax numeric:=0;
 v_total numeric:=0; v_paid numeric:=0; v_payment_method text;
 v_qty numeric; v_price numeric; v_item_discount_percent numeric;
 v_item_discount numeric; v_item_tax_rate numeric; v_gross numeric;
 v_payload jsonb; v_result jsonb;
begin
 if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
 select * into d from integration_private.inbound_financial_documents
 where id=p_document_id for update;
 if not found then raise exception 'financial_document_not_found'; end if;
 if d.status='posted' and d.result_json<>'{}'::jsonb then
  return jsonb_set(d.result_json,'{duplicate}','true'::jsonb,true);
 end if;
 if d.status not in ('awaiting_mapping','ready') then raise exception 'financial_document_not_importable'; end if;
 if d.document_kind<>'purchase_invoice' then
  raise exception 'financial_adapter_not_yet_enabled_for_this_document_kind';
 end if;
 if not private.has_company_permission(d.company_id,'purchases','create') then
  raise exception 'purchase_create_permission_required' using errcode='42501';
 end if;
 select * into ci from integration_private.company_integrations
 where id=d.integration_id and company_id=d.company_id and is_enabled=true
  and status in ('connected','configured','degraded');
 if not found then raise exception 'integration_not_enabled'; end if;
 select * into cfg from integration_private.financial_import_profiles
 where integration_id=d.integration_id and company_id=d.company_id and is_enabled=true;
 if not found then raise exception 'financial_import_profile_not_configured'; end if;
 v_data:=coalesce(d.payload->'data',d.payload->'object',d.payload);
 if jsonb_typeof(v_data)<>'object' then raise exception 'canonical_financial_object_required'; end if;
 v_ext:=coalesce(nullif(v_data->>'supplier_external_id',''),nullif(v_data->>'party_external_id',''));
 if v_ext is null then raise exception 'supplier_external_id_required'; end if;
 select el.local_id,p.id into v_supplier_id,v_party_id
 from integration_private.external_object_links el
 join public.parties p on p.supplier_id=el.local_id and p.company_id=d.company_id
 where el.integration_id=d.integration_id and el.company_id=d.company_id
  and el.entity_type='supplier' and el.external_id=v_ext
  and coalesce(p.is_active,false)
  and ('supplier'=any(coalesce(p.roles,array[]::text[])) or p.party_type='supplier')
 limit 1;
 if v_party_id is null then raise exception 'supplier_external_mapping_not_found'; end if;
 v_date:=nullif(v_data->>'date','')::date;
 if v_date is null then raise exception 'document_date_required'; end if;
 v_due:=nullif(v_data->>'due_date','')::date;
 select coalesce(nullif(cs.base_currency_code,''),cur.code) into v_base_currency
 from public.company_settings cs left join public.currencies cur on cur.id=cs.base_currency_id
 where cs.company_id=d.company_id limit 1;
 if v_base_currency is null or btrim(v_base_currency)='' then raise exception 'company_base_currency_missing'; end if;
 v_currency:=upper(coalesce(nullif(v_data->>'currency',''),v_base_currency));
 if length(v_currency)<>3 then raise exception 'invalid_document_currency'; end if;
 if v_currency=v_base_currency then v_rate:=1;
 else
  v_rate:=private.resolve_company_exchange_rate(d.company_id,v_base_currency,v_currency,
   (v_date::timestamp+interval '1 day'-interval '1 microsecond') at time zone 'UTC','SPOT');
 end if;
 if v_rate is null or v_rate<=0 then raise exception 'company_exchange_rate_unavailable'; end if;
 v_items_in:=v_data->'items';
 if jsonb_typeof(v_items_in)<>'array' or jsonb_array_length(v_items_in)=0 then raise exception 'purchase_invoice_items_required'; end if;
 v_discount_percent:=coalesce(nullif(v_data->>'discount_percent','')::numeric,0);
 v_bonus_percent:=coalesce(nullif(v_data->>'bonus_percent','')::numeric,0);
 v_bonus:=coalesce(nullif(v_data->>'bonus_amount','')::numeric,0);
 v_tax_rate:=coalesce(nullif(v_data->>'tax_rate','')::numeric,0);
 v_paid:=coalesce(nullif(v_data->>'paid_amount','')::numeric,0);
 if v_discount_percent<0 or v_discount_percent>100 or v_bonus_percent<0 or v_bonus_percent>100
   or v_bonus<0 or v_tax_rate<0 or v_paid<0 then raise exception 'invalid_purchase_invoice_amounts'; end if;
 for v_item in select value from jsonb_array_elements(v_items_in)
 loop
  v_ext:=coalesce(nullif(v_item->>'external_product_id',''),nullif(v_item->>'product_external_id',''));
  if v_ext is null then raise exception 'external_product_id_required'; end if;
  select el.local_id,p.name into v_product_id,v_product_name
  from integration_private.external_object_links el
  join public.products p on p.id=el.local_id and p.company_id=d.company_id
  where el.integration_id=d.integration_id and el.company_id=d.company_id
   and el.entity_type='product' and el.external_id=v_ext and coalesce(p.is_active,false)
  limit 1;
  if v_product_id is null then raise exception 'product_external_mapping_not_found: %',v_ext; end if;
  v_qty:=coalesce(nullif(v_item->>'quantity','')::numeric,0);
  v_price:=coalesce(nullif(v_item->>'unit_price','')::numeric,0);
  v_item_discount_percent:=coalesce(nullif(v_item->>'discount_percent','')::numeric,0);
  v_item_discount:=coalesce(nullif(v_item->>'discount_amount','')::numeric,0);
  v_item_tax_rate:=coalesce(nullif(v_item->>'tax_rate','')::numeric,v_tax_rate);
  v_gross:=v_qty*v_price;
  if v_qty<=0 or v_price<0 or v_item_discount_percent<0 or v_item_discount_percent>100
    or v_item_discount<0 or v_item_discount>v_gross or v_item_tax_rate<0 then
   raise exception 'invalid_purchase_invoice_line';
  end if;
  if v_item_discount<=0 then v_item_discount:=v_gross*v_item_discount_percent/100; end if;
  v_subtotal:=v_subtotal+v_gross;
  v_line_discount:=v_line_discount+v_item_discount;
  v_line_tax:=v_line_tax+(v_gross-v_item_discount)*(v_item_tax_rate/100);
  v_items:=v_items||jsonb_build_array(jsonb_build_object(
   'product_id',v_product_id,'product_name',v_product_name,'quantity',v_qty,'unit_price',v_price,
   'discount_percent',v_item_discount_percent,'discount_amount',v_item_discount,
   'tax_rate',v_item_tax_rate,'expiry_date',nullif(v_item->>'expiry_date','')
  ));
 end loop;
 v_header_discount:=(v_subtotal-v_line_discount)*(v_discount_percent/100);
 v_discount:=v_line_discount+v_header_discount;
 v_after_discount:=v_subtotal-v_discount;
 if v_bonus<=0 then v_bonus:=v_after_discount*(v_bonus_percent/100); end if;
 if v_bonus>v_after_discount then raise exception 'purchase_bonus_exceeds_net'; end if;
 v_taxable_ratio:=case when (v_subtotal-v_line_discount)>0 then (v_after_discount-v_bonus)/(v_subtotal-v_line_discount) else 0 end;
 v_tax:=v_line_tax*v_taxable_ratio;
 v_total:=v_after_discount-v_bonus+v_tax;
 v_payment_method:=case when v_paid=0 then 'credit' else coalesce(nullif(v_data->>'payment_method',''),'cash') end;
 if v_payment_method not in ('cash','bank','credit') or (v_paid>0 and v_payment_method='credit') then
  raise exception 'invalid_purchase_payment_method';
 end if;
 if v_payment_method='cash' and v_paid>0 and cfg.default_cash_box_id is null then
  raise exception 'cash_box_mapping_required_for_paid_purchase';
 end if;
 v_payload:=jsonb_build_object('header',jsonb_build_object(
  'company_id',d.company_id,'branch_id',cfg.default_branch_id,'warehouse_id',cfg.default_warehouse_id,
  'party_id',v_party_id,'period_id',cfg.default_period_id,'cash_box_id',cfg.default_cash_box_id,
  'cost_center_id',cfg.default_cost_center_id,'date',v_date,'due_date',v_due,
  'currency',v_currency,'exchange_rate',v_rate,'payment_method',v_payment_method,
  'paid_amount',v_paid,'discount_percent',v_discount_percent,'bonus_percent',v_bonus_percent,
  'bonus_amount',v_bonus,'tax_rate',v_tax_rate,'requested_status','confirmed',
  'created_by',v_uid,'base_currency_code',v_base_currency,'subtotal',v_subtotal,
  'discount_amount',v_discount,'tax_amount',v_tax,'total_amount',v_total
 ),'items',v_items);
 v_result:=public.sync_purchase_invoice_create_v1(p_document_id,v_payload);
 if coalesce((v_result->>'success')::boolean,false) is not true then raise exception 'atomic_purchase_import_failed'; end if;
 update integration_private.inbound_financial_documents
 set status='posted',local_document_id=coalesce(nullif(v_result->>'document_id','')::uuid,nullif(v_result->>'purchase_id','')::uuid),
  mapping_version=cfg.mapping_version,result_json=v_result,posted_at=now(),updated_at=now(),error_code=null
 where id=d.id;
 return v_result||jsonb_build_object('imported_from_integration',true,'external_document_id',d.external_document_id);
end;
$$;
revoke all on function public.integration_import_financial_document(uuid) from public,anon;
grant execute on function public.integration_import_financial_document(uuid) to authenticated;
