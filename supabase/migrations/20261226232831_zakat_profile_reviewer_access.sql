-- Reviewers and approvers need read access to framework metadata in the workflow UI.
create or replace function public.get_company_zakat_profiles(p_company_id uuid)
returns setof jsonb
language plpgsql security definer
set search_path=pg_catalog,public,private,zakat_private,auth,pg_temp
as $$
begin
 if auth.uid() is null then raise exception using errcode='42501',message='Authentication required'; end if;
 if not exists(select 1 from public.user_profiles up where up.id=auth.uid() and up.company_id=p_company_id and coalesce(up.is_active,false))
  and not private.is_platform_admin() then raise exception using errcode='42501',message='Company access denied'; end if;
 if not private.has_company_permission(p_company_id,'zakat','view')
  and not private.has_company_permission(p_company_id,'zakat','manage')
  and not private.has_company_permission(p_company_id,'zakat','review')
  and not private.has_company_permission(p_company_id,'zakat','approve') then
  raise exception using errcode='42501',message='Missing Zakat read permission';
 end if;
 return query
 select to_jsonb(p)-'created_by'
 from zakat_private.company_zakat_profiles p
 where p.company_id=p_company_id
 order by p.effective_from desc,p.created_at desc;
end;
$$;
revoke all on function public.get_company_zakat_profiles(uuid) from public,anon;
grant execute on function public.get_company_zakat_profiles(uuid) to authenticated;
