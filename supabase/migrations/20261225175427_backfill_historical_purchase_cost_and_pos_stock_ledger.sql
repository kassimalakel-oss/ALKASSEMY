WITH line_discounts AS (
  SELECT purchase_id,COALESCE(sum(COALESCE(discount_amount,0)),0) AS total_line_discount
  FROM public.purchase_items GROUP BY purchase_id
), line_costs AS (
  SELECT pi.id,
         CASE WHEN pi.quantity>0 AND p.exchange_rate>0 THEN
           GREATEST(0,
             ((pi.quantity*pi.unit_price-COALESCE(pi.discount_amount,0))
              - CASE WHEN p.subtotal-ld.total_line_discount>0 THEN
                  (pi.quantity*pi.unit_price-COALESCE(pi.discount_amount,0))
                  * (CASE WHEN COALESCE(p.discount_percent,0)>0
                      THEN (p.subtotal-ld.total_line_discount)*p.discount_percent/100
                      ELSE GREATEST(COALESCE(p.discount_amount,0)-ld.total_line_discount,0) END)
                  /(p.subtotal-ld.total_line_discount) ELSE 0 END
              - CASE WHEN p.subtotal-ld.total_line_discount
                       - (CASE WHEN COALESCE(p.discount_percent,0)>0
                         THEN (p.subtotal-ld.total_line_discount)*p.discount_percent/100
                         ELSE GREATEST(COALESCE(p.discount_amount,0)-ld.total_line_discount,0) END)>0
                THEN ((pi.quantity*pi.unit_price-COALESCE(pi.discount_amount,0))
                 - CASE WHEN p.subtotal-ld.total_line_discount>0 THEN
                    (pi.quantity*pi.unit_price-COALESCE(pi.discount_amount,0))
                    * (CASE WHEN COALESCE(p.discount_percent,0)>0
                      THEN (p.subtotal-ld.total_line_discount)*p.discount_percent/100
                      ELSE GREATEST(COALESCE(p.discount_amount,0)-ld.total_line_discount,0) END)
                    /(p.subtotal-ld.total_line_discount) ELSE 0 END)
                 *COALESCE(p.bonus_amount,0)/
                 (p.subtotal-ld.total_line_discount
                  - CASE WHEN COALESCE(p.discount_percent,0)>0
                    THEN (p.subtotal-ld.total_line_discount)*p.discount_percent/100
                    ELSE GREATEST(COALESCE(p.discount_amount,0)-ld.total_line_discount,0) END)
                ELSE 0 END)/pi.quantity/p.exchange_rate)
         ELSE NULL END AS cost_base
  FROM public.purchase_items pi JOIN public.purchases p ON p.id=pi.purchase_id
  JOIN line_discounts ld ON ld.purchase_id=pi.purchase_id
  WHERE pi.product_id IS NOT NULL AND pi.cost_per_unit_base IS NULL
)
UPDATE public.purchase_items pi SET cost_per_unit_base=round(lc.cost_base,6)
FROM line_costs lc WHERE lc.id=pi.id AND lc.cost_base IS NOT NULL;

WITH candidates AS (
  SELECT sm.id AS movement_id,pi.id AS item_id,pi.cost_per_unit_base,
         count(*) OVER(PARTITION BY sm.id) AS matches,
         row_number() OVER(PARTITION BY pi.id ORDER BY sm.created_at,sm.id) AS item_rank
  FROM public.stock_movements sm
  JOIN public.purchases p ON p.id=sm.reference_id AND p.warehouse_id=sm.warehouse_id
  JOIN public.purchase_items pi ON pi.purchase_id=p.id AND pi.product_id=sm.product_id
    AND abs(pi.quantity-sm.quantity)<0.000001
  WHERE sm.reference_type='purchase' AND sm.unit_cost IS NULL AND pi.cost_per_unit_base IS NOT NULL
)
UPDATE public.stock_movements sm
SET unit_cost=c.cost_per_unit_base,
    reference_line_id=CASE WHEN c.item_rank=1 AND NOT EXISTS(
      SELECT 1 FROM public.stock_movements other
      WHERE other.reference_type=sm.reference_type AND other.reference_id=sm.reference_id
        AND other.reference_line_id=c.item_id AND other.id<>sm.id
    ) THEN c.item_id ELSE sm.reference_line_id END
FROM candidates c WHERE sm.id=c.movement_id AND c.matches=1;

ALTER TABLE public.stock_movements DISABLE TRIGGER trg_stock_movements_apply;
INSERT INTO public.stock_movements(
  company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,unit_price,
  reference_type,reference_id,reference_line_id,movement_number,notes,created_by,period_id,created_at
)
SELECT t.company_id,i.product_id,t.warehouse_id,t.branch_id,'sale_out',i.quantity,
       COALESCE(i.cost_per_unit,0),COALESCE(i.unit_price,0),'pos_transaction',t.id,i.id,
       'MV-POS-HIST-'||replace(i.id::text,'-',''),
       'Historical stock movement restored from completed POS transaction',
       COALESCE(t.user_id,t.created_by),t.period_id,t.created_at::timestamp
FROM public.pos_transactions t JOIN public.pos_transaction_items i ON i.transaction_id=t.id
WHERE t.status='completed' AND i.quantity>0
  AND NOT EXISTS(SELECT 1 FROM public.stock_movements m
    WHERE m.reference_type='pos_transaction' AND m.reference_line_id=i.id);

ALTER TABLE public.stock_movements ENABLE TRIGGER trg_stock_movements_apply;
SELECT public.rebuild_stock_caches();
