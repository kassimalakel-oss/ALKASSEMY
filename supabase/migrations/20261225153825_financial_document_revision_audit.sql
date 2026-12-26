-- Additive revision metadata and immutable audit snapshots for financial documents.
-- This is a foundation only: existing update APIs are not switched to optimistic
-- concurrency until their callers send expected versions through command RPCs.
BEGIN;

ALTER TABLE public.sales_invoices
  ADD COLUMN IF NOT EXISTS document_version integer NOT NULL DEFAULT 1
  CHECK (document_version > 0);
ALTER TABLE public.purchases
  ADD COLUMN IF NOT EXISTS document_version integer NOT NULL DEFAULT 1
  CHECK (document_version > 0);
ALTER TABLE public.sales_returns
  ADD COLUMN IF NOT EXISTS document_version integer NOT NULL DEFAULT 1
  CHECK (document_version > 0);
ALTER TABLE public.purchase_returns
  ADD COLUMN IF NOT EXISTS document_version integer NOT NULL DEFAULT 1
  CHECK (document_version > 0);
ALTER TABLE public.receipt_vouchers
  ADD COLUMN IF NOT EXISTS document_version integer NOT NULL DEFAULT 1
  CHECK (document_version > 0);
ALTER TABLE public.payment_vouchers
  ADD COLUMN IF NOT EXISTS document_version integer NOT NULL DEFAULT 1
  CHECK (document_version > 0);

COMMENT ON COLUMN public.sales_invoices.document_version IS 'Database-managed monotonically increasing revision; use expected-version command RPCs for concurrency control.';
COMMENT ON COLUMN public.purchases.document_version IS 'Database-managed monotonically increasing revision; use expected-version command RPCs for concurrency control.';
COMMENT ON COLUMN public.sales_returns.document_version IS 'Database-managed monotonically increasing revision; use expected-version command RPCs for concurrency control.';
COMMENT ON COLUMN public.purchase_returns.document_version IS 'Database-managed monotonically increasing revision; use expected-version command RPCs for concurrency control.';
COMMENT ON COLUMN public.receipt_vouchers.document_version IS 'Database-managed monotonically increasing revision; use expected-version command RPCs for concurrency control.';
COMMENT ON COLUMN public.payment_vouchers.document_version IS 'Database-managed monotonically increasing revision; use expected-version command RPCs for concurrency control.';

CREATE TABLE IF NOT EXISTS public.financial_document_revisions (
  revision_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  company_id uuid,
  branch_id uuid,
  document_type text NOT NULL,
  document_id uuid NOT NULL,
  event_type text NOT NULL CHECK (event_type IN ('created','updated')),
  actor_id uuid,
  operation_id uuid,
  previous_version integer,
  current_version integer NOT NULL CHECK (current_version > 0),
  old_data jsonb,
  new_data jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE INDEX IF NOT EXISTS financial_document_revisions_lookup_idx
  ON public.financial_document_revisions(company_id, document_type, document_id, revision_id);

CREATE OR REPLACE FUNCTION public.reject_financial_revision_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog','public','pg_temp'
AS $function$
BEGIN
  RAISE EXCEPTION USING ERRCODE='55000',
    MESSAGE='financial_document_revisions is append-only';
END;
$function$;

DROP TRIGGER IF EXISTS trg_financial_revisions_no_mutation
  ON public.financial_document_revisions;
CREATE TRIGGER trg_financial_revisions_no_mutation
  BEFORE UPDATE OR DELETE ON public.financial_document_revisions
  FOR EACH ROW EXECUTE FUNCTION public.reject_financial_revision_mutation();

DROP TRIGGER IF EXISTS trg_financial_revisions_no_truncate
  ON public.financial_document_revisions;
CREATE TRIGGER trg_financial_revisions_no_truncate
  BEFORE TRUNCATE ON public.financial_document_revisions
  FOR EACH STATEMENT EXECUTE FUNCTION public.reject_financial_revision_mutation();

CREATE OR REPLACE FUNCTION public.bump_financial_document_version()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog','public','pg_temp'
AS $function$
DECLARE
  v_old_version integer;
  v_requested_version integer;
BEGIN
  IF TG_OP='INSERT' THEN
    NEW := jsonb_populate_record(
      NEW,
      jsonb_build_object(
        'document_version',
        COALESCE(NULLIF(to_jsonb(NEW)->>'document_version','')::integer,1)
      )
    );
    RETURN NEW;
  END IF;

  v_old_version := COALESCE(NULLIF(to_jsonb(OLD)->>'document_version','')::integer,1);
  v_requested_version := COALESCE(NULLIF(to_jsonb(NEW)->>'document_version','')::integer,v_old_version);
  IF v_requested_version IS DISTINCT FROM v_old_version THEN
    RAISE EXCEPTION USING ERRCODE='22023',
      MESSAGE='document_version is database-managed; use a version-aware command';
  END IF;

  NEW := jsonb_populate_record(
    NEW,
    jsonb_build_object('document_version',v_old_version+1)
  );
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.capture_financial_document_revision()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $function$
DECLARE
  v_new jsonb := to_jsonb(NEW);
  v_old jsonb;
  v_version integer;
  v_old_version integer;
BEGIN
  IF TG_OP='UPDATE' THEN
    v_old := to_jsonb(OLD);
    v_old_version := COALESCE(NULLIF(v_old->>'document_version','')::integer,1);
  END IF;
  v_version := COALESCE(NULLIF(v_new->>'document_version','')::integer,1);

  INSERT INTO public.financial_document_revisions(
    company_id, branch_id, document_type, document_id, event_type,
    actor_id, previous_version, current_version, old_data, new_data
  ) VALUES (
    NULLIF(v_new->>'company_id','')::uuid,
    NULLIF(v_new->>'branch_id','')::uuid,
    TG_TABLE_NAME,
    NULLIF(v_new->>'id','')::uuid,
    CASE WHEN TG_OP='INSERT' THEN 'created' ELSE 'updated' END,
    auth.uid(),
    v_old_version,
    v_version,
    v_old,
    v_new
  );
  RETURN NEW;
END;
$function$;

DO $triggers$
DECLARE
  v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'sales_invoices','purchases','sales_returns','purchase_returns',
    'receipt_vouchers','payment_vouchers'
  ] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON public.%I','trg_'||v_table||'_document_version',v_table);
    EXECUTE format(
      'CREATE TRIGGER %I BEFORE INSERT OR UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.bump_financial_document_version()',
      'trg_'||v_table||'_document_version',v_table
    );
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON public.%I','trg_'||v_table||'_revision_audit',v_table);
    EXECUTE format(
      'CREATE TRIGGER %I AFTER INSERT OR UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.capture_financial_document_revision()',
      'trg_'||v_table||'_revision_audit',v_table
    );
  END LOOP;
END;
$triggers$;

COMMIT;
