-- Secure company-scoped Zakat workflows.
-- Does not expose zakat_private tables and does not alter existing RLS policies.
-- Company roles receive only the explicit zakat permissions assigned by an administrator.

insert into public.permissions(module, action, name, name_ar, description, is_active)
select v.module, v.action, v.name, v.name_ar, v.description, true
from (values
 ('zakat','view','zakat.view','عرض ملف الزكاة واحتساباته','View company Zakat profiles and calculations'),
 ('zakat','manage','zakat.manage','إدارة إعدادات الزكاة وإنشاء الاحتسابات','Create and maintain draft Zakat profiles and calculations'),
 ('zakat','review','zakat.review','مراجعة احتساب الزكاة','Review Zakat calculations'),
 ('zakat','approve','zakat.approve','اعتماد احتساب الزكاة','Approve Zakat calculations before any accounting posting')
) as v(module,action,name,name_ar,description)
where not exists (
 select 1 from public.permissions p where p.module=v.module and p.action=v.action
);

create or replace function public.get_company_zakat_profiles(p_company_id uuid)
returns setof jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, private, zakat_private, auth, pg_temp
as $$
declare v_actor uuid := auth.uid();
begin
 if v_actor is null then raise exception using errcode='42501', message='Authentication required'; end if;
 if not exists (
   select 1 from public.user_profiles up
   where up.id=v_actor and up.company_id=p_company_id and coalesce(up.is_active,false)
 ) and not private.is_platform_admin() then
   raise exception using errcode='42501', message='Company access denied';
 end if;
 if not private.has_company_permission(p_company_id,'zakat','view')
    and not private.has_company_permission(p_company_id,'zakat','manage') then
   raise exception using errcode='42501', message='Missing zakat.view permission';
 end if;
 return query
 select to_jsonb(p) - 'created_by'
 from zakat_private.company_zakat_profiles p
 where p.company_id=p_company_id
 order by p.effective_from desc, p.created_at desc;
end;
$$;

create or replace function public.create_company_zakat_profile(p_profile jsonb)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public, private, zakat_private, auth, pg_temp
as $$
declare
 v_actor uuid := auth.uid();
 v_company_id uuid;
 v_id uuid;
 v_country text;
 v_currency text;
 v_nisab_currency text;
 v_effective_from date;
 v_method text;
 v_calendar text;
 v_framework text;
 v_rules jsonb;
begin
 if v_actor is null then raise exception using errcode='42501', message='Authentication required'; end if;
 if jsonb_typeof(p_profile) <> 'object' then raise exception using errcode='22023', message='Profile payload must be an object'; end if;
 v_company_id := nullif(p_profile->>'company_id','')::uuid;
 if v_company_id is null then raise exception using errcode='22023', message='company_id is required'; end if;
 if not exists (select 1 from public.user_profiles up where up.id=v_actor and up.company_id=v_company_id and coalesce(up.is_active,false))
    and not private.is_platform_admin() then
   raise exception using errcode='42501', message='Company access denied';
 end if;
 if not private.has_company_permission(v_company_id,'zakat','manage') then
   raise exception using errcode='42501', message='Missing zakat.manage permission';
 end if;

 v_country := upper(trim(coalesce(p_profile->>'country_code','')));
 v_currency := upper(trim(coalesce(p_profile->>'base_currency_code','')));
 v_nisab_currency := nullif(upper(trim(coalesce(p_profile->>'nisab_currency_code',''))),'');
 v_effective_from := nullif(p_profile->>'effective_from','')::date;
 v_method := coalesce(p_profile->>'calculation_method','');
 v_calendar := coalesce(p_profile->>'calendar_type','');
 v_framework := trim(coalesce(p_profile->>'framework_key',''));
 v_rules := coalesce(p_profile->'ruleset','{}'::jsonb);

 if v_country !~ '^[A-Z]{2}$' then raise exception using errcode='22023', message='Invalid ISO country code'; end if;
 if v_currency !~ '^[A-Z]{3}$' then raise exception using errcode='22023', message='Invalid ISO base currency'; end if;
 if v_nisab_currency is not null and v_nisab_currency !~ '^[A-Z]{3}$' then raise exception using errcode='22023', message='Invalid nisab currency'; end if;
 if v_effective_from is null then raise exception using errcode='22023', message='effective_from is required'; end if;
 if v_framework='' then raise exception using errcode='22023', message='framework_key is required'; end if;
 if v_method not in ('net_assets','sources_and_uses','custom_ruleset') then raise exception using errcode='22023', message='Unsupported calculation method'; end if;
 if v_calendar not in ('hijri','gregorian','fiscal','custom') then raise exception using errcode='22023', message='Unsupported calendar type'; end if;
 if jsonb_typeof(v_rules) <> 'object' then raise exception using errcode='22023', message='ruleset must be a JSON object'; end if;

 -- Client submissions can only create drafts. Verification is a separate privileged workflow.
 insert into zakat_private.company_zakat_profiles(
   company_id,country_code,jurisdiction_code,framework_key,framework_version,legal_reference,
   calculation_method,calendar_type,base_currency_code,nisab_basis,nisab_amount,nisab_currency_code,
   rate,day_count_basis,effective_from,effective_to,ruleset,verification_status,is_active,created_by
 ) values (
   v_company_id,v_country,nullif(trim(p_profile->>'jurisdiction_code'),''),v_framework,
   nullif(trim(p_profile->>'framework_version'),''),nullif(trim(p_profile->>'legal_reference'),''),
   v_method,v_calendar,v_currency,nullif(trim(p_profile->>'nisab_basis'),''),
   nullif(p_profile->>'nisab_amount','')::numeric,v_nisab_currency,
   nullif(p_profile->>'rate','')::numeric,nullif(p_profile->>'day_count_basis','')::integer,
   v_effective_from,nullif(p_profile->>'effective_to','')::date,v_rules,'draft',false,v_actor
 ) returning id into v_id;
 return v_id;
