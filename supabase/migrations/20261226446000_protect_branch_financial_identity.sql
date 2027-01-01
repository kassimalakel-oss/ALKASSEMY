CREATE OR REPLACE FUNCTION private.guard_company_branch_scope_and_headquarters()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $branch_scope$
DECLARE
  v_parent_company uuid;
BEGIN
  IF TG_OP='UPDATE'
     AND current_setting('request.jwt.claim.role',true)='authenticated'
     AND (
       NEW.id IS DISTINCT FROM OLD.id
       OR NEW.created_at IS DISTINCT FROM OLD.created_at
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='معرّف الفرع وتاريخ إنشائه حقول ثابتة لا يمكن تعديلها';
  END IF;

  IF TG_OP='UPDATE'
     AND current_setting('request.jwt.claim.role',true)='authenticated'
     AND NOT (
       private.is_company_admin(NEW.company_id)
       OR private.has_company_permission(NEW.company_id,'settings','manage_company')
     )
     AND (
       NEW.parent_branch_id IS DISTINCT FROM OLD.parent_branch_id
       OR NEW.currency_code IS DISTINCT FROM OLD.currency_code
       OR NEW.invoice_prefix IS DISTINCT FROM OLD.invoice_prefix
       OR NEW.tax_number IS DISTINCT FROM OLD.tax_number
       OR NEW.tax_region_id IS DISTINCT FROM OLD.tax_region_id
       OR NEW.cost_center_code IS DISTINCT FROM OLD.cost_center_code
       OR NEW.region_code IS DISTINCT FROM OLD.region_code
       OR NEW.timezone IS DISTINCT FROM OLD.timezone
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='تعديل الهوية المالية أو الهيكلية للفرع يتطلب صلاحية إدارة الشركة';
  END IF;

  IF current_setting('request.jwt.claim.role',true)='authenticated'
     AND (
       (TG_OP='INSERT' AND COALESCE(NEW.is_headquarters,false))
       OR (TG_OP='UPDATE' AND (
         NEW.is_headquarters IS DISTINCT FROM OLD.is_headquarters
         OR (
           COALESCE(OLD.is_headquarters,false)
           AND COALESCE(OLD.is_active,false)
           AND NOT COALESCE(NEW.is_active,false)
         )
       ))
     )
     AND NOT (
       private.is_company_admin(NEW.company_id)
       OR private.has_company_permission(NEW.company_id,'settings','manage_company')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='تغيير المقر الرئيسي أو تعطيله يتطلب صلاحية إدارة الشركة';
  END IF;

  IF TG_OP='UPDATE'
     AND NEW.company_id IS DISTINCT FROM OLD.company_id
     AND current_setting('request.jwt.claim.role',true)='authenticated'
     AND NOT private.is_platform_admin() THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='لا يمكن نقل فرع من شركة إلى شركة أخرى';
  END IF;

  IF NEW.parent_branch_id IS NOT NULL THEN
    IF NEW.parent_branch_id IS NOT DISTINCT FROM NEW.id THEN
      RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا يمكن جعل الفرع أباً لنفسه';
    END IF;
    SELECT b.company_id INTO v_parent_company
    FROM public.company_branches b
    WHERE b.id=NEW.parent_branch_id;
    IF NOT FOUND OR v_parent_company IS DISTINCT FROM NEW.company_id THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='الفرع الأب يجب أن يتبع الشركة نفسها';
    END IF;

    IF NEW.id IS NOT NULL AND EXISTS (
      WITH RECURSIVE parent_chain(id,parent_branch_id) AS (
        SELECT b.id,b.parent_branch_id
        FROM public.company_branches b
        WHERE b.id=NEW.parent_branch_id AND b.company_id=NEW.company_id
        UNION
        SELECT b.id,b.parent_branch_id
        FROM public.company_branches b
        JOIN parent_chain pc ON b.id=pc.parent_branch_id
        WHERE b.company_id=NEW.company_id
      )
      SELECT 1 FROM parent_chain WHERE id=NEW.id
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='تعيين الفرع الأب سيؤدي إلى دورة في هيكل الفروع';
    END IF;
  END IF;

  IF TG_OP='UPDATE'
     AND COALESCE(OLD.is_headquarters,false)
     AND COALESCE(OLD.is_active,false)
     AND NOT COALESCE(NEW.is_active,false) THEN
    NEW.is_headquarters=false;
  END IF;

  IF COALESCE(NEW.is_headquarters,false) AND NOT COALESCE(NEW.is_active,false) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن اعتماد فرع غير نشط كمقر رئيسي';
  END IF;

  IF COALESCE(NEW.is_headquarters,false) THEN
    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended('company-headquarters:'||NEW.company_id::text,0)
    );
    UPDATE public.company_branches
    SET is_headquarters=false,updated_at=now()
    WHERE company_id=NEW.company_id
      AND id IS DISTINCT FROM NEW.id
      AND COALESCE(is_headquarters,false);
  END IF;

  RETURN NEW;
END;
$branch_scope$;

-- Column-level update grants prevent clients from changing branch identity,
-- generated numbering, or invoice counters. SECURITY DEFINER posting RPCs remain
-- able to update these columns as the function owner.
REVOKE UPDATE ON TABLE public.company_branches FROM PUBLIC,anon,authenticated;
GRANT UPDATE (
  name,name_ar,address,city,phone,email,manager_name,
  is_headquarters,is_active,parent_branch_id,branch_type,
  region_code,settings,printer_ip,cash_drawer_ip,
  invoice_prefix,tax_number,tax_region_id,currency_code,
  cost_center_code,timezone,updated_at
) ON TABLE public.company_branches TO authenticated;
