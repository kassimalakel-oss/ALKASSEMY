-- Reconcile already-posted journal entries that have no fiscal period.
-- Create calendar-month periods only for companies with no fiscal-period rows at all.
-- For companies that already have a fiscal calendar, never invent missing periods.
-- Link a posted entry only when exactly one active, non-deleted period in its own
-- company covers its accounting date. Closed periods remain valid historical references.

-- The existing guard rejects every UPDATE that points at a closed period.
-- Permit only a metadata-only repair of a missing period_id on an already-posted
-- entry, with all other journal fields unchanged and strict company/date matching.
CREATE OR REPLACE FUNCTION public.prevent_edit_in_closed_period()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
DECLARE
  v_is_closed boolean;
  v_period_company_id uuid;
  v_period_start date;
  v_period_end date;
BEGIN
  SELECT fp.is_closed, fp.company_id, fp.start_date, fp.end_date
    INTO v_is_closed, v_period_company_id, v_period_start, v_period_end
  FROM public.fiscal_periods fp
  WHERE fp.id = NEW.period_id
    AND fp.is_active = true
    AND fp.deleted_at IS NULL;

  IF TG_OP = 'UPDATE'
     AND OLD.period_id IS NULL
     AND NEW.period_id IS NOT NULL
     AND OLD.is_posted = true
     AND NEW.is_posted = true
     AND (to_jsonb(NEW) - 'period_id' - 'updated_at')
         = (to_jsonb(OLD) - 'period_id' - 'updated_at')
     AND v_period_company_id = NEW.company_id
     AND NEW.date >= v_period_start
     AND NEW.date <= v_period_end THEN
    RETURN NEW;
  END IF;

  IF COALESCE(v_is_closed, false) = true
     AND TG_OP IN ('UPDATE', 'INSERT') THEN
    RAISE EXCEPTION 'لا يمكن تعديل أو إضافة قيود في فترة مالية مغلقة';
  END IF;

  RETURN NEW;
END;
$function$;

DO $$
DECLARE
  v_company_id uuid;
  v_period_start date;
  v_period_end date;
  v_period_number integer;
  v_year integer;
  v_month_name text;
BEGIN
  FOR v_company_id, v_period_start, v_period_end, v_period_number, v_year, v_month_name IN
    SELECT DISTINCT
      je.company_id,
      date_trunc('month', je.date)::date,
      (date_trunc('month', je.date) + interval '1 month - 1 day')::date,
      extract(month FROM je.date)::integer,
      extract(year FROM je.date)::integer,
      CASE extract(month FROM je.date)::integer
        WHEN 1 THEN 'يناير'
        WHEN 2 THEN 'فبراير'
        WHEN 3 THEN 'مارس'
        WHEN 4 THEN 'أبريل'
        WHEN 5 THEN 'مايو'
        WHEN 6 THEN 'يونيو'
        WHEN 7 THEN 'يوليو'
        WHEN 8 THEN 'أغسطس'
        WHEN 9 THEN 'سبتمبر'
        WHEN 10 THEN 'أكتوبر'
        WHEN 11 THEN 'نوفمبر'
        WHEN 12 THEN 'ديسمبر'
      END
    FROM public.journal_entries je
    WHERE je.period_id IS NULL
      AND je.is_posted = true
      AND COALESCE(je.is_deleted, false) = false
      AND je.company_id IS NOT NULL
      AND NOT EXISTS (
        SELECT 1
        FROM public.fiscal_periods existing
        WHERE existing.company_id = je.company_id
      )
    ORDER BY 1, 2
  LOOP
    INSERT INTO public.fiscal_periods (
      company_id, period_number, period_name, start_date, end_date,
      year, period_type, is_closed, is_active, created_at, updated_at
    )
    VALUES (
      v_company_id,
      v_period_number,
      'شهر ' || v_month_name || ' ' || v_year::text,
      v_period_start,
      v_period_end,
      v_year,
      'monthly',
      false,
      true,
      now(),
      now()
    )
    ON CONFLICT (company_id, period_number, year) DO NOTHING;
  END LOOP;
END;
$$;

WITH unique_period_matches AS (
  SELECT
    je.id AS entry_id,
    (array_agg(fp.id ORDER BY fp.start_date DESC))[1] AS period_id,
    count(*) AS match_count
  FROM public.journal_entries je
  JOIN public.fiscal_periods fp
    ON fp.company_id = je.company_id
   AND fp.is_active = true
   AND fp.deleted_at IS NULL
   AND fp.start_date <= je.date
   AND fp.end_date >= je.date
  WHERE je.period_id IS NULL
    AND je.is_posted = true
    AND COALESCE(je.is_deleted, false) = false
  GROUP BY je.id
  HAVING count(*) = 1
)
UPDATE public.journal_entries je
SET period_id = matches.period_id
FROM unique_period_matches matches
WHERE je.id = matches.entry_id
  AND je.period_id IS NULL;

-- Keep ambiguous or out-of-calendar entries untouched for explicit reconciliation.
