-- Live accounting and inventory source classification for company-specific Zakat profiles.
-- All source reads and writes go through company-scoped RPCs; private tables remain unexposed.

create table if not exists zakat_private.source_classifications (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.companies(id) on delete cascade,
 profile_id uuid not null references zakat_private.company_zakat_profiles(id) on delete cascade,
 source_type text not null check (source_type in ('ledger_account','inventory_category')),
 source_key text not null,
 source_account_id uuid null references public.chart_of_accounts(id),
 inventory_control_account_id uuid null references public.chart_of_accounts(id),
 zakat_category_key text not null,
 treatment text not null check (treatment in ('included','deducted','excluded','deferred','manual_adjustment')),
 valuation_method text not null,
 is_active boolean not null default true,
 notes text null,
 created_by uuid null,
 updated_by uuid null,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint source_classifications_profile_source_unique unique(profile_id,source_type,source_key),
 constraint source_classifications_type_shape check (
  (source_type='ledger_account' and source_account_id is not null and inventory_control_account_id is null)
  or
  (source_type='inventory_category' and source_account_id is null)
 )
);
create index if not exists source_classifications_company_profile_idx
 on zakat_private.source_classifications(company_id,profile_id,is_active);

revoke all on zakat_private.source_classifications from public,anon,authenticated;

create or replace function zakat_private.inventory_position_as_of(
 p_company_id uuid,p_product_id uuid,p_warehouse_id uuid,p_as_of date
) returns jsonb
language plpgsql stable
set search_path=pg_catalog,public,zakat_private,pg_temp
as $$
declare
 v_move record;
 v_qty numeric:=0;
 v_value numeric:=0;
 v_cost numeric:=0;
 v_direction text;
 v_unit_cost numeric;
 v_complete boolean:=true;
begin
 for v_move in
  select sm.id,sm.type,sm.quantity,sm.unit_cost,sm.reverses_movement_id,
         original.unit_cost as original_unit_cost,
         coalesce(mtd.direction,case when sm.type in
          ('purchase_in','return_in','transfer_in','adjustment_in','initial_balance','opening_stock','reversal_in','in')
          then 'in' else 'out' end) as direction
  from public.stock_movements sm
  left join public.movement_type_direction mtd on mtd.type=sm.type
  left join public.stock_movements original on original.id=sm.reverses_movement_id
  where sm.company_id=p_company_id and sm.product_id=p_product_id
    and sm.warehouse_id=p_warehouse_id
    and sm.created_at < (p_as_of + 1)::timestamp
  order by sm.created_at,sm.id
 loop
  if v_move.quantity is null or v_move.quantity<=0 then
   v_complete:=false; exit;
  end if;
  if v_move.direction='in' then
   v_unit_cost:=v_move.unit_cost;
   if v_move.type='reversal_in' and (v_unit_cost is null or v_unit_cost=0) then
    v_unit_cost:=v_move.original_unit_cost;
   end if;
   if v_unit_cost is null or v_unit_cost<0 then
    v_complete:=false; exit;
   end if;
   v_value:=v_value+(v_move.quantity*v_unit_cost);
   v_qty:=v_qty+v_move.quantity;
   if v_qty<=0 then v_complete:=false; exit; end if;
   v_cost:=v_value/v_qty;
  elsif v_move.direction='out' then
   if v_qty+0.000001<v_move.quantity or v_qty<=0 then
    v_complete:=false; exit;
   end if;
   v_value:=v_value-(v_move.quantity*v_cost);
   v_qty:=v_qty-v_move.quantity;
   if v_qty<=0.000001 then
    v_qty:=0;v_value:=0;v_cost:=0;
   else
    v_cost:=v_value/v_qty;
   end if;
  else
   v_complete:=false; exit;
  end if;
 end loop;
 if not v_complete then
  return jsonb_build_object('quantity',v_qty,'average_cost',null,'inventory_value',null,'valuation_complete',false);
 end if;
 return jsonb_build_object('quantity',v_qty,'average_cost',case when v_qty>0 then round(v_cost,6) else 0 end,
  'inventory_value',round(v_value,6),'valuation_complete',true);
