-- Enable the existing audit trigger framework. The previous trigger function was a no-op.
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
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_old := to_jsonb(OLD);
    v_new := NULL;
    v_row := v_old;
  ELSIF TG_OP = 'INSERT' THEN
    v_old := NULL;
    v_new := to_jsonb(NEW);
    v_row := v_new;
  ELSE
    v_old := to_jsonb(OLD);
    v_new := to_jsonb(NEW);
    v_row := v_new;
  END IF;

  v_action := lower(TG_OP);
  v_record_id := COALESCE(v_row->>'id', v_row->>'uuid', v_row->>'purchase_id',
                          v_row->>'invoice_id', v_row->>'journal_id', v_row->>'voucher_id');
  v_company_id := NULLIF(v_row->>'company_id', '')::uuid;

  -- Prefer the authenticated JWT identity. For trusted server-side offline-sync
  -- writes, retain the actor explicitly carried by the persisted document.
  v_actor_id := auth.uid();
  IF v_actor_id IS NULL THEN
    BEGIN
      v_actor_id := NULLIF(COALESCE(v_row->>'created_by', v_row->>'user_id',
                                    v_row->>'changed_by', v_row->>'updated_by'), '')::uuid;
    EXCEPTION WHEN invalid_text_representation THEN
      v_actor_id := NULL;
    END;
  END IF;

  INSERT INTO public.audit_logs
    (company_id, table_name, record_id, action, old_data, new_data,
     changed_by, changed_at, data)
  VALUES
    (v_company_id, TG_TABLE_NAME, v_record_id, v_action, v_old, v_new,
     v_actor_id, clock_timestamp(),
     jsonb_build_object('schema', TG_TABLE_SCHEMA, 'operation', TG_OP,
                        'transaction_id', txid_current(),
                        'actor_source', CASE WHEN auth.uid() IS NOT NULL
                                             THEN 'auth.uid'
                                             WHEN v_actor_id IS NOT NULL
                                             THEN 'document_actor_fallback'
                                             ELSE 'unattributed' END));

  RETURN NULL;
END;
$$;

-- Attach auditing to business and configuration tables, excluding the audit
-- sink itself and authentication secrets/telemetry that should not be copied.
DO $$
DECLARE
  r record;
BEGIN
  FOR r IN
    SELECT c.relname
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind = 'r'
      AND c.relname NOT IN (
        'audit_logs', 'migration_log', 'system_logs',
        'login_device_fingerprints', 'login_ua_ip_pairs',
        'verification_codes', 'login_alerts', 'login_logs',
        'search_history', 'ai_conversations', 'ai_feedback',
        'ai_training_data', 'ai_training_phrases', 'ai_error_alerts',
        'ai_usage_stats'
      )
  LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS audit_all_changes ON public.%I', r.relname);
    EXECUTE format(
      'CREATE TRIGGER audit_all_changes AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.audit_log_trigger()',
      r.relname
    );
  END LOOP;
END;
$$;

CREATE INDEX IF NOT EXISTS idx_audit_logs_company_changed_at
  ON public.audit_logs (company_id, changed_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_logs_record_changed_at
  ON public.audit_logs (table_name, record_id, changed_at DESC);

COMMENT ON FUNCTION public.audit_log_trigger() IS
'Captures row-level INSERT/UPDATE/DELETE audit events with authenticated actor identity and before/after JSON snapshots.';
