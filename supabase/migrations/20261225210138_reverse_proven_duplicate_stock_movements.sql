-- Reconcile only historical stock rows proven to be duplicated by complete,
-- line-linked document movements. No source movement is deleted or rewritten.
-- The correction is represented by immutable reversing movements.

BEGIN;

LOCK TABLE public.stock_movements IN SHARE ROW EXCLUSIVE MODE;

-- Reversals are allowed to bring legacy balances below zero when the source
-- ledger itself proves an excess receipt. Rebuild caches from the immutable
-- movement ledger after inserting the compensating rows.
ALTER TABLE public.stock_movements DISABLE TRIGGER trg_stock_movements_apply;

WITH pos_lines AS (
  SELECT
    t.id AS transaction_id,
    t.company_id,
    t.warehouse_id,
    i.id AS item_id,
    i.product_id,
    i.quantity
  FROM public.pos_transactions t
  JOIN public.pos_transaction_items i ON i.transaction_id = t.id
  WHERE t.status = 'completed'
),
pos_line_matches AS (
  SELECT
    pl.transaction_id,
    pl.company_id,
    pl.warehouse_id,
    pl.product_id,
    pl.item_id,
    pl.quantity,
    count(sm.id) AS linked_rows,
    COALESCE(sum(sm.quantity), 0) AS linked_quantity
  FROM pos_lines pl
  LEFT JOIN public.stock_movements sm
    ON sm.reference_type = 'pos_transaction'
   AND sm.reference_id = pl.transaction_id
   AND sm.reference_line_id = pl.item_id
   AND sm.product_id = pl.product_id
   AND sm.warehouse_id = pl.warehouse_id
   AND sm.type = 'sale_out'
  GROUP BY
    pl.transaction_id, pl.company_id, pl.warehouse_id,
    pl.product_id, pl.item_id, pl.quantity
),
pos_complete AS (
  SELECT
    transaction_id,
    company_id,
    warehouse_id,
    product_id,
    count(*) AS item_lines,
    count(*) FILTER (
      WHERE linked_rows = 1 AND linked_quantity = quantity
    ) AS exact_linked_lines,
    sum(quantity) AS item_quantity
  FROM pos_line_matches
  GROUP BY transaction_id, company_id, warehouse_id, product_id
),
pos_movement_totals AS (
  SELECT
    reference_id AS transaction_id,
    company_id,
    warehouse_id,
    product_id,
    count(*) AS sale_movement_rows,
    count(*) FILTER (WHERE reference_line_id IS NULL) AS unlinked_rows,
    sum(quantity) AS sale_movement_quantity
  FROM public.stock_movements
  WHERE reference_type = 'pos_transaction'
    AND type = 'sale_out'
  GROUP BY reference_id, company_id, warehouse_id, product_id
),
pos_eligible AS (
  SELECT pc.*
  FROM pos_complete pc
  JOIN pos_movement_totals mt
    USING (transaction_id, company_id, warehouse_id, product_id)
  WHERE pc.exact_linked_lines = pc.item_lines
    AND mt.sale_movement_rows = pc.item_lines
    AND mt.unlinked_rows = 0
    AND mt.sale_movement_quantity = pc.item_quantity
)
INSERT INTO public.stock_movements (
  company_id, product_id, warehouse_id, branch_id, type, quantity,
  unit_cost, unit_price, reference_type, reference_id, reference_line_id,
  reverses_movement_id, movement_number, notes, created_by, period_id, created_at
)
SELECT
  sm.company_id,
  sm.product_id,
  sm.warehouse_id,
  sm.branch_id,
  'reversal_in',
  sm.quantity,
  COALESCE(sm.unit_cost, 0),
  sm.unit_price,
  'reversal',
  sm.id,
  NULL,
  sm.id,
  'MV-POS-DUP-REV-' || replace(sm.id::text, '-', ''),
  'Reverse legacy POS out movement: exact line-linked sale_out rows already cover every original POS item.',
  sm.created_by,
  sm.period_id,
  now()
FROM public.stock_movements sm
JOIN pos_eligible e
  ON e.transaction_id = sm.reference_id
 AND e.company_id = sm.company_id
 AND e.product_id = sm.product_id
 AND e.warehouse_id = sm.warehouse_id
