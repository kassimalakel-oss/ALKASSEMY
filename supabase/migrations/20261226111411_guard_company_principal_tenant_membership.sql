-- Prevent a tenant member from being assigned as another company's principal.
-- Re-check only when ownership changes; legacy owner references remain untouched.
CREATE OR REPLACE FUNCTION private.guard_company_owner_identity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $company_owner_guard$
DECLARE
  v_conflicting_company_id uuid;
BEGIN
  IF NEW.owner_id IS NULL THEN
    RETURN NEW;
  END IF;

  IF TG_OP='UPDATE' AND NEW.owner_id IS NOT DISTINCT FROM OLD.owner_id THEN
    RETURN NEW;
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('company-owner:' || NEW.owner_id::text, 0)
  );

  IF EXISTS (
    SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=NEW.owner_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='حساب إدارة المنصة مركزي ولا يجوز تعيينه مالكاً تشغيلياً لشركة';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=NEW.owner_id
      AND up.company_id IS NOT NULL
      AND up.company_id IS DISTINCT FROM NEW.id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='مستخدم الشركة لا يمكن تعيينه مالكاً لشركة أخرى';
  END IF;

  SELECT c.id INTO v_conflicting_company_id
  FROM public.companies c
  WHERE c.owner_id=NEW.owner_id
    AND c.id IS DISTINCT FROM NEW.id
  LIMIT 1;

  IF FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23505',
      MESSAGE='الحساب مرتبط بالفعل بملكية شركة أخرى';
  END IF;

  RETURN NEW;
END;
$company_owner_guard$;