exception
 when unique_violation then
   raise exception using errcode='23505', message='A framework profile already exists for this company and effective date';
end;
$$;

create or replace function public.create_company_zakat_calculation(p_calculation jsonb, p_lines jsonb)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public, private, zakat_private, auth, pg_temp
as $$
declare
 v_actor uuid := auth.uid();
 v_company_id uuid;
 v_profile_id uuid;
 v_calculation_id uuid;
 v_profile zakat_private.company_zakat_profiles%rowtype;
 v_start date;
 v_end date;
 v_date date;
 v_currency text;
 v_assets numeric(20,6) := 0;
 v_liabilities numeric(20,6) := 0;
 v_adjustments numeric(20,6) := 0;
 v_base numeric(20,6);
 v_nisab_met boolean;
 v_hawl boolean;
 v_amount numeric(20,6);
 v_line jsonb;
 v_treatment text;
 v_line_amount numeric(20,6);
 v_total_lines integer := 0;
begin
 if v_actor is null then raise exception using errcode='42501', message='Authentication required'; end if;
 if jsonb_typeof(p_calculation) <> 'object' or jsonb_typeof(p_lines) <> 'array' then
   raise exception using errcode='22023', message='Invalid calculation payload';
 end if;
 v_company_id := nullif(p_calculation->>'company_id','')::uuid;
 v_profile_id := nullif(p_calculation->>'profile_id','')::uuid;
 if v_company_id is null or v_profile_id is null then raise exception using errcode='22023', message='Company and profile are required'; end if;
 if not exists (select 1 from public.user_profiles up where up.id=v_actor and up.company_id=v_company_id and coalesce(up.is_active,false))
    and not private.is_platform_admin() then
   raise exception using errcode='42501', message='Company access denied';
 end if;
 if not private.has_company_permission(v_company_id,'zakat','manage') then
   raise exception using errcode='42501', message='Missing zakat.manage permission';
 end if;
 select * into v_profile from zakat_private.company_zakat_profiles
 where id=v_profile_id and company_id=v_company_id and is_active and verification_status='verified';
 if not found then raise exception using errcode='22023', message='A verified active company framework is required'; end if;

 v_start := (p_calculation->>'period_start')::date;
 v_end := (p_calculation->>'period_end')::date;
 v_date := (p_calculation->>'calculation_date')::date;
 v_currency := upper(trim(coalesce(p_calculation->>'currency_code','')));
 v_nisab_met := (p_calculation->>'is_nisab_met')::boolean;
 v_hawl := (p_calculation->>'is_hawl_complete')::boolean;
 if v_start is null or v_end is null or v_date is null or v_end < v_start then
   raise exception using errcode='22023', message='Invalid calculation period';
 end if;
 if v_currency <> v_profile.base_currency_code then
   raise exception using errcode='22023', message='Calculation currency must equal the profile base currency';
 end if;
 if v_profile.nisab_amount is null or v_profile.rate is null or v_nisab_met is null or v_hawl is null then
   raise exception using errcode='22023', message='Verified nisab, rate, and explicit nisab/hawl assessments are required';
 end if;
 if jsonb_array_length(p_lines)=0 then raise exception using errcode='22023', message='At least one auditable source line is required'; end if;

 for v_line in select value from jsonb_array_elements(p_lines)
 loop
   v_total_lines := v_total_lines + 1;
   v_treatment := coalesce(v_line->>'treatment','');
   v_line_amount := (v_line->>'base_amount')::numeric;
   if v_line_amount is null or v_line_amount < 0 then
     raise exception using errcode='22023', message='Line base_amount must be a non-negative number';
   end if;
   if v_treatment='included' then v_assets := v_assets + v_line_amount;
   elsif v_treatment='deducted' then v_liabilities := v_liabilities + v_line_amount;
   elsif v_treatment='manual_adjustment' then
     v_line_amount := (v_line->>'base_amount')::numeric;
     v_adjustments := v_adjustments + v_line_amount;
   elsif v_treatment not in ('excluded','deferred') then
     raise exception using errcode='22023', message='Unsupported line treatment';
   end if;
 end loop;

 v_base := v_assets - v_liabilities + v_adjustments;
 if v_base < 0 then v_base := 0; end if;
 v_amount := case when v_base > 0 and v_nisab_met and v_hawl then round(v_base * v_profile.rate / 100, 6) else 0 end;

 insert into zakat_private.calculations(
   company_id,profile_id,period_start,period_end,calculation_date,currency_code,
   eligible_assets,deductible_liabilities,adjustments,zakatable_base,nisab_amount,
   applied_rate,day_count_basis,amount_due,is_nisab_met,is_hawl_complete,status,
   input_snapshot,rules_snapshot,calculation_notes,created_by
 ) values (
   v_company_id,v_profile_id,v_start,v_end,v_date,v_currency,
   v_assets,v_liabilities,v_adjustments,v_base,v_profile.nisab_amount,
   v_profile.rate,v_profile.day_count_basis,v_amount,v_nisab_met,v_hawl,'calculated',
   jsonb_build_object('source_line_count',v_total_lines,'currency_code',v_currency),
   to_jsonb(v_profile),'',
   v_actor
 ) returning id into v_calculation_id;

 for v_line in select value from jsonb_array_elements(p_lines)
 loop
   insert into zakat_private.calculation_lines(
     calculation_id,line_code,category,source_table,source_record_id,source_account_id,
     source_currency_code,source_amount,exchange_rate,base_amount,treatment,
     treatment_reference,valuation_method,valuation_date,notes
   ) values (
     v_calculation_id,trim(coalesce(v_line->>'line_code','unspecified')),
     trim(coalesce(v_line->>'category','uncategorized')),
     nullif(v_line->>'source_table',''),nullif(v_line->>'source_record_id','')::uuid,
     nullif(v_line->>'source_account_id','')::uuid,
     nullif(upper(v_line->>'source_currency_code'),''),
     coalesce(nullif(v_line->>'source_amount','')::numeric,0),
     nullif(v_line->>'exchange_rate','')::numeric,
     (v_line->>'base_amount')::numeric,v_line->>'treatment',
     nullif(v_line->>'treatment_reference',''),nullif(v_line->>'valuation_method',''),
     nullif(v_line->>'valuation_date','')::date,nullif(v_line->>'notes','')
   );
 end loop;
 return v_calculation_id;
