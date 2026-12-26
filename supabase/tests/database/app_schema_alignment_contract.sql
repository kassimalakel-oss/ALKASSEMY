-- Contract for the live Flutter services touched by the schema-alignment repair.
-- Read-only assertions; no application rows or policies are changed.
DO $contract$
DECLARE
  v_missing text;
  v_definition text;
BEGIN
  SELECT string_agg(required.table_name || '.' || required.column_name, ', ')
    INTO v_missing
  FROM (VALUES
    ('opening_stock','created_by'),
    ('opening_stock','posted_at'),
    ('opening_stock','original_currency_code'),
    ('opening_stock','original_unit_cost'),
    ('opening_stock','original_total_cost'),
    ('opening_stock','base_currency_unit_cost'),
    ('opening_stock','base_currency_total_cost'),
    ('chart_of_accounts','type'),
    ('fiscal_periods','is_closed'),
    ('fiscal_periods','closed_by'),
    ('fiscal_periods','closed_at'),
    ('fiscal_periods','closing_entry_id'),
    ('subscription_plans','type'),
    ('subscription_plans','price'),
    ('wallet_payments','id'),
    ('wallet_payments','subscription_id'),
    ('wallet_payments','company_id'),
    ('wallet_payments','amount'),
    ('wallet_payments','transaction_reference'),
    ('wallet_payments','sender_name'),
    ('wallet_payments','sender_phone'),
    ('wallet_payments','status'),
    ('wallet_payments','approved_at'),
    ('wallet_payments','approved_by'),
    ('wallet_payments','rejection_reason'),
    ('wallet_payments','created_at'),
    ('company_subscriptions','plan_id'),
    ('company_subscriptions','status'),
    ('company_subscriptions','start_date'),
    ('company_subscriptions','end_date'),
    ('companies','name'),
    ('companies','email'),
    ('companies','phone'),
    ('subscription_plans','name_ar'),
    ('subscription_plans','display_name'),
    ('subscription_plans','price'),
    ('verification_codes','user_id'),
    ('verification_codes','code'),
    ('verification_codes','type'),
    ('verification_codes','expires_at'),
    ('verification_codes','used_at'),
    ('cash_box_summary','id'),
    ('currencies','code'),
    ('company_exchange_rates','company_id'),
    ('company_exchange_rates','from_currency_id'),
    ('company_exchange_rates','to_currency_id'),
    ('company_exchange_rates','exchange_rate'),
    ('company_exchange_rates','is_current'),
    ('user_profiles','role_id'),
    ('user_profiles','email'),
    ('user_profiles','full_name'),
    ('user_profiles','is_verified'),
    ('company_settings','company_id'),
    ('company_settings','base_currency_code'),
    ('currencies','id'),
    ('role_permissions','role_id'),
    ('role_permissions','permission_id'),
    ('permissions','is_active')
  ) AS required(table_name, column_name)
  LEFT JOIN information_schema.columns actual
    ON actual.table_schema='public'
   AND actual.table_name=required.table_name
   AND actual.column_name=required.column_name
  WHERE actual.column_name IS NULL;

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'APP_SCHEMA_ALIGNMENT_FAILED: missing columns: %', v_missing;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.wallet_payments'::regclass
      AND conname='wallet_payments_subscription_id_fkey'
      AND contype='f'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.company_subscriptions'::regclass
      AND conname='company_subscriptions_plan_id_fkey'
      AND contype='f'
  ) THEN
    RAISE EXCEPTION 'APP_SCHEMA_ALIGNMENT_FAILED: wallet payment subscription/plan relationships are missing';
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='cash_box_summary'
      AND column_name='cash_box_id'
  ) THEN
    RAISE EXCEPTION 'APP_SCHEMA_ALIGNMENT_FAILED: cash_box_summary must be keyed by id';
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='currencies'
      AND column_name='exchange_rate'
  ) THEN
    RAISE EXCEPTION 'APP_SCHEMA_ALIGNMENT_FAILED: currency rates must come from company_exchange_rates';
  END IF;

  IF to_regprocedure('public.verify_email_otp(uuid,text)') IS NULL
     OR to_regprocedure('public.resend_verification_code(uuid,text,text)') IS NULL
     OR to_regprocedure('public.get_email_verification_status(uuid)') IS NULL THEN
    RAISE EXCEPTION 'APP_SCHEMA_ALIGNMENT_FAILED: email verification RPCs are missing';
  END IF;

  SELECT pg_get_functiondef('public.verify_email_otp(uuid,text)'::regprocedure)
    INTO v_definition;
  IF position('verification_codes' in v_definition)=0
     OR position('email_verifications' in v_definition)>0 THEN
    RAISE EXCEPTION 'APP_SCHEMA_ALIGNMENT_FAILED: verify_email_otp is not bound to verification_codes';
  END IF;

  SELECT pg_get_functiondef('public.resend_verification_code(uuid,text,text)'::regprocedure)
    INTO v_definition;
  IF position('verification_codes' in v_definition)=0
     OR position('email_verifications' in v_definition)>0 THEN
    RAISE EXCEPTION 'APP_SCHEMA_ALIGNMENT_FAILED: resend_verification_code is not bound to verification_codes';
  END IF;

  IF has_function_privilege('anon', 'public.verify_email_otp(uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.resend_verification_code(uuid,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'APP_SCHEMA_ALIGNMENT_FAILED: email verification RPCs remain executable by anon';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.verify_email_otp(uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.resend_verification_code(uuid,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'APP_SCHEMA_ALIGNMENT_FAILED: authenticated email verification RPC grants are missing';
  END IF;

  IF COALESCE(public.get_email_verification_status('00000000-0000-0000-0000-000000000001'::uuid)->>'hasPendingVerification','true') <> 'false' THEN
    RAISE EXCEPTION 'APP_SCHEMA_ALIGNMENT_FAILED: verification status RPC leaked another user status';
  END IF;

  RAISE NOTICE 'APP_SCHEMA_ALIGNMENT_CONTRACT: PASS';
END;
$contract$;
