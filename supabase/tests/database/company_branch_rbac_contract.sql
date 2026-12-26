-- Contract checks for company/branch authority hardening.
DO $contract$
DECLARE
  v_def text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_class c
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='companies' AND c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'Companies RLS must be enabled after tenant policy validation';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM unnest(ARRAY[
      'public.company_branches'::regclass,
      'public.user_profiles'::regclass,
      'public.user_branches'::regclass,
      'public.roles'::regclass,
      'public.role_permissions'::regclass,
      'public.permissions'::regclass
    ]) AS t(table_oid)
    JOIN pg_class c ON c.oid=t.table_oid
    WHERE NOT c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'A group-one RBAC table has RLS disabled';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname='trg_guard_company_owner_identity' AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Company owner identity guard trigger is missing';
  END IF;

  IF has_table_privilege('authenticated','public.company_branches','DELETE') THEN
    RAISE EXCEPTION 'Hard deletion of company branches must not be granted';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public'
      AND tablename='company_branches'
      AND policyname='rbac_company_members_read_accessible_branches'
      AND position('can_access_branch' in COALESCE(qual,''))>0
  ) THEN
    RAISE EXCEPTION 'Branch reads are not scoped to company/branch visibility';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname='generate_branch_code'
      AND p.prosecdef
      AND array_to_string(COALESCE(p.proconfig,ARRAY[]::text[]),',') LIKE '%search_path=""%'
      AND array_to_string(COALESCE(p.proconfig,ARRAY[]::text[]),',') LIKE '%row_security=off%'
  ) THEN
    RAISE EXCEPTION 'Branch code generator must be SECURITY DEFINER with a pinned empty search_path';
  END IF;

  SELECT pg_get_functiondef(
    'public.create_company_branch_v1(uuid,jsonb)'::regprocedure
  ) INTO v_def;
  IF position('v_code IS NULL' in v_def)>0 THEN
    RAISE EXCEPTION 'Branch code must be generated server-side when omitted by client';
  END IF;

  IF to_regprocedure('public.create_company_branch_v1(uuid,jsonb)') IS NULL
     OR has_function_privilege('anon','public.create_company_branch_v1(uuid,jsonb)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.create_company_branch_v1(uuid,jsonb)','EXECUTE') THEN
    RAISE EXCEPTION 'Atomic branch creation RPC grants are incorrect';
  END IF;

  IF has_table_privilege('authenticated','public.company_branches','UPDATE')
     OR has_column_privilege('authenticated','public.company_branches','last_invoice_number','UPDATE')
     OR has_column_privilege('authenticated','public.company_branches','serial_number','UPDATE')
     OR has_column_privilege('authenticated','public.company_branches','code','UPDATE')
     OR NOT has_column_privilege('authenticated','public.company_branches','name','UPDATE') THEN
    RAISE EXCEPTION 'Branch column-level update grants are not restricted correctly';
  END IF;

  IF has_table_privilege('authenticated','public.company_branches','INSERT') THEN
    RAISE EXCEPTION 'Branch creation must use the scoped atomic RPC';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='private'
      AND p.proname='guard_company_branch_scope_and_headquarters'
      AND position('settings' in pg_get_functiondef(p.oid))>0
      AND position('manage_company' in pg_get_functiondef(p.oid))>0
  ) THEN
    RAISE EXCEPTION 'Headquarters authority guard is missing';
  END IF;

  IF to_regprocedure('public.set_company_user_branch_v1(uuid,uuid,text,boolean,boolean)') IS NULL THEN
    RAISE EXCEPTION 'Missing atomic company branch membership RPC';
  END IF;

  SELECT pg_get_functiondef(
    'public.set_company_user_branch_v1(uuid,uuid,text,boolean,boolean)'::regprocedure
  ) INTO v_def;
  IF position('private.is_company_admin' in v_def)=0
     OR position('private.has_company_permission' in v_def)=0
     OR position('p_user_id' in v_def)=0
     OR position('p_branch_id' in v_def)=0
     OR position('default_branch_id' in v_def)=0 THEN
    RAISE EXCEPTION 'Branch RPC is missing company authorization, target validation, or default-branch synchronization';
  END IF;

  IF has_function_privilege('anon',
       'public.set_company_user_branch_v1(uuid,uuid,text,boolean,boolean)','EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute company branch membership RPC';
  END IF;

  IF NOT has_function_privilege('authenticated',
       'public.set_company_user_branch_v1(uuid,uuid,text,boolean,boolean)','EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must execute the scoped company branch membership RPC';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='companies'
      AND policyname IN (
        'companies_authenticated_write',
        'Company owners can manage company',
        'Company users can view company'
      )
  ) THEN
    RAISE EXCEPTION 'A legacy broad company policy still exists';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='companies'
      AND policyname='rbac_active_company_member_read_companies'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='companies'
      AND policyname='rbac_company_admin_manage_companies'
  ) THEN
    RAISE EXCEPTION 'Scoped company policies are incomplete';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='company_branches'
      AND policyname='rbac_company_members_read_accessible_branches'
      AND position('can_access_branch' in COALESCE(qual,''))>0
      AND position('branches' in COALESCE(qual,''))>0
  ) THEN
    RAISE EXCEPTION 'Branch reads are not constrained by assignment or explicit branch-view permission';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='company_branches'
      AND policyname='rbac_company_admin_update_branches'
      AND position('can_access_branch' in COALESCE(qual,''))>0
  ) THEN
    RAISE EXCEPTION 'Branch updates are not constrained to the actor branch scope';
  END IF;

  IF has_table_privilege('authenticated','public.company_branches','DELETE')
     OR EXISTS (
       SELECT 1 FROM pg_policies
       WHERE schemaname='public' AND tablename='company_branches'
         AND cmd IN ('DELETE','ALL')
     ) THEN
    RAISE EXCEPTION 'Hard branch deletion must not be exposed to tenant clients';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname='trg_validate_user_profile_default_branch' AND NOT tgisinternal
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname='trg_sync_user_profile_default_branch' AND NOT tgisinternal
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname='trg_guard_platform_admin_profile_identity' AND NOT tgisinternal
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname='trg_guard_platform_admin_branch_membership' AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Default-branch or platform-identity guard triggers are incomplete';
  END IF;

  IF to_regprocedure('public.create_default_roles(uuid)') IS NOT NULL
     AND has_function_privilege('authenticated',
       'public.create_default_roles(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'Retired create_default_roles RPC is still executable by authenticated';
  END IF;
END;
$contract$;
