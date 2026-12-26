-- Prevent cancelling an invoice while linked installment vouchers remain active.
-- The linked voucher must be reversed first so its journal, cash box and party
-- ledger effects are reversed and the invoice balance is restored atomically.
CREATE OR REPLACE FUNCTION public.guard_invoice_linked_vouchers_before_cancel()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_active_voucher_exists boolean := false;
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status
     AND lower(COALESCE(NEW.status::text, '')) IN ('cancelled', 'canceled') THEN
    IF TG_TABLE_NAME = 'sales_invoices' THEN
      SELECT EXISTS (
        SELECT 1
        FROM public.receipt_vouchers rv
        WHERE rv.source_document_type = 'sales_invoice'
          AND rv.source_document_id = OLD.id
          AND lower(COALESCE(rv.status::text, '')) NOT IN ('cancelled', 'canceled')
      ) INTO v_active_voucher_exists;
    ELSIF TG_TABLE_NAME = 'purchases' THEN
      SELECT EXISTS (
        SELECT 1
        FROM public.payment_vouchers pv
        WHERE pv.source_document_type = 'purchase_invoice'
          AND pv.source_document_id = OLD.id
          AND lower(COALESCE(pv.status::text, '')) NOT IN ('cancelled', 'canceled')
      ) INTO v_active_voucher_exists;
    END IF;

    IF v_active_voucher_exists THEN
      RAISE EXCEPTION USING ERRCODE = '23514',
        MESSAGE = 'لا يمكن إلغاء الفاتورة قبل إلغاء سندات الدفعات المرتبطة بها؛ ألغِ السند أولاً لعكس القيد والصندوق وحركة الطرف.';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_guard_sales_invoice_linked_vouchers_cancel
  ON public.sales_invoices;
CREATE TRIGGER trg_guard_sales_invoice_linked_vouchers_cancel
BEFORE UPDATE OF status ON public.sales_invoices
FOR EACH ROW
EXECUTE FUNCTION public.guard_invoice_linked_vouchers_before_cancel();

DROP TRIGGER IF EXISTS trg_guard_purchase_invoice_linked_vouchers_cancel
  ON public.purchases;
CREATE TRIGGER trg_guard_purchase_invoice_linked_vouchers_cancel
BEFORE UPDATE OF status ON public.purchases
FOR EACH ROW
EXECUTE FUNCTION public.guard_invoice_linked_vouchers_before_cancel();

REVOKE ALL ON FUNCTION public.guard_invoice_linked_vouchers_before_cancel() FROM PUBLIC, anon, authenticated;
