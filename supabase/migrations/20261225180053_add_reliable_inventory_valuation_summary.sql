CREATE OR REPLACE FUNCTION public.get_inventory_valuation(p_company_id uuid, p_product_id uuid DEFAULT NULL::uuid, p_warehouse_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
 WITH positions AS (
  SELECT ps.product_id,ps.warehouse_id,ps.quantity,
         public.get_product_warehouse_average_cost(ps.company_id,ps.product_id,ps.warehouse_id) AS average_cost
  FROM public.product_stock ps
  WHERE ps.company_id=p_company_id
    AND (p_product_id IS NULL OR ps.product_id=p_product_id)
    AND (p_warehouse_id IS NULL OR ps.warehouse_id=p_warehouse_id)
 )
 SELECT jsonb_build_object(
   'position_count',count(*),
   'quantity_total',COALESCE(sum(quantity),0),
   'valued_quantity',COALESCE(sum(quantity) FILTER(WHERE quantity>0 AND average_cost IS NOT NULL),0),
   'inventory_value',COALESCE(sum(quantity*average_cost) FILTER(WHERE quantity>0 AND average_cost IS NOT NULL),0),
   'unresolved_positions',count(*) FILTER(WHERE quantity<0 OR (quantity>0 AND average_cost IS NULL)),
   'valuation_complete',count(*) FILTER(WHERE quantity<0 OR (quantity>0 AND average_cost IS NULL))=0
 )
 FROM positions;
$function$;
REVOKE ALL ON FUNCTION public.get_inventory_valuation(uuid,uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_inventory_valuation(uuid,uuid,uuid) TO authenticated;
