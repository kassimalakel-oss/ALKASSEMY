-- Complete audit attribution for authenticated online writes and offline-sync replay.
-- Additive only: no RLS policy is created, changed, or removed.
BEGIN;

ALTER TABLE public.audit_logs
  ADD COLUMN IF NOT EXISTS device_id text,
  ADD COLUMN IF NOT EXISTS operation_id text,
  ADD COLUMN IF NOT EXISTS actor_source text;

CREATE INDEX IF NOT EXISTS idx_audit_logs_device_changed_at
  ON public.audit_logs (company_id, device_id, changed_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_logs_operation_id
  ON public.audit_logs (operation_id)
  WHERE operation_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.audit_log_trigger()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $$
DECLARE
  v_old jsonb;
  v_new jsonb;
  v_row jsonb;
  v_company_id uuid;
  v_actor_id uuid;
  v_record_id text;
  v_action text;
  v_actor_source text := 'unattributed';
  v_context jsonb := '{}'::jsonb;
  v_headers jsonb := '{}'::jsonb;
  v_ip text;
  v_user_agent text;
  v_device_id text;
  v_operation_id text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_old := to_jsonb(OLD); v_new := NULL; v_row := v_old;
  ELSIF TG_OP = 'INSERT' THEN
    v_old := NULL; v_new := to_jsonb(NEW); v_row := v_new;
  ELSE
    v_old := to_jsonb(OLD); v_new := to_jsonb(NEW); v_row := v_new;
  END IF;

  v_context := COALESCE(v_row->'_audit_context', '{}'::jsonb);
  v_action := lower(TG_OP);
  v_record_id := COALESCE(v_row->>'id', v_row->>'uuid', v_row->>'purchase_id',
                          v_row->>'invoice_id', v_row->>'journal_id', v_row->>'voucher_id');
  v_company_id := NULLIF(v_row->>'company_id', '')::uuid;

  v_actor_id := auth.uid();
  IF v_actor_id IS NOT NULL THEN
    v_actor_source := 'auth.uid';
  ELSE
    BEGIN
      IF TG_OP = 'INSERT' THEN
        v_actor_id := NULLIF(COALESCE(v_context->>'actor_id', v_row->>'created_by',
                                      v_row->>'user_id', v_row->>'changed_by',
                                      v_row->>'updated_by'), '')::uuid;
      ELSE
        v_actor_id := NULLIF(COALESCE(v_context->>'actor_id', v_row->>'changed_by',
                                      v_row->>'updated_by', v_row->>'user_id'), '')::uuid;
      END IF;
      IF v_actor_id IS NOT NULL THEN v_actor_source := 'document_actor_fallback'; END IF;
    EXCEPTION WHEN invalid_text_representation THEN
      v_actor_id := NULL;
      v_actor_source := 'unattributed';
    END;
  END IF;

  BEGIN
    v_headers := COALESCE(NULLIF(current_setting('request.headers', true), '')::jsonb, '{}'::jsonb);
  EXCEPTION WHEN OTHERS THEN
    v_headers := '{}'::jsonb;
  END;
  v_ip := COALESCE(
    NULLIF(split_part(COALESCE(v_headers->>'cf-connecting-ip',
                               v_headers->>'x-real-ip',
                               v_headers->>'x-forwarded-for'), ',', 1), ''),
    NULLIF(current_setting('request.jwt.claim.ip', true), '')
  );
  v_user_agent := NULLIF(v_headers->>'user-agent', '');
  v_device_id := COALESCE(NULLIF(v_context->>'device_id', ''),
                          NULLIF(v_row->>'device_id', ''),
                          NULLIF(current_setting('app.device_id', true), ''));
  v_operation_id := COALESCE(NULLIF(v_context->>'operation_id', ''),
                             NULLIF(v_row->>'operation_id', ''),
                             NULLIF(current_setting('app.operation_id', true), ''));

  INSERT INTO public.audit_logs
    (company_id, table_name, record_id, action, old_data, new_data,
     changed_by, changed_at, data, ip_address, user_agent,
     device_id, operation_id, actor_source)
  VALUES
    (v_company_id, TG_TABLE_NAME, v_record_id, v_action, v_old, v_new,
     v_actor_id, clock_timestamp(),
     jsonb_build_object('schema', TG_TABLE_SCHEMA, 'operation', TG_OP,
                        'transaction_id', txid_current(),
                        'actor_source', v_actor_source),
     v_ip, v_user_agent, v_device_id, v_operation_id, v_actor_source);

  RETURN NULL;
END;
$$;


-- Every atomic offline RPC that accepts p_payload and p_operation_id gets a
-- transaction-local audit context. This avoids trusting or persisting client
-- metadata as business columns and makes every trigger in the RPC transaction
-- see the same device and operation identifiers.
DO $audit_context$
DECLARE
  r record;
  v_definition text;
  v_injection text := E'\nBEGIN\n'
    || E'  PERFORM set_config(''app.device_id'', COALESCE(NULLIF(p_payload->>''device_id'', ''''), NULLIF(p_payload#>>''{_audit_context,device_id}'', ''''), ''''), true);\n'
    || E'  PERFORM set_config(''app.operation_id'', COALESCE(NULLIF(p_operation_id::text, ''''), NULLIF(p_payload->>''operation_id'', ''''), ''''), true);';
BEGIN
  FOR r IN
    SELECT p.oid
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proargnames @> ARRAY['p_payload','p_operation_id']::text[]
      AND pg_get_functiondef(p.oid) LIKE '%p_payload%'
  LOOP
    v_definition := pg_get_functiondef(r.oid);
    IF position(E'\nBEGIN\n' IN v_definition) > 0
       AND position('app.device_id' IN v_definition) = 0 THEN
      v_definition := replace(v_definition, E'\nBEGIN\n', v_injection);
      EXECUTE v_definition;
    END IF;
  END LOOP;
END;
$audit_context$;

COMMENT ON FUNCTION public.audit_log_trigger() IS
'Captures row changes, authenticated actor, device/operation context, and request IP/user-agent when exposed by PostgREST headers.';

COMMIT;
