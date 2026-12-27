-- Test-only fixture in the disposable PostgreSQL service. No production rows are read or written.
-- Create the authenticated principal first. The company-owner trigger provisions
-- the matching admin role/profile; tests must not bypass company identity guards.
INSERT INTO auth.users(
  id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES (
  'f1111111-1111-4111-8111-111111111111',
  'authenticated','authenticated','voucher-test@example.invalid','',
  '{}'::jsonb,'{}'::jsonb,now(),now()
) ON CONFLICT (id) DO NOTHING;

-- Voucher tests need a company FK target, not the company-currency
-- bootstrap behavior. The isolated schema-only database has no currency seed.
ALTER TABLE public.companies
  DISABLE TRIGGER trg_initialize_company_currency_settings;
INSERT INTO public.companies(id,name,email,is_active,owner_id)
VALUES (
  'f2222222-2222-4222-8222-222222222222',
  'Atomic voucher integration test',
  'alakelalakel341@gmail.com',
  true,
  'f1111111-1111-4111-8111-111111111111'
);
ALTER TABLE public.companies
  ENABLE TRIGGER trg_initialize_company_currency_settings;

INSERT INTO public.company_branches(id,company_id,code,name,name_ar,is_active)
VALUES (
  'f3333333-3333-4333-8333-333333333333',
  'f2222222-2222-4222-8222-222222222222',
  'VCH-TEST','Voucher test branch','فرع اختبار السندات',true
);

INSERT INTO public.fiscal_periods(
  id,company_id,period_number,period_name,start_date,end_date,year,is_active,is_closed
) VALUES (
  'f4444444-4444-4444-8444-444444444444',
  'f2222222-2222-4222-8222-222222222222',
  1,'Voucher test period','2000-01-01','2100-12-31',2026,true,false
);

INSERT INTO public.cash_boxes(
  id,company_id,branch_id,code,name,name_ar,opening_balance,base_currency_balance,
  currency_code,company_currency_code,is_active,is_default,is_closed,is_deleted,account_id
) VALUES (
  'f5555555-5555-4555-8555-555555555555',
  'f2222222-2222-4222-8222-222222222222',
  'f3333333-3333-4333-8333-333333333333',
  'VCH-CASH','Voucher test cash box','صندوق اختبار السندات',1000,1000,
  'YER','YER',true,true,false,false,
  (SELECT id FROM public.chart_of_accounts WHERE company_id='f2222222-2222-4222-8222-222222222222' AND code='1100' LIMIT 1)
);

INSERT INTO public.parties(
  id,company_id,party_type,roles,code,first_name,full_name,is_active
) VALUES (
  'f6666666-6666-4666-8666-666666666666',
  'f2222222-2222-4222-8222-222222222222',
  'customer',ARRAY['customer']::text[],'VCH-CUSTOMER','Voucher','Voucher test customer',true
);

-- The company-owner trigger already assigned the admin role and company identity.
-- Only set non-authoritative fixture display/default fields here.
UPDATE public.user_profiles SET
  full_name='Voucher integration actor',
  email='voucher-profile@example.invalid',
  is_active=true,
  default_cash_box_id='f5555555-5555-4555-8555-555555555555'
WHERE id='f1111111-1111-4111-8111-111111111111';
