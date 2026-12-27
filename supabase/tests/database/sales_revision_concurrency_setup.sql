-- Committed fixture for two-session optimistic concurrency verification.
INSERT INTO public.movement_type_direction(type,direction)
VALUES ('purchase_in','in'),('sale_out','out'),('return_in','in'),
       ('return_out','out'),('reversal_in','in'),('reversal_out','out')
ON CONFLICT (type) DO NOTHING;

INSERT INTO public.currencies(code,name,name_ar,symbol,iso_numeric,is_active)
VALUES ('YER','Yemeni Rial','ريال يمني','﷼',886,true)
ON CONFLICT (code) DO UPDATE SET
  name=EXCLUDED.name,name_ar=EXCLUDED.name_ar,symbol=EXCLUDED.symbol,
  iso_numeric=EXCLUDED.iso_numeric,is_active=true;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES ('c1111111-1111-4111-8111-111111111111','authenticated','authenticated',
        'sales-revision-concurrency@example.invalid','','{}'::jsonb,'{}'::jsonb,now(),now());
INSERT INTO public.companies(id,name,email,currency_code,subscription_status,is_active,owner_id)
VALUES ('c2222222-2222-4222-8222-222222222222','Sales revision concurrency test',
        'alakelalakel341@gmail.com','YER','active',true,
        'c1111111-1111-4111-8111-111111111111');



UPDATE public.user_profiles SET
  full_name='Sales revision concurrency actor',
  email='sales-revision-concurrency@example.invalid',
  company_id='c2222222-2222-4222-8222-222222222222',
  role='admin',user_type='admin',is_active=true
WHERE id='c1111111-1111-4111-8111-111111111111';

UPDATE public.company_settings
SET company_name='Sales revision concurrency test',
    base_currency_code='YER',base_currency_name='ريال يمني',language='ar',country='YE'
WHERE company_id='c2222222-2222-4222-8222-222222222222';

INSERT INTO public.company_branches(id,company_id,code,name,name_ar,is_active)
VALUES ('c3333333-3333-4333-8333-333333333333','c2222222-2222-4222-8222-222222222222',
        'REV-RACE','Revision race branch','فرع اختبار التزامن',true);
INSERT INTO public.user_branches(user_id,branch_id,company_id,access_level,is_default)
VALUES ('c1111111-1111-4111-8111-111111111111','c3333333-3333-4333-8333-333333333333',
        'c2222222-2222-4222-8222-222222222222','admin',true);
INSERT INTO public.fiscal_periods(id,company_id,period_number,period_name,start_date,end_date,year,is_active,is_closed)
VALUES ('c4444444-4444-4444-8444-444444444444','c2222222-2222-4222-8222-222222222222',
        1,'Revision race period','2000-01-01','2100-12-31',2026,true,false);
INSERT INTO public.warehouses(id,company_id,branch_id,code,name,is_default,is_active)
VALUES ('c5555555-5555-4555-8555-555555555555','c2222222-2222-4222-8222-222222222222',
        'c3333333-3333-4333-8333-333333333333','REV-WH','Revision race warehouse',true,true);
INSERT INTO public.parties(id,company_id,party_type,roles,code,first_name,full_name,is_active)
VALUES ('c7777777-7777-4777-8777-777777777777','c2222222-2222-4222-8222-222222222222',
        'customer',ARRAY['customer']::text[],'REV-CUS','Customer','Revision race customer',true);
INSERT INTO public.customers(id,company_id,code,name)
VALUES ('caaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','c2222222-2222-4222-8222-222222222222',
        'REV-CUS','Revision race customer');
UPDATE public.parties SET customer_id='caaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
WHERE id='c7777777-7777-4777-8777-777777777777';
INSERT INTO public.products(id,company_id,code,name,name_ar,unit,purchase_price,selling_price,quantity,
                            is_active,branch_id,warehouse_id,purchase_price_currency_code)
VALUES ('c8888888-8888-4888-8888-888888888888','c2222222-2222-4222-8222-222222222222',
        'REV-PRODUCT','Revision test product','صنف اختبار التزامن','piece',280,400,10,
        true,'c3333333-3333-4333-8333-333333333333','c5555555-5555-4555-8555-555555555555','YER');
INSERT INTO public.product_stock(company_id,product_id,warehouse_id,quantity)
VALUES ('c2222222-2222-4222-8222-222222222222',
        'c8888888-8888-4888-8888-888888888888',
        'c5555555-5555-4555-8555-555555555555',10);

CREATE TABLE public.sales_revision_concurrency_fixture(
  invoice_id uuid NOT NULL,
  expected_version integer NOT NULL
);

DO $setup$
DECLARE
  v_result jsonb;
  v_invoice_id uuid;
  v_version integer;
BEGIN
  PERFORM set_config('request.jwt.claim.sub','c1111111-1111-4111-8111-111111111111',false);
  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub','c1111111-1111-4111-8111-111111111111','role','authenticated')::text,false);
  v_result := public.sync_sales_invoice_create_v1(
    'c1000000-0000-4000-8000-000000000001',
    jsonb_build_object(
      'header',jsonb_build_object(
        'company_id','c2222222-2222-4222-8222-222222222222',
        'branch_id','c3333333-3333-4333-8333-333333333333',
        'warehouse_id','c5555555-5555-4555-8555-555555555555',
        'party_id','c7777777-7777-4777-8777-777777777777',
        'period_id','c4444444-4444-4444-8444-444444444444',
        'created_by','c1111111-1111-4111-8111-111111111111',
        'date',current_date,'currency','YER','exchange_rate',1,'base_currency_code','YER',
        'payment_method','credit','paid_amount',0,'requested_status','confirmed',
        'subtotal',800,'discount_amount',0,'discount_percent',0,'bonus_amount',0,
        'bonus_percent',0,'tax_amount',0,'tax_rate',0,'total_amount',800
      ),
      'items',jsonb_build_array(jsonb_build_object(
        'product_id','c8888888-8888-4888-8888-888888888888',
        'product_name','Revision test product','quantity',2,'unit_price',400,
        'discount_percent',0,'tax_rate',0,'cost_per_unit_base',280,'cost_currency_code','YER'
      ))
    )
  );
  IF COALESCE((v_result->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'Concurrency fixture invoice create failed: %',v_result;
  END IF;
  v_invoice_id := (v_result->>'invoice_id')::uuid;
  SELECT document_version INTO v_version FROM public.sales_invoices WHERE id=v_invoice_id;
  INSERT INTO public.sales_revision_concurrency_fixture(invoice_id,expected_version)
  VALUES(v_invoice_id,v_version);
END;
$setup$;

CREATE OR REPLACE FUNCTION public.test_pause_sales_revision_journal()
RETURNS trigger
LANGUAGE plpgsql
AS $trigger$
BEGIN
  IF COALESCE(NEW.description,'') LIKE 'إلغاء فاتورة بيع%'
     OR COALESCE(NEW.description,'') LIKE 'ترحيل فاتورة بيع%' THEN
    PERFORM pg_sleep(1.25);
  END IF;
  RETURN NEW;
END;
$trigger$;
CREATE TRIGGER trg_test_pause_sales_revision_journal
BEFORE INSERT ON public.journal_entries
FOR EACH ROW EXECUTE FUNCTION public.test_pause_sales_revision_journal();
