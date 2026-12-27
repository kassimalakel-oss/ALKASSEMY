
create table if not exists integration_private.external_document_links (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.companies(id) on delete cascade,
 integration_id uuid not null,
 entity_kind text not null check (entity_kind in (
  'sales_invoice','sales_invoice_line','purchase_invoice','purchase_invoice_line',
  'sales_return','purchase_return','receipt_voucher','payment_voucher'
 )),
 external_id text not null, local_id uuid not null, parent_local_id uuid,
 created_at timestamptz not null default now(),
 unique(integration_id,entity_kind,external_id),
 foreign key(integration_id,company_id)
  references integration_private.company_integrations(id,company_id) on delete cascade
);
alter table integration_private.external_document_links enable row level security;
revoke all on integration_private.external_document_links from public,anon,authenticated,service_role;
alter table public.sales_invoice_items add column if not exists integration_external_line_id text;
alter table public.purchase_items add column if not exists integration_external_line_id text;
create unique index if not exists sales_invoice_items_external_line_uq
 on public.sales_invoice_items(invoice_id,integration_external_line_id) where integration_external_line_id is not null;
create unique index if not exists purchase_items_external_line_uq
 on public.purchase_items(purchase_id,integration_external_line_id) where integration_external_line_id is not null;

create or replace function private.integration_batch_cost_for_outflow(
 p_company_id uuid,p_product_id uuid,p_warehouse_id uuid,p_quantity numeric,p_offset numeric
) returns numeric language plpgsql security definer set search_path='' set row_security='off'
as $$
declare v_cost numeric; v_allocated numeric;
begin
 if p_quantity is null or p_quantity<=0 or p_offset is null or p_offset<0 then
  raise exception 'invalid_batch_cost_request' using errcode='22023';
 end if;
 with layers as (
  select pb.id batch_id,pb.expiry_date,pb.created_at,
   sum(case when a.direction='in' then a.quantity else -a.quantity end) available_qty,
   sum(case when a.direction='in' then a.quantity*a.unit_cost else -a.quantity*a.unit_cost end) cost_value
  from public.product_batches pb join public.stock_movement_batch_allocations a
   on a.batch_id=pb.id and a.company_id=pb.company_id and a.product_id=pb.product_id
  where pb.company_id=p_company_id and pb.product_id=p_product_id and pb.is_active
   and a.warehouse_id=p_warehouse_id
  group by pb.id,pb.expiry_date,pb.created_at
  having sum(case when a.direction='in' then a.quantity else -a.quantity end)>0.000001
 ), ordered as (
  select *,sum(available_qty) over(order by expiry_date asc nulls last,created_at asc nulls last,batch_id
   rows between unbounded preceding and current row) cumulative_end from layers
 ), allocated as (
  select greatest(0,least(cumulative_end,p_offset+p_quantity)
   -greatest(cumulative_end-available_qty,p_offset)) take_qty,
   cost_value/nullif(available_qty,0) unit_cost from ordered
 )
 select coalesce(sum(take_qty),0),coalesce(sum(take_qty*unit_cost),0)
 into v_allocated,v_cost from allocated;
 if v_allocated+0.000001<p_quantity then
  raise exception using errcode='P0001',message=format(
   'HISTORICAL_BATCH_COST_UNAVAILABLE: product=%s required=%s offset=%s allocated=%s',
   p_product_id,p_quantity,p_offset,v_allocated);
 end if;
 return round(v_cost/p_quantity,6);
end;
$$;
revoke all on function private.integration_batch_cost_for_outflow(uuid,uuid,uuid,numeric,numeric)
 from public,anon,authenticated,service_role;

