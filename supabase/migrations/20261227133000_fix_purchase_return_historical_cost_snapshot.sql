-- Prefer the immutable base-currency acquisition-cost snapshot on purchase lines.
-- For older lines without a snapshot, reproduce the purchase posting allocation:
-- line discount, proportional document discount, then proportional bonus.
-- This migration changes only the purchase-return source-line trigger.
BEGIN;

CREATE OR REPLACE FUNCTION public.guard_purchase_return_source_line()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_purchase_id uuid;
  v_company_id uuid;
  v_source_purchase_id uuid;
  v_source_product_id uuid;
  v_source_quantity numeric;
  v_source_unit_price numeric;
  v_exchange_rate numeric;
  v_saved_cost numeric;
  v_line_net numeric;
  v_total_line_discount numeric;
  v_header_discount numeric;
  v_discount_share numeric;
  v_bonus_share numeric;
  v_purchase_subtotal numeric;
  v_purchase_discount_amount numeric;
  v_purchase_discount_percent numeric;
  v_purchase_bonus_amount numeric;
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
         pi.unit_price, p.exchange_rate, pi.cost_per_unit_base,
         p.subtotal, p.discount_amount, p.discount_percent, p.bonus_amount
    INTO v_source_purchase_id, v_source_product_id, v_source_quantity,
         v_source_unit_price, v_exchange_rate, v_saved_cost,
         v_purchase_subtotal, v_purchase_discount_amount,
         v_purchase_discount_percent, v_purchase_bonus_amount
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

  IF v_source_quantity IS NULL OR v_source_quantity <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'كمية سطر الشراء الأصلي غير صالحة';
  END IF;

  -- Saved snapshot is already in the company's base currency and is authoritative.
  IF v_saved_cost IS NOT NULL THEN
    IF v_saved_cost < 0 OR v_saved_cost::text IN ('NaN','Infinity','-Infinity') THEN
      RAISE EXCEPTION USING ERRCODE = '23514',
        MESSAGE = 'لقطة تكلفة الشراء المحفوظة بالعملة الأساسية غير صالحة';
    END IF;
    v_cost := v_saved_cost;
  ELSE
    IF v_source_unit_price IS NULL OR v_source_unit_price < 0
       OR v_exchange_rate IS NULL OR v_exchange_rate <= 0
       OR v_exchange_rate::text IN ('NaN','Infinity','-Infinity') THEN
      RAISE EXCEPTION USING ERRCODE = '23514',
        MESSAGE = 'لا يمكن اشتقاق تكلفة شراء تاريخية صحيحة بالعملة الأساسية';
    END IF;

    v_line_net := v_source_quantity * v_source_unit_price
      - COALESCE((SELECT pi.discount_amount FROM public.purchase_items pi
                  WHERE pi.id = NEW.source_item_id), 0);

    SELECT COALESCE(SUM(COALESCE(pi.discount_amount, 0)), 0)
      INTO v_total_line_discount
    FROM public.purchase_items pi
    WHERE pi.purchase_id = v_purchase_id;

    v_header_discount := CASE
      WHEN COALESCE(v_purchase_discount_percent, 0) > 0
        THEN GREATEST(v_purchase_subtotal - v_total_line_discount, 0)
             * v_purchase_discount_percent / 100
      ELSE GREATEST(COALESCE(v_purchase_discount_amount, 0)
                    - v_total_line_discount, 0)
    END;

    v_discount_share := CASE
      WHEN v_purchase_subtotal - v_total_line_discount > 0
        THEN v_line_net * v_header_discount
             / (v_purchase_subtotal - v_total_line_discount)
      ELSE 0
    END;

    v_bonus_share := CASE
      WHEN v_purchase_subtotal - v_total_line_discount - v_header_discount > 0
        THEN (v_line_net - v_discount_share) * COALESCE(v_purchase_bonus_amount, 0)
             / (v_purchase_subtotal - v_total_line_discount - v_header_discount)
      ELSE 0
    END;

    v_cost := (v_line_net-v_discount_share-v_bonus_share)/v_source_quantity/v_exchange_rate;
  END IF;

  IF v_cost IS NULL OR v_cost < 0
     OR v_cost::text IN ('NaN','Infinity','-Infinity') THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'تعذر تحديد تكلفة المرتجع بالعملة الأساسية';
  END IF;

  SELECT COALESCE(SUM(ri.quantity), 0)
    INTO v_already_returned
  FROM public.purchase_return_items ri
  JOIN public.purchase_returns rh ON rh.id = ri.return_id
  WHERE ri.source_item_id = NEW.source_item_id
    AND ri.id IS DISTINCT FROM NEW.id
    AND rh.company_id = v_company_id
    AND COALESCE(rh.status, '') <> 'cancelled';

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

COMMIT;
