
create or replace function integration_private.enqueue_erp_event_internal(
  p_company_id uuid,
  p_event_key text,
  p_event_type text,
  p_payload jsonb
) returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_endpoint record;
  v_event_id uuid;
  v_added integer := 0;
begin
  if p_company_id is null or p_event_key is null or length(p_event_key) not between 1 and 240
     or p_event_type is null or length(p_event_type) not between 1 and 160
     or p_payload is null or jsonb_typeof(p_payload) <> 'object'
     or length(p_payload::text) > 524288 then
    raise exception 'invalid_erp_integration_event';
  end if;

  for v_endpoint in
    select e.id, e.integration_id
    from integration_private.webhook_endpoints e
    where e.company_id = p_company_id
      and e.direction = 'outbound'
      and e.is_enabled
      and e.verification_status = 'verified'
      and e.secret_ref_id is not null
      and (p_event_type = any(e.subscribed_events) or '*' = any(e.subscribed_events))
    order by e.created_at
  loop
    v_event_id := null;
    insert into integration_private.events(
      company_id, integration_id, event_key, event_type, source, payload
    ) values (
      p_company_id, v_endpoint.integration_id,
      'out:' || v_endpoint.id::text || ':' || p_event_key,
      p_event_type, 'erp', p_payload
    )
    on conflict(company_id, event_key) do nothing
    returning id into v_event_id;

    if v_event_id is null then
      select id into v_event_id
      from integration_private.events
      where company_id = p_company_id
        and event_key = 'out:' || v_endpoint.id::text || ':' || p_event_key;
    end if;

    insert into integration_private.webhook_deliveries(
      company_id, endpoint_id, event_id, idempotency_key
    ) values (p_company_id, v_endpoint.id, v_event_id, p_event_key)
    on conflict(endpoint_id, idempotency_key) do nothing;

    if found then v_added := v_added + 1; end if;
  end loop;
  return v_added;
end;
$$;

revoke all on function integration_private.enqueue_erp_event_internal(uuid,text,text,jsonb) from public, anon, authenticated;

create or replace function integration_private.trg_enqueue_erp_document_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  r jsonb;
  v_company uuid;
  v_id uuid;
  v_event_type text;
  v_state text;
  v_posted boolean := false;
  v_cancelled boolean := false;
  v_version text;
  v_journal text;
  v_date text;
  v_number text;
  v_party text;
  v_total text;
  v_currency text;
  v_branch text;
  v_event_key text;
  v_payload jsonb;
begin
  r := to_jsonb(new);
  v_company := nullif(r->>'company_id','')::uuid;
  v_id := nullif(r->>'id','')::uuid;
  if v_company is null or v_id is null then return new; end if;

  v_state := lower(coalesce(r->>'status',''));
  v_version := coalesce(r->>'document_version','');
  v_journal := coalesce(r->>'journal_entry_id','');
  v_date := coalesce(r->>'date', r->>'return_date','');
  v_number := coalesce(r->>'invoice_number',r->>'purchase_number',r->>'voucher_number',r->>'return_number','');
  v_party := coalesce(r->>'party_id',r->>'customer_id',r->>'supplier_id','');
  v_total := coalesce(r->>'total_amount',r->>'total',r->>'amount','');
  v_currency := coalesce(r->>'base_currency_code',r->>'original_currency_code',r->>'currency_code',r->>'currency','');
  v_branch := coalesce(r->>'branch_id','');

  if tg_table_name in ('sales_invoices','purchases') then
    v_posted := coalesce((r->>'is_posted')::boolean,false) or v_journal <> '';
    v_cancelled := coalesce(r->>'cancellation_journal_entry_id','') <> ''
                   or coalesce(r->>'cancelled_at','') <> '';
  elsif tg_table_name in ('payment_vouchers','receipt_vouchers') then
    v_posted := v_state = 'posted' or v_journal <> '';
    v_cancelled := coalesce(r->>'cancellation_journal_entry_id','') <> ''
                   or coalesce(r->>'cancelled_at','') <> '';
  elsif tg_table_name in ('sales_returns','purchase_returns') then
    v_posted := v_journal <> '';
    v_cancelled := coalesce(r->>'cancellation_journal_entry_id','') <> ''
                   or coalesce(r->>'cancelled_at','') <> '';
  else
    return new;
  end if;

  if not v_posted then return new; end if;

  case tg_table_name
    when 'sales_invoices' then v_event_type := case when v_cancelled then 'sales.invoice.cancelled' else 'sales.invoice.posted' end;
    when 'purchases' then v_event_type := case when v_cancelled then 'purchases.invoice.cancelled' else 'purchases.invoice.posted' end;
    when 'payment_vouchers' then v_event_type := case when v_cancelled then 'finance.payment_voucher.cancelled' else 'finance.payment_voucher.posted' end;
    when 'receipt_vouchers' then v_event_type := case when v_cancelled then 'finance.receipt_voucher.cancelled' else 'finance.receipt_voucher.posted' end;
    when 'sales_returns' then v_event_type := case when v_cancelled then 'sales.return.cancelled' else 'sales.return.posted' end;
    when 'purchase_returns' then v_event_type := case when v_cancelled then 'purchases.return.cancelled' else 'purchases.return.posted' end;
  end case;

  v_event_key := tg_table_name || ':' || v_id::text || ':' ||
    coalesce(nullif(v_version,''), nullif(v_journal,''), md5(r::text)) || ':' ||
    case when v_cancelled then 'cancelled' else 'posted' end;

  v_payload := jsonb_build_object(
    'schema_version',1,
    'document_type',tg_table_name,
    'document_id',v_id,
    'document_number',nullif(v_number,''),
    'document_date',nullif(v_date,''),
    'company_id',v_company,
    'party_id',nullif(v_party,''),
    'branch_id',nullif(v_branch,''),
    'total_amount',nullif(v_total,''),
    'currency_code',nullif(v_currency,''),
    'journal_entry_id',nullif(v_journal,''),
    'document_version',nullif(v_version,''),
    'status',case when v_cancelled then 'cancelled' else 'posted' end,
    'occurred_at',now()
  );

  perform integration_private.enqueue_erp_event_internal(
    v_company,v_event_key,v_event_type,v_payload
  );
  return new;