end;
$$;

create or replace function public.get_company_zakat_source_catalog(
 p_company_id uuid,p_profile_id uuid,p_as_of date
) returns jsonb
language plpgsql security definer
set search_path=pg_catalog,public,private,zakat_private,auth,pg_temp
as $$
declare
 v_actor uuid:=auth.uid();
 v_base_currency text;
 v_accounts jsonb;
 v_inventory jsonb;
begin
 if v_actor is null then raise exception using errcode='42501',message='Authentication required'; end if;
 if not exists(select 1 from public.user_profiles up where up.id=v_actor and up.company_id=p_company_id and coalesce(up.is_active,false))
  and not private.is_platform_admin() then raise exception using errcode='42501',message='Company access denied'; end if;
 if not private.has_company_permission(p_company_id,'zakat','view')
  and not private.has_company_permission(p_company_id,'zakat','manage') then
  raise exception using errcode='42501',message='Missing zakat.view permission';
 end if;
 if p_as_of is null then raise exception using errcode='22023',message='As-of date is required'; end if;
 if not exists(select 1 from zakat_private.company_zakat_profiles p where p.id=p_profile_id and p.company_id=p_company_id) then
  raise exception using errcode='P0002',message='Zakat profile not found for company';
 end if;
 select upper(c.currency_code) into v_base_currency from public.companies c where c.id=p_company_id;
 if v_base_currency is null then raise exception using errcode='P0002',message='Company base currency is missing'; end if;

 with line_amounts as (
  select jd.account_id,jd.party_id,
   upper(coalesce(jd.currency_code,je.currency_code,je.currency,v_base_currency)) as line_currency,
   case
    when jd.base_currency_debit is not null then jd.base_currency_debit
    when upper(coalesce(jd.currency_code,je.currency_code,je.currency,v_base_currency))=v_base_currency then jd.debit
    when coalesce(jd.exchange_rate,je.exchange_rate)>0 then jd.debit*coalesce(jd.exchange_rate,je.exchange_rate)
    else null end as base_debit,
   case
    when jd.base_currency_credit is not null then jd.base_currency_credit
    when upper(coalesce(jd.currency_code,je.currency_code,je.currency,v_base_currency))=v_base_currency then jd.credit
    when coalesce(jd.exchange_rate,je.exchange_rate)>0 then jd.credit*coalesce(jd.exchange_rate,je.exchange_rate)
    else null end as base_credit,
   case when jd.base_currency_debit is null and jd.base_currency_credit is null
     and upper(coalesce(jd.currency_code,je.currency_code,je.currency,v_base_currency))<>v_base_currency
     and coalesce(jd.exchange_rate,je.exchange_rate) is null then 1 else 0 end as missing_fx
  from public.journal_details jd
  join public.journal_entries je on je.id=jd.entry_id
  where je.company_id=p_company_id and je.is_posted=true and coalesce(je.is_deleted,false)=false
    and je.date<=p_as_of
 ), account_totals as (
  select co.id,co.code,co.name,co.name_ar,co.type,co.normal_balance,co.is_parent,co.is_postable,
   coalesce(sum(case when la.base_debit is not null and la.base_credit is not null
     then case when lower(coalesce(co.normal_balance,'debit'))='credit'
       then la.base_credit-la.base_debit else la.base_debit-la.base_credit end end),0)::numeric as balance_amount,
   count(*) filter(where la.missing_fx=1) as missing_fx_count,
   count(distinct la.party_id) filter(where la.party_id is not null) as party_count
  from public.chart_of_accounts co
  left join line_amounts la on la.account_id=co.id
  where co.company_id=p_company_id and co.is_active=true and co.is_postable=true and co.is_parent=false
  group by co.id,co.code,co.name,co.name_ar,co.type,co.normal_balance,co.is_parent,co.is_postable
 )
 select coalesce(jsonb_agg(jsonb_build_object(
   'source_type','ledger_account','source_key',a.id::text,'source_account_id',a.id,
   'code',a.code,'name',a.name,'name_ar',a.name_ar,'account_type',a.type,
   'normal_balance',a.normal_balance,'balance_amount',
     case when a.missing_fx_count>0 then null else round(a.balance_amount,6) end,
   'currency_code',v_base_currency,'missing_fx_count',a.missing_fx_count,'party_count',a.party_count,
   'classification_id',sc.id,'zakat_category_key',sc.zakat_category_key,
   'treatment',sc.treatment,'valuation_method',sc.valuation_method,
   'is_classified',sc.id is not null,'is_active',coalesce(sc.is_active,false),
   'notes',sc.notes
  ) order by a.code,a.name),'[]'::jsonb)
 into v_accounts
 from account_totals a
 left join zakat_private.source_classifications sc
  on sc.profile_id=p_profile_id and sc.source_type='ledger_account' and sc.source_key=a.id::text;

 with product_positions as (
  select distinct sm.product_id,sm.warehouse_id
  from public.stock_movements sm
  where sm.company_id=p_company_id and sm.created_at < (p_as_of+1)::timestamp
 ), valued as (
  select pp.product_id,pp.warehouse_id,
   coalesce(nullif(trim(p.category),''),'__uncategorized__') as category_key,
   p.name as product_name,
   (zakat_private.inventory_position_as_of(p_company_id,pp.product_id,pp.warehouse_id,p_as_of)->>'quantity')::numeric as quantity,
   (zakat_private.inventory_position_as_of(p_company_id,pp.product_id,pp.warehouse_id,p_as_of)->>'average_cost')::numeric as average_cost,
   (zakat_private.inventory_position_as_of(p_company_id,pp.product_id,pp.warehouse_id,p_as_of)->>'inventory_value')::numeric as inventory_value,
   coalesce((zakat_private.inventory_position_as_of(p_company_id,pp.product_id,pp.warehouse_id,p_as_of)->>'valuation_complete')::boolean,false) as valuation_complete
  from product_positions pp join public.products p on p.id=pp.product_id and p.company_id=p_company_id
 ), category_totals as (
  select category_key,count(distinct product_id) product_count,
   coalesce(sum(quantity),0) quantity,
   coalesce(sum(inventory_value) filter(where valuation_complete and quantity>0),0) inventory_value,
   count(*) filter(where quantity>0 and not valuation_complete) unresolved_positions,
   bool_and(valuation_complete or quantity<=0) valuation_complete
  from valued group by category_key
 )
 select coalesce(jsonb_agg(jsonb_build_object(
  'source_type','inventory_category','source_key',ct.category_key,'category_key',ct.category_key,
  'product_count',ct.product_count,'quantity',round(ct.quantity,6),
  'inventory_value',case when ct.valuation_complete then round(ct.inventory_value,6) else null end,
  'currency_code',v_base_currency,'unresolved_positions',ct.unresolved_positions,
  'valuation_complete',ct.valuation_complete,
  'classification_id',sc.id,'zakat_category_key',sc.zakat_category_key,
  'treatment',sc.treatment,'valuation_method',sc.valuation_method,
  'inventory_control_account_id',sc.inventory_control_account_id,
  'is_classified',sc.id is not null,'is_active',coalesce(sc.is_active,false),'notes',sc.notes
 ) order by ct.category_key),'[]'::jsonb)
 into v_inventory
 from category_totals ct
 left join zakat_private.source_classifications sc
  on sc.profile_id=p_profile_id and sc.source_type='inventory_category' and sc.source_key=ct.category_key;

 return jsonb_build_object('company_id',p_company_id,'profile_id',p_profile_id,
  'as_of',p_as_of,'base_currency_code',v_base_currency,
  'accounts',v_accounts,'inventory_categories',v_inventory);
