-- Global, jurisdiction-configurable Zakat foundation.
-- Internal schema is deliberately not exposed through the Supabase Data API.
-- No existing RLS policy, tax setting, journal, or historical balance is changed.

create schema if not exists zakat_private;
revoke all on schema zakat_private from public, anon, authenticated;

create table if not exists zakat_private.company_zakat_profiles (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  country_code char(2) not null,
  jurisdiction_code text,
  framework_key text not null,
  framework_version text,
  legal_reference text,
  calculation_method text not null,
  calendar_type text not null default 'gregorian',
  base_currency_code char(3) not null,
  nisab_basis text,
  nisab_amount numeric(20,6),
  nisab_currency_code char(3),
  rate numeric(12,8),
  day_count_basis integer,
  effective_from date not null,
  effective_to date,
  ruleset jsonb not null default '{}'::jsonb,
  verification_status text not null default 'draft',
  is_active boolean not null default false,
  created_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint zakat_profile_country_iso check (country_code ~ '^[A-Z]{2}$'),
  constraint zakat_profile_currency_iso check (base_currency_code ~ '^[A-Z]{3}$'),
  constraint zakat_profile_nisab_nonnegative check (nisab_amount is null or nisab_amount >= 0),
  constraint zakat_profile_rate_range check (rate is null or (rate >= 0 and rate <= 100)),
  constraint zakat_profile_day_basis check (day_count_basis is null or day_count_basis > 0),
  constraint zakat_profile_dates check (effective_to is null or effective_to >= effective_from),
  constraint zakat_profile_method check (calculation_method in
    ('net_assets','sources_and_uses','custom_ruleset')),
  constraint zakat_profile_calendar check (calendar_type in
    ('hijri','gregorian','fiscal','custom')),
  constraint zakat_profile_verification check (verification_status in
    ('draft','under_review','verified','rejected'))
);

create unique index if not exists uq_zakat_profile_company_framework_period
  on zakat_private.company_zakat_profiles
  (company_id, framework_key, effective_from);

create index if not exists ix_zakat_profile_company_active
  on zakat_private.company_zakat_profiles(company_id, is_active);

create table if not exists zakat_private.calculations (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  profile_id uuid not null references zakat_private.company_zakat_profiles(id) on delete restrict,
  period_start date not null,
  period_end date not null,
  calculation_date date not null,
  currency_code char(3) not null,
  eligible_assets numeric(20,6) not null default 0,
  deductible_liabilities numeric(20,6) not null default 0,
  adjustments numeric(20,6) not null default 0,
  zakatable_base numeric(20,6) not null default 0,
  nisab_amount numeric(20,6),
  applied_rate numeric(12,8),
  day_count_basis integer,
  amount_due numeric(20,6),
  is_nisab_met boolean,
  is_hawl_complete boolean,
  status text not null default 'draft',
  input_snapshot jsonb not null default '{}'::jsonb,
  rules_snapshot jsonb not null default '{}'::jsonb,
  calculation_notes text,
  reviewed_by uuid,
  reviewed_at timestamptz,
  approved_by uuid,
  approved_at timestamptz,
  created_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint zakat_calculation_period check (period_end >= period_start),
  constraint zakat_calculation_nonnegative_assets check (eligible_assets >= 0),
  constraint zakat_calculation_nonnegative_liabilities check (deductible_liabilities >= 0),
  constraint zakat_calculation_rate check (applied_rate is null or (applied_rate >= 0 and applied_rate <= 100)),
  constraint zakat_calculation_status check (status in
    ('draft','calculated','under_review','approved','posted','partially_paid','paid','cancelled'))
);

create unique index if not exists uq_zakat_calculation_company_profile_period
  on zakat_private.calculations(company_id, profile_id, period_start, period_end);

create index if not exists ix_zakat_calculations_company_date
  on zakat_private.calculations(company_id, calculation_date desc);

create table if not exists zakat_private.calculation_lines (
  id uuid primary key default gen_random_uuid(),
  calculation_id uuid not null references zakat_private.calculations(id) on delete cascade,
  line_code text not null,
  category text not null,
  source_table text,
  source_record_id uuid,
  source_account_id uuid,
  source_currency_code char(3),
  source_amount numeric(20,6) not null default 0,
  exchange_rate numeric(24,12),
  base_amount numeric(20,6) not null default 0,
  treatment text not null,
  treatment_reference text,
  valuation_method text,
  valuation_date date,
  notes text,
  created_at timestamptz not null default now(),
  constraint zakat_line_treatment check (treatment in
    ('included','deducted','excluded','deferred','manual_adjustment')),
  constraint zakat_line_exchange_rate check (exchange_rate is null or exchange_rate > 0)
);

create index if not exists ix_zakat_lines_calculation
  on zakat_private.calculation_lines(calculation_id, category);

create table if not exists zakat_private.payments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  calculation_id uuid not null references zakat_private.calculations(id) on delete restrict,
  payment_date date not null,
  amount numeric(20,6) not null check (amount > 0),
  currency_code char(3) not null,
  exchange_rate numeric(24,12),
  base_amount numeric(20,6) not null check (base_amount > 0),
  payment_method text,
  reference_number text,
  voucher_id uuid,
  journal_entry_id uuid,
  status text not null default 'recorded',
  notes text,
  created_by uuid,
  created_at timestamptz not null default now(),
  constraint zakat_payment_status check (status in ('recorded','reversed'))
);

create index if not exists ix_zakat_payments_company_date
  on zakat_private.payments(company_id, payment_date desc);
create index if not exists ix_zakat_payments_calculation
  on zakat_private.payments(calculation_id);

comment on schema zakat_private is
  'Private storage for jurisdiction-configurable Zakat calculations; access only through reviewed API functions.';
comment on table zakat_private.company_zakat_profiles is
  'Company-specific legal/accounting Zakat framework. Rates and rules are explicit and never defaulted globally.';
comment on table zakat_private.calculations is
  'Immutable-ready calculation header with input and rule snapshots; approval/posting is a separate workflow.';
comment on table zakat_private.calculation_lines is
  'Auditable source lines for included, deducted, excluded, deferred and manually adjusted balances.';
comment on table zakat_private.payments is
  'Zakat settlement records; journal/voucher links are nullable until an approved posting workflow is implemented.';
