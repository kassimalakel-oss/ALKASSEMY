-- Serialize sales-return creation with sales-invoice revision/cancellation.
-- The invoice row is the common lock: invoice revisions lock it before checking
-- for linked returns, so return creation must acquire that same lock before
-- inserting its header. This closes the check-then-insert race.
BEGIN;

CREATE OR REPLACE FUNCTION public.lock_sales_invoice_for_return_creation_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_invoice_id uuid;
  v_invoice record;
BEGIN
  v_invoice_id := COALESCE(NEW.original_invoice_id, NEW.invoice_id);
  IF v_invoice_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='فاتورة البيع الأصلية مطلوبة قبل إنشاء مرتجع المبيعات';
  END IF;

  SELECT i.id, i.company_id, i.party_id, i.warehouse_id, i.status, i.is_posted
    INTO v_invoice
  FROM public.sales_invoices i
  WHERE i.id=v_invoice_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='فاتورة البيع الأصلية غير موجودة';
  END IF;

  IF v_invoice.company_id IS DISTINCT FROM NEW.company_id
     OR v_invoice.party_id IS DISTINCT FROM NEW.party_id
     OR v_invoice.warehouse_id IS DISTINCT FROM NEW.warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='مرتجع المبيعات لا يطابق الشركة أو العميل أو المستودع في الفاتورة الأصلية';
  END IF;

  IF NOT COALESCE(v_invoice.is_posted,false)
     OR v_invoice.status NOT IN ('confirmed','completed','posted') THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إنشاء مرتجع لفاتورة بيع غير مرحلة أو ملغاة';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_lock_sales_invoice_for_return_creation
  ON public.sales_returns;
CREATE TRIGGER trg_lock_sales_invoice_for_return_creation
BEFORE INSERT OR UPDATE OF company_id, party_id, warehouse_id, invoice_id, original_invoice_id
ON public.sales_returns
FOR EACH ROW
EXECUTE FUNCTION public.lock_sales_invoice_for_return_creation_v1();

REVOKE ALL ON FUNCTION public.lock_sales_invoice_for_return_creation_v1() FROM PUBLIC, anon;

COMMIT;
