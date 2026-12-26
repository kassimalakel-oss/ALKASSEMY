-- RBAC security contract: run with supabase test db after applying the migration.
BEGIN;

DO $$
DECLARE
  v_count integer;
  v_definition text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM private.platform_admins
    WHERE user_id = '88372e89-63ab-4ff9-9e27-f52b119725d7'::uuid
  ) THEN
    RAISE EXCEPTION 'Platform account is not pinned to the expected immutable user id';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.role_permissions rp
    JOIN public.roles r ON r.id=rp.role_id
    JOIN public.permissions p ON p.id=rp.permission_id
    WHERE r.company_id IS NOT NULL AND p.name='system.owner'
  ) THEN
    RAISE EXCEPTION 'Platform-only permission is still assigned to a company role';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public'
      AND p.proname='auto_assign_admin_permissions'
      AND position('system.owner' in pg_get_functiondef(p.oid))=0
  ) THEN
    RAISE EXCEPTION 'Admin role permission trigger does not exclude platform-only capability';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'private' AND p.proname = 'is_company_admin'
  ) THEN
    RAISE EXCEPTION 'Company-admin authorization helper is missing';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'roles'
      AND cmd IN ('INSERT','UPDATE','DELETE','ALL')
      AND policyname NOT LIKE 'rbac_company_admin_%'
  ) THEN
    RAISE EXCEPTION 'A legacy permissive write policy remains on roles';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'role_permissions'
      AND cmd IN ('INSERT','UPDATE','DELETE','ALL')
      AND policyname NOT LIKE 'rbac_company_admin_%'
  ) THEN
    RAISE EXCEPTION 'A legacy permissive write policy remains on role_permissions';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'permissions'
      AND cmd IN ('INSERT','UPDATE','DELETE','ALL')
  ) THEN
    RAISE EXCEPTION 'Permission catalog still has a client write policy';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('company_branches','user_branches')
      AND cmd IN ('INSERT','UPDATE','DELETE','ALL')
      AND policyname NOT LIKE 'rbac_company_admin_%'
  ) THEN
    RAISE EXCEPTION 'A legacy broad branch write policy remains';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname='public'
      AND tablename='user_branches'
      AND indexname='uq_user_branches_single_default'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.user_branches'::regclass
      AND tgname='trg_guard_user_branch_assignment'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Branch membership integrity guards are missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.user_profiles'::regclass
      AND tgname = 'trg_guard_user_profile_authority'
      AND NOT tgisinternal
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.user_profiles'::regclass
      AND tgname = 'trg_guard_user_profile_insert'
      AND NOT tgisinternal
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.roles'::regclass
      AND tgname = 'trg_guard_company_role'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Profile or role authority guard trigger is missing';
  END IF;

  IF has_function_privilege('anon', 'public.create_company_with_owner(text,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous callers can still create companies';
  END IF;

  IF has_function_privilege('authenticated', 'public.create_company_for_user(uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated callers can still target arbitrary user ids for company creation';
  END IF;

  IF has_function_privilege('anon', 'public.get_user_permissions(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.get_user_branches(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.check_user_permission(uuid,text,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.switch_user_branch(uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'An identity-scoped RPC remains executable by anon';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'private'
      AND p.proname IN (
        'guard_user_profile_authority',
        'guard_user_profile_insert',
        'guard_company_role'
      )
      AND p.prosecdef
  ) THEN
    RAISE EXCEPTION 'A guard trigger must run with the invoking role context';
  END IF;

  IF position('''owner''' in pg_get_functiondef('public.sync_company_owner_roles()'::regprocedure))>0
     OR position('''admin''' in pg_get_functiondef('public.sync_company_owner_roles()'::regprocedure))=0 THEN
    RAISE EXCEPTION 'Company registration still confuses company admin with platform identity';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.user_profiles up
    JOIN public.companies c ON c.id=up.company_id
    WHERE lower(COALESCE(up.user_type,''))='owner'
      AND up.id<>'88372e89-63ab-4ff9-9e27-f52b119725d7'::uuid
  ) THEN
    RAISE EXCEPTION 'A company profile is incorrectly marked as the platform identity';
  END IF;

  IF has_function_privilege('authenticated','public.sync_company_owner_roles()','EXECUTE')
     OR has_function_privilege('anon','public.sync_company_owner_roles()','EXECUTE') THEN
    RAISE EXCEPTION 'Company-owner trigger function is directly executable';
  END IF;

  IF NOT has_function_privilege('authenticated',
       'public.save_company_role_v1(uuid,text,text,text,uuid[])', 'EXECUTE')
     OR NOT has_function_privilege('authenticated',
       'public.delete_company_role_v1(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated',
       'public.assign_company_user_role_v1(uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.save_company_role_v1(uuid,text,text,text,uuid[])', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.delete_company_role_v1(uuid)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.assign_company_user_role_v1(uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Atomic company role RPC grants are incorrect';
  END IF;

  IF has_function_privilege('authenticated',
       'public.add_company_user(text,text,uuid,text,uuid[],boolean)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.add_company_user(text,text,uuid,text,uuid[],boolean)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Legacy direct Auth provisioning RPC must be disabled';
  END IF;

  IF has_function_privilege('authenticated',
       'public.convert_company_balances(uuid,numeric)', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'public.create_pos_transaction_full(uuid,uuid,uuid,uuid,jsonb,text,numeric,numeric,uuid,text)', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'public.transfer_stock_between_branches(uuid,uuid,uuid,numeric,uuid,text)', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'public.post_journal_entry_v2(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'An unsafe legacy SECURITY DEFINER RPC remains callable';
  END IF;

  IF NOT has_function_privilege('authenticated',
       'public.update_company_settings(text,text,text,text,text,text,text,text,text,text,numeric)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.update_company_settings(text,text,text,text,text,text,text,text,text,text,numeric)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Company settings RPC grants are incorrect';
  END IF;

  IF has_function_privilege('anon',
       'public.add_product_opening_stock_atomic_v1(uuid,uuid,uuid,numeric,numeric,uuid,uuid,uuid,text,date,date,text)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.apply_stock_adjustment_delta_atomic_v1(uuid,uuid,uuid,numeric,uuid,uuid,text,numeric)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.create_stock_adjustment_atomic_v1(uuid,uuid,uuid,numeric,uuid,uuid,text,numeric)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous callers can execute stock mutation RPCs';
  END IF;

  IF has_function_privilege('anon','public.get_cash_differences_stats(uuid,date,date)','EXECUTE')
     OR has_function_privilege('anon','public.get_period_summary(uuid,uuid)','EXECUTE')
     OR has_function_privilege('anon','public.get_product_branch_stock(uuid,uuid)','EXECUTE')
     OR has_function_privilege('anon','public.transfer_stock_between_branches(uuid,uuid,uuid,numeric,uuid,text)','EXECUTE')
     OR has_function_privilege('anon','public.get_user_by_email(text)','EXECUTE')
     OR has_function_privilege('anon','public.get_user_full_name(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous access remains on tenant or identity scoped SECURITY DEFINER RPCs';
  END IF;

  IF has_schema_privilege('anon','public','CREATE')
     OR has_schema_privilege('authenticated','public','CREATE') THEN
    RAISE EXCEPTION 'Untrusted API roles can create objects in public schema';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public'
      AND p.prosecdef
      AND NOT COALESCE(array_to_string(p.proconfig,','),'') LIKE '%search_path=%'
  ) THEN
    RAISE EXCEPTION 'A public SECURITY DEFINER function has no pinned search_path';
  END IF;

  v_definition := pg_get_functiondef(
    'public.post_voucher_v1(text,uuid,uuid,uuid,uuid)'::regprocedure
  );
  IF position('payments' in v_definition)=0
     OR position('approve' in v_definition)=0
     OR position('has_company_permission(v_company_id,''receipt_vouchers'',''create'')' in v_definition)>0
     OR position('has_company_permission(v_company_id,''payment_vouchers'',''create'')' in v_definition)>0 THEN
    RAISE EXCEPTION 'Voucher posting must require independent approval, not create permission';
  END IF;

  IF NOT has_function_privilege('authenticated',
       'public.post_manual_journal_entry_v1(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.post_manual_journal_entry_v1(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'public.post_journal_entry_v3(uuid,uuid,date,text,text,uuid,text,jsonb,text,numeric,uuid,uuid,uuid,uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Manual journal posting is not routed through its permission-checked wrapper';
  END IF;

  IF position('auth.uid()' in pg_get_functiondef(
       'public.create_pos_transaction_full_v2(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid)'::regprocedure
     ))=0
     OR position('pos' in pg_get_functiondef(
       'public.create_pos_transaction_full_v2(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid)'::regprocedure
     ))=0 THEN
    RAISE EXCEPTION 'POS transaction RPC lacks authenticated cashier authorization';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='private' AND p.proname='has_company_permission'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='private' AND p.proname='can_access_branch'
  ) THEN
    RAISE EXCEPTION 'Delegated permission or branch-scope helper is missing';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_class c
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public'
      AND c.relname IN (
        'user_profiles','roles','role_permissions','permissions',
        'company_branches','user_branches'
      )
      AND NOT c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'A protected RBAC or branch table has RLS disabled';
  END IF;
END;
$$;

ROLLBACK;
