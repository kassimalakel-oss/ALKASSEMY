-- Tighten initial revision ownership and correlate audit snapshots with durable commands.
-- This does not claim optimistic concurrency: update RPCs must still compare expected_version.
BEGIN;

CREATE OR REPLACE FUNCTION public.bump_financial_document_version()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog','public','pg_temp'
AS $function$
DECLARE
  v_old_version integer;
  v_requested_version integer;
BEGIN
  IF TG_OP = 'INSERT' THEN
    -- The first persisted revision is always 1. Never trust a client-supplied
    -- initial revision, even when the column is writable through another path.
    NEW := jsonb_populate_record(
      NEW,
      jsonb_build_object('document_version', 1)
    );
    RETURN NEW;
  END IF;

  v_old_version := COALESCE(NULLIF(to_jsonb(OLD)->>'document_version','')::integer,1);
  v_requested_version := COALESCE(NULLIF(to_jsonb(NEW)->>'document_version','')::integer,v_old_version);
  IF v_requested_version IS DISTINCT FROM v_old_version THEN
    RAISE EXCEPTION USING ERRCODE='22023',
      MESSAGE='document_version is database-managed; use a version-aware command';
  END IF;

  IF v_old_version >= 2147483647 THEN
    RAISE EXCEPTION USING ERRCODE='22003',
      MESSAGE='financial document revision counter exhausted';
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
  v_operation_id text;
  v_operation_uuid uuid;
BEGIN
  IF TG_OP='UPDATE' THEN
    v_old := to_jsonb(OLD);
    v_old_version := COALESCE(NULLIF(v_old->>'document_version','')::integer,1);
  END IF;
  v_version := COALESCE(NULLIF(v_new->>'document_version','')::integer,1);

  v_operation_id := NULLIF(current_setting('app.operation_id', true), '');
  IF v_operation_id IS NOT NULL THEN
    BEGIN
      v_operation_uuid := v_operation_id::uuid;
    EXCEPTION WHEN invalid_text_representation THEN
      RAISE EXCEPTION USING ERRCODE='22023',
        MESSAGE='app.operation_id must be a UUID when set';
    END;
  END IF;

  INSERT INTO public.financial_document_revisions(
    company_id, branch_id, document_type, document_id, event_type,
    actor_id, operation_id, previous_version, current_version, old_data, new_data
  ) VALUES (
    NULLIF(v_new->>'company_id','')::uuid,
    NULLIF(v_new->>'branch_id','')::uuid,
    TG_TABLE_NAME,
    NULLIF(v_new->>'id','')::uuid,
    CASE WHEN TG_OP='INSERT' THEN 'created' ELSE 'updated' END,
    auth.uid(),
    v_operation_uuid,
    v_old_version,
    v_version,
    v_old,
    v_new
  );
  RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION public.bump_financial_document_version() IS
  'Forces initial document_version=1 and increments on each update. Does not replace expected-version compare-and-swap RPCs.';
COMMENT ON FUNCTION public.capture_financial_document_revision() IS
  'Captures immutable before/after snapshots and reads transaction-local app.operation_id for command correlation.';

COMMIT;
