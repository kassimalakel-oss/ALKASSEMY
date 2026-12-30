-- Least-privilege permissions for company backup operations.
-- The schema guarantees uniqueness on (module, action), not on permission.name.
insert into public.permissions
  (module, action, name, name_ar, description, is_active)
values
  ('backup', 'manage', 'backup.manage', 'إدارة النسخ الاحتياطية',
   'Create, export, and delete company backup archives.', true),
  ('backup', 'restore', 'backup.restore', 'استعادة النسخ الاحتياطية',
   'Restore a company backup archive; replaces local offline data.', true)
on conflict (module, action) do update
set name = excluded.name,
    name_ar = excluded.name_ar,
    description = excluded.description,
    is_active = true;

-- role_permissions has no unique constraint on (role_id, permission_id),
-- so use an idempotent anti-join instead of an unsupported ON CONFLICT clause.
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
cross join public.permissions p
where lower(r.name) = 'admin'
  and coalesce(r.is_active, true)
  and p.name in ('backup.manage', 'backup.restore')
  and not exists (
    select 1
    from public.role_permissions existing
    where existing.role_id = r.id
      and existing.permission_id = p.id
  );
