-- Tighten source snapshot completeness, zero-amount FX handling and reversal valuation.

create or replace function zakat_private.inventory_position_as_of(
 p_company_id uuid,p_product_id uuid,p_warehouse_id uuid,p_as_of date
) returns jsonb
language plpgsql stable
set search_path=pg_catalog,public,zakat_private,pg_temp
as $$
declare
 v_move record;v_qty numeric:=0;v_value numeric:=0;v_cost numeric:=0;
 v_direction text;v_unit_cost numeric;v_complete boolean:=true;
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
    and sm.warehouse_id is not distinct from p_warehouse_id
    and sm.created_at < (p_as_of+1)::timestamp
  order by sm.created_at,sm.id
 loop
  if v_move.quantity is null or v_move.quantity<=0 then v_complete:=false;exit;end if;
  if v_move.direction='in' then
   v_unit_cost:=v_move.unit_cost;
   if v_move.type='reversal_in' and (v_unit_cost is null or v_unit_cost=0) then
    v_unit_cost:=v_move.original_unit_cost;
   end if;
   if v_unit_cost is null or v_unit_cost<0 then v_complete:=false;exit;end if;
   v_value:=v_value+(v_move.quantity*v_unit_cost);v_qty:=v_qty+v_move.quantity;
   if v_qty<=0 then v_complete:=false;exit;end if;
   v_cost:=v_value/v_qty;
  elsif v_move.direction='out' then
   if v_qty+0.000001<v_move.quantity or v_qty<=0 then v_complete:=false;exit;end if;
   if v_move.type='reversal_out' then
    v_unit_cost:=v_move.unit_cost;
    if v_unit_cost is null or v_unit_cost=0 then v_unit_cost:=v_move.original_unit_cost;end if;
    if v_unit_cost is null or v_unit_cost<0 then v_complete:=false;exit;end if;
    v_value:=v_value-(v_move.quantity*v_unit_cost);
   else
    v_value:=v_value-(v_move.quantity*v_cost);
   end if;
   v_qty:=v_qty-v_move.quantity;
   if v_value < -0.000001 then v_complete:=false;exit;end if;
   if v_qty<=0.000001 then v_qty:=0;v_value:=0;v_cost:=0;
   else v_cost:=v_value/v_qty;end if;
  else v_complete:=false;exit;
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
declare v_actor uuid:=auth.uid();v_base_currency text;v_accounts jsonb;v_inventory jsonb;
begin
 if v_actor is null then raise exception using errcode='42501',message='Authentication required';end if;
 if not exists(select 1 from public.user_profiles up where up.id=v_actor and up.company_id=p_company_id and coalesce(up.is_active,false))
  and not private.is_platform_admin() then raise exception using errcode='42501',message='Company access denied';end if;
 if not private.has_company_permission(p_company_id,'zakat','view')
  and not private.has_company_permission(p_company_id,'zakat','manage') then
  raise exception using errcode='42501',message='Missing zakat.view permission';
 end if;
 if p_as_of is null then raise exception using errcode='22023',message='As-of date is required';end if;
 if not exists(select 1 from zakat_private.company_zakat_profiles where id=p_profile_id and company_id=p_company_id) then
  raise exception using errcode='P0002',message='Zakat profile not found for company';
 end if;
 select upper(currency_code) into v_base_currency from public.companies where id=p_company_id;
 if v_base_currency is null then raise exception using errcode='P0002',message='Company base currency is missing';end if;

 with line_amounts as (
  select jd.account_id,coalesce(jd.party_id,je.party_id) party_id,
   upper(coalesce(jd.currency_code,je.currency_code,je.currency,v_base_currency)) line_currency,
   case when jd.base_currency_debit is not null then jd.base_currency_debit
    when coalesce(jd.debit,0)=0 then 0
    when upper(coalesce(jd.currency_code,je.currency_code,je.currency,v_base_currency))=v_base_currency then jd.debit
    when coalesce(jd.exchange_rate,je.exchange_rate)>0 then jd.debit*coalesce(jd.exchange_rate,je.exchange_rate) else null end base_debit,
   case when jd.base_currency_credit is not null then jd.base_currency_credit
    when coalesce(jd.credit,0)=0 then 0
    when upper(coalesce(jd.currency_code,je.currency_code,je.currency,v_base_currency))=v_base_currency then jd.credit
    when coalesce(jd.exchange_rate,je.exchange_rate)>0 then jd.credit*coalesce(jd.exchange_rate,je.exchange_rate) else null end base_credit,
   case when upper(coalesce(jd.currency_code,je.currency_code,je.currency,v_base_currency))<>v_base_currency
     and coalesce(jd.exchange_rate,je.exchange_rate) is null
     and ((jd.base_currency_debit is null and coalesce(jd.debit,0)<>0)
       or (jd.base_currency_credit is null and coalesce(jd.credit,0)<>0))
    then 1 else 0 end missing_fx
  from public.journal_details jd join public.journal_entries je on je.id=jd.entry_id
  where je.company_id=p_company_id and je.is_posted=true and coalesce(je.is_deleted,false)=false and je.date<=p_as_of
 ), account_totals as (
  select co.id,co.code,co.name,co.name_ar,co.type,co.normal_balance,
   coalesce(sum(case when la.base_debit is not null and la.base_credit is not null
    then case when lower(coalesce(co.normal_balance,'debit'))='credit' then la.base_credit-la.base_debit else la.base_debit-la.base_credit end end),0)::numeric balance_amount,
   count(*) filter(where la.missing_fx=1) missing_fx_count,
   count(distinct la.party_id) filter(where la.party_id is not null) party_count
  from public.chart_of_accounts co left join line_amounts la on la.account_id=co.id
  where co.company_id=p_company_id and co.is_active=true and co.is_postable=true and co.is_parent=false
  group by co.id,co.code,co.name,co.name_ar,co.type,co.normal_balance
 ), party_totals as (
  select la.account_id,la.party_id,
   coalesce(p.full_name,p.company_name,concat_ws(' ',p.first_name,p.last_name),'Unidentified party') party_name,
   sum(case when la.base_debit is not null and la.base_credit is not null
    then case when lower(coalesce(co.normal_balance,'debit'))='credit' then la.base_credit-la.base_debit else la.base_debit-la.base_credit end end) balance_amount
  from line_amounts la join public.chart_of_accounts co on co.id=la.account_id
  left join public.parties p on p.id=la.party_id and p.company_id=p_company_id
  where la.party_id is not null group by la.account_id,la.party_id,p.full_name,p.company_name,p.first_name,p.last_name,co.normal_balance
 )
 select coalesce(jsonb_agg(jsonb_build_object(
  'source_type','ledger_account','source_key',a.id::text,'source_account_id',a.id,
  'code',a.code,'name',a.name,'name_ar',a.name_ar,'account_type',a.type,'normal_balance',a.normal_balance,
  'balance_amount',case when a.missing_fx_count>0 then null else round(a.balance_amount,6) end,
  'currency_code',v_base_currency,'missing_fx_count',a.missing_fx_count,'party_count',a.party_count,
  'party_balances',coalesce((select jsonb_agg(jsonb_build_object('party_id',pt.party_id,'party_name',pt.party_name,'balance_amount',round(pt.balance_amount,6)) order by pt.party_name) from party_totals pt where pt.account_id=a.id),'[]'::jsonb),
  'classification_id',sc.id,'zakat_category_key',sc.zakat_category_key,'treatment',sc.treatment,
  'valuation_method',sc.valuation_method,'is_classified',sc.id is not null,
  'is_active',coalesce(sc.is_active,false),'notes',sc.notes
 ) order by a.code,a.name),'[]'::jsonb)
 into v_accounts from account_totals a
 left join zakat_private.source_classifications sc
  on sc.profile_id=p_profile_id and sc.source_type='ledger_account' and sc.source_key=a.id::text;

 with product_positions as (
  select product_id,warehouse_id from public.stock_movements
   where company_id=p_company_id and created_at < (p_as_of+1)::timestamp
  union
  select product_id,warehouse_id from public.product_stock where company_id=p_company_id
 ), valued as (
  select pp.product_id,pp.warehouse_id,coalesce(nullif(trim(p.category),''),'__uncategorized__') category_key,
   p.name product_name,(pos.data->>'quantity')::numeric quantity,
   (pos.data->>'average_cost')::numeric average_cost,(pos.data->>'inventory_value')::numeric inventory_value,
   coalesce((pos.data->>'valuation_complete')::boolean,false) valuation_complete,
   coalesce(ps.quantity,0)::numeric current_stock_quantity,
   case when p_as_of>=current_date then abs(coalesce(ps.quantity,0)-(pos.data->>'quantity')::numeric)>0.0001 else false end stock_balance_mismatch
  from product_positions pp join public.products p on p.id=pp.product_id and p.company_id=p_company_id
  cross join lateral (select zakat_private.inventory_position_as_of(p_company_id,pp.product_id,pp.warehouse_id,p_as_of) data) pos
  left join public.product_stock ps on ps.company_id=p_company_id and ps.product_id=pp.product_id
   and ps.warehouse_id is not distinct from pp.warehouse_id
 ), category_totals as (
  select category_key,count(distinct product_id) product_count,coalesce(sum(quantity),0) quantity,
   coalesce(sum(inventory_value) filter(where valuation_complete and not stock_balance_mismatch and quantity>0),0) inventory_value,
   count(*) filter(where quantity<0 or (quantity>0 and not valuation_complete) or stock_balance_mismatch) unresolved_positions,
   bool_and(valuation_complete and not stock_balance_mismatch and quantity>=0) valuation_complete
  from valued group by category_key
  having abs(coalesce(sum(quantity),0))>0.000001
    or count(*) filter(where quantity<0 or (quantity>0 and not valuation_complete) or stock_balance_mismatch)>0
 )
 select coalesce(jsonb_agg(jsonb_build_object(
  'source_type','inventory_category','source_key',ct.category_key,'category_key',ct.category_key,
  'product_count',ct.product_count,'quantity',round(ct.quantity,6),
  'inventory_value',case when ct.valuation_complete then round(ct.inventory_value,6) else null end,
  'currency_code',v_base_currency,'unresolved_positions',ct.unresolved_positions,'valuation_complete',ct.valuation_complete,
  'classification_id',sc.id,'zakat_category_key',sc.zakat_category_key,'treatment',sc.treatment,
  'valuation_method',sc.valuation_method,'inventory_control_account_id',sc.inventory_control_account_id,
  'is_classified',sc.id is not null,'is_active',coalesce(sc.is_active,false),'notes',sc.notes
 ) order by ct.category_key),'[]'::jsonb)
 into v_inventory from category_totals ct
 left join zakat_private.source_classifications sc
  on sc.profile_id=p_profile_id and sc.source_type='inventory_category' and sc.source_key=ct.category_key;

 return jsonb_build_object('company_id',p_company_id,'profile_id',p_profile_id,'as_of',p_as_of,
  'base_currency_code',v_base_currency,'accounts',v_accounts,'inventory_categories',v_inventory);
