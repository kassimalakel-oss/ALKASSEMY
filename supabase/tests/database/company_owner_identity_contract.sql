-- Structural and rollback-only behavioral contract for company principals.
BEGIN;

DO $contract$
DECLARE
  v_platform_user_id uuid;
  v_existing_company_owner uuid;
  v_blocked boolean;
BEGIN
  IF to_regprocedure('private.guard_company_owner_identity()') IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM pg_trigger
       WHERE tgrelid='public.companies'::regclass
         AND tgname='trg_guard_company_owner_identity'
         AND NOT tgisinternal
     ) THEN
    RAISE EXCEPTION 'Company owner identity guard is not installed';
  END IF;

  SELECT user_id INTO v_platform_user_id
  FROM private.platform_admins
  ORDER BY user_id
  LIMIT 1;
  IF v_platform_user_id IS NULL THEN
    RAISE EXCEPTION 'Central platform identity is not configured';
  END IF;

  v_blocked := false;
  BEGIN
    INSERT INTO public.companies(name,owner_id,is_active)
    VALUES ('__platform_owner_guard_probe__' || gen_random_uuid()::text,
            v_platform_user_id,true);
  EXCEPTION WHEN insufficient_privilege THEN
    v_blocked := true;
  END;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'Platform identity was accepted as a company principal';
  END IF;

  SELECT c.owner_id INTO v_existing_company_owner
  FROM public.companies c
  WHERE c.owner_id IS NOT NULL
    AND NOT EXISTS (
      SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=c.owner_id
    )
  GROUP BY c.owner_id
  HAVING count(*)=1
  ORDER BY c.owner_id
  LIMIT 1;

  IF v_existing_company_owner IS NULL THEN
    RAISE EXCEPTION 'No non-platform company principal is available for duplicate-owner probe';
  END IF;

  v_blocked := false;
  BEGIN
    INSERT INTO public.companies(name,owner_id,is_active)
    VALUES ('__duplicate_owner_guard_probe__' || gen_random_uuid()::text,
            v_existing_company_owner,true);
  EXCEPTION WHEN insufficient_privilege OR unique_violation THEN
    v_blocked := true;
  END;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'An account was accepted as principal of multiple companies';
  END IF;

  SELECT up.id INTO v_existing_company_owner
  FROM public.user_profiles up
  WHERE up.company_id IS NOT NULL
    AND NOT EXISTS (
      SELECT 1 FROM public.companies c WHERE c.owner_id=up.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=up.id
    )
  LIMIT 1;

  IF v_existing_company_owner IS NULL THEN
    RAISE EXCEPTION 'No existing tenant member is available for membership probe';
  END IF;

  v_blocked := false;
  BEGIN
    INSERT INTO public.companies(name,owner_id,is_active)
    VALUES ('__tenant_member_owner_guard_probe__' || gen_random_uuid()::text,
            v_existing_company_owner,true);
  EXCEPTION WHEN insufficient_privilege THEN
    v_blocked := true;
  END;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'An existing tenant member was accepted as another company principal';
  END IF;
END;
$contract$;

ROLLBACK;
