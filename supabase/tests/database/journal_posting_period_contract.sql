-- Contract test: posting must resolve and validate a company/date-scoped open period.
DO $$
DECLARE
  v_definition text;
  v_missing_count bigint;
BEGIN
  SELECT pg_get_functiondef(p.oid)
    INTO v_definition
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'post_journal_entry_v3';

  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'post_journal_entry_v3 is missing';
  END IF;

  IF position('v_period_id' IN v_definition) = 0
     OR position('fiscal_periods' IN v_definition) = 0
     OR position('is_closed' IN v_definition) = 0
     OR position('start_date' IN v_definition) = 0
     OR position('end_date' IN v_definition) = 0
     OR position('v_period_id,' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'post_journal_entry_v3 does not enforce fiscal-period ownership, date coverage, and open status';
  END IF;

  SELECT count(*)
    INTO v_missing_count
  FROM public.journal_entries
  WHERE period_id IS NULL
    AND is_posted = true
    AND COALESCE(is_deleted, false) = false;

  IF v_missing_count > 0 THEN
    RAISE EXCEPTION 'Found % posted journal entries without a fiscal period', v_missing_count;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.journal_entries je
    JOIN public.fiscal_periods fp ON fp.id = je.period_id
    WHERE je.is_posted = true
      AND COALESCE(je.is_deleted, false) = false
      AND (
        fp.company_id IS DISTINCT FROM je.company_id
        OR je.date < fp.start_date
        OR je.date > fp.end_date
        OR COALESCE(fp.is_active, false) = false
        OR fp.deleted_at IS NOT NULL
      )
  ) THEN
    RAISE EXCEPTION 'Found posted journal entries with an invalid fiscal-period reference';
  END IF;
END;
$$;
