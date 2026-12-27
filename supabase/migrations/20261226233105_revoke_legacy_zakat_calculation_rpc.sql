-- Retire the legacy client-supplied source-line calculation endpoint.
-- All new calculations must be generated from verified ledger/inventory source snapshots.
revoke all on function public.create_company_zakat_calculation(jsonb,jsonb) from public,anon,authenticated;
