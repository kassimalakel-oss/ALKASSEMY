-- Fix source snapshot authentication guard and retain profile/company scoping.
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
 v_ready boolean:=true;v_controlled_accounts uuid[]:='{}';
 v_amount numeric;v_treatment text;
begin
 if auth.uid() is null then raise exception using errcode='42501',message='Authentication required'; end if;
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
  if v_treatment in ('included','deducted') and ((v_item->>'balance_amount') is null or v_amount<0) then
   v_ready:=false;continue;
  end if;
  if v_treatment='included' then v_assets:=v_assets+v_amount;
  elsif v_treatment='deducted' then v_liabilities:=v_liabilities+v_amount;
  elsif v_treatment='manual_adjustment' then v_adjustments:=v_adjustments+v_amount;
  end if;
  v_lines:=v_lines||jsonb_build_array(jsonb_build_object(
   'line_code','account:'||(v_item->>'code'),'category',v_item->>'zakat_category_key',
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
   'line_code','inventory:'||(v_item->>'category_key'),'category',v_item->>'zakat_category_key',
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
revoke all on function public.get_company_zakat_source_snapshot(uuid,uuid,date) from public,anon;
grant execute on function public.get_company_zakat_source_snapshot(uuid,uuid,date) to authenticated;
