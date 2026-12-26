-- Enforce company-scoped barcode uniqueness and attach purchase receipts to product batches.
CREATE UNIQUE INDEX IF NOT EXISTS products_company_barcode_normalized_uidx
  ON public.products (company_id, lower(btrim(barcode)))
  WHERE NULLIF(btrim(barcode), '') IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS product_batches_company_product_batch_no_uidx
  ON public.product_batches (company_id, product_id, batch_no)
  WHERE batch_no IS NOT NULL;

CREATE OR REPLACE FUNCTION public.assign_purchase_stock_batch_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_purchase_id uuid;
  v_purchase_number text;
  v_item_product_id uuid;
  v_expiry_date date;
  v_batch_no text;
BEGIN
  IF NEW.type IS DISTINCT FROM 'purchase_in'
     OR NEW.reference_type IS DISTINCT FROM 'purchase' THEN
    RETURN NEW;
  END IF;

  IF NEW.reference_line_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'Purchase receipt movement must reference its source purchase item';
  END IF;

  SELECT pi.purchase_id, pi.product_id, pi.expiry_date, p.purchase_number
    INTO v_purchase_id, v_item_product_id, v_expiry_date, v_purchase_number
  FROM public.purchase_items pi
  JOIN public.purchases p ON p.id = pi.purchase_id
  WHERE pi.id = NEW.reference_line_id
    AND p.company_id = NEW.company_id;

  IF NOT FOUND OR v_item_product_id IS DISTINCT FROM NEW.product_id THEN
    RAISE EXCEPTION USING ERRCODE = '23503',
      MESSAGE = 'Purchase item reference does not match the stock movement product/company';
  END IF;

  IF NEW.batch_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.product_batches pb
      WHERE pb.id = NEW.batch_id
        AND pb.company_id = NEW.company_id
        AND pb.product_id = NEW.product_id
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '23503',
        MESSAGE = 'Purchase stock movement batch does not match product/company';
    END IF;
    RETURN NEW;
  END IF;

  v_batch_no := 'PUR-' ||
    COALESCE(NULLIF(v_purchase_number, ''), LEFT(v_purchase_id::text, 8)) ||
    '-' || LEFT(REPLACE(NEW.reference_line_id::text, '-', ''), 8);

  INSERT INTO public.product_batches (
    company_id, product_id, batch_no, expiry_date, is_active
  ) VALUES (
    NEW.company_id, NEW.product_id, v_batch_no, v_expiry_date, true
  )
  ON CONFLICT (company_id, product_id, batch_no)
    WHERE batch_no IS NOT NULL
  DO UPDATE SET
    expiry_date = COALESCE(public.product_batches.expiry_date, EXCLUDED.expiry_date),
    is_active = true
  RETURNING id INTO NEW.batch_id;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS a_stock_purchase_batch_assign ON public.stock_movements;
CREATE TRIGGER a_stock_purchase_batch_assign
BEFORE INSERT ON public.stock_movements
FOR EACH ROW EXECUTE FUNCTION public.assign_purchase_stock_batch_v1();

COMMENT ON FUNCTION public.assign_purchase_stock_batch_v1() IS
  'Assigns purchase-in movements to deterministic product batches using purchase item expiry metadata.';
