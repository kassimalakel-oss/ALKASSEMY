-- The central platform identity must never be provisioned as a tenant user.
CREATE OR REPLACE FUNCTION private.guard_company_user_type()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $company_user_type$
BEGIN
  IF NEW.company_id IS NOT NULL
     AND EXISTS (
       SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=NEW.id
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='حساب إدارة المنصة مركزي ولا يمكن ربطه بملف مستخدم تابع لشركة';
  END IF;

  IF NEW.company_id IS NOT NULL
     AND lower(COALESCE(NEW.user_type,''))='admin'
     AND NOT EXISTS (
       SELECT 1 FROM public.companies c
       WHERE c.id=NEW.company_id AND c.owner_id=NEW.id
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='صفة مدير الشركة محجوزة لصاحب الشركة المسجل فقط';
  END IF;
  RETURN NEW;
END;
$company_user_type$;
