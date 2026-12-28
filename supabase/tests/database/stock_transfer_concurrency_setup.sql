-- Install a test-only delay so the second session overlaps the first transfer
-- while the canonical per-product/warehouse lock is held.
CREATE OR REPLACE FUNCTION public.test_pause_stock_transfer_out_v1()
RETURNS trigger LANGUAGE plpgsql AS $fn$
BEGIN
 IF NEW.type='transfer_out' AND NEW.reference_type='transfer' THEN
  PERFORM pg_sleep(1.0);
 END IF;
 RETURN NEW;
END
$fn$;
DROP TRIGGER IF EXISTS zz_test_pause_stock_transfer_out ON public.stock_movements;
CREATE TRIGGER zz_test_pause_stock_transfer_out
BEFORE INSERT ON public.stock_movements
FOR EACH ROW EXECUTE FUNCTION public.test_pause_stock_transfer_out_v1();
