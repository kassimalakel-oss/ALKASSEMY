-- Validate the profile's default branch against an actual active membership.
CREATE OR REPLACE FUNCTION private.validate_user_profile_default_branch()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $default_branch_guard$
BEGIN
  IF NEW.default_branch_id IS DISTINCT FROM OLD.default_branch_id
     AND NEW.default_branch_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1
       FROM public.user_branches ub
       JOIN public.company_branches b
         ON b.id=ub.branch_id AND b.company_id=ub.company_id
       WHERE ub.user_id=NEW.id
         AND ub.company_id=NEW.company_id
         AND ub.branch_id=NEW.default_branch_id
         AND COALESCE(b.is_active,false)
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='الفرع الافتراضي يجب أن يكون فرعاً نشطاً مسنداً للمستخدم ضمن شركته';
  END IF;
  RETURN NEW;
END;
$default_branch_guard$;

DROP TRIGGER IF EXISTS trg_validate_user_profile_default_branch ON public.user_profiles;
CREATE TRIGGER trg_validate_user_profile_default_branch
BEFORE UPDATE OF default_branch_id ON public.user_profiles
FOR EACH ROW EXECUTE FUNCTION private.validate_user_profile_default_branch();
REVOKE ALL ON FUNCTION private.validate_user_profile_default_branch() FROM PUBLIC,anon,authenticated;

-- Keep user_profiles.default_branch_id synchronized for every default
-- membership, including users provisioned through the invitation RPC.
CREATE OR REPLACE FUNCTION private.sync_user_profile_default_branch()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $sync_default_branch$
BEGIN
  IF COALESCE(NEW.is_default,false) THEN
    UPDATE public.user_profiles
    SET default_branch_id=NEW.branch_id,updated_at=now()
    WHERE id=NEW.user_id
      AND company_id=NEW.company_id
      AND default_branch_id IS DISTINCT FROM NEW.branch_id;
  END IF;
  RETURN NEW;
END;
$sync_default_branch$;

DROP TRIGGER IF EXISTS trg_sync_user_profile_default_branch ON public.user_branches;
CREATE TRIGGER trg_sync_user_profile_default_branch
AFTER INSERT OR UPDATE OF is_default,branch_id,company_id ON public.user_branches
FOR EACH ROW EXECUTE FUNCTION private.sync_user_profile_default_branch();
REVOKE ALL ON FUNCTION private.sync_user_profile_default_branch() FROM PUBLIC,anon,authenticated;

-- Protect the central platform identity from tenant role/identity changes.
CREATE OR REPLACE FUNCTION private.guard_platform_admin_profile_identity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $platform_profile_guard$
BEGIN
  IF current_setting('request.jwt.claim.role',true)='authenticated'
     AND EXISTS (
       SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=OLD.id
     )
     AND (
       NEW.company_id IS DISTINCT FROM OLD.company_id
       OR NEW.role_id IS DISTINCT FROM OLD.role_id
       OR NEW.role IS DISTINCT FROM OLD.role
       OR NEW.user_type IS DISTINCT FROM OLD.user_type
       OR NEW.is_active IS DISTINCT FROM OLD.is_active
       OR NEW.is_verified IS DISTINCT FROM OLD.is_verified
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='لا يمكن إسناد هوية إدارة المنصة إلى دور أو شركة أو حالة مستخدم خاصة بالشركات';
  END IF;
  RETURN NEW;
END;
$platform_profile_guard$;

DROP TRIGGER IF EXISTS trg_guard_platform_admin_profile_identity ON public.user_profiles;
CREATE TRIGGER trg_guard_platform_admin_profile_identity
BEFORE UPDATE ON public.user_profiles
FOR EACH ROW EXECUTE FUNCTION private.guard_platform_admin_profile_identity();
REVOKE ALL ON FUNCTION private.guard_platform_admin_profile_identity() FROM PUBLIC,anon,authenticated;

-- The central platform identity is not a tenant branch member.
CREATE OR REPLACE FUNCTION private.guard_platform_admin_branch_membership()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $platform_branch_guard$
BEGIN
  IF current_setting('request.jwt.claim.role',true)='authenticated'
     AND EXISTS (
       SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=NEW.user_id
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='حساب إدارة المنصة لا يُضاف كعضو تشغيلي في فروع الشركات';
  END IF;
  RETURN NEW;
END;
$platform_branch_guard$;

DROP TRIGGER IF EXISTS trg_guard_platform_admin_branch_membership ON public.user_branches;
CREATE TRIGGER trg_guard_platform_admin_branch_membership
BEFORE INSERT OR UPDATE ON public.user_branches
FOR EACH ROW EXECUTE FUNCTION private.guard_platform_admin_branch_membership();
REVOKE ALL ON FUNCTION private.guard_platform_admin_branch_membership() FROM PUBLIC,anon,authenticated;
