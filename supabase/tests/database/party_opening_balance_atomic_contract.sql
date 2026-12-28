-- Contract checks for the atomic party opening-balance RPC.
DO $$
DECLARE
  v_function oid;
  v_security_definer boolean;
  v_core_oid oid;
  v_core_security_definer boolean;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'party_transactions'
      AND column_name = 'journal_entry_id' AND data_type = 'uuid'
  ) THEN
    RAISE EXCEPTION 'party_transactions.journal_entry_id is missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'party_transactions'
      AND column_name = 'idempotency_key' AND data_type = 'text'
  ) THEN
    RAISE EXCEPTION 'party_transactions.idempotency_key is missing';
  END IF;

  SELECT p.oid, p.prosecdef
    INTO v_function, v_security_definer
  FROM pg_proc p
  WHERE p.oid = to_regprocedure(
    'public.post_party_opening_balance_v1(uuid,uuid,text,uuid,numeric,uuid,text,numeric,date,text,text)'
  );

  IF v_function IS NULL THEN
    RAISE EXCEPTION 'post_party_opening_balance_v1 signature is missing';
  END IF;
  IF v_security_definer THEN
    RAISE EXCEPTION 'Public opening balance RPC must remain SECURITY INVOKER';
  END IF;

  SELECT p.oid, p.prosecdef
    INTO v_core_oid, v_core_security_definer
  FROM pg_proc p
  WHERE p.oid = to_regprocedure(
    'private.post_party_opening_balance_core_v1(uuid,uuid,text,uuid,numeric,uuid,text,numeric,date,text,text)'
  );
  IF v_core_oid IS NULL OR NOT v_core_security_definer THEN
    RAISE EXCEPTION 'Private atomic core must exist and use SECURITY DEFINER';
  END IF;
  IF NOT has_function_privilege(
    'authenticated',
    'private.post_party_opening_balance_core_v1(uuid,uuid,text,uuid,numeric,uuid,text,numeric,date,text,text)',
    'EXECUTE'
  ) OR has_function_privilege(
    'anon',
    'private.post_party_opening_balance_core_v1(uuid,uuid,text,uuid,numeric,uuid,text,numeric,date,text,text)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'Private atomic core execute grants are not scoped correctly';
  END IF;

  IF NOT has_function_privilege(
    'authenticated',
    'public.post_party_opening_balance_v1(uuid,uuid,text,uuid,numeric,uuid,text,numeric,date,text,text)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'authenticated cannot execute opening balance RPC';
  END IF;
  IF has_function_privilege(
    'anon',
    'public.post_party_opening_balance_v1(uuid,uuid,text,uuid,numeric,uuid,text,numeric,date,text,text)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'anon must not execute opening balance RPC';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public'
      AND indexname = 'party_transactions_company_idempotency_uidx'
      AND indexdef ILIKE '%UNIQUE%'
  ) THEN
    RAISE EXCEPTION 'party transaction idempotency unique index is missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.party_transactions'::regclass
      AND conname = 'party_transactions_journal_entry_id_fkey'
  ) THEN
    RAISE EXCEPTION 'party transaction journal foreign key is missing';
  END IF;
END;
$$;
