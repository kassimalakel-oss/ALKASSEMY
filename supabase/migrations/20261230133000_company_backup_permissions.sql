-- Least-privilege permissions for company-local backup operations.
-- Backup export/delete and destructive restore are separate capabilities.
insert into public.permissions
  (module, action, name, name_ar, description, is_active)
values
  ('backup', 'manage', 'backup.manage', 'إدارة النسخ الاحتياطية',
   'Create, export, and delete company-local backup archives.', true),
  ('backup', 'restore', 'backup.restore', 'استعادة النسخ الاحتياطية',
   'Restore a company-local backup archive; replaces local offline data.', true)
on conflict (name) do update
set module = excluded.module,
    action = excluded.action,
    name_ar = excluded.name_ar,
    description = excluded.description,
    is_active = true;

-- Only the active company administrator role receives these high-impact
-- permissions by default. Other roles may be granted them explicitly by an
-- authorized administrator through the existing role-permission UI.
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
cross join public.permissions p
where lower(r.name) = 'admin'
  and coalesce(r.is_active, true)
  and p.name in ('backup.manage', 'backup.restore')
on conflict (role_id, permission_id) do nothing;