end;
$$;

create or replace function public.save_company_zakat_source_classifications(
 p_company_id uuid,p_profile_id uuid,p_items jsonb
) returns integer
language plpgsql security definer
set search_path=pg_catalog,public,private,zakat_private,auth,pg_temp
as $$
declare
 v_actor uuid:=auth.uid();v_item jsonb;v_type text;v_key text;v_treatment text;
 v_control uuid;v_count integer:=0;
begin
 if v_actor is null then raise exception using errcode='42501',message='Authentication required'; end if;
 if not exists(select 1 from public.user_profiles up where up.id=v_actor and up.company_id=p_company_id and coalesce(up.is_active,false))
  and not private.is_platform_admin() then raise exception using errcode='42501',message='Company access denied'; end if;
 if not private.has_company_permission(p_company_id,'zakat','manage') then
  raise exception using errcode='42501',message='Missing zakat.manage permission';
 end if;
 if jsonb_typeof(p_items)<>'array' then raise exception using errcode='22023',message='Classification items must be an array'; end if;
 if not exists(select 1 from zakat_private.company_zakat_profiles where id=p_profile_id and company_id=p_company_id) then
  raise exception using errcode='P0002',message='Zakat profile not found';
 end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_type:=coalesce(v_item->>'source_type','');
  v_key:=trim(coalesce(v_item->>'source_key',''));
  v_treatment:=coalesce(v_item->>'treatment','');
  v_control:=nullif(v_item->>'inventory_control_account_id','')::uuid;
  if v_type not in ('ledger_account','inventory_category') or v_key='' then
   raise exception using errcode='22023',message='Invalid source type or key';
  end if;
  if v_treatment not in ('included','deducted','excluded','deferred','manual_adjustment') then
   raise exception using errcode='22023',message='Invalid Zakat treatment';
  end if;
  if v_type='ledger_account' then
   if not exists(select 1 from public.chart_of_accounts where id=v_key::uuid and company_id=p_company_id and is_active and is_postable and not is_parent) then
    raise exception using errcode='22023',message='Ledger account does not belong to this company or is not postable';
   end if;
   insert into zakat_private.source_classifications(
    company_id,profile_id,source_type,source_key,source_account_id,zakat_category_key,
    treatment,valuation_method,is_active,notes,created_by,updated_by
   ) values (
    p_company_id,p_profile_id,v_type,v_key,v_key::uuid,
    trim(coalesce(v_item->>'zakat_category_key','uncategorized')),v_treatment,
    coalesce(nullif(trim(v_item->>'valuation_method'),''),'ledger_balance'),
    coalesce((v_item->>'is_active')::boolean,true),nullif(v_item->>'notes',''),v_actor,v_actor
   )
   on conflict(profile_id,source_type,source_key) do update set
    zakat_category_key=excluded.zakat_category_key,treatment=excluded.treatment,
    valuation_method=excluded.valuation_method,is_active=excluded.is_active,
    notes=excluded.notes,updated_by=v_actor,updated_at=now();
  else
   if not exists(select 1 from public.products where company_id=p_company_id
     and coalesce(nullif(trim(category),''),'__uncategorized__')=v_key) then
    raise exception using errcode='22023',message='Inventory category does not exist for this company';
   end if;
   if coalesce((v_item->>'is_active')::boolean,true) and v_treatment in ('included','deducted')
     and v_control is null then
    raise exception using errcode='22023',message='Select the inventory control account to prevent double counting inventory in the general ledger';
   end if;
   if v_control is not null and not exists(select 1 from public.chart_of_accounts
     where id=v_control and company_id=p_company_id and is_active and is_postable and not is_parent) then
    raise exception using errcode='22023',message='Inventory control account does not belong to this company';
   end if;
   insert into zakat_private.source_classifications(
    company_id,profile_id,source_type,source_key,inventory_control_account_id,zakat_category_key,
    treatment,valuation_method,is_active,notes,created_by,updated_by
   ) values (
    p_company_id,p_profile_id,v_type,v_key,v_control,
    trim(coalesce(v_item->>'zakat_category_key','inventory')),
    v_treatment,coalesce(nullif(trim(v_item->>'valuation_method'),''),'moving_average'),
    coalesce((v_item->>'is_active')::boolean,true),nullif(v_item->>'notes',''),v_actor,v_actor
   )
   on conflict(profile_id,source_type,source_key) do update set
    inventory_control_account_id=excluded.inventory_control_account_id,
    zakat_category_key=excluded.zakat_category_key,treatment=excluded.treatment,
    valuation_method=excluded.valuation_method,is_active=excluded.is_active,
    notes=excluded.notes,updated_by=v_actor,updated_at=now();
  end if;
  v_count:=v_count+1;
 end loop;
 return v_count;
