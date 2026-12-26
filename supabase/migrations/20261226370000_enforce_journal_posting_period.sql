-- Enforce a company- and date-scoped open fiscal period for every posted journal entry.
-- Null period ids are resolved only when exactly one open period covers the date.
-- Idempotent retries are returned before this validation, preserving replay safety.

CREATE OR REPLACE FUNCTION public.post_journal_entry_v3(
  p_company_id uuid,
  p_period_id uuid,
  p_date date,
  p_description text,
  p_reference text,
  p_created_by uuid,
  p_entry_type text,
  p_details jsonb,
  p_currency_code text DEFAULT 'YER'::text,
  p_exchange_rate numeric DEFAULT 1.0,
  p_cash_box_id uuid DEFAULT NULL::uuid,
  p_cost_center_id uuid DEFAULT NULL::uuid,
  p_branch_id uuid DEFAULT NULL::uuid,
  p_party_id uuid DEFAULT NULL::uuid,
  p_idempotency_key text DEFAULT NULL::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_actor_id uuid;
  v_profile record;
  v_existing_id uuid;
  v_existing_company_id uuid;
  v_existing_number integer;
  v_period_id uuid;
  v_period_count integer;
BEGIN
  v_actor_id := auth.uid();
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول لترحيل القيد';
  END IF;

  IF p_idempotency_key IS NULL OR btrim(p_idempotency_key) = '' THEN
    RAISE EXCEPTION 'idempotency_key مطلوب';
  END IF;

  IF p_date IS NULL THEN
    RAISE EXCEPTION 'تاريخ القيد مطلوب';
  END IF;

  SELECT company_id, role, user_type, is_active
    INTO v_profile
  FROM public.user_profiles
  WHERE id = v_actor_id;

  IF NOT FOUND OR COALESCE(v_profile.is_active, false) = false
     OR v_profile.company_id IS DISTINCT FROM p_company_id THEN
    RAISE EXCEPTION 'المستخدم غير مخول للعمل على هذه الشركة';
  END IF;

  IF p_created_by IS NOT NULL AND p_created_by <> v_actor_id THEN
    RAISE EXCEPTION 'هوية منشئ القيد لا تطابق المستخدم الحالي';
  END IF;

  IF p_branch_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.company_branches b
      WHERE b.id = p_branch_id
        AND b.company_id = p_company_id
        AND COALESCE(b.is_active, false) = true
    ) THEN
      RAISE EXCEPTION 'الفرع غير نشط أو لا يتبع الشركة';
    END IF;

    IF lower(COALESCE(v_profile.role, '')) NOT IN ('admin', 'owner')
       AND lower(COALESCE(v_profile.user_type, '')) NOT IN ('admin', 'owner')
       AND NOT EXISTS (
         SELECT 1
         FROM public.user_branches ub
         WHERE ub.user_id = v_actor_id
           AND ub.company_id = p_company_id
           AND ub.branch_id = p_branch_id
           AND lower(COALESCE(ub.access_level, '')) IN ('write', 'admin')
       ) THEN
      RAISE EXCEPTION 'ليس للمستخدم صلاحية الترحيل في هذا الفرع';
    END IF;
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('journal-v3:' || p_idempotency_key, 0)
  );

  SELECT id, company_id, entry_number
    INTO v_existing_id, v_existing_company_id, v_existing_number
  FROM public.journal_entries
  WHERE idempotency_key = p_idempotency_key
  LIMIT 1;

  IF v_existing_id IS NOT NULL THEN
    IF v_existing_company_id IS DISTINCT FROM p_company_id THEN
      RAISE EXCEPTION 'تم استخدام مفتاح العملية لشركة أخرى';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.journal_entries
      WHERE id = v_existing_id AND is_deleted = true
    ) THEN
      RAISE EXCEPTION 'مفتاح العملية مرتبط بقيد محذوف ولا يمكن إعادة استخدامه';
    END IF;

    RETURN jsonb_build_object(
      'success', true,
      'entry_id', v_existing_id,
      'entry_number', v_existing_number,
      'duplicate', true
    );
  END IF;

  -- A caller may omit the period, but it may never post without one.
  -- Resolve only a single active, non-deleted, open period for this company/date.
  IF p_period_id IS NULL THEN
    SELECT count(*), (array_agg(fp.id ORDER BY fp.start_date DESC))[1]
      INTO v_period_count, v_period_id
    FROM public.fiscal_periods fp
    WHERE fp.company_id = p_company_id
      AND COALESCE(fp.is_active, false) = true
      AND COALESCE(fp.is_closed, false) = false
      AND fp.deleted_at IS NULL
      AND fp.start_date <= p_date
      AND fp.end_date >= p_date;

    IF v_period_count <> 1 OR v_period_id IS NULL THEN
      RAISE EXCEPTION 'لا توجد فترة مالية مفتوحة وحيدة تغطي تاريخ القيد في الشركة المحددة';
    END IF;
  ELSE
    SELECT fp.id
      INTO v_period_id
    FROM public.fiscal_periods fp
    WHERE fp.id = p_period_id
      AND fp.company_id = p_company_id
      AND COALESCE(fp.is_active, false) = true
      AND COALESCE(fp.is_closed, false) = false
      AND fp.deleted_at IS NULL
      AND fp.start_date <= p_date
      AND fp.end_date >= p_date;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'الفترة المالية لا تتبع الشركة أو لا تغطي تاريخ القيد أو أنها مغلقة';
    END IF;
  END IF;

  RETURN public.post_journal_entry_v2(
    p_company_id,
    v_period_id,
    p_date,
    p_description,
    p_reference,
    v_actor_id,
    p_entry_type,
    p_details,
    p_currency_code,
    p_exchange_rate,
    p_cash_box_id,
    p_cost_center_id,
    p_branch_id,
    p_party_id,
    p_idempotency_key
  );
END;
$function$;