WHERE sm.reference_type = 'pos_transaction'
  AND sm.type = 'out'
  AND sm.reference_line_id IS NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.stock_movements reversal
    WHERE reversal.reverses_movement_id = sm.id
  )
ON CONFLICT DO NOTHING;

WITH purchase_lines AS (
  SELECT
    p.id AS purchase_id,
    p.company_id,
    p.warehouse_id,
    pi.id AS item_id,
    pi.product_id,
    pi.quantity
  FROM public.purchases p
  JOIN public.purchase_items pi ON pi.purchase_id = p.id
  WHERE p.status NOT IN ('cancelled', 'canceled', 'voided')
),
purchase_line_matches AS (
  SELECT
    pl.purchase_id,
    pl.company_id,
    pl.warehouse_id,
    pl.product_id,
    pl.item_id,
    pl.quantity,
    count(sm.id) AS linked_rows,
    COALESCE(sum(sm.quantity), 0) AS linked_quantity
  FROM purchase_lines pl
  LEFT JOIN public.stock_movements sm
    ON sm.reference_type = 'purchase'
   AND sm.reference_id = pl.purchase_id
   AND sm.reference_line_id = pl.item_id
   AND sm.product_id = pl.product_id
   AND sm.warehouse_id = pl.warehouse_id
   AND sm.type IN ('in', 'purchase_in')
  GROUP BY
    pl.purchase_id, pl.company_id, pl.warehouse_id,
    pl.product_id, pl.item_id, pl.quantity
),
purchase_complete AS (
  SELECT
    purchase_id,
    company_id,
    warehouse_id,
    product_id,
    count(*) AS item_lines,
    count(*) FILTER (
      WHERE linked_rows = 1 AND linked_quantity = quantity
    ) AS exact_linked_lines
  FROM purchase_line_matches
  GROUP BY purchase_id, company_id, warehouse_id, product_id
),
purchase_unlinked AS (
  SELECT
    company_id,
    reference_id AS purchase_id,
    warehouse_id,
    product_id,
    count(*) AS movement_rows,
    sum(quantity) AS movement_quantity
  FROM public.stock_movements
  WHERE reference_type = 'purchase'
    AND type = 'purchase_in'
    AND reference_line_id IS NULL
  GROUP BY company_id, reference_id, warehouse_id, product_id
),
purchase_eligible AS (
  SELECT pc.*
  FROM purchase_complete pc
  JOIN purchase_unlinked pu
    USING (purchase_id, company_id, warehouse_id, product_id)
  WHERE pc.exact_linked_lines = pc.item_lines
    AND pu.movement_quantity = (
      SELECT sum(pl.quantity)
      FROM purchase_lines pl
      WHERE pl.purchase_id = pc.purchase_id
        AND pl.company_id = pc.company_id
        AND pl.warehouse_id = pc.warehouse_id
        AND pl.product_id = pc.product_id
    )
)
INSERT INTO public.stock_movements (
  company_id, product_id, warehouse_id, branch_id, type, quantity,
  unit_cost, unit_price, reference_type, reference_id, reference_line_id,
  reverses_movement_id, movement_number, notes, created_by, period_id, created_at
)
SELECT
  sm.company_id,
  sm.product_id,
  sm.warehouse_id,
  sm.branch_id,
  'reversal_out',
  sm.quantity,
  COALESCE(sm.unit_cost, 0),
  sm.unit_price,
  'reversal',
  sm.id,
  NULL,
  sm.id,
  'MV-PUR-DUP-REV-' || replace(sm.id::text, '-', ''),
  'Reverse unlinked duplicate purchase_in: every purchase item already has one exact source-line-linked receipt movement.',
  sm.created_by,
  sm.period_id,
  now()
FROM public.stock_movements sm
JOIN purchase_eligible e
  ON e.purchase_id = sm.reference_id
 AND e.company_id = sm.company_id
 AND e.product_id = sm.product_id
 AND e.warehouse_id = sm.warehouse_id
WHERE sm.reference_type = 'purchase'
  AND sm.type = 'purchase_in'
  AND sm.reference_line_id IS NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.stock_movements reversal
    WHERE reversal.reverses_movement_id = sm.id
  )
ON CONFLICT DO NOTHING;

ALTER TABLE public.stock_movements ENABLE TRIGGER trg_stock_movements_apply;
SELECT public.rebuild_stock_caches();

COMMIT;
