BEGIN;

DO $$
DECLARE
  v_canonical_function text;
  v_legacy_function text;
BEGIN
  IF to_regclass('public.pos_session_seq') IS NULL THEN
    RAISE EXCEPTION 'Required sequence public.pos_session_seq is missing';
  END IF;

  SELECT p.proname
    INTO v_canonical_function
  FROM pg_trigger t
  JOIN pg_proc p ON p.oid = t.tgfoid
  WHERE t.tgrelid = 'public.pos_sessions'::regclass
    AND t.tgname = 'pos_session_number_trigger'
    AND NOT t.tgisinternal;

  IF v_canonical_function IS DISTINCT FROM 'generate_pos_session_number' THEN
    RAISE EXCEPTION 'Canonical POS session trigger is missing or points to unexpected function: %', v_canonical_function;
  END IF;

  SELECT p.proname
    INTO v_legacy_function
  FROM pg_trigger t
  JOIN pg_proc p ON p.oid = t.tgfoid
  WHERE t.tgrelid = 'public.pos_sessions'::regclass
    AND t.tgname = 'trigger_generate_session_number'
    AND NOT t.tgisinternal;

  IF v_legacy_function IS DISTINCT FROM 'generate_session_number' THEN
    RAISE EXCEPTION 'Legacy POS session trigger is missing or points to unexpected function: %', v_legacy_function;
  END IF;
END;
$$;

ALTER TABLE public.pos_sessions
  DISABLE TRIGGER trigger_generate_session_number;

ALTER TABLE public.pos_sessions
  ENABLE TRIGGER pos_session_number_trigger;

COMMIT;