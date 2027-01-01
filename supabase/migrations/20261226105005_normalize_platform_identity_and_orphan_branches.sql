-- Detach the central platform identity from legacy tenant membership.
WITH removed AS (
  DELETE FROM public.user_branches ub
  USING private.platform_admins pa
  WHERE ub.user_id=pa.user_id
  RETURNING ub.company_id,ub.id,ub.user_id,to_jsonb(ub) AS old_data
)
INSERT INTO public.audit_logs(
  company_id,table_name,record_id,action,old_data,new_data,changed_at,data
)
SELECT company_id,'user_branches',id::text,'DELETE',old_data,NULL,now(),
       jsonb_build_object('source','platform_identity_tenant_detach')
FROM removed;

WITH candidates AS MATERIALIZED (
  SELECT up.id,up.company_id,to_jsonb(up) AS old_data
  FROM public.user_profiles up
  JOIN private.platform_admins pa ON pa.user_id=up.id
  WHERE up.company_id IS NOT NULL
),
changed AS (
  UPDATE public.user_profiles up
  SET company_id=NULL,
      role_id=NULL,
      role='admin',
      user_type='owner',
      default_branch_id=NULL,
      current_branch_id=NULL,
      updated_at=now()
  FROM candidates c
  WHERE up.id=c.id
  RETURNING up.id,c.company_id,to_jsonb(up) AS new_data
)
INSERT INTO public.audit_logs(
  company_id,table_name,record_id,action,old_data,new_data,changed_at,data
)
SELECT ch.company_id,'user_profiles',ch.id::text,'UPDATE',
       c.old_data,ch.new_data,now(),
       jsonb_build_object('source','platform_identity_tenant_detach')
FROM changed ch JOIN candidates c ON c.id=ch.id;

-- Remove branch links whose user has neither an application profile nor an
-- Auth identity. They cannot represent an active membership and only leave
-- stale tenant references behind.
WITH removed AS (
  DELETE FROM public.user_branches ub
  WHERE NOT EXISTS (
    SELECT 1 FROM public.user_profiles up WHERE up.id=ub.user_id
  )
  AND NOT EXISTS (
    SELECT 1 FROM auth.users au WHERE au.id=ub.user_id
  )
  RETURNING ub.company_id,ub.id,ub.user_id,to_jsonb(ub) AS old_data
)
INSERT INTO public.audit_logs(
  company_id,table_name,record_id,action,old_data,new_data,changed_at,data
)
SELECT company_id,'user_branches',id::text,'DELETE',old_data,NULL,now(),
       jsonb_build_object('source','orphan_user_branch_cleanup','user_id',user_id)
FROM removed;