end;
$$;

create or replace function public.get_company_zakat_source_snapshot(
 p_company_id uuid,p_profile_id uuid,p_as_of date
) returns jsonb
language plpgsql security definer
set search_path=pg_catalog,public,private,zakat_private,auth,pg_temp
as $$
declare
 v_catalog jsonb;v_item jsonb;v_mapping record;v_lines jsonb:='[]'::jsonb;
 v_unclassified_accounts integer:=0;v_unclassified_inventory integer:=0;
 v_assets numeric:=0;v_liabilities numeric:=0;v_adjustments numeric:=0;
 v_ready boolean:=true;v_controlled_accounts uuid[]:='{}';
 v_amount numeric;v_treatment text;
begin
 if v_actor_is_null(auth.uid()) then raise exception using errcode='42501',message='Authentication required'; end if;
 v_catalog:=public.get_company_zakat_source_catalog(p_company_id,p_profile_id,p_as_of);
 select coalesce(array_agg(distinct inventory_control_account_id) filter(where inventory_control_account_id is not null),'{}')
 into v_controlled_accounts from zakat_private.source_classifications
 where company_id=p_company_id and profile_id=p_profile_id and source_type='inventory_category' and is_active
  and treatment in ('included','deducted');

 for v_item in select value from jsonb_array_elements(v_catalog->'accounts') loop
  if (v_item->>'source_account_id')::uuid=any(v_controlled_accounts) then continue; end if;
  if not coalesce((v_item->>'is_classified')::boolean,false) and
     (coalesce((v_item->>'balance_amount')::numeric,0)<>0 or coalesce((v_item->>'missing_fx_count')::integer,0)>0) then
   v_unclassified_accounts:=v_unclassified_accounts+1;v_ready:=false;continue;
  end if;
  if not coalesce((v_item->>'is_classified')::boolean,false) or not coalesce((v_item->>'is_active')::boolean,false) then continue; end if;
  v_treatment:=v_item->>'treatment';v_amount:=coalesce((v_item->>'balance_amount')::numeric,0);
  if v_treatment in ('included','deducted') and (v_item->>'balance_amount') is null then
   v_ready:=false;continue;
  end if;
  if v_treatment in ('included','deducted') and v_amount<0 then
   v_ready:=false;continue;
  end if;
  if v_treatment='included' then v_assets:=v_assets+v_amount;
  elsif v_treatment='deducted' then v_liabilities:=v_liabilities+v_amount;
  elsif v_treatment='manual_adjustment' then v_adjustments:=v_adjustments+v_amount;
  end if;
  v_lines:=v_lines||jsonb_build_array(jsonb_build_object(
   'line_code','account:'||v_item->>'code','category',v_item->>'zakat_category_key',
   'source_table','journal_details','source_record_id',null,'source_account_id',v_item->>'source_account_id',
   'source_currency_code',v_catalog->>'base_currency_code','source_amount',v_amount,
   'exchange_rate',1,'base_amount',v_amount,'treatment',v_treatment,
   'treatment_reference',v_item->>'name','valuation_method',v_item->>'valuation_method',
   'valuation_date',p_as_of,'notes',v_item->>'notes'
  ));
 end loop;
 for v_item in select value from jsonb_array_elements(v_catalog->'inventory_categories') loop
  if not coalesce((v_item->>'is_classified')::boolean,false) and coalesce((v_item->>'quantity')::numeric,0)<>0 then
   v_unclassified_inventory:=v_unclassified_inventory+1;v_ready:=false;continue;
  end if;
  if not coalesce((v_item->>'is_classified')::boolean,false) or not coalesce((v_item->>'is_active')::boolean,false) then continue; end if;
  v_treatment:=v_item->>'treatment';
  if v_treatment in ('included','deducted') and not coalesce((v_item->>'valuation_complete')::boolean,false) then
   v_ready:=false;continue;
  end if;
  v_amount:=coalesce((v_item->>'inventory_value')::numeric,0);
  if v_treatment='included' then v_assets:=v_assets+v_amount;
  elsif v_treatment='deducted' then v_liabilities:=v_liabilities+v_amount;
  end if;
  v_lines:=v_lines||jsonb_build_array(jsonb_build_object(
   'line_code','inventory:'||v_item->>'category_key','category',v_item->>'zakat_category_key',
   'source_table','product_stock','source_record_id',null,
   'source_account_id',v_item->>'inventory_control_account_id',
   'source_currency_code',v_catalog->>'base_currency_code','source_amount',v_amount,
   'exchange_rate',1,'base_amount',v_amount,'treatment',v_treatment,
   'treatment_reference',v_item->>'category_key','valuation_method',v_item->>'valuation_method',
   'valuation_date',p_as_of,'notes',v_item->>'notes'
  ));
 end loop;
 return v_catalog||jsonb_build_object('ready_for_calculation',v_ready,
  'unclassified_account_count',v_unclassified_accounts,
  'unclassified_inventory_category_count',v_unclassified_inventory,
  'eligible_assets',round(v_assets,6),'deductible_liabilities',round(v_liabilities,6),
  'adjustments',round(v_adjustments,6),'zakatable_base',greatest(round(v_assets-v_liabilities+v_adjustments,6),0),
  'source_lines',v_lines);
