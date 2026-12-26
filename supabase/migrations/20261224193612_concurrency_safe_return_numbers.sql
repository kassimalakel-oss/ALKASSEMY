-- Allocate return numbers inside the insert transaction.
-- This prevents two devices from selecting the same next number.
-- No RLS, policy, grant, or production data changes.
BEGIN;

CREATE OR REPLACE FUNCTION public.assign_sales_return_number()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_next bigint;
BEGIN
  PERFORM pg_advisory_xact_lock(
    hashtextextended('sales-return-number:' || NEW.company_id::text, 0)
  );

  SELECT COALESCE(
    MAX(substring(return_number FROM '^SR-([0-9]+)$')::bigint), 0
  ) + 1
  INTO v_next
  FROM public.sales_returns
  WHERE company_id = NEW.company_id
    AND return_number ~ '^SR-[0-9]+$';

  NEW.return_number := 'SR-' || lpad(v_next::text, 4, '0');
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.assign_purchase_return_number()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_next bigint;
BEGIN
  PERFORM pg_advisory_xact_lock(
    hashtextextended('purchase-return-number:' || NEW.company_id::text, 0)
  );

  SELECT COALESCE(
    MAX(substring(return_number FROM '^PR-([0-9]+)$')::bigint), 0
  ) + 1
  INTO v_next
  FROM public.purchase_returns
  WHERE company_id = NEW.company_id
    AND return_number ~ '^PR-[0-9]+$';

  NEW.return_number := 'PR-' || lpad(v_next::text, 4, '0');
  RETURN NEW;
END;
$$;

CREATE UNIQUE INDEX IF NOT EXISTS uq_sales_returns_company_number
  ON public.sales_returns(company_id, return_number)
  WHERE return_number IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_purchase_returns_company_number
  ON public.purchase_returns(company_id, return_number)
  WHERE return_number IS NOT NULL;

DROP TRIGGER IF EXISTS trg_assign_sales_return_number ON public.sales_returns;
CREATE TRIGGER trg_assign_sales_return_number
BEFORE INSERT ON public.sales_returns
FOR EACH ROW EXECUTE FUNCTION public.assign_sales_return_number();

DROP TRIGGER IF EXISTS trg_assign_purchase_return_number ON public.purchase_returns;
CREATE TRIGGER trg_assign_purchase_return_number
BEFORE INSERT ON public.purchase_returns
FOR EACH ROW EXECUTE FUNCTION public.assign_purchase_return_number();

COMMIT;
