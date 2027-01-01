-- Private cloud storage for encrypted, company-scoped Offline-First backup archives.
-- This adds policies only for the new bucket; existing Storage policies are untouched.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('company-backups', 'company-backups', false, 104857600, array['application/octet-stream'])
on conflict (id) do update
set public = false,
    file_size_limit = 104857600,
    allowed_mime_types = array['application/octet-stream'];

create policy "company backups upload by company permission"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'company-backups'
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and right(name, 4) = '.enc'
  and exists (
    select 1
    from public.user_profiles up
    where up.id = (select auth.uid())
      and up.company_id::text = (storage.foldername(name))[1]
      and coalesce(up.is_active, false)
      and private.has_company_permission(up.company_id, 'backup', 'manage')
  )
);

create policy "company backups read by company permission"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'company-backups'
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and right(name, 4) = '.enc'
  and exists (
    select 1
    from public.user_profiles up
    where up.id = (select auth.uid())
      and up.company_id::text = (storage.foldername(name))[1]
      and coalesce(up.is_active, false)
      and (
        private.has_company_permission(up.company_id, 'backup', 'manage')
        or private.has_company_permission(up.company_id, 'backup', 'restore')
      )
  )
);

create policy "company backups delete by company permission"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'company-backups'
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and right(name, 4) = '.enc'
  and exists (
    select 1
    from public.user_profiles up
    where up.id = (select auth.uid())
      and up.company_id::text = (storage.foldername(name))[1]
      and coalesce(up.is_active, false)
      and private.has_company_permission(up.company_id, 'backup', 'manage')
  )
);

comment on policy "company backups upload by company permission" on storage.objects is
'Only active company users with backup.manage can upload encrypted .enc objects into their own company UUID folder.';
comment on policy "company backups read by company permission" on storage.objects is
'Only active company users with backup.manage or backup.restore can read/list encrypted backup objects in their own company folder.';
comment on policy "company backups delete by company permission" on storage.objects is
'Only active company users with backup.manage can delete encrypted backup objects in their own company folder.';
