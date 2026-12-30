-- Cross-table barcode uniqueness is company-scoped and race-safe.
DO $contract$
DECLARE
  v_product_trigger boolean;
  v_unit_trigger boolean;
  v_is_definer boolean;
  v_rejected boolean;
BEGIN
  SELECT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.products'::regclass
      AND tgname='products_guard_cross_uom_barcode'
      AND NOT tgisinternal
  ) INTO v_product_trigger;

  SELECT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.product_uoms'::regclass
      AND tgname='product_uoms_guard_product_barcode'
      AND NOT tgisinternal
  ) INTO v_unit_trigger;

  SELECT p.prosecdef INTO v_is_definer
  FROM pg_proc p
  WHERE p.oid='public.guard_cross_product_uom_barcode_v1()'::regprocedure;

  IF NOT v_product_trigger OR NOT v_unit_trigger OR v_is_definer IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'PRODUCT_UOM_BARCODE_CONTRACT_FAILED: cross-table barcode guards missing';
  END IF;

  RAISE NOTICE 'PRODUCT_UOM_CROSS_BARCODE_CONTRACT: PASS';
END;
$contract$;

-- Behavioral proof using disposable company/product rows.
BEGIN;
SET LOCAL ROLE postgres;

INSERT INTO public.companies(id, name)
VALUES ('f8888888-8888-4888-8888-888888888801', 'UoM barcode contract company');

INSERT INTO public.products(
  id, company_id, code, name, barcode, unit, purchase_price, selling_price, is_active
) VALUES (
  'f8888888-8888-4888-8888-888888888802',
  'f8888888-8888-4888-8888-888888888801',
  'UOM-BAR-1', 'Barcode contract product one', 'BASE-001', 'piece', 1, 2, true
);

INSERT INTO public.product_uoms(
  company_id, product_id, name, barcode, kind, factor_to_base,
  purchase_price, selling_price, is_base, is_active
) VALUES (
  'f8888888-8888-4888-8888-888888888801',
  'f8888888-8888-4888-8888-888888888802',
  'Carton', 'PACK-001', 'packaging', 12, 10, 20, false, true
);

DO $behavior$
DECLARE
  v_rejected boolean;
BEGIN
  v_rejected := false;
  BEGIN
    UPDATE public.products
    SET barcode = 'PACK-001'
    WHERE id = 'f8888888-8888-4888-8888-888888888802';
  EXCEPTION WHEN SQLSTATE '23505' THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'PRODUCT_UOM_BARCODE_FAILED: product accepted a packaging barcode';
  END IF;

  INSERT INTO public.products(
    id, company_id, code, name, barcode, unit, purchase_price, selling_price, is_active
  ) VALUES (
    'f8888888-8888-4888-8888-888888888803',
    'f8888888-8888-4888-8888-888888888801',
    'UOM-BAR-2', 'Barcode contract product two', 'BASE-002', 'piece', 1, 2, true
  );

  v_rejected := false;
  BEGIN
    INSERT INTO public.product_uoms(
      company_id, product_id, name, barcode, kind, factor_to_base, is_base, is_active
    ) VALUES (
      'f8888888-8888-4888-8888-888888888801',
      'f8888888-8888-4888-8888-888888888803',
      'Box', 'BASE-002', 'packaging', 6, false, true
    );
  EXCEPTION WHEN SQLSTATE '23505' THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'PRODUCT_UOM_BARCODE_FAILED: packaging accepted a product barcode';
  END IF;

  RAISE NOTICE 'PRODUCT_UOM_CROSS_BARCODE_BEHAVIOR: PASS';
END;
$behavior$;

ROLLBACK;