do $$
declare v_def text; v_old text; v_new text;
begin
 v_old:=E'      created_at, expiry_date, cost_per_unit_base, cost_currency_code\n    ) VALUES (';
 v_new:=E'      created_at, expiry_date, cost_per_unit_base, cost_currency_code, integration_external_line_id\n    ) VALUES (';
 select pg_get_functiondef('public.sync_sales_invoice_create_v1(uuid,jsonb)'::regprocedure) into v_def;
 if position(v_old in v_def)=0 then raise exception 'sales_invoice_core_insert_columns_pattern_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old:=E'      now(), NULLIF(v_item->>''expiry_date'', '''')::date,\n      v_cost, v_cost_currency\n    )';
 v_new:=E'      now(), NULLIF(v_item->>''expiry_date'', '''')::date,\n      v_cost, v_cost_currency, NULLIF(v_item->>''external_line_id'', '''')\n    )';
 if position(v_old in v_def)=0 then raise exception 'sales_invoice_core_insert_values_pattern_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new); execute v_def;

 v_old:=E'      created_at, expiry_date, cost_per_unit_base\n    ) VALUES (';
 v_new:=E'      created_at, expiry_date, cost_per_unit_base, integration_external_line_id\n    ) VALUES (';
 select pg_get_functiondef('public.sync_purchase_invoice_create_v1(uuid,jsonb)'::regprocedure) into v_def;
 if position(v_old in v_def)=0 then raise exception 'purchase_invoice_core_insert_columns_pattern_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old:=E'      NULLIF(v_item->>''expiry_date'', '''')::date, v_cost_per_unit_base\n    )';
 v_new:=E'      NULLIF(v_item->>''expiry_date'', '''')::date, v_cost_per_unit_base,\n      NULLIF(v_item->>''external_line_id'', '''')\n    )';
 if position(v_old in v_def)=0 then raise exception 'purchase_invoice_core_insert_values_pattern_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new); execute v_def;

 select pg_get_functiondef('public.integration_import_financial_document(uuid)'::regprocedure) into v_def;
 v_old:=E'   ''tax_rate'',v_item_tax_rate,''expiry_date'',nullif(v_item->>''expiry_date'','''')';
 v_new:=E'   ''tax_rate'',v_item_tax_rate,''expiry_date'',nullif(v_item->>''expiry_date'',''''),\n   ''external_line_id'',nullif(v_item->>''external_line_id'','''')';
 if position(v_old in v_def)=0 then raise exception 'purchase_import_line_identity_pattern_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old:=E' perform set_config(''app.integration_source_integration_id'',d.integration_id::text,true);\n v_result:=public.sync_purchase_invoice_create_v1(p_document_id,v_payload);\n if coalesce((v_result->>''success'')::boolean,false) is not true then raise exception ''atomic_purchase_import_failed''; end if;';
 v_new:=E' if exists(select 1 from jsonb_array_elements(v_items_in) x where nullif(x->>''external_line_id'','''') is null) then\n  raise exception ''external_line_id_required_for_purchase_returns'';\n end if;\n perform set_config(''app.integration_source_integration_id'',d.integration_id::text,true);\n v_result:=public.sync_purchase_invoice_create_v1(p_document_id,v_payload);\n if coalesce((v_result->>''success'')::boolean,false) is not true then raise exception ''atomic_purchase_import_failed''; end if;\n insert into integration_private.external_document_links(company_id,integration_id,entity_kind,external_id,local_id)\n values(d.company_id,d.integration_id,''purchase_invoice'',d.external_document_id,\n  coalesce(nullif(v_result->>''document_id'','''')::uuid,nullif(v_result->>''purchase_id'','''')::uuid))\n on conflict(integration_id,entity_kind,external_id) do nothing;\n insert into integration_private.external_document_links(company_id,integration_id,entity_kind,external_id,local_id,parent_local_id)\n select d.company_id,d.integration_id,''purchase_invoice_line'',pi.integration_external_line_id,pi.id,pi.purchase_id\n from public.purchase_items pi\n where pi.purchase_id=coalesce(nullif(v_result->>''document_id'','''')::uuid,nullif(v_result->>''purchase_id'','''')::uuid)\n  and pi.integration_external_line_id is not null\n on conflict(integration_id,entity_kind,external_id) do nothing;';
 if position(v_old in v_def)=0 then raise exception 'purchase_import_mapping_injection_pattern_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new); execute v_def;
end $$;
