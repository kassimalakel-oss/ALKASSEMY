CREATE OR REPLACE FUNCTION public.get_product_warehouse_average_cost(p_company_id uuid, p_product_id uuid, p_warehouse_id uuid)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_movement record;
  v_quantity numeric := 0;
  v_inventory_value numeric := 0;
  v_average_cost numeric := 0;
  v_direction text;
BEGIN
  IF p_company_id IS NULL OR p_product_id IS NULL OR p_warehouse_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='الشركة والصنف والمخزن مطلوبة لحساب متوسط التكلفة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.products p
    WHERE p.id=p_product_id AND p.company_id=p_company_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='الصنف لا يتبع الشركة المحددة';
  END IF;

  FOR v_movement IN
    SELECT sm.type,sm.quantity,sm.unit_cost,sm.created_at,sm.id,
           COALESCE(mtd.direction,
             CASE WHEN sm.type IN ('purchase_in','return_in','transfer_in','adjustment_in',
               'initial_balance','opening_stock','reversal_in','in') THEN 'in' ELSE 'out' END) AS direction
    FROM public.stock_movements sm
    LEFT JOIN public.movement_type_direction mtd ON mtd.type=sm.type
    WHERE sm.company_id=p_company_id
      AND sm.product_id=p_product_id
      AND sm.warehouse_id=p_warehouse_id
    ORDER BY sm.created_at,sm.id
  LOOP
    IF v_movement.quantity IS NULL OR v_movement.quantity<=0 THEN
      RETURN NULL;
    END IF;
    v_direction:=v_movement.direction;
    IF v_direction='in' THEN
      IF v_movement.unit_cost IS NULL OR v_movement.unit_cost<0 THEN
        RETURN NULL;
      END IF;
      v_inventory_value:=v_inventory_value+(v_movement.quantity*v_movement.unit_cost);
      v_quantity:=v_quantity+v_movement.quantity;
      IF v_quantity<=0 THEN RETURN NULL; END IF;
      v_average_cost:=v_inventory_value/v_quantity;
    ELSIF v_direction='out' THEN
      IF v_quantity+0.000001<v_movement.quantity OR v_quantity<=0 THEN
        -- A historical negative balance makes the cost sequence untrustworthy.
        RETURN NULL;
      END IF;
      v_inventory_value:=v_inventory_value-(v_movement.quantity*v_average_cost);
      v_quantity:=v_quantity-v_movement.quantity;
      IF v_quantity<=0.000001 THEN
        v_quantity:=0;
        v_inventory_value:=0;
        v_average_cost:=0;
      ELSE
        v_average_cost:=v_inventory_value/v_quantity;
      END IF;
    ELSE
      RETURN NULL;
    END IF;
  END LOOP;

  IF v_quantity<=0 OR v_average_cost<0 THEN RETURN NULL; END IF;
  RETURN round(v_average_cost,6);
END;
$function$;
REVOKE ALL ON FUNCTION public.get_product_warehouse_average_cost(uuid,uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_product_warehouse_average_cost(uuid,uuid,uuid) TO authenticated;
