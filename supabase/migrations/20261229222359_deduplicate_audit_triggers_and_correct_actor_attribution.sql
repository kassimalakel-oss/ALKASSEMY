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
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_old := to_jsonb(OLD); v_new := NULL; v_row := v_old;
  ELSIF TG_OP = 'INSERT' THEN
    v_old := NULL; v_new := to_jsonb(NEW); v_row := v_new;
  ELSE
    v_old := to_jsonb(OLD); v_new := to_jsonb(NEW); v_row := v_new;
  END IF;

  v_action := lower(TG_OP);
  v_record_id := COALESCE(v_row->>'id', v_row->>'uuid', v_row->>'purchase_id',
                          v_row->>'invoice_id', v_row->>'journal_id', v_row->>'voucher_id');
  v_company_id := NULLIF(v_row->>'company_id', '')::uuid;

  v_actor_id := auth.uid();
  IF v_actor_id IS NOT NULL THEN
    v_actor_source := 'auth.uid';
  ELSE
    BEGIN
      -- created_by is accepted only for INSERT (including trusted offline sync).
      -- Never attribute an UPDATE/DELETE to the original creator.
      IF TG_OP = 'INSERT' THEN
        v_actor_id := NULLIF(COALESCE(v_row->>'created_by', v_row->>'user_id',
                                      v_row->>'changed_by', v_row->>'updated_by'), '')::uuid;
      ELSE
        v_actor_id := NULLIF(COALESCE(v_row->>'changed_by', v_row->>'updated_by',
                                      v_row->>'user_id'), '')::uuid;
      END IF;
      IF v_actor_id IS NOT NULL THEN v_actor_source := 'document_actor_fallback'; END IF;
    EXCEPTION WHEN invalid_text_representation THEN
      v_actor_id := NULL;
      v_actor_source := 'unattributed';
    END;
  END IF;

  INSERT INTO public.audit_logs
    (company_id, table_name, record_id, action, old_data, new_data,
     changed_by, changed_at, data)
  VALUES
    (v_company_id, TG_TABLE_NAME, v_record_id, v_action, v_old, v_new,
     v_actor_id, clock_timestamp(),
     jsonb_build_object('schema', TG_TABLE_SCHEMA, 'operation', TG_OP,
                        'transaction_id', txid_current(), 'actor_source', v_actor_source));
  RETURN NULL;
END;
$$;

DO $$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT n.nspname, c.relname, t.tgname
    FROM pg_trigger t
    JOIN pg_proc p ON p.oid=t.tgfoid
    JOIN pg_class c ON c.oid=t.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE NOT t.tgisinternal
      AND p.proname='audit_log_trigger'
      AND n.nspname='public'
      AND t.tgname <> 'audit_all_changes'
  LOOP
    EXECUTE format('DROP TRIGGER %I ON %I.%I',r.tgname,r.nspname,r.relname);
  END LOOP;
END;
$$;
