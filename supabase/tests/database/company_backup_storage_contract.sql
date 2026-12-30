-- Structural security contract for the company backup Storage bucket.
do $$
declare
  v_bucket storage.buckets%rowtype;
  v_policy_count integer;
  v_insert_check text;
  v_select_check text;
  v_delete_check text;
begin
  select * into v_bucket
  from storage.buckets
  where id = 'company-backups';

  if not found then
    raise exception 'company-backups bucket was not created';
  end if;
  if v_bucket.public is distinct from false then
    raise exception 'company-backups bucket must remain private';
  end if;
  if v_bucket.file_size_limit is distinct from 104857600 then
    raise exception 'company-backups must enforce the 100 MiB object limit';
  end if;
  if v_bucket.allowed_mime_types is distinct from array['application/octet-stream']::text[] then
    raise exception 'company-backups must accept only the opaque encrypted archive MIME type';
  end if;

  select count(*) into v_policy_count
  from pg_policies
  where schemaname = 'storage'
    and tablename = 'objects'
    and policyname in (
      'company backups upload by company permission',
      'company backups read by company permission',
      'company backups delete by company permission'
    );
  if v_policy_count <> 3 then
    raise exception 'expected exactly three company backup Storage policies, found %', v_policy_count;
  end if;

  select with_check into v_insert_check
  from pg_policies
  where schemaname = 'storage' and tablename = 'objects'
    and policyname = 'company backups upload by company permission';
  select qual into v_select_check
  from pg_policies
  where schemaname = 'storage' and tablename = 'objects'
    and policyname = 'company backups read by company permission';
  select qual into v_delete_check
  from pg_policies
  where schemaname = 'storage' and tablename = 'objects'
    and policyname = 'company backups delete by company permission';

  if v_insert_check not like '%user_profiles%'
     or v_insert_check not like '%company_id%'
     or v_insert_check not like '%backup%'
     or v_insert_check not like '%.enc%' then
    raise exception 'upload policy is missing active company scope, backup permission, or encrypted-file suffix';
  end if;
  if v_select_check not like '%user_profiles%'
     or v_select_check not like '%company_id%'
     or v_select_check not like '%backup%'
     or v_select_check not like '%.enc%' then
    raise exception 'read policy is missing active company scope, backup permission, or encrypted-file suffix';
  end if;
  if v_delete_check not like '%user_profiles%'
     or v_delete_check not like '%company_id%'
     or v_delete_check not like '%manage%'
     or v_delete_check not like '%.enc%' then
    raise exception 'delete policy is missing company scope or backup.manage permission';
  end if;

  if exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects'
      and cmd = 'UPDATE'
      and policyname ilike '%company backup%'
  ) then
    raise exception 'backup Storage must not expose object update/upsert policy';
  end if;
end;
$$;
