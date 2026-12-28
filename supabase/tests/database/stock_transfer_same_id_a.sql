SELECT set_config('request.jwt.claim.sub','f1111111-1111-4111-8111-111111111111',false);
SELECT set_config('request.jwt.claims','{"sub":"f1111111-1111-4111-8111-111111111111","role":"authenticated"}',false);
SELECT public.sync_stock_transfer_v1(
 'f8888888-8888-4888-8888-888888888813',
 jsonb_build_object(
  'company_id','f2222222-2222-4222-8222-222222222222',
  'product_id','f7777777-7777-4777-8777-777777777703',
  'from_warehouse_id','f7777777-7777-4777-8777-777777777701',
  'to_warehouse_id','f7777777-7777-4777-8777-777777777702',
  'quantity',2,'period_id','f4444444-4444-4444-8444-444444444444',
  'notes','same operation replay race'
 )
);
