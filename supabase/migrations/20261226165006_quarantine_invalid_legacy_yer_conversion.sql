WITH invalid AS (
  SELECT r.id FROM public.company_exchange_rates r
  JOIN public.currencies f ON f.id=r.from_currency_id
  JOIN public.currencies t ON t.id=r.to_currency_id
  WHERE r.company_id='c4641b02-3662-421c-8189-a6254ffbce5e'::uuid
    AND f.code='USD' AND t.code='YER' AND r.exchange_rate=140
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
