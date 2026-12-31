-- Ensure the automatically provisioned employee record for a new company
-- owner satisfies the employees table NOT NULL contract.
CREATE OR REPLACE FUNCTION public.provision_user_defaults_trg()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
 SET row_security TO 'off'
AS $function$
DECLARE
  v_company_id uuid;

  -- IDs resolved from official codes (defaults ONLY)
  v_hq_branch_id uuid;
  v_default_cash_box_id uuid;
  v_default_cost_center_id uuid;
  v_default_period_id uuid;

BEGIN
  v_company_id := NEW.company_id;
  IF v_company_id IS NULL THEN
    RETURN NEW;
  END IF;

  -- 1) Resolve HQ by official code
  SELECT cb.id
  INTO v_hq_branch_id
  FROM public.company_branches cb
  WHERE cb.company_id = v_company_id
    AND cb.code = 'HQ-001'
    AND cb.is_active = true
  LIMIT 1;

  -- 2) Resolve CashBox by official code
  SELECT bx.id
  INTO v_default_cash_box_id
  FROM public.cash_boxes bx
  WHERE bx.company_id = v_company_id
    AND bx.code = 'CASH-001'
    AND COALESCE(bx.is_deleted, false) = false
    AND bx.is_active = true
  LIMIT 1;

  -- 3) Resolve CostCenter by official code
  SELECT cc.id
  INTO v_default_cost_center_id
  FROM public.cost_centers cc
  WHERE cc.company_id = v_company_id
    AND cc.code = 'CC-001'
    AND COALESCE(cc.is_deleted, false) = false
    AND cc.is_active = true
  LIMIT 1;

  -- 4) Resolve Fiscal Period (current month/year) created by create_default_company_entities()
  SELECT fp.id
  INTO v_default_period_id
  FROM public.fiscal_periods fp
  WHERE fp.company_id = v_company_id
    AND fp.is_active = true
    AND fp.year = EXTRACT(YEAR FROM CURRENT_DATE)::int
    AND fp.period_number = EXTRACT(MONTH FROM CURRENT_DATE)::int
  LIMIT 1;

  -- 5) Update user_profiles defaults IF we successfully resolved IDs.
  --    DO NOT create defaults here.
  UPDATE public.user_profiles up
  SET
    default_branch_id =
      CASE WHEN v_hq_branch_id IS NOT NULL THEN v_hq_branch_id ELSE up.default_branch_id END,
    default_cash_box_id =
      CASE WHEN v_default_cash_box_id IS NOT NULL THEN v_default_cash_box_id ELSE up.default_cash_box_id END,
    default_cost_center_id =
      CASE WHEN v_default_cost_center_id IS NOT NULL THEN v_default_cost_center_id ELSE up.default_cost_center_id END,
    default_period_id =
      CASE WHEN v_default_period_id IS NOT NULL THEN v_default_period_id ELSE up.default_period_id END,

    current_branch_id =
      COALESCE(up.current_branch_id, v_hq_branch_id),
    current_cash_box_id =
      COALESCE(up.current_cash_box_id, v_default_cash_box_id),
    current_cost_center_id =
      COALESCE(up.current_cost_center_id, v_default_cost_center_id),
    current_period_id =
      COALESCE(up.current_period_id, v_default_period_id),

    updated_at = now()
  WHERE up.id = NEW.id;

  -- 6) Create employee row (once)
  IF NOT EXISTS (
    SELECT 1
    FROM public.employees e
    WHERE e.user_id = NEW.id
      AND e.company_id = v_company_id
  ) THEN
    INSERT INTO public.employees (
      id,
      user_id,
      company_id,
      branch_id,
      first_name,
      last_name,
      hire_date,
      email,
      phone,
      is_active,
      created_at,
      updated_at
    )
    VALUES (
      gen_random_uuid(),
      NEW.id,
      v_company_id,
      v_hq_branch_id,
      split_part(coalesce(NEW.full_name,''),' ',1),
      COALESCE(NULLIF(regexp_replace(coalesce(NEW.full_name,''),'^\S+\s*',''), ''), ''),
      CURRENT_DATE,
      NEW.email,
      NEW.phone,
      true,
      now(),
      now()
    );
  END IF;

  -- 7) Create user_branches for each company branch
  INSERT INTO public.user_branches (
    user_id,
    branch_id,
    company_id,
    access_level,
    is_default,
    created_at,
    updated_at
  )
  SELECT
    NEW.id,
    cb.id,
    cb.company_id,
    'full'::character varying,
    (v_hq_branch_id IS NOT NULL AND cb.id = v_hq_branch_id) as is_default,
    now(),
    now()
  FROM public.company_branches cb
  WHERE cb.company_id = v_company_id
    AND cb.is_active = true
    AND NOT EXISTS (
      SELECT 1
      FROM public.user_branches ub
      WHERE ub.user_id = NEW.id
        AND ub.branch_id = cb.id
    );

  RETURN NEW;
END;
$function$
;