end;
$$;

revoke all on function integration_private.trg_enqueue_erp_document_event() from public, anon, authenticated;

create or replace function integration_private.trg_enqueue_stock_movement_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb;
begin
  if new.company_id is null then return new; end if;
  v_payload := jsonb_build_object(
    'schema_version',1,
    'document_type','stock_movement',
    'movement_id',new.id,
    'product_id',new.product_id,
    'warehouse_id',new.warehouse_id,
    'movement_type',coalesce(new.movement_type,new.type),
    'quantity',new.quantity,
    'unit_cost',new.unit_cost,
    'reference_type',new.reference_type,
    'reference_id',new.reference_id,
    'branch_id',new.branch_id,
    'occurred_at',new.created_at
  );
  perform integration_private.enqueue_erp_event_internal(
    new.company_id,
    'stock_movements:' || new.id::text,
    'inventory.stock_movement.created',
    v_payload
  );
  return new;
end;
$$;

revoke all on function integration_private.trg_enqueue_stock_movement_event() from public, anon, authenticated;

drop trigger if exists trg_integrations_sales_invoices on public.sales_invoices;
create trigger trg_integrations_sales_invoices
after insert or update on public.sales_invoices
for each row execute function integration_private.trg_enqueue_erp_document_event();

drop trigger if exists trg_integrations_purchases on public.purchases;
create trigger trg_integrations_purchases
after insert or update on public.purchases
for each row execute function integration_private.trg_enqueue_erp_document_event();

drop trigger if exists trg_integrations_payment_vouchers on public.payment_vouchers;
create trigger trg_integrations_payment_vouchers
after insert or update on public.payment_vouchers
for each row execute function integration_private.trg_enqueue_erp_document_event();

drop trigger if exists trg_integrations_receipt_vouchers on public.receipt_vouchers;
create trigger trg_integrations_receipt_vouchers
after insert or update on public.receipt_vouchers
for each row execute function integration_private.trg_enqueue_erp_document_event();

drop trigger if exists trg_integrations_sales_returns on public.sales_returns;
create trigger trg_integrations_sales_returns
after insert or update on public.sales_returns
for each row execute function integration_private.trg_enqueue_erp_document_event();

drop trigger if exists trg_integrations_purchase_returns on public.purchase_returns;
create trigger trg_integrations_purchase_returns
after insert or update on public.purchase_returns
for each row execute function integration_private.trg_enqueue_erp_document_event();

drop trigger if exists trg_integrations_stock_movements on public.stock_movements;
create trigger trg_integrations_stock_movements
after insert on public.stock_movements
for each row execute function integration_private.trg_enqueue_stock_movement_event();
