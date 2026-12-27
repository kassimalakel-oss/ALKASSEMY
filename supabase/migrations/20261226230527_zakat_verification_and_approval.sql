-- Auditable verification and controlled review/approval for Zakat.
alter table zakat_private.company_zakat_profiles
 add column if not exists verified_by uuid,
 add column if not exists verified_at timestamptz,
 add column if not exists verification_notes text;

create or replace function public.review_company_zakat_profile(
 p_company_id uuid,p_profile_id uuid,p_decision text,p_notes text
) returns boolean
language plpgsql security definer
set search_path=pg_catalog,public,private,zakat_private,auth,pg_temp
as $$
declare v_profile zakat_private.company_zakat_profiles%rowtype;
begin
 if auth.uid() is null or not private.is_platform_admin() then
  raise exception using errcode='42501',message='Only the platform compliance authority can verify a Zakat framework';
 end if;
 if p_decision not in ('verified','rejected') then
  raise exception using errcode='22023',message='Decision must be verified or rejected';
 end if;
 if nullif(trim(p_notes),'') is null then
  raise exception using errcode='22023',message='A documented verification or rejection note is required';
 end if;
 select * into v_profile from zakat_private.company_zakat_profiles
 where id=p_profile_id and company_id=p_company_id for update;
 if not found then raise exception using errcode='P0002',message='Zakat profile not found'; end if;
 if p_decision='verified' and (
   nullif(trim(v_profile.legal_reference),'') is null
   or v_profile.nisab_amount is null
   or v_profile.nisab_currency_code is null
   or v_profile.rate is null or v_profile.rate<=0
   or nullif(trim(v_profile.nisab_basis),'') is null
 ) then
  raise exception using errcode='22023',message='Legal reference, nisab basis/value/currency and applicable rate are required before verification';
 end if;
 update zakat_private.company_zakat_profiles
 set verification_status=p_decision,
     is_active=(p_decision='verified'),
     verified_by=auth.uid(),
     verified_at=now(),
     verification_notes=trim(p_notes),
     updated_at=now()
 where id=p_profile_id and company_id=p_company_id;
 return true;
end;
$$;

create or replace function public.review_company_zakat_calculation(
 p_company_id uuid,p_calculation_id uuid,p_notes text
) returns boolean
language plpgsql security definer
set search_path=pg_catalog,public,private,zakat_private,auth,pg_temp
as $$
begin
 if auth.uid() is null then raise exception using errcode='42501',message='Authentication required'; end if;
 if not exists(select 1 from public.user_profiles up where up.id=auth.uid() and up.company_id=p_company_id and coalesce(up.is_active,false))
    and not private.is_platform_admin() then raise exception using errcode='42501',message='Company access denied'; end if;
 if not private.has_company_permission(p_company_id,'zakat','review') then
  raise exception using errcode='42501',message='Missing zakat.review permission';
 end if;
 if nullif(trim(p_notes),'') is null then raise exception using errcode='22023',message='Review notes are required'; end if;
 update zakat_private.calculations
 set status='under_review',reviewed_by=auth.uid(),reviewed_at=now(),
     calculation_notes=concat_ws(E'\n',nullif(calculation_notes,''),'Review: '||trim(p_notes)),updated_at=now()
 where id=p_calculation_id and company_id=p_company_id and status='calculated';
 if not found then raise exception using errcode='P0002',message='Calculation not found or not eligible for review'; end if;
 return true;
end;
$$;

create or replace function public.approve_company_zakat_calculation(
 p_company_id uuid,p_calculation_id uuid,p_notes text
) returns boolean
language plpgsql security definer
set search_path=pg_catalog,public,private,zakat_private,auth,pg_temp
as $$
begin
 if auth.uid() is null then raise exception using errcode='42501',message='Authentication required'; end if;
 if not exists(select 1 from public.user_profiles up where up.id=auth.uid() and up.company_id=p_company_id and coalesce(up.is_active,false))
    and not private.is_platform_admin() then raise exception using errcode='42501',message='Company access denied'; end if;
 if not private.has_company_permission(p_company_id,'zakat','approve') then
  raise exception using errcode='42501',message='Missing zakat.approve permission';
 end if;
 if nullif(trim(p_notes),'') is null then raise exception using errcode='22023',message='Approval notes are required'; end if;
 update zakat_private.calculations
 set status='approved',approved_by=auth.uid(),approved_at=now(),
     calculation_notes=concat_ws(E'\n',nullif(calculation_notes,''),'Approval: '||trim(p_notes)),updated_at=now()
 where id=p_calculation_id and company_id=p_company_id and status='under_review'
   and reviewed_by is not null and reviewed_at is not null;
 if not found then raise exception using errcode='P0002',message='Calculation must be reviewed before approval'; end if;
 return true;
end;
$$;

revoke all on function public.review_company_zakat_profile(uuid,uuid,text,text) from public,anon;
revoke all on function public.review_company_zakat_calculation(uuid,uuid,text) from public,anon;
revoke all on function public.approve_company_zakat_calculation(uuid,uuid,text) from public,anon;
grant execute on function public.review_company_zakat_profile(uuid,uuid,text,text) to authenticated;
grant execute on function public.review_company_zakat_calculation(uuid,uuid,text) to authenticated;
grant execute on function public.approve_company_zakat_calculation(uuid,uuid,text) to authenticated;
