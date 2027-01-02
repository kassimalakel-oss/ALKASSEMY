create table if not exists private.company_default_role_permission_templates (
  role_name text not null, permission_name text not null,
  primary key(role_name,permission_name)
);
insert into private.company_default_role_permission_templates(role_name,permission_name)
select x.role_name,p.permission_name from (values
('user',array['dashboard.view','notifications.view']::text[]),
('sales',array['customers.create','customers.update','customers.view','dashboard.view','notifications.send','notifications.view','payments.create','payments.edit','payments.view','pos.cancel','pos.close_session','pos.create','pos.edit','pos.open_session','pos.view','products.create','products.update','products.view','receipt_vouchers.create','receipt_vouchers.edit','receipt_vouchers.view','sales_returns.create','sales_returns.view','sales.create','sales.update','sales.view']::text[]),
('viewer',array['accounts.view','branches.view','budget.view','companies.view','currencies.view','customers.view','dashboard.view','employees.view','integrations.view','inventory_counts.view','inventory.view','journal_vouchers.view','journals.view','notifications.view','parties.view','payment_vouchers.view','payments.view','pos.view','products.view','purchase_returns.view','purchases.view','receipt_vouchers.view','reports.view','roles.view','sales_returns.view','sales.view','settings.view','stock_movements.view','subscriptions.view','suppliers.view','taxes.view','units.view','users.view','warehouses.view','zakat.view']::text[]),
('manager',array['branches.create','branches.update','branches.view','currencies.create','currencies.update','currencies.view','customers.create','customers.update','customers.view','dashboard.view','employees.create','employees.update','employees.view','inventory_counts.approve','inventory_counts.create','inventory_counts.update','inventory_counts.view','inventory.create','inventory.update','inventory.view','journal_vouchers.create','journal_vouchers.view','journals.approve','journals.create','journals.edit','journals.view','notifications.send','notifications.view','parties.manage','parties.view','payment_vouchers.create','payment_vouchers.edit','payment_vouchers.view','payments.approve','payments.create','payments.edit','payments.view','pos.cancel','pos.close_session','pos.create','pos.edit','pos.open_session','pos.view','products.create','products.update','products.view','purchase_returns.create','purchase_returns.view','purchases.create','purchases.update','purchases.view','receipt_vouchers.create','receipt_vouchers.edit','receipt_vouchers.view','reports.export','reports.print','reports.view','sales_returns.create','sales_returns.view','sales.create','sales.update','sales.view','stock_movements.export','stock_movements.view','suppliers.create','suppliers.update','suppliers.view','taxes.create','taxes.update','taxes.view','units.create','units.update','units.view','users.create','users.update','users.view','warehouses.create','warehouses.update','warehouses.view']::text[]),
('accountant',array['accounts.create','accounts.update','accounts.view','currencies.create','currencies.update','currencies.view','customers.create','customers.update','customers.view','dashboard.view','journal_vouchers.create','journal_vouchers.view','journals.approve','journals.create','journals.edit','journals.view','notifications.send','notifications.view','parties.manage','parties.view','payment_vouchers.create','payment_vouchers.edit','payment_vouchers.view','payments.approve','payments.create','payments.edit','payments.view','purchase_returns.create','purchase_returns.view','purchases.create','purchases.update','purchases.view','receipt_vouchers.create','receipt_vouchers.edit','receipt_vouchers.view','reports.export','reports.print','reports.view','sales_returns.create','sales_returns.view','sales.create','sales.update','sales.view','suppliers.create','suppliers.update','suppliers.view']::text[]),
('warehouse_keeper',array['dashboard.view','inventory_counts.approve','inventory_counts.create','inventory_counts.update','inventory_counts.view','inventory.create','inventory.update','inventory.view','products.create','products.update','products.view','purchase_returns.create','purchase_returns.view','stock_movements.export','stock_movements.view','suppliers.create','suppliers.update','suppliers.view','units.create','units.update','units.view','warehouses.create','warehouses.update','warehouses.view']::text[])
) as x(role_name,permission_names) cross join lateral unnest(x.permission_names) p(permission_name)
on conflict(role_name,permission_name) do nothing;

do $$ declare v_missing text; begin
  select t.role_name||'.'||t.permission_name into v_missing
  from private.company_default_role_permission_templates t
  left join public.permissions p on p.name=t.permission_name and coalesce(p.is_active,true)
  where p.id is null limit 1;
  if v_missing is not null then raise exception 'Default role template references missing permission %',v_missing; end if;
end $$;

create or replace function private.ensure_company_default_roles_v1(p_company_id uuid)
returns jsonb language plpgsql security definer
set search_path=pg_catalog,public,private,pg_temp set row_security=off
as $$
declare v_admin_role_id uuid; v_template record; v_role_id uuid; v_is_system boolean;
  v_created integer:=0; v_linked integer:=0; v_rows integer:=0;
  v_expected text[]:=array['manager','accountant','warehouse_keeper','sales','user','viewer'];
begin
  if p_company_id is null or not exists(select 1 from public.companies where id=p_company_id) then
    raise exception using errcode='22023',message='Invalid company id';
  end if;
  v_admin_role_id:=public.ensure_company_admin_role(p_company_id);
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
    v_role_id:=null; v_is_system:=null;
    select id,is_system into v_role_id,v_is_system from public.roles
    where company_id=p_company_id and lower(name)=lower(v_template.role_name)
    order by created_at,id limit 1;
    if v_role_id is null then
      insert into public.roles(company_id,name,name_ar,description,is_system,is_active,priority)
      values(p_company_id,v_template.role_name,v_template.role_name_ar,v_template.role_description,true,true,v_template.role_priority)
      returning id into v_role_id;
      v_created:=v_created+1;
    elsif not coalesce(v_is_system,false) then
      -- Do not overwrite a customer-created role that happens to share a default name.
      continue;
    end if;

    delete from public.role_permissions rp
    where rp.role_id=v_role_id and not exists(
      select 1 from private.company_default_role_permission_templates t
      join public.permissions p on p.name=t.permission_name
      where t.role_name=lower(v_template.role_name) and p.id=rp.permission_id
    );
    insert into public.role_permissions(role_id,permission_id)
    select v_role_id,p.id from private.company_default_role_permission_templates t
    join public.permissions p on p.name=t.permission_name and coalesce(p.is_active,true)
    where t.role_name=lower(v_template.role_name)
    on conflict(role_id,permission_id) do nothing;
    get diagnostics v_rows=row_count; v_linked:=v_linked+v_rows;
  end loop;

  if exists(select 1 from unnest(v_expected) x(role_name) where not exists(
    select 1 from public.roles r where r.company_id=p_company_id
      and lower(r.name)=lower(x.role_name) and coalesce(r.is_active,true)
  )) then raise exception 'Default role provisioning incomplete for company %',p_company_id; end if;
  if exists(select 1 from public.role_permissions rp join public.roles r on r.id=rp.role_id
    join public.permissions p on p.id=rp.permission_id
    where r.company_id=p_company_id and p.name='system.owner' and lower(r.name)<>'admin') then
    raise exception 'Platform owner permission detected on an operational company role';
  end if;
  return jsonb_build_object('company_id',p_company_id,'created_roles',v_created,'linked_permissions',v_linked,'status','ready');
end $$;

do $$ declare v_company_id uuid; begin
  for v_company_id in select id from public.companies order by created_at,id loop
    perform private.ensure_company_default_roles_v1(v_company_id);
  end loop;
end $$;