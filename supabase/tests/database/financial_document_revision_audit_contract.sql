-- Contract and behavioral coverage for financial document revision snapshots.
BEGIN;

DO $contract$
DECLARE
  v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'sales_invoices','purchases','sales_returns','purchase_returns',
    'receipt_vouchers','payment_vouchers'
  ] LOOP
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema='public' AND table_name=v_table
        AND column_name='document_version' AND data_type='integer'
        AND is_nullable='NO'
    ) THEN
      RAISE EXCEPTION 'document_version missing or nullable on %',v_table;
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM pg_trigger t
      JOIN pg_class c ON c.oid=t.tgrelid
      JOIN pg_namespace n ON n.oid=c.relnamespace
      WHERE n.nspname='public' AND c.relname=v_table
        AND t.tgname='trg_'||v_table||'_document_version' AND NOT t.tgisinternal
    ) THEN
      RAISE EXCEPTION 'version trigger missing on %',v_table;
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM pg_trigger t
      JOIN pg_class c ON c.oid=t.tgrelid
      JOIN pg_namespace n ON n.oid=c.relnamespace
      WHERE n.nspname='public' AND c.relname=v_table
        AND t.tgname='trg_'||v_table||'_revision_audit' AND NOT t.tgisinternal
    ) THEN
      RAISE EXCEPTION 'revision audit trigger missing on %',v_table;
    END IF;
  END LOOP;
  IF to_regclass('public.financial_document_revisions') IS NULL THEN
    RAISE EXCEPTION 'financial_document_revisions table is missing';
  END IF;
END;
$contract$;

-- This trigger-only probe deliberately uses a NULL company_id so it does not
-- depend on tenant seed rows in the isolated schema-only integration database.
CREATE TEMP TABLE revision_probe (
  id uuid PRIMARY KEY,
  company_id uuid,
  branch_id uuid,
  document_version integer NOT NULL DEFAULT 1,
  memo text
);

CREATE TRIGGER trg_revision_probe_version
BEFORE INSERT OR UPDATE ON revision_probe
FOR EACH ROW EXECUTE FUNCTION public.bump_financial_document_version();

CREATE TRIGGER trg_revision_probe_audit
AFTER INSERT OR UPDATE ON revision_probe
FOR EACH ROW EXECUTE FUNCTION public.capture_financial_document_revision();

DO $behavior$
DECLARE
  v_id uuid := 'a0000000-0000-4000-8000-000000000001';
  v_operation uuid := 'a0000000-0000-4000-8000-000000000004';
  v_branch uuid := 'a0000000-0000-4000-8000-000000000003';
  v_version integer;
  v_events integer;
  v_rejected boolean := false;
  v_audit_operation uuid;
  v_previous_version integer;
  v_current_version integer;
  v_rows integer;
BEGIN
  PERFORM set_config('app.operation_id',v_operation::text,true);

  -- Even an explicit client-supplied initial version must be normalized to 1.
  INSERT INTO revision_probe(id,company_id,branch_id,document_version,memo)
  VALUES(v_id,NULL,v_branch,77,'created');

  SELECT document_version INTO v_version FROM revision_probe WHERE id=v_id;
  IF v_version <> 1 THEN
    RAISE EXCEPTION 'initial document version must be forced to 1; got %',v_version;
  END IF;

  UPDATE revision_probe SET memo='updated' WHERE id=v_id;
  SELECT document_version INTO v_version FROM revision_probe WHERE id=v_id;
  IF v_version <> 2 THEN
    RAISE EXCEPTION 'expected revision 2 after one update; got %',v_version;
  END IF;

  SELECT count(*), min(previous_version), max(current_version)
  INTO v_events,v_previous_version,v_current_version
  FROM public.financial_document_revisions
  WHERE document_type='revision_probe' AND document_id=v_id;

  SELECT operation_id INTO v_audit_operation
  FROM public.financial_document_revisions
  WHERE document_type='revision_probe' AND document_id=v_id
  ORDER BY revision_id
  LIMIT 1;

  IF v_events <> 2 THEN
    RAISE EXCEPTION 'expected create + update audit events; got %',v_events;
  END IF;
  IF v_audit_operation IS DISTINCT FROM v_operation THEN
    RAISE EXCEPTION 'audit operation_id was not correlated to the current command';
  END IF;
  IF v_previous_version <> 1 OR v_current_version <> 2 THEN
    RAISE EXCEPTION 'audit version transition incorrect: previous %, current %',
      v_previous_version,v_current_version;
  END IF;

  -- A version-aware client update succeeds only for the revision it loaded.
  UPDATE revision_probe
  SET memo='fresh revision'
  WHERE id=v_id AND document_version=2;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'expected-version update should affect exactly one row; got %',v_rows;
  END IF;

  -- Replaying the old expected version must be a no-op, not a lost update.
  UPDATE revision_probe
  SET memo='stale overwrite'
  WHERE id=v_id AND document_version=2;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'stale expected-version update must affect zero rows; got %',v_rows;
  END IF;

  SELECT document_version INTO v_version FROM revision_probe WHERE id=v_id;
  IF v_version <> 3 OR
     (SELECT memo FROM revision_probe WHERE id=v_id) <> 'fresh revision' THEN
    RAISE EXCEPTION 'stale update changed the current document state';
  END IF;

  BEGIN
    UPDATE revision_probe SET document_version=99 WHERE id=v_id;
  EXCEPTION WHEN SQLSTATE '22023' THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'client-supplied document_version update was not rejected';
  END IF;

  v_rejected := false;
  BEGIN
    UPDATE public.financial_document_revisions
    SET new_data='{}'::jsonb
    WHERE document_type='revision_probe' AND document_id=v_id;
  EXCEPTION WHEN SQLSTATE '55000' THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'revision audit row mutation was not rejected';
  END IF;

  v_rejected := false;
  BEGIN
    EXECUTE 'TRUNCATE public.financial_document_revisions';
  EXCEPTION WHEN SQLSTATE '55000' THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'revision audit truncation was not rejected';
  END IF;
END;
$behavior$;

ROLLBACK;
