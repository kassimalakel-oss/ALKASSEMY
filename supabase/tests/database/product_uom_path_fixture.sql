-- Shared synthetic fixture for isolated product-UoM transaction behavior tests.
-- Included by each focused test file; every test rolls this transaction back.
BEGIN;

INSERT INTO public.movement_type_direction(type,direction) VALUES
 ('purchase_in','in'),('sale_out','out'),('return_in','in'),('return_out','out'),
 ('reversal_in','in'),('reversal_out','out'),('initial_balance','in')
ON CONFLICT(type) DO NOTHING;

INSERT INTO public.currencies(code,name,name_ar,symbol,iso_numeric,is_active)
VALUES ('YER','Yemeni Rial','ريال يمني','﷼',886,true)
ON CONFLICT(code) DO NOTHING;

INSERT INTO auth.users(
 id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES (
 'e1111111-1111-4111-8111-111111111111','authenticated','authenticated',
 'uom-path-test@example.invalid','','{}'::jsonb,'{}'::jsonb,now(),now()
);

INSERT INTO public.companies(id,name,email,currency_code,subscription_status,is_active,owner_id)
VALUES ('e2222222-2222-4222-8222-222222222222','UoM path test company',
 'alqasemy-uom-path-test@example.invalid','YER','active',true,
 'e1111111-1111-4111-8111-111111111111');

UPDATE public.user_profiles SET
 full_name='UoM path integration actor',email='uom-path-test@example.invalid',
 company_id='e2222222-2222-4222-8222-222222222222',
 role='admin',is_active=true,user_type='admin'
WHERE id='e1111111-1111-4111-8111-111111111111';

UPDATE public.company_settings SET
 company_name='UoM path test company',base_currency_code='YER',
 base_currency_name='ريال يمني',language='ar',country='YE'
WHERE company_id='e2222222-2222-4222-8222-222222222222';

INSERT INTO public.company_branches(id,company_id,code,name,name_ar,is_active)
VALUES ('e3333333-3333-4333-8333-333333333333',
 'e2222222-2222-4222-8222-222222222222','UOM-TEST','UoM test branch','فرع اختبار الوحدات',true);

INSERT INTO public.user_branches(user_id,branch_id,company_id,access_level,is_default)
VALUES ('e1111111-1111-4111-8111-111111111111',
 'e3333333-3333-4333-8333-333333333333',
 'e2222222-2222-4222-8222-222222222222','admin',true);

INSERT INTO public.fiscal_periods(id,company_id,period_number,period_name,start_date,end_date,year,is_active,is_closed)
VALUES ('e4444444-4444-4444-8444-444444444444',
 'e2222222-2222-4222-8222-222222222222',1,'UoM test period',
 '2000-01-01','2100-12-31',2026,true,false);

INSERT INTO public.warehouses(id,company_id,branch_id,code,name,is_default,is_active)
VALUES ('e5555555-5555-4555-8555-555555555555',
 'e2222222-2222-4222-8222-222222222222',
 'e3333333-3333-4333-8333-333333333333','UOM-WH','UoM test warehouse',true,true);

INSERT INTO public.cash_boxes(
 id,company_id,branch_id,code,name,name_ar,opening_balance,base_currency_balance,
 currency_code,company_currency_code,is_active,is_default,is_closed,is_deleted,account_id
) VALUES (
 'ebbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
 'e2222222-2222-4222-8222-222222222222',
 'e3333333-3333-4333-8333-333333333333',
 'UOM-CASH','UoM test cash','صندوق اختبار الوحدات',10000,10000,
 'YER','YER',true,true,false,false,
 (SELECT id FROM public.chart_of_accounts
  WHERE company_id='e2222222-2222-4222-8222-222222222222' AND code='1100' LIMIT 1)
);

INSERT INTO public.parties(id,company_id,party_type,roles,code,first_name,full_name,is_active)
VALUES
 ('e6666666-6666-4666-8666-666666666666','e2222222-2222-4222-8222-222222222222',
  'supplier',ARRAY['supplier']::text[],'UOM-SUP','Supplier','UoM supplier',true),
 ('e7777777-7777-4777-8777-777777777777','e2222222-2222-4222-8222-222222222222',
  'customer',ARRAY['customer']::text[],'UOM-CUS','Customer','UoM customer',true);

INSERT INTO public.suppliers(id,company_id,code,name)
VALUES ('e9999999-9999-4999-8999-999999999999',
 'e2222222-2222-4222-8222-222222222222','UOM-SUP','UoM supplier');
INSERT INTO public.customers(id,company_id,code,name)
VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
 'e2222222-2222-4222-8222-222222222222','UOM-CUS','UoM customer');

UPDATE public.parties SET supplier_id='e9999999-9999-4999-8999-999999999999'
WHERE id='e6666666-6666-4666-8666-666666666666';
UPDATE public.parties SET customer_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
WHERE id='e7777777-7777-4777-8777-777777777777';

INSERT INTO public.products(
 id,company_id,code,name,name_ar,unit,purchase_price,selling_price,quantity,
 is_active,branch_id,warehouse_id,purchase_price_currency_code
) VALUES (
 'e8888888-8888-4888-8888-888888888888',
 'e2222222-2222-4222-8222-222222222222',
 'UOM-PRODUCT','UoM test product','صنف اختبار الوحدات','piece',280,400,0,
 true,'e3333333-3333-4333-8333-333333333333',
 'e5555555-5555-4555-8555-555555555555','YER'
);

INSERT INTO public.product_stock(company_id,product_id,warehouse_id,quantity)
VALUES ('e2222222-2222-4222-8222-222222222222',
 'e8888888-8888-4888-8888-888888888888',
 'e5555555-5555-4555-8555-555555555555',0);

SELECT set_config('request.jwt.claim.sub','e1111111-1111-4111-8111-111111111111',true);
SELECT set_config('request.jwt.claims',
 jsonb_build_object('sub','e1111111-1111-4111-8111-111111111111','role','authenticated')::text,true);