end;
$$;

create or replace function public.get_company_zakat_source_snapshot(
 p_company_id uuid,p_profile_id uuid,p_as_of date
) returns jsonb
language plpgsql security definer
set search_path=pg_catalog,public,private,zakat_private,auth,pg_temp
as $$
declare
 v_catalog jsonb;v_item jsonb;v_lines jsonb:='[]'::jsonb;
 v_unclassified_accounts integer:=0;v_unclassified_inventory integer:=0;
 v_assets numeric:=0;v_liabilities numeric:=0;v_adjustments numeric:=0;
 v_ready boolean:=true;v_controlled_accounts uuid[]:='{}';v_amount numeric;v_treatment text;
begin
 if auth.uid() is null then raise exception using errcode='42501',message='Authentication required';end if;
 v_catalog:=public.get_company_zakat_source_catalog(p_company_id,p_profile_id,p_as_of);
 select coalesce(array_agg(distinct inventory_control_account_id) filter(where inventory_control_account_id is not null),'{}')
 into v_controlled_accounts from zakat_private.source_classifications
 where company_id=p_company_id and profile_id=p_profile_id and source_type='inventory_category'
  and is_active and treatment in ('included','deducted');

 for v_item in select value from jsonb_array_elements(v_catalog->'accounts') loop
  if (v_item->>'source_account_id')::uuid=any(v_controlled_accounts) then continue;end if;
  if not coalesce((v_item->>'is_classified')::boolean,false) and
   (coalesce((v_item->>'balance_amount')::numeric,0)<>0 or coalesce((v_item->>'missing_fx_count')::integer,0)>0) then
   v_unclassified_accounts:=v_unclassified_accounts+1;v_ready:=false;continue;
  end if;
  if not coalesce((v_item->>'is_classified')::boolean,false) or not coalesce((v_item->>'is_active')::boolean,false) then continue;end if;
  v_treatment:=v_item->>'treatment';v_amount:=coalesce((v_item->>'balance_amount')::numeric,0);
  if v_treatment in ('included','deducted') and ((v_item->>'balance_amount') is null or v_amount<0) then v_ready:=false;continue;end if;
  if v_treatment='included' then v_assets:=v_assets+v_amount;
  elsif v_treatment='deducted' then v_liabilities:=v_liabilities+v_amount;
  elsif v_treatment='manual_adjustment' then v_adjustments:=v_adjustments+v_amount;end if;
  v_lines:=v_lines||jsonb_build_array(jsonb_build_object(
   'line_code','account:'||(v_item->>'code'),'category',v_item->>'zakat_category_key',
   'source_table','journal_details','source_record_id',null,'source_account_id',v_item->>'source_account_id',
   'source_currency_code',v_catalog->>'base_currency_code','source_amount',v_amount,'exchange_rate',1,
   'base_amount',v_amount,'treatment',v_treatment,'treatment_reference',v_item->>'name',
   'valuation_method',v_item->>'valuation_method','valuation_date',p_as_of,'notes',v_item->>'notes'
  ));
 end loop;
 for v_item in select value from jsonb_array_elements(v_catalog->'inventory_categories') loop
  if not coalesce((v_item->>'is_classified')::boolean,false) and
   (coalesce((v_item->>'quantity')::numeric,0)<>0 or coalesce((v_item->>'unresolved_positions')::integer,0)>0) then
   v_unclassified_inventory:=v_unclassified_inventory+1;v_ready:=false;continue;
  end if;
  if not coalesce((v_item->>'is_classified')::boolean,false) or not coalesce((v_item->>'is_active')::boolean,false) then continue;end if;
  v_treatment:=v_item->>'treatment';
  if v_treatment in ('included','deducted') and not coalesce((v_item->>'valuation_complete')::boolean,false) then v_ready:=false;continue;end if;
  v_amount:=coalesce((v_item->>'inventory_value')::numeric,0);
  if v_treatment='included' then v_assets:=v_assets+v_amount;elsif v_treatment='deducted' then v_liabilities:=v_liabilities+v_amount;end if;
  v_lines:=v_lines||jsonb_build_array(jsonb_build_object(
   'line_code','inventory:'||(v_item->>'category_key'),'category',v_item->>'zakat_category_key',
   'source_table','product_stock','source_record_id',null,'source_account_id',v_item->>'inventory_control_account_id',
   'source_currency_code',v_catalog->>'base_currency_code','source_amount',v_amount,'exchange_rate',1,
   'base_amount',v_amount,'treatment',v_treatment,'treatment_reference',v_item->>'category_key',
   'valuation_method',v_item->>'valuation_method','valuation_date',p_as_of,'notes',v_item->>'notes'
  ));
 end loop;
 if jsonb_array_length(v_lines)=0 then v_ready:=false;end if;
 return v_catalog||jsonb_build_object('ready_for_calculation',v_ready,
  'unclassified_account_count',v_unclassified_accounts,'unclassified_inventory_category_count',v_unclassified_inventory,
  'source_line_count',jsonb_array_length(v_lines),
  'eligible_assets',round(v_assets,6),'deductible_liabilities',round(v_liabilities,6),
  'adjustments',round(v_adjustments,6),'zakatable_base',greatest(round(v_assets-v_liabilities+v_adjustments,6),0),
  'source_lines',v_lines);
end;
$$;

revoke all on function public.get_company_zakat_source_catalog(uuid,uuid,date) from public,anon;
revoke all on function public.get_company_zakat_source_snapshot(uuid,uuid,date) from public,anon;
grant execute on function public.get_company_zakat_source_catalog(uuid,uuid,date) to authenticated;
grant execute on function public.get_company_zakat_source_snapshot(uuid,uuid,date) to authenticated;
