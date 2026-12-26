-- Explicitly identify the currency of the product master purchase cost.
-- Product purchase prices are entered/displayed in the company's base currency.
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS purchase_price_currency_code text;

UPDATE public.products p
SET purchase_price_currency_code = COALESCE(
  NULLIF(cs.base_currency_code, ''),
  cur.code,
  'YER'
)
FROM public.company_settings cs
LEFT JOIN public.currencies cur ON cur.id = cs.base_currency_id
WHERE cs.company_id = p.company_id
  AND p.purchase_price_currency_code IS NULL;

UPDATE public.products
SET purchase_price_currency_code = 'YER'
WHERE purchase_price_currency_code IS NULL;

COMMENT ON COLUMN public.products.purchase_price_currency_code IS
  'Currency of purchase_price; product master acquisition cost is stored in the company base currency at the time it is set.';
