DO $test$
DECLARE
  v_core oid;
  v_sales oid;
  v_purchase oid;
  v_core_def text;
  v_sales_def text;
  v_purchase_def text;
  v_oid oid;
  v_security_definer boolean;
BEGIN
  SELECT p.oid, pg_get_functiondef(p.oid)
    INTO v_core, v_core_def
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public'
    AND p.proname='sync_return_create_core_v1'
    AND pg_get_function_identity_arguments(p.oid) =
      'p_operation_id uuid, p_payload jsonb, p_return_kind text';

  IF v_core IS NULL THEN
    RAISE EXCEPTION 'Missing sync_return_create_core_v1(uuid,jsonb,text)';
  END IF;

  SELECT p.oid, pg_get_functiondef(p.oid)
    INTO v_sales, v_sales_def
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public'
    AND p.proname='sync_sales_return_create_v1'
    AND pg_get_function_identity_arguments(p.oid)='p_operation_id uuid, p_payload jsonb';

  SELECT p.oid, pg_get_functiondef(p.oid)
    INTO v_purchase, v_purchase_def
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public'
    AND p.proname='sync_purchase_return_create_v1'
    AND pg_get_function_identity_arguments(p.oid)='p_operation_id uuid, p_payload jsonb';

  IF v_sales IS NULL OR v_purchase IS NULL THEN
    RAISE EXCEPTION 'Both public return synchronization wrappers must exist';
  END IF;

  FOREACH v_oid IN ARRAY ARRAY[v_core,v_sales,v_purchase]
  LOOP
    SELECT prosecdef INTO v_security_definer FROM pg_proc WHERE oid=v_oid;
    IF NOT COALESCE(v_security_definer,false) THEN
      RAISE EXCEPTION 'Every return sync function must be SECURITY DEFINER';
    END IF;
    IF EXISTS (
      SELECT 1
      FROM pg_proc p,
           LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a
      WHERE p.oid=v_oid
        AND a.privilege_type='EXECUTE'
        AND a.grantee IN (0,(SELECT oid FROM pg_roles WHERE rolname='anon'))
    ) THEN
      RAISE EXCEPTION 'PUBLIC/anon must not have direct EXECUTE on return sync functions';
    END IF;
  END LOOP;

  IF (
    SELECT count(DISTINCT p.oid) FROM pg_proc p,
      LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a
    WHERE p.oid IN (v_sales,v_purchase)
      AND a.privilege_type='EXECUTE'
      AND a.grantee=(SELECT oid FROM pg_roles WHERE rolname='authenticated')
  ) <> 2 THEN
    RAISE EXCEPTION 'Both return wrappers must grant EXECUTE to authenticated';
  END IF;

  IF position('sync_return_create_core_v1' in v_sales_def)=0
     OR position('sales' in v_sales_def)=0
     OR position('sync_return_create_core_v1' in v_purchase_def)=0
     OR position('purchase' in v_purchase_def)=0 THEN
    RAISE EXCEPTION 'Return wrappers must route to the shared core with the correct kind';
  END IF;

  IF regexp_count(v_core_def, 'ORDER BY value->>''source_item_id''') < 2 THEN
    RAISE EXCEPTION 'Both validation and insertion loops must acquire source lines in deterministic order';
  END IF;

  IF position('auth.uid()' in v_core_def)=0
     OR position('pg_advisory_xact_lock' in v_core_def)=0
     OR position('offline_operation_inbox' in v_core_def)=0
     OR position('payload_hash' in v_core_def)=0
     OR position('CONFLICT:' in v_core_def)=0
     OR position('duplicate' in v_core_def)=0 THEN
    RAISE EXCEPTION 'Return core is missing authentication, serialization or idempotency controls';
  END IF;

  IF position('sales_returns' in v_core_def)=0
     OR position('purchase_returns' in v_core_def)=0
     OR position('sales_return_items' in v_core_def)=0
     OR position('purchase_return_items' in v_core_def)=0
     OR position('stock_movements' in v_core_def)=0
     OR position('post_journal_entry_v3' in v_core_def)=0 THEN
    RAISE EXCEPTION 'Return core is missing one or more atomic document, stock or journal writes';
  END IF;

  IF position('INSERT INTO PUBLIC.CASH_BOX_TRANSACTIONS' in upper(v_core_def))>0
     OR position('UPDATE PUBLIC.PRODUCTS' in upper(v_core_def))>0
     OR position('UPDATE PUBLIC.PRODUCT_STOCK' in upper(v_core_def))>0 THEN
    RAISE EXCEPTION 'Return core must rely on journal/stock triggers, not duplicate ledger writes';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_class c
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='offline_operation_inbox'
      AND c.relkind='r' AND c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'offline_operation_inbox must retain RLS enabled';
  END IF;

  IF to_regclass('public.sales_return_items') IS NULL
     OR to_regclass('public.purchase_return_items') IS NULL
     OR to_regclass('public.stock_movements') IS NULL THEN
    RAISE EXCEPTION 'Required return or stock ledger tables are missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname='trg_guard_sales_return_source_line'
      AND tgrelid='public.sales_return_items'::regclass AND NOT tgisinternal
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname='trg_guard_purchase_return_source_line'
      AND tgrelid='public.purchase_return_items'::regclass AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Source quantity and historical cost guards must remain installed';
  END IF;
END
$test$;

SELECT 'atomic return synchronization database contract: PASS' AS result;
