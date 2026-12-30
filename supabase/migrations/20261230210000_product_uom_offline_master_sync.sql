-- Offline-first product UoM master-data synchronization.
-- Each queued change is idempotent and scoped to the authenticated company.
BEGIN;

ALTER TABLE public.product_uoms
  ADD COLUMN IF NOT EXISTS last_sync_operation_id uuid;

CREATE OR REPLACE FUNCTION public.ensure_product_base_uom_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.product_uoms u
    WHERE u.product_id = NEW.id AND u.is_base = true
  ) THEN
    INSERT INTO public.product_uoms (
      company_id, product_id, name, kind, factor_to_base, is_base, is_active
    )
    VALUES (
      NEW.company_id, NEW.id,
      COALESCE(NULLIF(btrim(NEW.unit), ''), 'piece'),
      'unit', 1, true, true
    )
    ON CONFLICT (company_id, product_id, name) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS products_seed_base_uom_after_insert ON public.products;
CREATE TRIGGER products_seed_base_uom_after_insert
AFTER INSERT ON public.products
FOR EACH ROW
EXECUTE FUNCTION public.ensure_product_base_uom_v1();

CREATE OR REPLACE FUNCTION public.sync_product_uom_upsert_v1(
  p_operation_id uuid,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'private', 'pg_temp'
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_profile_company_id uuid;
  v_company_id uuid;
  v_product_id uuid;
  v_unit_id uuid;
  v_expected_last_sync_operation_id uuid;
  v_name text;
  v_barcode text;
  v_kind text;
  v_factor numeric;
  v_purchase_price numeric;
  v_selling_price numeric;
  v_is_base boolean;
  v_is_active boolean;
  v_payload_hash text;
  v_inserted integer;
  v_inbox public.offline_operation_inbox%ROWTYPE;
  v_existing public.product_uoms%ROWTYPE;
  v_unit public.product_uoms%ROWTYPE;
  v_result jsonb;
BEGIN
  IF p_operation_id IS NULL OR p_payload IS NULL
     OR jsonb_typeof(p_payload) <> 'object' THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'بيانات مزامنة وحدة القياس غير صالحة';
  END IF;

  IF v_user_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'يجب تسجيل الدخول لمزامنة وحدات القياس';
  END IF;

  v_company_id := NULLIF(p_payload->>'company_id', '')::uuid;
  v_product_id := NULLIF(p_payload->>'product_id', '')::uuid;
  v_unit_id := NULLIF(p_payload->>'id', '')::uuid;
  v_expected_last_sync_operation_id :=
    NULLIF(p_payload->>'expected_last_sync_operation_id', '')::uuid;
  v_name := NULLIF(btrim(p_payload->>'name'), '');
  v_barcode := NULLIF(btrim(p_payload->>'barcode'), '');
  v_kind := COALESCE(NULLIF(p_payload->>'kind', ''), 'unit');
  v_factor := NULLIF(p_payload->>'factor_to_base', '')::numeric;
  v_purchase_price := NULLIF(p_payload->>'purchase_price', '')::numeric;
  v_selling_price := NULLIF(p_payload->>'selling_price', '')::numeric;
  v_is_base := COALESCE(NULLIF(p_payload->>'is_base', '')::boolean, false);
  v_is_active := COALESCE(NULLIF(p_payload->>'is_active', '')::boolean, true);

  IF v_company_id IS NULL OR v_product_id IS NULL OR v_unit_id IS NULL
     OR v_name IS NULL OR v_factor IS NULL OR v_factor <= 0
     OR v_kind NOT IN ('unit', 'packaging')
     OR (v_purchase_price IS NOT NULL AND v_purchase_price < 0)
     OR (v_selling_price IS NOT NULL AND v_selling_price < 0)
     OR (v_is_base AND v_factor <> 1) THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'حقول وحدة القياس أو معامل التحويل غير صالحة';
  END IF;

  SELECT up.company_id INTO v_profile_company_id
  FROM public.user_profiles up
  WHERE up.id = v_user_id
    AND up.is_active IS DISTINCT FROM false;

  IF NOT FOUND OR v_profile_company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'لا يملك المستخدم صلاحية مزامنة وحدات هذه الشركة';
  END IF;

  PERFORM 1 FROM public.products p
  WHERE p.id = v_product_id AND p.company_id = v_company_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = '23503',
      MESSAGE = 'الصنف غير موجود ضمن الشركة المحددة';
  END IF;

  v_payload_hash := md5(p_payload::text);
  INSERT INTO public.offline_operation_inbox (
    operation_id, company_id, operation_type, payload_hash, status, created_by
  )
  VALUES (
    p_operation_id, v_company_id, 'product_uom.upsert', v_payload_hash,
    'processing', v_user_id
  )
  ON CONFLICT (operation_id) DO NOTHING;

  GET DIAGNOSTICS v_inserted = ROW_COUNT;
  IF v_inserted = 0 THEN
    SELECT * INTO v_inbox
    FROM public.offline_operation_inbox
    WHERE operation_id = p_operation_id
    FOR UPDATE;

    IF v_inbox.company_id IS DISTINCT FROM v_company_id
       OR v_inbox.operation_type IS DISTINCT FROM 'product_uom.upsert'
       OR v_inbox.payload_hash IS DISTINCT FROM v_payload_hash THEN
      RAISE EXCEPTION USING ERRCODE = '23505',
        MESSAGE = 'تمت إعادة استخدام معرّف عملية المزامنة بحمولة مختلفة';
    END IF;

    IF v_inbox.status = 'completed' THEN
      RETURN COALESCE(v_inbox.result, '{}'::jsonb)
        || jsonb_build_object('duplicate', true);
    END IF;

    RAISE EXCEPTION USING ERRCODE = '40001',
      MESSAGE = 'عملية مزامنة وحدة القياس قيد التنفيذ؛ أعد المحاولة';
  END IF;

  SELECT * INTO v_existing
  FROM public.product_uoms WHERE id = v_unit_id FOR UPDATE;

  IF FOUND THEN
    IF v_existing.company_id IS DISTINCT FROM v_company_id
       OR v_existing.product_id IS DISTINCT FROM v_product_id THEN
      RAISE EXCEPTION USING ERRCODE = '23503',
        MESSAGE = 'معرّف وحدة القياس مرتبط بصنف أو شركة أخرى';
    END IF;

    IF v_existing.last_sync_operation_id
         IS DISTINCT FROM v_expected_last_sync_operation_id THEN
      IF v_expected_last_sync_operation_id IS NOT NULL
         AND EXISTS (
           SELECT 1 FROM public.offline_operation_inbox previous_operation
           WHERE previous_operation.operation_id = v_expected_last_sync_operation_id
             AND previous_operation.company_id = v_company_id
             AND previous_operation.operation_type = 'product_uom.upsert'
             AND previous_operation.status = 'completed'
         ) THEN
        RAISE EXCEPTION USING ERRCODE = '23505',
          MESSAGE = 'STALE_PRODUCT_UOM_VERSION: تم تعديل وحدة القياس من جهاز آخر؛ أعد تحميلها قبل الحفظ';
      END IF;
      RAISE EXCEPTION USING ERRCODE = '40001',
        MESSAGE = 'PENDING_PRODUCT_UOM_VERSION: عملية الوحدة السابقة لم تكتمل بعد؛ أعد المحاولة';
    END IF;

    IF v_existing.is_base
       AND (NOT v_is_base OR v_factor <> 1 OR NOT v_is_active) THEN
      RAISE EXCEPTION USING ERRCODE = '23514',
        MESSAGE = 'لا يمكن تعطيل وحدة المخزون الأساسية أو تغيير معاملها';
    END IF;
  ELSIF v_expected_last_sync_operation_id IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE = '40001',
      MESSAGE = 'PENDING_PRODUCT_UOM_VERSION: إنشاء وحدة القياس السابقة لم يكتمل بعد؛ أعد المحاولة';
  END IF;

  IF v_is_base AND EXISTS (
    SELECT 1 FROM public.product_uoms u
    WHERE u.product_id = v_product_id AND u.is_base = true AND u.id <> v_unit_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '23505',
      MESSAGE = 'يوجد بالفعل وحدة مخزون أساسية لهذا الصنف';
  END IF;

  INSERT INTO public.product_uoms (
    id, company_id, product_id, name, barcode, kind, factor_to_base,
    purchase_price, selling_price, is_base, is_active, updated_at,
    last_sync_operation_id
  )
  VALUES (
    v_unit_id, v_company_id, v_product_id, v_name, v_barcode, v_kind, v_factor,
    v_purchase_price, v_selling_price, v_is_base, v_is_active, now(), p_operation_id
  )
  ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    barcode = EXCLUDED.barcode,
    kind = EXCLUDED.kind,
    factor_to_base = EXCLUDED.factor_to_base,
    purchase_price = EXCLUDED.purchase_price,
    selling_price = EXCLUDED.selling_price,
    is_base = EXCLUDED.is_base,
    is_active = EXCLUDED.is_active,
    updated_at = now(),
    last_sync_operation_id = EXCLUDED.last_sync_operation_id
  RETURNING * INTO v_unit;

  v_result := jsonb_build_object(
    'success', true, 'duplicate', false,
    'product_uom_id', v_unit.id, 'product_id', v_unit.product_id,
    'name', v_unit.name, 'is_active', v_unit.is_active,
    'updated_at', v_unit.updated_at,
    'last_sync_operation_id', v_unit.last_sync_operation_id
  );

  UPDATE public.offline_operation_inbox
  SET status = 'completed', result = v_result, completed_at = now()
  WHERE operation_id = p_operation_id;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_product_uom_upsert_v1(uuid, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sync_product_uom_upsert_v1(uuid, jsonb)
  TO authenticated, service_role;

COMMIT;
