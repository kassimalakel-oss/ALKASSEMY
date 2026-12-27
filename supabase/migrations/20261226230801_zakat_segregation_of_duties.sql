-- Enforce reviewer/approver separation for Zakat calculations.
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
   and reviewed_by is not null and reviewed_at is not null
   and reviewed_by is distinct from auth.uid();
 if not found then
  raise exception using errcode='42501',message='Calculation must be reviewed by a different user before approval';
 end if;
 return true;
end;
$$;
revoke all on function public.approve_company_zakat_calculation(uuid,uuid,text) from public,anon;
grant execute on function public.approve_company_zakat_calculation(uuid,uuid,text) to authenticated;
