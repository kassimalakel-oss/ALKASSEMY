BEGIN;

-- Return source-batch allocation is only valid for the three return movement
-- shapes. Do not run its direction lookup for ordinary transfers, purchases,
-- sales, adjustments, or reversals.
DROP TRIGGER IF EXISTS a_stock_movement_document_return_batches
  ON public.stock_movements;

CREATE TRIGGER a_stock_movement_document_return_batches
BEFORE INSERT ON public.stock_movements
FOR EACH ROW
WHEN (
  (NEW.reference_type='pos_return' AND NEW.type='return_in')
  OR (NEW.reference_type='sales_return' AND NEW.type='return_in')
  OR (NEW.reference_type='purchase_return' AND NEW.type='return_out')
)
EXECUTE FUNCTION public.allocate_document_return_source_batches_v1();

COMMIT;
