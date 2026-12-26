-- Enforce source-line quantity ceilings and preserve acquisition cost on returns.
-- The source row lock serializes competing returns from separate devices.
-- No RLS, policy, grant, or production-data changes.
BEGIN;

ALTER TABLE public.sales_return_items
  ADD COLUMN IF NOT EXISTS cost_per_unit_base numeric;
ALTER TABLE public.purchase_return_items
  ADD COLUMN IF NOT EXISTS cost_per_unit_base numeric;

CREATE OR REPLACE FUNCTION public.guard_sales_return_source_line()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_invoice_id uuid;
  v_company_id uuid;
  v_source_invoice_id uuid;
  v_source_product_id uuid;
  v_source_quantity numeric;
  v_cost numeric;
  v_cost_currency text;
  v_base_currency text;
  v_already_returned numeric;
BEGIN
  IF NEW.product_id IS NULL THEN
    NEW.cost_per_unit_base := NULL;
    RETURN NEW;
  END IF;

  IF NEW.source_item_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'يجب ربط سطر مرتجع المبيعات بسطر الفاتورة الأصلي لحماية الكمية والتكلفة';
  END IF;

  SELECT sr.original_invoice_id, sr.company_id
    INTO v_invoice_id, v_company_id
  FROM public.sales_returns sr
  WHERE sr.id = NEW.return_id
  FOR UPDATE;

  IF v_invoice_id IS NULL OR v_company_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23503',
      MESSAGE = 'الفاتورة الأصلية أو الشركة المرتبطة بمرتجع المبيعات غير موجودة';
  END IF;

  SELECT si.invoice_id, si.product_id, COALESCE(si.quantity, 0),
         si.cost_per_unit_base, si.cost_currency_code, inv.base_currency_code
    INTO v_source_invoice_id, v_source_product_id, v_source_quantity,
         v_cost, v_cost_currency, v_base_currency
  FROM public.sales_invoice_items si
  JOIN public.sales_invoices inv ON inv.id = si.invoice_id
  WHERE si.id = NEW.source_item_id
    AND inv.company_id = v_company_id
  FOR UPDATE OF si;

  IF NOT FOUND OR v_source_invoice_id IS DISTINCT FROM v_invoice_id
     OR v_source_product_id IS DISTINCT FROM NEW.product_id THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'سطر المصدر لا ينتمي إلى فاتورة المبيعات أو الصنف المحدد';
  END IF;

  IF v_cost IS NULL OR v_cost < 0
     OR COALESCE(v_cost_currency, '') <> COALESCE(v_base_currency, 'YER') THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'لا توجد تكلفة شراء تاريخية صالحة بالعملة الأساسية لسطر الفاتورة';
  END IF;

  SELECT COALESCE(SUM(ri.quantity), 0)
    INTO v_already_returned
  FROM public.sales_return_items ri
  JOIN public.sales_returns rh ON rh.id = ri.return_id
  WHERE ri.source_item_id = NEW.source_item_id
    AND ri.id IS DISTINCT FROM NEW.id
    AND rh.company_id = v_company_id;

  IF NEW.quantity IS NULL OR NEW.quantity <= 0
     OR v_already_returned + NEW.quantity > v_source_quantity THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = format(
        'كمية المرتجع تتجاوز الكمية المتبقية في سطر الفاتورة. الأصل=%s، المرتجع السابق=%s، المطلوب=%s',
        v_source_quantity, v_already_returned, NEW.quantity
      );
  END IF;

  NEW.cost_per_unit_base := v_cost;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.guard_purchase_return_source_line()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_purchase_id uuid;
  v_company_id uuid;
  v_source_purchase_id uuid;
  v_source_product_id uuid;
  v_source_quantity numeric;
  v_source_unit_price numeric;
  v_exchange_rate numeric;
  v_cost numeric;
  v_already_returned numeric;
BEGIN
  IF NEW.product_id IS NULL THEN
    NEW.cost_per_unit_base := NULL;
    RETURN NEW;
  END IF;

  IF NEW.source_item_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'يجب ربط سطر مرتجع المشتريات بسطر الشراء الأصلي لحماية الكمية والتكلفة';
  END IF;

  SELECT pr.purchase_id, pr.company_id
    INTO v_purchase_id, v_company_id
  FROM public.purchase_returns pr
  WHERE pr.id = NEW.return_id
  FOR UPDATE;

  IF v_purchase_id IS NULL OR v_company_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23503',
      MESSAGE = 'مستند الشراء الأصلي أو الشركة المرتبطة بمرتجع المشتريات غير موجودة';
  END IF;

  SELECT pi.purchase_id, pi.product_id, COALESCE(pi.quantity, 0),
         pi.unit_price, p.exchange_rate
    INTO v_source_purchase_id, v_source_product_id, v_source_quantity,
         v_source_unit_price, v_exchange_rate
  FROM public.purchase_items pi
  JOIN public.purchases p ON p.id = pi.purchase_id
  WHERE pi.id = NEW.source_item_id
    AND p.company_id = v_company_id
  FOR UPDATE OF pi;

  IF NOT FOUND OR v_source_purchase_id IS DISTINCT FROM v_purchase_id
     OR v_source_product_id IS DISTINCT FROM NEW.product_id THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'سطر المصدر لا ينتمي إلى مستند الشراء أو الصنف المحدد';
  END IF;

  IF v_source_unit_price IS NULL OR v_source_unit_price < 0
     OR v_exchange_rate IS NULL OR v_exchange_rate <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'لا يمكن اشتقاق تكلفة شراء تاريخية صحيحة بالعملة الأساسية';
  END IF;

  v_cost := v_source_unit_price / v_exchange_rate;

  SELECT COALESCE(SUM(ri.quantity), 0)
    INTO v_already_returned
  FROM public.purchase_return_items ri
  JOIN public.purchase_returns rh ON rh.id = ri.return_id
  WHERE ri.source_item_id = NEW.source_item_id
    AND ri.id IS DISTINCT FROM NEW.id
    AND rh.company_id = v_company_id;

  IF NEW.quantity IS NULL OR NEW.quantity <= 0
     OR v_already_returned + NEW.quantity > v_source_quantity THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = format(
        'كمية المرتجع تتجاوز الكمية المتبقية في سطر الشراء. الأصل=%s، المرتجع السابق=%s، المطلوب=%s',
        v_source_quantity, v_already_returned, NEW.quantity
      );
  END IF;

  NEW.cost_per_unit_base := v_cost;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_sales_return_source_line ON public.sales_return_items;
CREATE TRIGGER trg_guard_sales_return_source_line
BEFORE INSERT OR UPDATE OF source_item_id, product_id, quantity
ON public.sales_return_items
FOR EACH ROW EXECUTE FUNCTION public.guard_sales_return_source_line();

DROP TRIGGER IF EXISTS trg_guard_purchase_return_source_line ON public.purchase_return_items;
CREATE TRIGGER trg_guard_purchase_return_source_line
BEFORE INSERT OR UPDATE OF source_item_id, product_id, quantity
ON public.purchase_return_items
FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_return_source_line();

COMMIT;
