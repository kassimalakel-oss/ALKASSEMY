-- A platform administrator is not a tenant-company principal.
-- Also serialize ownership assignment to prevent concurrent duplicate owners.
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

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('company-owner:' || NEW.owner_id::text, 0)
  );

  IF EXISTS (
    SELECT 1
    FROM private.platform_admins pa
    WHERE pa.user_id = NEW.owner_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='حساب إدارة المنصة مركزي ولا يجوز تعيينه مالكاً تشغيلياً لشركة';
  END IF;

  SELECT c.id INTO v_conflicting_company_id
  FROM public.companies c
  WHERE c.owner_id = NEW.owner_id
    AND c.id IS DISTINCT FROM NEW.id
  LIMIT 1;

  IF FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23505',
      MESSAGE='الحساب مرتبط بالفعل بملكية شركة أخرى';
  END IF;

  RETURN NEW;
END;
$company_owner_guard$;

DROP TRIGGER IF EXISTS trg_guard_company_owner_identity ON public.companies;
CREATE TRIGGER trg_guard_company_owner_identity
BEFORE INSERT OR UPDATE OF owner_id ON public.companies
FOR EACH ROW
EXECUTE FUNCTION private.guard_company_owner_identity();

REVOKE ALL ON FUNCTION private.guard_company_owner_identity()
FROM PUBLIC, anon, authenticated;
