-- Apply manual stock add/deduct as a locked delta, not a stale client-side target.
CREATE OR REPLACE FUNCTION public.apply_stock_adjustment_delta_atomic_v1(p_company_id uuid, p_product_id uuid, p_warehouse_id uuid, p_quantity_delta numeric, p_user_id uuid, p_period_id uuid, p_notes text DEFAULT NULL::text, p_fallback_unit_cost numeric DEFAULT NULL::numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
 v_current_quantity numeric:=0;
 v_target_quantity numeric;
 v_result jsonb;
BEGIN
 IF p_quantity_delta IS NULL OR p_quantity_delta=0
    OR p_quantity_delta::text IN ('NaN','Infinity','-Infinity') THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='فرق كمية التسوية غير صالح';
 END IF;

 PERFORM pg_advisory_xact_lock(
  hashtextextended('stock-adjustment:'||p_company_id::text||':'||p_product_id::text||':'||p_warehouse_id::text,0)
 );

 SELECT COALESCE(s.quantity,0) INTO v_current_quantity
 FROM public.item_warehouse_stock s
 WHERE s.product_id=p_product_id AND s.warehouse_id=p_warehouse_id
 FOR UPDATE;
 v_current_quantity:=COALESCE(v_current_quantity,0);
 v_target_quantity:=v_current_quantity+p_quantity_delta;

 IF v_target_quantity<0 THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='الكمية المطلوبة للصرف أكبر من الرصيد المتاح في المخزن';
 END IF;

 v_result:=public.create_stock_adjustment_atomic_v1(
  p_company_id,
  p_product_id,
  p_warehouse_id,
  v_target_quantity,
  p_user_id,
  p_period_id,
  p_notes,
  p_fallback_unit_cost
 );
 RETURN v_result;
END;
$function$
