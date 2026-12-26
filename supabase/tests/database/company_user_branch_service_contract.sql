-- Structural contract for company/user/branch transactional service paths.
DO $contract$
DECLARE
  v_def text;
BEGIN
  IF to_regprocedure('public.set_my_default_branch_v1(uuid)') IS NULL
     OR to_regprocedure('public.save_company_user_v1(uuid,text,text,text,text,uuid,uuid[])') IS NULL
     OR to_regprocedure('public.replace_company_user_branches_v1(uuid,uuid[])') IS NULL THEN
    RAISE EXCEPTION 'Atomic user/branch RPCs are incomplete';
  END IF;

  IF has_function_privilege('anon','public.set_my_default_branch_v1(uuid)','EXECUTE')
     OR has_function_privilege('anon','public.save_company_user_v1(uuid,text,text,text,text,uuid,uuid[])','EXECUTE')
     OR has_function_privilege('anon','public.replace_company_user_branches_v1(uuid,uuid[])','EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute company user/branch RPCs';
  END IF;

  IF NOT has_function_privilege('authenticated','public.set_my_default_branch_v1(uuid)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.save_company_user_v1(uuid,text,text,text,text,uuid,uuid[])','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.replace_company_user_branches_v1(uuid,uuid[])','EXECUTE') THEN
    RAISE EXCEPTION 'authenticated execution grants are incomplete';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_guard_company_tenant_fields' AND NOT tgisinternal)
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_guard_company_branch_scope_and_headquarters' AND NOT tgisinternal)
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_promote_headquarters_after_deactivation' AND NOT tgisinternal)
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_guard_company_user_type' AND NOT tgisinternal) THEN
    RAISE EXCEPTION 'Company and branch integrity triggers are incomplete';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.user_profiles up
    JOIN public.companies c ON c.id=up.company_id
    WHERE lower(COALESCE(up.user_type,''))='admin'
      AND c.owner_id IS DISTINCT FROM up.id
      AND NOT EXISTS (SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=up.id)
  ) THEN
    RAISE EXCEPTION 'A non-principal company user still has admin user_type';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM unnest(ARRAY[
      'public.companies'::regclass,
      'public.company_branches'::regclass,
      'public.user_profiles'::regclass,
      'public.user_branches'::regclass,
      'public.roles'::regclass,
      'public.role_permissions'::regclass,
      'public.permissions'::regclass
    ]) AS t(table_oid)
    WHERE has_table_privilege('anon',t.table_oid,'SELECT')
       OR has_table_privilege('anon',t.table_oid,'INSERT')
       OR has_table_privilege('anon',t.table_oid,'UPDATE')
       OR has_table_privilege('anon',t.table_oid,'DELETE')
       OR has_table_privilege('authenticated',t.table_oid,'TRUNCATE')
       OR has_table_privilege('authenticated',t.table_oid,'REFERENCES')
       OR has_table_privilege('authenticated',t.table_oid,'TRIGGER')
  ) THEN
    RAISE EXCEPTION 'Tenant/RBAC table grants exceed the least-privilege contract';
  END IF;

  IF has_table_privilege('authenticated','public.roles','INSERT')
     OR has_table_privilege('authenticated','public.roles','UPDATE')
     OR has_table_privilege('authenticated','public.roles','DELETE')
     OR has_table_privilege('authenticated','public.role_permissions','INSERT')
     OR has_table_privilege('authenticated','public.role_permissions','UPDATE')
     OR has_table_privilege('authenticated','public.role_permissions','DELETE')
     OR has_table_privilege('authenticated','public.user_branches','INSERT')
     OR has_table_privilege('authenticated','public.user_branches','UPDATE')
     OR has_table_privilege('authenticated','public.user_branches','DELETE')
     OR has_table_privilege('authenticated','public.permissions','INSERT')
     OR has_table_privilege('authenticated','public.permissions','UPDATE')
     OR has_table_privilege('authenticated','public.permissions','DELETE') THEN
    RAISE EXCEPTION 'Direct RBAC writes must use scoped atomic RPCs';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.user_profiles up
    JOIN private.platform_admins pa ON pa.user_id=up.id
    WHERE up.company_id IS NOT NULL OR up.role_id IS NOT NULL
  ) OR EXISTS (
    SELECT 1 FROM public.user_branches ub
    JOIN private.platform_admins pa ON pa.user_id=ub.user_id
  ) THEN
    RAISE EXCEPTION 'Platform identity is still linked to tenant role or branch scope';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.user_branches ub
    WHERE NOT EXISTS (SELECT 1 FROM public.user_profiles up WHERE up.id=ub.user_id)
      AND NOT EXISTS (SELECT 1 FROM auth.users au WHERE au.id=ub.user_id)
  ) THEN
    RAISE EXCEPTION 'Orphan user branch memberships remain';
  END IF;

  SELECT pg_get_functiondef(
    'public.set_company_user_branch_v1(uuid,uuid,text,boolean,boolean)'::regprocedure
  ) INTO v_def;
  IF position('private.can_access_branch' in v_def)=0
     OR position('auth.uid()' in v_def)=0
     OR position('owner_id' in v_def)=0 THEN
    RAISE EXCEPTION 'Branch assignment is missing scope, self-assignment, or principal protection';
  END IF;

  SELECT pg_get_functiondef('public.save_company_user_v1(uuid,text,text,text,text,uuid,uuid[])'::regprocedure)
  INTO v_def;
  IF position('private.platform_admins' in v_def)=0
     OR position('private.is_company_admin' in v_def)=0
     OR position('role_permissions' in v_def)=0
     OR position('user_branches' in v_def)=0
     OR position('audit_logs' in v_def)=0 THEN
    RAISE EXCEPTION 'Atomic user save is missing identity, delegation, branch, or audit controls';
  END IF;
END;
$contract$;
