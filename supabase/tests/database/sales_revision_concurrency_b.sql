BEGIN;
SELECT set_config('request.jwt.claim.sub','c1111111-1111-4111-8111-111111111111',true);
SELECT set_config('request.jwt.claims',jsonb_build_object('sub','c1111111-1111-4111-8111-111111111111','role','authenticated')::text,true);
SELECT public.sync_sales_invoice_update_v1(
  'c1000000-0000-4000-8000-00000000000b',
  jsonb_build_object(
    'operation','update','invoice_id',f.invoice_id,'expected_version',f.expected_version,
    'header',jsonb_build_object(
      'company_id','c2222222-2222-4222-8222-222222222222',
      'branch_id','c3333333-3333-4333-8333-333333333333',
      'warehouse_id','c5555555-5555-4555-8555-555555555555',
      'party_id','c7777777-7777-4777-8777-777777777777',
      'period_id','c4444444-4444-4444-8444-444444444444',
      'created_by','c1111111-1111-4111-8111-111111111111',
      'date',current_date,'currency','YER','exchange_rate',1,'base_currency_code','YER',
      'payment_method','credit','paid_amount',0,'requested_status','confirmed',
      'subtotal',820,'discount_amount',0,'discount_percent',0,'bonus_amount',0,
      'bonus_percent',0,'tax_amount',0,'tax_rate',0,'total_amount',820
    ),
    'items',jsonb_build_array(jsonb_build_object(
      'product_id','c8888888-8888-4888-8888-888888888888',
      'product_name','Revision test product','quantity',2,'unit_price',410,
      'discount_percent',0,'tax_rate',0,'cost_per_unit_base',280,'cost_currency_code','YER'
    ))
  )
)
FROM public.sales_revision_concurrency_fixture f;
COMMIT;
