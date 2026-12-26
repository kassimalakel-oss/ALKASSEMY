-- Prevent source invoice/purchase lines from being reduced below active returned quantities.
-- Return creation already locks the source item row; these source-side triggers
-- serialize edits against that same row lock and reject destructive reductions.
-- Cancelled returns remain historical but no longer consume the returnable quantity.
-- This migration deliberately does not enable RLS or alter any policies/grants.

BEGIN;

CREATE OR REPLACE FUNCTION public.guard_sales_invoice_item_return_ceiling()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $function$
DECLARE
  v_active_returned numeric := 0;
BEGIN
  SELECT COALESCE(SUM(ri.quantity), 0)
    INTO v_active_returned
  FROM public.sales_return_items ri
  JOIN public.sales_returns rh ON rh.id = ri.return_id
  WHERE ri.source_item_id = OLD.id
    AND COALESCE(rh.status, '') <> 'cancelled';

  IF TG_OP = 'DELETE' THEN
    IF v_active_returned > 0 THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE = format(
          'لا يمكن حذف سطر فاتورة بيع مرتبط بمرتجعات نشطة؛ الكمية المرتجعة=%s',
          v_active_returned
        );
    END IF;
    RETURN OLD;
  END IF;

  IF v_active_returned > 0
     AND (NEW.invoice_id IS DISTINCT FROM OLD.invoice_id
          OR NEW.product_id IS DISTINCT FROM OLD.product_id) THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE = 'لا يمكن نقل سطر فاتورة البيع أو تغيير صنفه بعد إنشاء مرتجعات نشطة مرتبطة به';
  END IF;

  IF v_active_returned > 0
     AND (NEW.quantity IS NULL OR NEW.quantity < v_active_returned) THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE = format(
        'لا يمكن خفض كمية سطر فاتورة البيع إلى أقل من الكمية المرتجعة النشطة. المرتجع=%s، المطلوب=%s',
        v_active_returned,
        NEW.quantity
      );
  END IF;

  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.guard_purchase_item_return_ceiling()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $function$
DECLARE
  v_active_returned numeric := 0;
BEGIN
  SELECT COALESCE(SUM(ri.quantity), 0)
    INTO v_active_returned
  FROM public.purchase_return_items ri
  JOIN public.purchase_returns rh ON rh.id = ri.return_id
  WHERE ri.source_item_id = OLD.id
    AND COALESCE(rh.status, '') <> 'cancelled';

  IF TG_OP = 'DELETE' THEN
    IF v_active_returned > 0 THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE = format(
          'لا يمكن حذف سطر فاتورة شراء مرتبط بمرتجعات نشطة؛ الكمية المرتجعة=%s',
          v_active_returned
        );
    END IF;
    RETURN OLD;
  END IF;

  IF v_active_returned > 0
     AND (NEW.purchase_id IS DISTINCT FROM OLD.purchase_id
          OR NEW.product_id IS DISTINCT FROM OLD.product_id) THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE = 'لا يمكن نقل سطر فاتورة الشراء أو تغيير صنفه بعد إنشاء مرتجعات نشطة مرتبطة به';
  END IF;

  IF v_active_returned > 0
     AND (NEW.quantity IS NULL OR NEW.quantity < v_active_returned) THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE = format(
        'لا يمكن خفض كمية سطر فاتورة الشراء إلى أقل من الكمية المرتجعة النشطة. المرتجع=%s، المطلوب=%s',
        v_active_returned,
        NEW.quantity
      );
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_guard_sales_invoice_item_return_ceiling
  ON public.sales_invoice_items;
CREATE TRIGGER trg_guard_sales_invoice_item_return_ceiling
BEFORE DELETE OR UPDATE OF invoice_id, product_id, quantity
ON public.sales_invoice_items
FOR EACH ROW
EXECUTE FUNCTION public.guard_sales_invoice_item_return_ceiling();

DROP TRIGGER IF EXISTS trg_guard_purchase_item_return_ceiling
  ON public.purchase_items;
CREATE TRIGGER trg_guard_purchase_item_return_ceiling
BEFORE DELETE OR UPDATE OF purchase_id, product_id, quantity
ON public.purchase_items
FOR EACH ROW
EXECUTE FUNCTION public.guard_purchase_item_return_ceiling();

COMMIT;
