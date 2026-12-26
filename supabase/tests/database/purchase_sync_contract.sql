DO $test$
DECLARE
  v_oid oid;
  v_def text;
  v_compact text;
BEGIN
  SELECT p.oid, pg_get_functiondef(p.oid)
    INTO v_oid, v_def
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'sync_purchase_invoice_create_v1'
    AND pg_get_function_identity_arguments(p.oid) = 'p_operation_id uuid, p_payload jsonb';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'purchase sync RPC is missing'; END IF;
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_oid) THEN
    RAISE EXCEPTION 'purchase sync RPC must be SECURITY DEFINER';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM pg_proc p,
         LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid = v_oid
      AND a.privilege_type = 'EXECUTE'
      AND a.grantee IN (0, (SELECT oid FROM pg_roles WHERE rolname = 'anon'))
  ) THEN
    RAISE EXCEPTION 'PUBLIC/anon must not have a direct EXECUTE grant on purchase sync RPC';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc p,
         LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid = v_oid
      AND a.privilege_type = 'EXECUTE'
      AND a.grantee = (SELECT oid FROM pg_roles WHERE rolname = 'authenticated')
  ) THEN
    RAISE EXCEPTION 'authenticated role must have an explicit EXECUTE grant on purchase sync RPC';
  END IF;
  v_compact := regexp_replace(v_def, '\s+', '', 'g');
  IF position('v_party_id,v_purchase_id,''purchase_invoice'',v_purchase_number,round(v_remaining/v_rate,2)' in v_compact) = 0 THEN
    RAISE EXCEPTION 'Supplier party-ledger movement must be stored in company base currency';
  END IF;
  IF position('cash_box_id' in v_def) = 0
     OR position('post_journal_entry_v3' in v_def) = 0 THEN
    RAISE EXCEPTION 'Purchase sync must post cash through the journal cash_box_id detail';
  END IF;
  IF position('INSERT INTO PUBLIC.CASH_BOX_TRANSACTIONS' in upper(v_def)) > 0 THEN
    RAISE EXCEPTION 'Purchase sync must not insert a second cash-box transaction after journal posting';
  END IF;
  IF position('offline_operation_inbox' in v_def) = 0
     OR position('purchase_items' in v_def) = 0
     OR position('stock_movements' in v_def) = 0
     OR position('party_transactions' in v_def) = 0
     OR position('post_journal_entry_v3' in v_def) = 0
     OR position('payload_hash' in v_def) = 0
     OR position('pg_advisory_xact_lock' in v_def) = 0 THEN
    RAISE EXCEPTION 'purchase sync RPC is missing required atomic/idempotency paths';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='purchases' AND column_name='is_posted'
  ) THEN RAISE EXCEPTION 'purchase posting state column is missing'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='purchase_items' AND column_name='expiry_date'
  ) THEN RAISE EXCEPTION 'purchase expiry snapshot column is missing'; END IF;
END;
$test$;
