-- Expose per-product/per-warehouse moving-average valuation in one report snapshot.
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
   'valuation_complete',count(*) FILTER(WHERE quantity<0 OR (quantity>0 AND average_cost IS NULL))=0,
   'positions',COALESCE(
     jsonb_agg(jsonb_build_object(
       'product_id',product_id,
       'warehouse_id',warehouse_id,
       'quantity',quantity,
       'average_cost',average_cost,
       'inventory_value',CASE WHEN quantity>0 AND average_cost IS NOT NULL
         THEN round(quantity*average_cost,2) ELSE NULL END
     ) ORDER BY product_id,warehouse_id) FILTER(WHERE quantity<>0),
     '[]'::jsonb
   )
 )
 FROM positions;
$function$