end;
$$;

create or replace function public.create_company_zakat_calculation_from_sources(
 p_company_id uuid,p_profile_id uuid,p_period_start date,p_period_end date,
 p_calculation_date date,p_nisab_exchange_rate numeric,p_is_hawl_complete boolean
) returns uuid
language plpgsql security definer
set search_path=pg_catalog,public,private,zakat_private,auth,pg_temp
as $$
declare
 v_profile zakat_private.company_zakat_profiles%rowtype;
 v_snapshot jsonb;v_line jsonb;v_id uuid;v_base numeric;v_nisab_base numeric;
 v_nisab_fx numeric;v_nisab_met boolean;v_amount numeric;
begin
 if auth.uid() is null then raise exception using errcode='42501',message='Authentication required'; end if;
 if not exists(select 1 from public.user_profiles up where up.id=auth.uid() and up.company_id=p_company_id and coalesce(up.is_active,false))
  and not private.is_platform_admin() then raise exception using errcode='42501',message='Company access denied'; end if;
 if not private.has_company_permission(p_company_id,'zakat','manage') then raise exception using errcode='42501',message='Missing zakat.manage permission'; end if;
 if p_period_start is null or p_period_end is null or p_calculation_date is null or p_period_end<p_period_start
  or p_is_hawl_complete is null then raise exception using errcode='22023',message='Invalid period or missing explicit hawl assessment'; end if;
 select * into v_profile from zakat_private.company_zakat_profiles
 where id=p_profile_id and company_id=p_company_id and is_active and verification_status='verified'
 for share;
 if not found then raise exception using errcode='22023',message='A verified active Zakat framework is required'; end if;
 if p_calculation_date<p_period_start or p_calculation_date>p_period_end then
  raise exception using errcode='22023',message='Calculation date must fall within the assessment period';
 end if;
 if p_calculation_date<v_profile.effective_from or (v_profile.effective_to is not null and p_calculation_date>v_profile.effective_to) then
  raise exception using errcode='22023',message='Framework is not effective on calculation date';
 end if;
 v_snapshot:=public.get_company_zakat_source_snapshot(p_company_id,p_profile_id,p_period_end);
 if not coalesce((v_snapshot->>'ready_for_calculation')::boolean,false) then
  raise exception using errcode='22023',message='Source classification or valuation is incomplete; review the source snapshot before calculation';
 end if;
 if v_profile.nisab_amount is null or v_profile.rate is null or v_profile.nisab_basis is null or v_profile.nisab_currency_code is null then
  raise exception using errcode='22023',message='Verified nisab basis, amount, currency and rate are required';
 end if;
 if v_profile.nisab_currency_code=v_profile.base_currency_code then v_nisab_fx:=1;
 else
  v_nisab_fx:=p_nisab_exchange_rate;
  if v_nisab_fx is null or v_nisab_fx<=0 then raise exception using errcode='22023',message='A valid nisab-to-base exchange rate is required'; end if;
 end if;
 v_nisab_base:=round(v_profile.nisab_amount*v_nisab_fx,6);
 v_base:=greatest((v_snapshot->>'zakatable_base')::numeric,0);
 v_nisab_met:=v_base>=v_nisab_base;
 v_amount:=case when v_base>0 and v_nisab_met and p_is_hawl_complete then round(v_base*v_profile.rate/100,6) else 0 end;
 insert into zakat_private.calculations(
  company_id,profile_id,period_start,period_end,calculation_date,currency_code,
  eligible_assets,deductible_liabilities,adjustments,zakatable_base,nisab_amount,
  nisab_source_amount,nisab_source_currency_code,nisab_exchange_rate,applied_rate,
  day_count_basis,amount_due,is_nisab_met,is_hawl_complete,status,
  input_snapshot,rules_snapshot,calculation_notes,created_by
 ) values (
  p_company_id,p_profile_id,p_period_start,p_period_end,p_calculation_date,
  v_profile.base_currency_code,(v_snapshot->>'eligible_assets')::numeric,
  (v_snapshot->>'deductible_liabilities')::numeric,(v_snapshot->>'adjustments')::numeric,
  v_base,v_nisab_base,v_profile.nisab_amount,v_profile.nisab_currency_code,v_nisab_fx,
  v_profile.rate,v_profile.day_count_basis,v_amount,v_nisab_met,p_is_hawl_complete,'calculated',
  v_snapshot,to_jsonb(v_profile),'Calculated from posted ledger balances and historical inventory positions',auth.uid()
 ) returning id into v_id;
 for v_line in select value from jsonb_array_elements(v_snapshot->'source_lines') loop
  insert into zakat_private.calculation_lines(
   calculation_id,line_code,category,source_table,source_record_id,source_account_id,
   source_currency_code,source_amount,exchange_rate,base_amount,treatment,treatment_reference,
   valuation_method,valuation_date,notes
  ) values (
   v_id,v_line->>'line_code',v_line->>'category',v_line->>'source_table',
   nullif(v_line->>'source_record_id','')::uuid,
   nullif(v_line->>'source_account_id','')::uuid,
   v_line->>'source_currency_code',(v_line->>'source_amount')::numeric,
   (v_line->>'exchange_rate')::numeric,(v_line->>'base_amount')::numeric,
   v_line->>'treatment',v_line->>'treatment_reference',v_line->>'valuation_method',
   (v_line->>'valuation_date')::date,v_line->>'notes'
  );
 end loop;
 return v_id;
end;
$$;

revoke all on function public.get_company_zakat_source_catalog(uuid,uuid,date) from public,anon;
revoke all on function public.save_company_zakat_source_classifications(uuid,uuid,jsonb) from public,anon;
revoke all on function public.get_company_zakat_source_snapshot(uuid,uuid,date) from public,anon;
revoke all on function public.create_company_zakat_calculation_from_sources(uuid,uuid,date,date,date,numeric,boolean) from public,anon;
grant execute on function public.get_company_zakat_source_catalog(uuid,uuid,date) to authenticated;
grant execute on function public.save_company_zakat_source_classifications(uuid,uuid,jsonb) to authenticated;
grant execute on function public.get_company_zakat_source_snapshot(uuid,uuid,date) to authenticated;
grant execute on function public.create_company_zakat_calculation_from_sources(uuid,uuid,date,date,date,numeric,boolean) to authenticated;

comment on table zakat_private.source_classifications is
 'Per-profile mapping of real ledger accounts and inventory categories to jurisdiction-specific Zakat treatments; never shared between frameworks.';