end;
$$;

create or replace function public.get_company_zakat_calculations(p_company_id uuid)
returns setof jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, private, zakat_private, auth, pg_temp
as $$
begin
 if auth.uid() is null then raise exception using errcode='42501', message='Authentication required'; end if;
 if not exists (select 1 from public.user_profiles up where up.id=auth.uid() and up.company_id=p_company_id and coalesce(up.is_active,false))
    and not private.is_platform_admin() then
   raise exception using errcode='42501', message='Company access denied';
 end if;
 if not private.has_company_permission(p_company_id,'zakat','view')
    and not private.has_company_permission(p_company_id,'zakat','manage')
    and not private.has_company_permission(p_company_id,'zakat','review')
    and not private.has_company_permission(p_company_id,'zakat','approve') then
   raise exception using errcode='42501', message='Missing zakat.view permission';
 end if;
 return query
 select jsonb_build_object(
   'id',c.id,'company_id',c.company_id,'profile_id',c.profile_id,
   'period_start',c.period_start,'period_end',c.period_end,'calculation_date',c.calculation_date,
   'currency_code',c.currency_code,'eligible_assets',c.eligible_assets,
   'deductible_liabilities',c.deductible_liabilities,'adjustments',c.adjustments,
   'zakatable_base',c.zakatable_base,'nisab_amount',c.nisab_amount,
   'applied_rate',c.applied_rate,'amount_due',c.amount_due,
   'is_nisab_met',c.is_nisab_met,'is_hawl_complete',c.is_hawl_complete,
   'status',c.status,'created_at',c.created_at,
   'line_count',(select count(*) from zakat_private.calculation_lines l where l.calculation_id=c.id)
 )
 from zakat_private.calculations c
 where c.company_id=p_company_id
 order by c.calculation_date desc,c.created_at desc;
end;
$$;

revoke all on function public.get_company_zakat_profiles(uuid) from public, anon;
revoke all on function public.create_company_zakat_profile(jsonb) from public, anon;
revoke all on function public.create_company_zakat_calculation(jsonb,jsonb) from public, anon;
revoke all on function public.get_company_zakat_calculations(uuid) from public, anon;
grant execute on function public.get_company_zakat_profiles(uuid) to authenticated;
grant execute on function public.create_company_zakat_profile(jsonb) to authenticated;
grant execute on function public.create_company_zakat_calculation(jsonb,jsonb) to authenticated;
grant execute on function public.get_company_zakat_calculations(uuid) to authenticated;

comment on function public.create_company_zakat_profile(jsonb) is
 'Creates an unverified, inactive company Zakat profile draft. Client input can never self-verify a legal framework.';
comment on function public.create_company_zakat_calculation(jsonb,jsonb) is
 'Creates an auditable calculation only from an active verified company framework and explicit source lines; does not post a journal.';
