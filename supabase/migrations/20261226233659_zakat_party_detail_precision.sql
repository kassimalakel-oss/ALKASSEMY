-- Party balances must come from the journal detail line itself, not the journal header.
-- Header party_id can describe the document while cash/revenue/inventory lines are not receivable/payable subledger lines.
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
  select jd.account_id,jd.party_id party_id,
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


revoke all on function public.get_company_zakat_source_catalog(uuid,uuid,date) from public,anon;
grant execute on function public.get_company_zakat_source_catalog(uuid,uuid,date) to authenticated;
