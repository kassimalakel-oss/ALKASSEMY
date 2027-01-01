-- Company-wide, idempotent default role provisioning.
create or replace function private.ensure_company_default_roles_v1(p_company_id uuid)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, public, private, pg_temp set row_security = off
as $$
declare
  v_admin_role_id uuid; v_template record; v_role_id uuid;
  v_created integer := 0; v_linked integer := 0; v_rows integer := 0;
  v_expected text[] := array['manager','accountant','warehouse_keeper','sales','user','viewer'];
begin
  if p_company_id is null or not exists(select 1 from public.companies where id=p_company_id) then
    raise exception using errcode='22023', message='Invalid company id';
  end if;
  v_admin_role_id := public.ensure_company_admin_role(p_company_id);
  if v_admin_role_id is null then raise exception 'Unable to ensure company admin role'; end if;

  for v_template in select * from (values
    ('manager','مدير فرع','إدارة الفرع والعمليات اليومية',80),
    ('accountant','محاسب','إدارة الحسابات والعمليات المالية',60),
    ('warehouse_keeper','أمين مخزن','إدارة المخزون والمستودعات',50),
    ('sales','مندوب مبيعات','إدارة المبيعات والعملاء',40),
    ('user','مستخدم عادي','استخدام الوظائف التشغيلية المصرح بها',20),
    ('Viewer','مشاهد','صلاحيات القراءة فقط',10)
  ) as d(role_name,role_name_ar,role_description,role_priority)
  loop
    v_role_id := null;
    select id into v_role_id from public.roles
    where company_id=p_company_id and lower(name)=lower(v_template.role_name)
    order by created_at,id limit 1;
    if v_role_id is null then
      insert into public.roles(company_id,name,name_ar,description,is_system,is_active,priority)
      values(p_company_id,v_template.role_name,v_template.role_name_ar,v_template.role_description,true,true,v_template.role_priority)
      returning id into v_role_id;
      v_created := v_created + 1;
    end if;
    with source_role as (
      select r.id from public.roles r
      join public.role_permissions rp on rp.role_id=r.id
      join public.permissions p on p.id=rp.permission_id
      where r.company_id is not null and r.company_id<>p_company_id
        and lower(r.name)=lower(v_template.role_name)
        and coalesce(p.is_active,true) and p.name<>'system.owner'
      group by r.id
      order by count(distinct p.id) desc, max(r.updated_at) desc nulls last, r.id
      limit 1
    )
    insert into public.role_permissions(role_id,permission_id)
    select v_role_id,rp.permission_id from source_role sr
    join public.role_permissions rp on rp.role_id=sr.id
    join public.permissions p on p.id=rp.permission_id
    where p.name<>'system.owner' and coalesce(p.is_active,true)
    on conflict(role_id,permission_id) do nothing;
    get diagnostics v_rows = row_count;
    v_linked := v_linked + v_rows;
  end loop;
  if exists(select 1 from unnest(v_expected) as x(role_name)
    where not exists(select 1 from public.roles r where r.company_id=p_company_id
      and lower(r.name)=lower(x.role_name) and coalesce(r.is_active,true))) then
    raise exception 'Default role provisioning incomplete for company %',p_company_id;
  end if;
  if exists(select 1 from public.role_permissions rp join public.roles r on r.id=rp.role_id
    join public.permissions p on p.id=rp.permission_id
    where r.company_id=p_company_id and p.name='system.owner' and lower(r.name)<>'admin') then
    raise exception 'Platform owner permission detected on an operational company role';
  end if;
  return jsonb_build_object('company_id',p_company_id,'created_roles',v_created,
    'linked_permissions',v_linked,'status','ready');
end $$;
revoke all on function private.ensure_company_default_roles_v1(uuid) from public,anon,authenticated;

create or replace function public.ensure_company_default_roles_v1(p_company_id uuid)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, public, private, auth, pg_temp set row_security = off
as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null or not exists(
    select 1 from public.user_profiles up join public.roles ar on ar.id=up.role_id
    where up.id=v_uid and up.company_id=p_company_id and lower(ar.name)='admin'
      and coalesce(ar.is_active,true) and coalesce(up.is_active,true)
  ) then
    raise exception using errcode='42501',message='Company administrator access required';
  end if;
  return private.ensure_company_default_roles_v1(p_company_id);
end $$;
revoke all on function public.ensure_company_default_roles_v1(uuid) from public,anon;
grant execute on function public.ensure_company_default_roles_v1(uuid) to authenticated;

create or replace function private.provision_company_default_roles_after_insert_v1()
returns trigger language plpgsql security definer
set search_path = pg_catalog, public, private, pg_temp set row_security = off
as $$
begin
  perform private.ensure_company_default_roles_v1(new.id);
  return new;
end $$;
revoke all on function private.provision_company_default_roles_after_insert_v1() from public,anon,authenticated;
drop trigger if exists trg_company_default_roles_after_insert on public.companies;
create trigger trg_company_default_roles_after_insert after insert on public.companies
for each row execute function private.provision_company_default_roles_after_insert_v1();

do $$
declare v_company_id uuid;
begin
  for v_company_id in select id from public.companies order by created_at,id loop
    perform private.ensure_company_default_roles_v1(v_company_id);
  end loop;
end $$;
