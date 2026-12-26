DO $test$
DECLARE
  v_rpc text;
  v_update text;
  v_oid oid;
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO v_rpc
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public' AND p.proname='sync_purchase_invoice_create_v1'
     AND pg_get_function_identity_arguments(p.oid)='p_operation_id uuid, p_payload jsonb';
  IF v_rpc IS NULL THEN RAISE EXCEPTION 'Unified purchase invoice RPC is missing'; END IF;
  IF position('sync_purchase_invoice_update_internal_v1' in v_rpc)=0
     OR position('p_payload->>''operation''' in v_rpc)=0 THEN
    RAISE EXCEPTION 'Existing create RPC does not dispatch update operations';
  END IF;
  IF position('NOT IN (''create'',''update'')' in v_rpc)=0
     OR position('Unsupported purchase invoice operation' in v_rpc)=0 THEN
    RAISE EXCEPTION 'Unified purchase invoice RPC must reject unknown operation discriminators';
  END IF;

  SELECT p.oid, pg_get_functiondef(p.oid) INTO v_oid,v_update
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public' AND p.proname='sync_purchase_invoice_update_internal_v1'
     AND pg_get_function_identity_arguments(p.oid)='p_operation_id uuid, p_payload jsonb';
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Atomic purchase update implementation is missing'; END IF;
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid=v_oid) THEN
    RAISE EXCEPTION 'Purchase update helper must be SECURITY DEFINER';
  END IF;
  IF position('FOR UPDATE' in upper(v_update))=0
     OR position('expected_version' in v_update)=0
     OR position('document_version' in v_update)=0 THEN
    RAISE EXCEPTION 'Purchase update must lock and compare the expected document revision';
  END IF;
  IF position('reversal_out' in v_update)=0
     OR position('reverses_movement_id' in v_update)=0
     OR position('post_journal_entry_v3' in v_update)=0
     OR position('purchase_invoice_revision_reversal' in v_update)=0 THEN
    RAISE EXCEPTION 'Purchase update is missing immutable stock/journal/party reversal paths';
  END IF;
  IF position('direction.direction=''out''' in v_update)=0
     OR position('historical cost' in v_update)=0 THEN
    RAISE EXCEPTION 'Purchase update must protect downstream COGS from historical cost rewrites';
  END IF;
  IF position('offline_operation_inbox' in v_update)=0
     OR position('payload_hash' in v_update)=0
     OR position('pg_advisory_xact_lock' in v_update)=0 THEN
    RAISE EXCEPTION 'Purchase update is missing idempotency protection';
  END IF;
  IF position('set_config(''app.operation_id''' in v_update)=0 THEN
    RAISE EXCEPTION 'Purchase revision audit must retain the originating operation id';
  END IF;
  IF position('payments' in v_update)=0
     OR position('payment_vouchers' in v_update)=0
     OR position('purchase_returns' in v_update)=0 THEN
    RAISE EXCEPTION 'Purchase update must reject linked payments, vouchers and returns';
  END IF;
  IF position('user_profiles' in v_update)=0
     OR position('user_branches' in v_update)=0
     OR position('company_branches' in v_update)=0 THEN
    RAISE EXCEPTION 'Purchase update must enforce company and branch authorization';
  END IF;
  IF position('company_subscriptions' in v_update)=0
     OR position('warehouses' in v_update)=0
     OR position('cash_boxes' in v_update)=0
     OR position('cost_centers' in v_update)=0
     OR position('public.parties' in v_update)=0 THEN
    RAISE EXCEPTION 'Purchase update must revalidate active company subscription and referenced master data';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema='public' AND table_name='party_transactions'
       AND column_name='reverses_transaction_id'
  ) OR position('reverses_transaction_id' in v_update)=0 THEN
    RAISE EXCEPTION 'Purchase revision must link party-ledger reversals to their original transaction';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_proc p, LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a
     WHERE p.oid=v_oid AND a.privilege_type='EXECUTE'
       AND a.grantee IN (0,(SELECT oid FROM pg_roles WHERE rolname='anon'),
                           (SELECT oid FROM pg_roles WHERE rolname='authenticated'))
  ) THEN
    RAISE EXCEPTION 'Internal purchase update helper must not be directly executable by API roles';
  END IF;
  IF position('v_old.cost_center_id' in v_update)=0 THEN
    RAISE EXCEPTION 'Offline purchase revisions must preserve the existing cost center when omitted from the queued payload';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='purchases' AND column_name='document_version') THEN
    RAISE EXCEPTION 'Purchase document_version migration must precede atomic update';
  END IF;
END;
$test$;
