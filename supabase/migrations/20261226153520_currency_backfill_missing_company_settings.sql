-- Normalize only missing/invalid legacy company currency codes to the platform
-- default. Valid existing company currencies are preserved.
UPDATE public.companies c
SET currency_code = 'YER',
    updated_at = now()
WHERE c.currency_code IS NULL
   OR btrim(c.currency_code) = ''
   OR NOT EXISTS (
     SELECT 1 FROM public.currencies cur
     WHERE cur.code = upper(btrim(c.currency_code))
       AND COALESCE(cur.is_active, true)
   );

UPDATE public.companies c
SET currency_code = cur.code,
    updated_at = now()
FROM public.currencies cur
WHERE cur.code = upper(btrim(c.currency_code))
  AND c.currency_code IS DISTINCT FROM cur.code;

-- Complete company_settings for legacy companies that predate the settings row.
-- Their own companies.currency_code is preserved as the source for this backfill.
INSERT INTO public.company_settings (
  company_id,
  company_name,
  base_currency_id,
  base_currency_code,
  base_currency_name,
  base_currency_symbol,
  language,
  timezone,
  country,
  vat_rate,
  created_at,
  updated_at
)
SELECT
  c.id,
  c.name,
  cur.id,
  cur.code,
  cur.name_ar,
  cur.symbol,
  'ar',
  'Asia/Aden',
  'YE',
  5.00,
  now(),
  now()
FROM public.companies c
JOIN public.currencies cur
  ON cur.code = c.currency_code
 AND COALESCE(cur.is_active, true)
WHERE NOT EXISTS (
  SELECT 1
  FROM public.company_settings cs
  WHERE cs.company_id = c.id
)
ON CONFLICT (company_id) DO NOTHING;

-- Reconcile company-currency metadata on all cashboxes after the backfill.
UPDATE public.cash_boxes cb
SET company_currency_code = COALESCE(cur.code, cs.base_currency_code, c.currency_code, 'YER'),
    updated_at = now()
FROM public.companies c
LEFT JOIN public.company_settings cs ON cs.company_id = c.id
LEFT JOIN public.currencies cur ON cur.id = cs.base_currency_id
WHERE cb.company_id = c.id
  AND cb.company_currency_code IS DISTINCT FROM
      COALESCE(cur.code, cs.base_currency_code, c.currency_code, 'YER');
