-- Forward-only contract: no accounting ledger report may silently assume YER.
DO $contract$
DECLARE v text;
BEGIN
  SELECT pg_get_functiondef('public.get_account_ledger(uuid,date,date,uuid,uuid,uuid)'::regprocedure) INTO v;
  IF position('YER' in v)>0 OR position('v_base IS NULL' in v)=0 THEN
    RAISE EXCEPTION 'BASE_CURRENCY_GUARD_FAILED: account ledger still has a currency fallback';
  END IF;

  SELECT pg_get_functiondef('public.get_party_ledger(uuid,text,date,date,uuid,uuid,uuid)'::regprocedure) INTO v;
  IF position('YER' in v)>0 OR position('v_base IS NULL' in v)=0
     OR (position('e.period_id IS NULL' in v)=0 AND position('e.pid IS NULL' in v)=0) THEN
    RAISE EXCEPTION 'BASE_CURRENCY_GUARD_FAILED: party ledger currency or period scope is incomplete';
  END IF;

  SELECT pg_get_functiondef('public.rpc_get_party_balance(uuid,uuid,text,date,uuid,uuid,uuid,uuid)'::regprocedure) INTO v;
  IF position('YER' in v)>0 OR position('v_base IS NULL' in v)=0
     OR position('reporting_base_amount_v1' in v)=0 THEN
    RAISE EXCEPTION 'BASE_CURRENCY_GUARD_FAILED: party balance RPC still has a currency fallback';
  END IF;

  SELECT pg_get_functiondef('public.get_balance_sheet(uuid,date,uuid,uuid,uuid,uuid,text[])'::regprocedure) INTO v;
  IF position('YER' in v)>0 OR position('v_base IS NULL' in v)=0 THEN
    RAISE EXCEPTION 'BASE_CURRENCY_GUARD_FAILED: balance sheet still has a currency fallback';
  END IF;
END;
$contract$;
SELECT 'party ledger base currency guard contract: PASS' AS result;
