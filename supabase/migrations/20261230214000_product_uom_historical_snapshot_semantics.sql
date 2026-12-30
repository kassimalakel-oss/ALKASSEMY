-- Preserve transaction-time UoM conversion snapshots for offline documents.
-- The live UoM factor/name may change after a device creates an offline invoice.
-- The server validates ownership and arithmetic, but never reinterprets that
-- historical transaction using the current master-data factor.
BEGIN;

CREATE OR REPLACE FUNCTION public.resolve_product_uom_snapshot(
  p_company_id uuid,
  p_product_id uuid,
  p_base_quantity numeric,
  p_item jsonb
)
RETURNS TABLE (
  selected_unit_id uuid,
  selected_unit_name text,
  selected_quantity numeric,
  unit_factor_to_base numeric
)
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_unit_id uuid;
  v_selected_quantity numeric;
  v_selected_unit_name text;
  v_supplied_factor numeric;
  v_unit public.product_uoms%ROWTYPE;
BEGIN
  v_unit_id := NULLIF(p_item->>'selected_unit_id', '')::uuid;
  v_selected_quantity := NULLIF(p_item->>'selected_quantity', '')::numeric;
  v_selected_unit_name := NULLIF(BTRIM(p_item->>'selected_unit_name'), '');
  v_supplied_factor := NULLIF(p_item->>'unit_factor_to_base', '')::numeric;

  -- Older app versions submit base-unit quantities without a UoM snapshot.
  IF v_unit_id IS NULL THEN
    IF v_selected_quantity IS NOT NULL
       OR v_supplied_factor IS NOT NULL
       OR v_selected_unit_name IS NOT NULL THEN
      RAISE EXCEPTION USING ERRCODE = '22023',
        MESSAGE = 'لقطة وحدة القياس غير مكتملة';
    END IF;
    RETURN QUERY
      SELECT NULL::uuid, NULL::text, NULL::numeric, NULL::numeric;
    RETURN;
  END IF;

  IF p_company_id IS NULL OR p_product_id IS NULL
     OR p_base_quantity IS NULL OR p_base_quantity <= 0
     OR v_selected_quantity IS NULL OR v_selected_quantity <= 0
     OR v_supplied_factor IS NULL OR v_supplied_factor <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'كمية أو معامل تحويل وحدة القياس غير صالح';
  END IF;

  -- Confirm the unit belongs to this exact company/product. Deliberately do
  -- not require it to be active or compare its current factor/name: offline
  -- transactions must remain valid after a unit is edited or deactivated.
  SELECT u.* INTO v_unit
  FROM public.product_uoms u
  WHERE u.id = v_unit_id
    AND u.company_id = p_company_id
    AND u.product_id = p_product_id
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'وحدة القياس المحددة غير موجودة أو لا تخص الصنف والشركة';
  END IF;

  -- The client supplies the factor captured at transaction time. Validate
  -- that its selected quantity produces the canonical base-stock quantity.
  IF abs(p_base_quantity - (v_selected_quantity * v_supplied_factor)) > 0.000001 THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'لقطة وحدة القياس لا تطابق كمية المخزون الأساسية';
  END IF;

  RETURN QUERY SELECT
    v_unit.id,
    COALESCE(v_selected_unit_name, v_unit.name),
    v_selected_quantity,
    v_supplied_factor;
END;
$function$;

REVOKE ALL ON FUNCTION public.resolve_product_uom_snapshot(uuid, uuid, numeric, jsonb)
  FROM PUBLIC, anon, authenticated;

COMMIT;
