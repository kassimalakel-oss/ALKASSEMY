-- Preserve the accounting base currency and per-line acquisition cost at document time.
-- Nullable columns keep legacy invoices readable; new sales code validates snapshots
-- before confirmation and posting. No table policies or RLS settings are changed.
ALTER TABLE public.sales_invoices
  ADD COLUMN IF NOT EXISTS base_currency_code text;

ALTER TABLE public.sales_invoice_items
  ADD COLUMN IF NOT EXISTS cost_per_unit_base numeric(20, 6),
  ADD COLUMN IF NOT EXISTS cost_currency_code text;

COMMENT ON COLUMN public.sales_invoices.base_currency_code IS
  'Company accounting base currency captured when the invoice was created.';
COMMENT ON COLUMN public.sales_invoice_items.cost_per_unit_base IS
  'Unit acquisition cost snapshot in the company base currency at invoice creation.';
COMMENT ON COLUMN public.sales_invoice_items.cost_currency_code IS
  'Currency code for cost_per_unit_base, captured at invoice creation.';
