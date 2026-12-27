
create or replace function integration_private.trg_enqueue_erp_master_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  r jsonb := to_jsonb(new);
  v_company uuid;
  v_id uuid;
  v_type text;
  v_action text;
  v_payload jsonb;
  v_key text;
begin
  v_company := nullif(r->>'company_id','')::uuid;
  v_id := nullif(r->>'id','')::uuid;
  if v_company is null or v_id is null then return new; end if;

  v_action := case when tg_op='INSERT' then 'created' else 'updated' end;
  case tg_table_name
    when 'customers' then v_type := 'crm.customer.'||v_action;
    when 'suppliers' then v_type := 'crm.supplier.'||v_action;
    when 'products' then v_type := 'catalog.product.'||v_action;
    else return new;
  end case;

  v_payload := jsonb_build_object(
    'schema_version',1,
    'entity_type',tg_table_name,
    'entity_id',v_id,
    'company_id',v_company,
    'code',nullif(r->>'code',''),
    'name',coalesce(nullif(r->>'name',''),nullif(r->>'name_ar','')),
    'barcode',case when tg_table_name='products' then nullif(r->>'barcode','') else null end,
    'unit',case when tg_table_name='products' then nullif(r->>'unit','') else null end,
    'is_active',case when r ? 'is_active' then (r->>'is_active')::boolean else null end,
    'occurred_at',now()
  );
  v_key := tg_table_name||':'||v_id::text||':'||v_action||':'||
    coalesce(nullif(r->>'updated_at',''),nullif(r->>'created_at',''),md5(r::text));
  perform integration_private.enqueue_erp_event_internal(v_company,v_key,v_type,v_payload);
  return new;
end;
$$;
revoke all on function integration_private.trg_enqueue_erp_master_event() from public,anon,authenticated;

drop trigger if exists trg_integrations_customers on public.customers;
create trigger trg_integrations_customers after insert or update on public.customers
for each row execute function integration_private.trg_enqueue_erp_master_event();

drop trigger if exists trg_integrations_suppliers on public.suppliers;
create trigger trg_integrations_suppliers after insert or update on public.suppliers
for each row execute function integration_private.trg_enqueue_erp_master_event();

drop trigger if exists trg_integrations_products on public.products;
create trigger trg_integrations_products after insert or update on public.products
for each row execute function integration_private.trg_enqueue_erp_master_event();
