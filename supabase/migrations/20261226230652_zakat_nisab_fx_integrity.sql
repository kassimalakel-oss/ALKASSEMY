-- Preserve source nisab currency and enforce date/FX consistency in calculations.
alter table zakat_private.calculations
 add column if not exists nisab_source_amount numeric(20,6),
 add column if not exists nisab_source_currency_code char(3),
 add column if not exists nisab_exchange_rate numeric(24,12);

create or replace function public.create_company_zakat_calculation(p_calculation jsonb,p_lines jsonb)
returns uuid language plpgsql security definer
set search_path=pg_catalog,public,private,zakat_private,auth,pg_temp
as $$
declare
 v_actor uuid:=auth.uid(); v_company_id uuid; v_profile_id uuid; v_calculation_id uuid;
 v_profile zakat_private.company_zakat_profiles%rowtype;
 v_start date; v_end date; v_date date; v_currency text;
 v_assets numeric(20,6):=0; v_liabilities numeric(20,6):=0; v_adjustments numeric(20,6):=0;
 v_base numeric(20,6); v_nisab_met boolean; v_hawl boolean; v_amount numeric(20,6);
 v_nisab_fx numeric(24,12); v_nisab_base numeric(20,6); v_expected_nisab_met boolean;
 v_line jsonb; v_treatment text; v_line_amount numeric(20,6); v_total_lines integer:=0;
