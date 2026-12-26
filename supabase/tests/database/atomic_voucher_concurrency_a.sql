SELECT set_config('request.jwt.claim.sub','f1111111-1111-4111-8111-111111111111',false);
SELECT set_config('request.jwt.claims','{"sub":"f1111111-1111-4111-8111-111111111111","role":"authenticated"}',false);
SELECT public.sync_receipt_voucher_create_v1(
  'f9999999-9999-4999-8999-999999999901',
  jsonb_build_object('header',jsonb_build_object(
    'company_id','f2222222-2222-4222-8222-222222222222',
    'branch_id','f3333333-3333-4333-8333-333333333333',
    'date',current_date,'party_id','f6666666-6666-4666-8666-666666666666',
    'party_name','Voucher test customer','amount',1,'payment_method','cash',
    'created_by','f1111111-1111-4111-8111-111111111111','currency','YER',
    'exchange_rate',1,'period_id','f4444444-4444-4444-8444-444444444444',
    'cash_box_id','f5555555-5555-4555-8555-555555555555','notes','parallel A'
  ))
);
