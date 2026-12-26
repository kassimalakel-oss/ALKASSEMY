-- Keep Flutter's payment_date field compatible with the required database date column.
-- No RLS, policy, or grant changes.
BEGIN;

UPDATE public.payments
SET payment_date = COALESCE(payment_date, date),
    date = COALESCE(payment_date, date)
WHERE payment_date IS NULL OR payment_date IS DISTINCT FROM date;

CREATE OR REPLACE FUNCTION public.sync_flutter_payment_date_columns()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.date := COALESCE(NEW.payment_date, NEW.date, CURRENT_DATE);
    NEW.payment_date := NEW.date;
  ELSE
    IF NEW.payment_date IS DISTINCT FROM OLD.payment_date THEN
      NEW.date := NEW.payment_date;
    ELSIF NEW.date IS DISTINCT FROM OLD.date THEN
      NEW.payment_date := NEW.date;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_flutter_payment_date_columns ON public.payments;
CREATE TRIGGER trg_sync_flutter_payment_date_columns
BEFORE INSERT OR UPDATE OF date, payment_date ON public.payments
FOR EACH ROW EXECUTE FUNCTION public.sync_flutter_payment_date_columns();

COMMIT;
