-- Idempotent offline replay wrapper for the existing atomic stock adjustment.
-- The underlying adjustment RPC still owns stock locks, movement insertion and
-- journal posting. This wrapper adds operation-level deduplication in the same
-- PostgreSQL transaction; it does not change RLS policies or enable UI queuing.
CREATE OR REPLACE FUNCTION public.sync_stock_adjustment_v1(
  p_operation_id uuid,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid;
  v_company_id uuid;
  v_product_id uuid;
  v_warehouse_id uuid;
  v_period_id uuid;
  v_quantity_delta numeric;
  v_fallback_unit_cost numeric;
  v_notes text;
  v_payload_hash text;
  v_existing public.offline_operation_inbox%ROWTYPE;
  v_result jsonb;
BEGIN
  v_actor := auth.uid();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'يجب تسجيل الدخول لمزامنة تسوية المخزون';
  END IF;
  IF p_operation_id IS NULL OR p_payload IS NULL
     OR jsonb_typeof(p_payload) <> 'object' THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'بيانات عملية تسوية المخزون غير صالحة';
  END IF;

  v_company_id := NULLIF(p_payload->>'company_id', '')::uuid;
  v_product_id := NULLIF(p_payload->>'product_id', '')::uuid;
  v_warehouse_id := NULLIF(p_payload->>'warehouse_id', '')::uuid;
  v_period_id := NULLIF(p_payload->>'period_id', '')::uuid;
  v_quantity_delta := NULLIF(p_payload->>'quantity_delta', '')::numeric;
  v_fallback_unit_cost := NULLIF(p_payload->>'fallback_unit_cost', '')::numeric;
  v_notes := NULLIF(btrim(p_payload->>'notes'), '');

  IF v_company_id IS NULL OR v_product_id IS NULL
     OR v_warehouse_id IS NULL OR v_period_id IS NULL
     OR v_quantity_delta IS NULL OR v_quantity_delta = 0
     OR v_quantity_delta::text IN ('NaN', 'Infinity', '-Infinity')
     OR (v_fallback_unit_cost IS NOT NULL AND
         (v_fallback_unit_cost < 0 OR
          v_fallback_unit_cost::text IN ('NaN', 'Infinity', '-Infinity'))) THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'الشركة والصنف والمخزن والفترة وفرق الكمية حقول إلزامية وصالحة';
  END IF;

  v_payload_hash := md5(p_payload::text);
  PERFORM pg_advisory_xact_lock(
    hashtextextended('stock-adjustment-operation:' || p_operation_id::text, 0)
  );

  SELECT * INTO v_existing
  FROM public.offline_operation_inbox
  WHERE operation_id = p_operation_id
  FOR UPDATE;

  IF FOUND THEN
    IF v_existing.operation_type <> 'stock_adjustment.apply'
       OR v_existing.company_id IS DISTINCT FROM v_company_id
       OR v_existing.created_by IS DISTINCT FROM v_actor
       OR v_existing.payload_hash <> v_payload_hash THEN
      RAISE EXCEPTION USING ERRCODE = '40001',
        MESSAGE = 'CONFLICT: معرّف تسوية المخزون مستخدم ببيانات أو هوية مختلفة';
    END IF;
    IF v_existing.status = 'completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result, '{duplicate}', 'true'::jsonb, true);
    END IF;
    RAISE EXCEPTION USING ERRCODE = '40001',
      MESSAGE = 'العملية قيد المعالجة؛ أعد المحاولة لاحقاً';
  END IF;

  INSERT INTO public.offline_operation_inbox(
    operation_id, company_id, operation_type, payload_hash,
    status, created_by, created_at
  ) VALUES (
    p_operation_id, v_company_id, 'stock_adjustment.apply',
    v_payload_hash, 'processing', v_actor, now()
  );

  v_result := public.apply_stock_adjustment_delta_atomic_v1(
    v_company_id,
    v_product_id,
    v_warehouse_id,
    v_quantity_delta,
    v_actor,
    v_period_id,
    v_notes,
    v_fallback_unit_cost
  );

  IF COALESCE((v_result->>'success')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001',
      MESSAGE = 'لم تؤكد قاعدة البيانات اعتماد تسوية المخزون';
  END IF;

  UPDATE public.offline_operation_inbox
  SET status = 'completed',
      result = v_result,
      completed_at = now()
  WHERE operation_id = p_operation_id
    AND created_by = v_actor
    AND status = 'processing';

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = '40001',
      MESSAGE = 'CONFLICT: تعذر تثبيت نتيجة عملية تسوية المخزون';
  END IF;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_stock_adjustment_v1(uuid, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sync_stock_adjustment_v1(uuid, jsonb)
  TO authenticated;
