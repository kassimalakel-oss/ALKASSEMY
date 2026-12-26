INSERT INTO public.exchange_rate_history(
  currency_code, base_currency_code, rate, source, company_id,
  from_currency_id, to_currency_id, rate_type, effective_from, effective_to,
  is_current, change_type, changed_by, exchange_rate_id, old_rate, change_reason
)
SELECT target.code, source.code, r.exchange_rate, r.source, r.company_id,
  r.from_currency_id, r.to_currency_id, r.rate_type, r.effective_from,
  r.effective_to, r.is_current, 'CREATE', r.created_by, r.id, NULL,
  'Backfilled from company_exchange_rates.'
FROM public.company_exchange_rates r
JOIN public.currencies source ON source.id=r.from_currency_id
JOIN public.currencies target ON target.id=r.to_currency_id
WHERE NOT EXISTS (
  SELECT 1 FROM public.exchange_rate_history h WHERE h.exchange_rate_id=r.id
);

WITH invalid AS (
  SELECT r.id FROM public.company_exchange_rates r
  JOIN public.currencies f ON f.id=r.from_currency_id
  JOIN public.currencies t ON t.id=r.to_currency_id
  WHERE r.company_id='c4641b02-3662-421c-8189-a6254ffbce5e'::uuid
    AND f.code='USD'
    AND ((t.code='YER' AND r.exchange_rate IN (0.008,1.0))
      OR (t.code='SAR' AND r.exchange_rate IN (1.0,140.0)))
)
UPDATE public.company_exchange_rates r
SET is_current=false, effective_to=r.effective_from,
    notes=left(concat_ws(' | ',NULLIF(r.notes,''),'INVALID LEGACY RATE - QUARANTINED'),100),
    updated_at=now()
WHERE r.id IN (SELECT id FROM invalid);

UPDATE public.exchange_rate_history h
SET is_current=false, effective_to=r.effective_from,
    change_reason=left(concat_ws(' | ',NULLIF(h.change_reason,''),'Invalid legacy rate quarantined'),100)
FROM public.company_exchange_rates r
WHERE h.exchange_rate_id=r.id
  AND r.company_id='c4641b02-3662-421c-8189-a6254ffbce5e'::uuid
  AND r.effective_to=r.effective_from
  AND r.notes ILIKE '%INVALID LEGACY RATE - QUARANTINED%';
