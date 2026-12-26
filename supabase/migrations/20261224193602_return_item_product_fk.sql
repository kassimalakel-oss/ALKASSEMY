-- Provide the product relationship used by Flutter's embedded return-item queries.
-- No RLS, policy, or grant changes.
BEGIN;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.purchase_return_items'::regclass
      AND conname='purchase_return_items_product_id_fkey'
  ) THEN
    ALTER TABLE public.purchase_return_items
      ADD CONSTRAINT purchase_return_items_product_id_fkey
      FOREIGN KEY (product_id) REFERENCES public.products(id) ON DELETE SET NULL;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.sales_return_items'::regclass
      AND conname='sales_return_items_product_id_fkey'
  ) THEN
    ALTER TABLE public.sales_return_items
      ADD CONSTRAINT sales_return_items_product_id_fkey
      FOREIGN KEY (product_id) REFERENCES public.products(id) ON DELETE SET NULL;
  END IF;
END;
$$;

CREATE INDEX IF NOT EXISTS idx_purchase_return_items_product_id
  ON public.purchase_return_items(product_id);
CREATE INDEX IF NOT EXISTS idx_sales_return_items_product_id
  ON public.sales_return_items(product_id);

COMMIT;
