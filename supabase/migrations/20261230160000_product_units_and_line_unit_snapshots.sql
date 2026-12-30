-- Product-specific units of measure and retail packaging.
-- Existing quantity columns remain the canonical base-stock quantity so
-- current stock, costing, FIFO/FEFO and accounting RPCs remain compatible.
-- New selected-unit fields are immutable transaction snapshots populated by
-- the application when a user chooses a non-base unit.
begin;

-- A composite key lets the unit row prove that its product belongs to the
-- same tenant/company, not merely that both UUIDs independently exist.
create unique index if not exists products_company_id_id_unique
  on public.products(company_id, id);

create table if not exists public.product_uoms (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  product_id uuid not null,
  name text not null check (length(btrim(name)) > 0),
  barcode text,
  kind text not null default 'unit'
    check (kind in ('unit', 'packaging')),
  factor_to_base numeric(20, 8) not null
    check (factor_to_base > 0 and factor_to_base < 1000000000000),
  purchase_price numeric(20, 8)
    check (purchase_price is null or purchase_price >= 0),
  selling_price numeric(20, 8)
    check (selling_price is null or selling_price >= 0),
  is_base boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint product_uoms_company_product_fk
    foreign key (company_id, product_id)
    references public.products(company_id, id) on delete cascade,
  constraint product_uoms_company_product_name_unique
    unique (company_id, product_id, name),
  constraint product_uoms_base_factor_guard
    check (not is_base or factor_to_base = 1),
  constraint product_uoms_base_active_guard
    check (not is_base or is_active)
);

create unique index if not exists product_uoms_one_base_per_product
  on public.product_uoms(product_id)
  where is_base;

create unique index if not exists product_uoms_company_barcode_unique
  on public.product_uoms(company_id, barcode)
  where barcode is not null and btrim(barcode) <> '';

create index if not exists product_uoms_product_active_idx
  on public.product_uoms(company_id, product_id, is_active);

-- Give every existing product an explicit base unit without changing its stock.
insert into public.product_uoms (
  company_id, product_id, name, factor_to_base, kind, is_base, is_active
)
select p.company_id, p.id, coalesce(nullif(btrim(p.unit), ''), 'piece'),
       1, 'unit', true, true
from public.products p
where not exists (
  select 1 from public.product_uoms u
  where u.product_id = p.id and u.is_base
)
on conflict (company_id, product_id, name) do nothing;

-- Base-unit prices and labels mirror the product master for newly created
-- products and remain synchronized when the product's base unit or prices change.
update public.product_uoms u
set purchase_price = p.purchase_price,
    selling_price = p.selling_price,
    updated_at = now()
from public.products p
where u.company_id = p.company_id
  and u.product_id = p.id
  and u.is_base = true;

create or replace function public.sync_product_base_uom()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog', 'public'
as $function$
declare
  v_unit_name text;
begin
  v_unit_name := coalesce(nullif(btrim(new.unit), ''), 'piece');

  -- Reuse an existing base row on both INSERT and UPDATE. This makes the
  -- trigger safe when product creation is replayed by integration adapters.
  update public.product_uoms
  set name = v_unit_name,
      kind = 'unit',
      factor_to_base = 1,
      purchase_price = new.purchase_price,
      selling_price = new.selling_price,
      is_active = true,
      updated_at = now()
  where company_id = new.company_id
    and product_id = new.id
    and is_base = true;

  if found then
    return new;
  end if;

  insert into public.product_uoms (
    company_id, product_id, name, kind, factor_to_base,
    purchase_price, selling_price, is_base, is_active
  ) values (
    new.company_id, new.id, v_unit_name, 'unit', 1,
    new.purchase_price, new.selling_price, true, true
  )
  on conflict on constraint product_uoms_company_product_name_unique
  do update set
    kind = 'unit',
    factor_to_base = 1,
    purchase_price = excluded.purchase_price,
    selling_price = excluded.selling_price,
    is_base = true,
    is_active = true,
    updated_at = now();

  return new;
end;
$function$;

revoke all on function public.sync_product_base_uom()
  from public, anon, authenticated;

drop trigger if exists products_sync_base_uom on public.products;
create trigger products_sync_base_uom
after insert or update of unit, purchase_price, selling_price
on public.products
for each row execute function public.sync_product_base_uom();

-- Selected unit and conversion are retained as a transaction-time snapshot.
-- quantity continues to mean base-stock units for compatibility with existing
-- posting functions and inventory movement triggers.
do $migration$
declare
  v_table text;
begin
  foreach v_table in array array[
    'sales_invoice_items',
    'purchase_items',
    'pos_transaction_items',
    'sales_return_items',
    'purchase_return_items'
  ]
  loop
    if to_regclass(format('public.%I', v_table)) is not null then
      execute format(
        'alter table public.%I
           add column if not exists selected_unit_id uuid,
           add column if not exists selected_unit_name text,
           add column if not exists selected_quantity numeric(20, 8),
           add column if not exists unit_factor_to_base numeric(20, 8)',
        v_table
      );
      if not exists (
        select 1 from pg_constraint
        where conrelid = format('public.%I', v_table)::regclass
          and conname = v_table || '_selected_unit_snapshot_check'
      ) then
        execute format(
          'alter table public.%I add constraint %I check (
             (selected_quantity is null or selected_quantity > 0)
             and (unit_factor_to_base is null or unit_factor_to_base > 0)
           )',
          v_table,
          v_table || '_selected_unit_snapshot_check'
        );
      end if;
    end if;
  end loop;
end
$migration$;

alter table public.product_uoms enable row level security;

drop policy if exists product_uoms_select_company on public.product_uoms;
create policy product_uoms_select_company
  on public.product_uoms for select to authenticated
  using (
    company_id in (
      select up.company_id
      from public.user_profiles up
      where up.id = (select auth.uid())
    )
  );

drop policy if exists product_uoms_insert_company on public.product_uoms;
create policy product_uoms_insert_company
  on public.product_uoms for insert to authenticated
  with check (
    company_id in (
      select up.company_id
      from public.user_profiles up
      where up.id = (select auth.uid())
    )
  );

drop policy if exists product_uoms_update_company on public.product_uoms;
create policy product_uoms_update_company
  on public.product_uoms for update to authenticated
  using (
    company_id in (
      select up.company_id
      from public.user_profiles up
      where up.id = (select auth.uid())
    )
  )
  with check (
    company_id in (
      select up.company_id
      from public.user_profiles up
      where up.id = (select auth.uid())
    )
  );

drop policy if exists product_uoms_delete_company on public.product_uoms;
create policy product_uoms_delete_company
  on public.product_uoms for delete to authenticated
  using (false); -- Units are deactivated, never hard-deleted; queued offline lines may still reference them.

revoke all on public.product_uoms from anon;
grant select, insert, update, delete on public.product_uoms to authenticated, service_role;

commit;