begin
 if v_actor is null then raise exception using errcode='42501',message='Authentication required'; end if;
 if jsonb_typeof(p_calculation)<>'object' or jsonb_typeof(p_lines)<>'array' then raise exception using errcode='22023',message='Invalid calculation payload'; end if;
 v_company_id:=nullif(p_calculation->>'company_id','')::uuid;
 v_profile_id:=nullif(p_calculation->>'profile_id','')::uuid;
 if v_company_id is null or v_profile_id is null then raise exception using errcode='22023',message='Company and profile are required'; end if;
 if not exists(select 1 from public.user_profiles up where up.id=v_actor and up.company_id=v_company_id and coalesce(up.is_active,false))
    and not private.is_platform_admin() then raise exception using errcode='42501',message='Company access denied'; end if;
 if not private.has_company_permission(v_company_id,'zakat','manage') then raise exception using errcode='42501',message='Missing zakat.manage permission'; end if;
 select * into v_profile from zakat_private.company_zakat_profiles
 where id=v_profile_id and company_id=v_company_id and is_active and verification_status='verified';
 if not found then raise exception using errcode='22023',message='A verified active company framework is required'; end if;

 v_start:=(p_calculation->>'period_start')::date;
 v_end:=(p_calculation->>'period_end')::date;
 v_date:=(p_calculation->>'calculation_date')::date;
 v_currency:=upper(trim(coalesce(p_calculation->>'currency_code','')));
 v_nisab_met:=(p_calculation->>'is_nisab_met')::boolean;
 v_hawl:=(p_calculation->>'is_hawl_complete')::boolean;
 if v_start is null or v_end is null or v_date is null or v_end<v_start then raise exception using errcode='22023',message='Invalid calculation period'; end if;
 if v_date<v_profile.effective_from or (v_profile.effective_to is not null and v_date>v_profile.effective_to) then
  raise exception using errcode='22023',message='Framework is not effective on the calculation date';
 end if;
 if v_currency<>v_profile.base_currency_code then raise exception using errcode='22023',message='Calculation currency must equal profile base currency'; end if;
 if v_profile.nisab_amount is null or v_profile.rate is null or v_nisab_met is null or v_hawl is null then
  raise exception using errcode='22023',message='Verified nisab, rate and explicit hawl assessment are required';
 end if;
 if v_profile.nisab_currency_code=v_profile.base_currency_code then
  v_nisab_fx:=1;
 else
  v_nisab_fx:=nullif(p_calculation->>'nisab_exchange_rate','')::numeric;
  if v_nisab_fx is null or v_nisab_fx<=0 then
   raise exception using errcode='22023',message='A dated positive nisab-to-base exchange rate is required';
  end if;
 end if;
 v_nisab_base:=round(v_profile.nisab_amount*v_nisab_fx,6);
 if nullif(p_calculation->>'nisab_amount_base','') is not null
    and abs((p_calculation->>'nisab_amount_base')::numeric-v_nisab_base)>0.000001 then
  raise exception using errcode='22023',message='Converted nisab does not match the verified framework and exchange rate';
 end if;
 if jsonb_array_length(p_lines)=0 then raise exception using errcode='22023',message='At least one auditable source line is required'; end if;
 for v_line in select value from jsonb_array_elements(p_lines) loop
  v_total_lines:=v_total_lines+1; v_treatment:=coalesce(v_line->>'treatment','');
  v_line_amount:=(v_line->>'base_amount')::numeric;
  if v_line_amount is null or (v_line_amount<0 and v_treatment<>'manual_adjustment') then
   raise exception using errcode='22023',message='Only manual adjustments may be negative';
  end if;
  if v_treatment='included' then v_assets:=v_assets+v_line_amount;
  elsif v_treatment='deducted' then v_liabilities:=v_liabilities+v_line_amount;
  elsif v_treatment='manual_adjustment' then v_adjustments:=v_adjustments+v_line_amount;
  elsif v_treatment not in ('excluded','deferred') then raise exception using errcode='22023',message='Unsupported line treatment';
  end if;
 end loop;
 v_base:=greatest(v_assets-v_liabilities+v_adjustments,0);
 v_expected_nisab_met:=(v_base>=v_nisab_base);
 if v_nisab_met is distinct from v_expected_nisab_met then
  raise exception using errcode='22023',message='Nisab assessment conflicts with the calculated zakatable base and converted threshold';
 end if;
 v_amount:=case when v_base>0 and v_nisab_met and v_hawl then round(v_base*v_profile.rate/100,6) else 0 end;
 insert into zakat_private.calculations(
  company_id,profile_id,period_start,period_end,calculation_date,currency_code,
  eligible_assets,deductible_liabilities,adjustments,zakatable_base,nisab_amount,
  nisab_source_amount,nisab_source_currency_code,nisab_exchange_rate,applied_rate,
  day_count_basis,amount_due,is_nisab_met,is_hawl_complete,status,input_snapshot,
  rules_snapshot,calculation_notes,created_by
 ) values (
  v_company_id,v_profile_id,v_start,v_end,v_date,v_currency,v_assets,v_liabilities,v_adjustments,
  v_base,v_nisab_base,v_profile.nisab_amount,v_profile.nisab_currency_code,v_nisab_fx,
  v_profile.rate,v_profile.day_count_basis,v_amount,v_nisab_met,v_hawl,'calculated',
  jsonb_build_object('source_line_count',v_total_lines,'currency_code',v_currency,
    'nisab_source_amount',v_profile.nisab_amount,'nisab_source_currency',v_profile.nisab_currency_code,
    'nisab_exchange_rate',v_nisab_fx,'nisab_amount_base',v_nisab_base),
  to_jsonb(v_profile),'',v_actor
 ) returning id into v_calculation_id;
 for v_line in select value from jsonb_array_elements(p_lines) loop
  insert into zakat_private.calculation_lines(
   calculation_id,line_code,category,source_table,source_record_id,source_account_id,
   source_currency_code,source_amount,exchange_rate,base_amount,treatment,treatment_reference,
   valuation_method,valuation_date,notes
  ) values (
   v_calculation_id,trim(coalesce(v_line->>'line_code','unspecified')),
   trim(coalesce(v_line->>'category','uncategorized')),nullif(v_line->>'source_table',''),
   nullif(v_line->>'source_record_id','')::uuid,nullif(v_line->>'source_account_id','')::uuid,
   nullif(upper(v_line->>'source_currency_code'),''),
   coalesce(nullif(v_line->>'source_amount','')::numeric,0),
   nullif(v_line->>'exchange_rate','')::numeric,(v_line->>'base_amount')::numeric,
   v_line->>'treatment',nullif(v_line->>'treatment_reference',''),
   nullif(v_line->>'valuation_method',''),nullif(v_line->>'valuation_date','')::date,
   nullif(v_line->>'notes','')
  );
 end loop;
 return v_calculation_id;
end;
$$;

revoke all on function public.create_company_zakat_calculation(jsonb,jsonb) from public,anon;
grant execute on function public.create_company_zakat_calculation(jsonb,jsonb) to authenticated;
