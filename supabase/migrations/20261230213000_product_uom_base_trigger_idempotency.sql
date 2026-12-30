-- Make the two legacy/base-unit triggers safe regardless of trigger firing order.
-- Both may execute on a new product; only one base UoM must ever be created.
BEGIN;

CREATE OR REPLACE FUNCTION public.sync_product_base_uom()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_unit_name text;
BEGIN
  v_unit_name := COALESCE(NULLIF(BTRIM(NEW.unit), ''), 'piece');

  -- Prefer updating the base row. This handles both UPDATE events and the
  -- second INSERT trigger after the first trigger has already seeded it.
  UPDATE public.product_uoms
  SET name = v_unit_name,
      purchase_price = NEW.purchase_price,
      selling_price = NEW.selling_price,
      updated_at = now()
  WHERE company_id = NEW.company_id
    AND product_id = NEW.id
    AND is_base = true;

  IF FOUND THEN
    RETURN NEW;
  END IF;

  -- A first INSERT event has no base row yet. The conflict-safe insert also
  -- protects concurrent/replayed trigger execution against the partial unique
  -- index enforcing one base unit per product.
  INSERT INTO public.product_uoms (
    company_id, product_id, name, kind, factor_to_base,
    purchase_price, selling_price, is_base, is_active
  ) VALUES (
    NEW.company_id, NEW.id, v_unit_name, 'unit', 1,
    NEW.purchase_price, NEW.selling_price, true, true
  )
  ON CONFLICT DO NOTHING;

  -- If another trigger invocation won the insert race, synchronize the row
  -- that now exists without attempting a second insert.
  UPDATE public.product_uoms
  SET name = v_unit_name,
      purchase_price = NEW.purchase_price,
      selling_price = NEW.selling_price,
      updated_at = now()
  WHERE company_id = NEW.company_id
    AND product_id = NEW.id
    AND is_base = true;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_product_base_uom()
  FROM PUBLIC, anon, authenticated;

COMMIT;
