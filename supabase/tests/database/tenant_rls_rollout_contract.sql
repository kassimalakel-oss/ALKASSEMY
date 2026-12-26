-- Structural contract for tenant RLS rollout. Safe to run repeatedly.
DO $body$
DECLARE
  v_table text;
  v_oid oid;
  v_missing text[] := ARRAY[]::text[];
  v_public_access text[] := ARRAY[]::text[];
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'cash_boxes','chart_of_accounts','company_settings','company_subscriptions',
    'cost_centers','currencies','invoices','parties','payment_vouchers',
    'payments','receipt_vouchers','subscription_plans','wallet_payments','warehouses'
  ] LOOP
    v_oid := format('public.%I',v_table)::regclass;
    IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid=v_oid) THEN
      v_missing := array_append(v_missing,v_table);
    END IF;
    IF has_table_privilege('anon',v_oid,'INSERT')
       OR has_table_privilege('anon',v_oid,'UPDATE')
       OR has_table_privilege('anon',v_oid,'DELETE')
       OR (v_table NOT IN ('currencies','subscription_plans')
           AND has_table_privilege('anon',v_oid,'SELECT')) THEN
      v_public_access := array_append(v_public_access,v_table);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_policy WHERE polrelid=v_oid) THEN
      RAISE EXCEPTION 'RLS policy set missing for public.%',v_table;
    END IF;
  END LOOP;
  IF cardinality(v_missing)>0 THEN
    RAISE EXCEPTION 'RLS disabled for: %',array_to_string(v_missing,',');
  END IF;
  IF cardinality(v_public_access)>0 THEN
    RAISE EXCEPTION 'Unexpected anon table privileges: %',array_to_string(v_public_access,',');
  END IF;
  IF NOT has_table_privilege('anon','public.currencies','SELECT')
     OR NOT has_table_privilege('anon','public.subscription_plans','SELECT') THEN
    RAISE EXCEPTION 'Public active reference catalogs must remain readable';
  END IF;
  IF has_table_privilege('authenticated','public.wallet_payments','DELETE')
     OR has_table_privilege('authenticated','public.company_subscriptions','DELETE') THEN
    RAISE EXCEPTION 'Billing history hard delete must remain revoked';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relkind='v'
      AND NOT (coalesce(c.reloptions,'{}') @> ARRAY['security_invoker=true'])
  ) THEN
    RAISE EXCEPTION 'A public view still bypasses invoker RLS';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relkind='v'
      AND has_table_privilege('anon',c.oid,'SELECT')
  ) THEN
    RAISE EXCEPTION 'Anonymous role can still select a public view';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid='public.stock_movement_batch_allocations'::regclass) THEN
    RAISE EXCEPTION 'Stock batch allocation ledger has RLS disabled';
  END IF;
  IF has_table_privilege('authenticated','public.stock_movement_batch_allocations','INSERT')
     OR has_table_privilege('authenticated','public.stock_movement_batch_allocations','UPDATE')
     OR has_table_privilege('authenticated','public.stock_movement_batch_allocations','DELETE') THEN
    RAISE EXCEPTION 'Authenticated users can mutate immutable stock batch allocation rows';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relkind='r' AND NOT c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'A public table still has RLS disabled';
  END IF;
END $body$;
