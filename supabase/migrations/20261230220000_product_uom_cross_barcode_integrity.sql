-- Prevent a product barcode from colliding with a retail-unit barcode
-- within the same company. Advisory locks close the cross-table race window.
BEGIN;

CREATE OR REPLACE FUNCTION public.guard_cross_product_uom_barcode_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_barcode text;
BEGIN
  v_barcode := NULLIF(btrim(NEW.barcode), '');
  NEW.barcode := v_barcode;
  IF v_barcode IS NULL OR NEW.company_id IS NULL THEN
    RETURN NEW;
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended(NEW.company_id::text || ':' || v_barcode, 0)
  );

  IF TG_TABLE_NAME = 'products' THEN
    IF EXISTS (
      SELECT 1 FROM public.product_uoms u
      WHERE u.company_id = NEW.company_id
        AND u.barcode = v_barcode
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '23505',
        MESSAGE = 'BARCODE_COLLISION: هذا الباركود مستخدم لوحدة تغليف أخرى في الشركة';
    END IF;
  ELSE
    IF EXISTS (
      SELECT 1 FROM public.products p
      WHERE p.company_id = NEW.company_id
        AND p.barcode = v_barcode
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '23505',
        MESSAGE = 'BARCODE_COLLISION: هذا الباركود مستخدم لصنف في الشركة';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.guard_cross_product_uom_barcode_v1()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS products_guard_cross_uom_barcode ON public.products;
CREATE TRIGGER products_guard_cross_uom_barcode
BEFORE INSERT OR UPDATE OF company_id, barcode
ON public.products
FOR EACH ROW
EXECUTE FUNCTION public.guard_cross_product_uom_barcode_v1();

DROP TRIGGER IF EXISTS product_uoms_guard_product_barcode ON public.product_uoms;
CREATE TRIGGER product_uoms_guard_product_barcode
BEFORE INSERT OR UPDATE OF company_id, barcode
ON public.product_uoms
FOR EACH ROW
EXECUTE FUNCTION public.guard_cross_product_uom_barcode_v1();

COMMIT;
