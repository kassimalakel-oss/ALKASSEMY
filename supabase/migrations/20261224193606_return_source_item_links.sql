-- Preserve the exact source invoice/purchase line for each return line.
-- Enables cumulative quantity validation and historical-cost restoration.
-- No RLS, policy, grant, or production-data changes.
BEGIN;

ALTER TABLE public.purchase_return_items
  ADD COLUMN IF NOT EXISTS source_item_id uuid;

ALTER TABLE public.sales_return_items
  ADD COLUMN IF NOT EXISTS source_item_id uuid;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.purchase_return_items'::regclass
      AND conname='purchase_return_items_source_item_id_fkey'
  ) THEN
    ALTER TABLE public.purchase_return_items
      ADD CONSTRAINT purchase_return_items_source_item_id_fkey
      FOREIGN KEY (source_item_id)
      REFERENCES public.purchase_items(id)
      ON DELETE SET NULL;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.sales_return_items'::regclass
      AND conname='sales_return_items_source_item_id_fkey'
  ) THEN
    ALTER TABLE public.sales_return_items
      ADD CONSTRAINT sales_return_items_source_item_id_fkey
      FOREIGN KEY (source_item_id)
      REFERENCES public.sales_invoice_items(id)
      ON DELETE SET NULL;
  END IF;
END;
$$;

CREATE INDEX IF NOT EXISTS idx_purchase_return_items_source_item_id
  ON public.purchase_return_items(source_item_id)
  WHERE source_item_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_sales_return_items_source_item_id
  ON public.sales_return_items(source_item_id)
  WHERE source_item_id IS NOT NULL;

COMMIT;
