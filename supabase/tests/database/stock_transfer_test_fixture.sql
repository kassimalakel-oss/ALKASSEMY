-- Dedicated stock-transfer fixtures. Run after voucher_test_fixture.sql and the
-- FIFO/FEFO allocation migration, only in the disposable PostgreSQL CI database.
BEGIN;
SET LOCAL ROLE postgres;

INSERT INTO public.warehouses(
  id,company_id,branch_id,code,name,is_active,is_default,created_at,updated_at
) VALUES
 ('f7777777-7777-4777-8777-777777777701','f2222222-2222-4222-8222-222222222222','f3333333-3333-4333-8333-333333333333','TRF-SRC','Transfer source',true,false,now(),now()),
 ('f7777777-7777-4777-8777-777777777702','f2222222-2222-4222-8222-222222222222','f3333333-3333-4333-8333-333333333333','TRF-DST','Transfer destination',true,false,now(),now());

INSERT INTO public.products(
  id,company_id,code,name,unit,purchase_price,selling_price,is_active,created_at,updated_at
) VALUES (
 'f7777777-7777-4777-8777-777777777703',
 'f2222222-2222-4222-8222-222222222222',
 'TRF-PRODUCT','Transfer behavior test product','piece',15,25,true,now(),now()
);

INSERT INTO public.product_batches(
  id,company_id,product_id,batch_no,expiry_date,is_active,created_at
) VALUES
 ('f7777777-7777-4777-8777-777777777704','f2222222-2222-4222-8222-222222222222','f7777777-7777-4777-8777-777777777703','TRF-BATCH-EARLY','2027-01-01',true,now()-interval '2 days'),
 ('f7777777-7777-4777-8777-777777777705','f2222222-2222-4222-8222-222222222222','f7777777-7777-4777-8777-777777777703','TRF-BATCH-LATE','2027-02-01',true,now()-interval '1 day');

INSERT INTO public.stock_movements(
  company_id,product_id,warehouse_id,type,quantity,unit_cost,batch_id,
  reference_type,reference_id,movement_number,notes,created_by,period_id,created_at
) VALUES
 ('f2222222-2222-4222-8222-222222222222','f7777777-7777-4777-8777-777777777703','f7777777-7777-4777-8777-777777777701','initial_balance',5,10,'f7777777-7777-4777-8777-777777777704','test_fixture','f7777777-7777-4777-8777-777777777704','MV-TRF-FIXTURE-1','Transfer fixture early batch','f1111111-1111-4111-8111-111111111111','f4444444-4444-4444-8444-444444444444',now()-interval '2 hours'),
 ('f2222222-2222-4222-8222-222222222222','f7777777-7777-4777-8777-777777777703','f7777777-7777-4777-8777-777777777701','initial_balance',5,20,'f7777777-7777-4777-8777-777777777705','test_fixture','f7777777-7777-4777-8777-777777777705','MV-TRF-FIXTURE-2','Transfer fixture late batch','f1111111-1111-4111-8111-111111111111','f4444444-4444-4444-8444-444444444444',now()-interval '1 hour');

DO $assert$
BEGIN
 IF (SELECT count(*) FROM public.product_uoms
     WHERE company_id='f2222222-2222-4222-8222-222222222222'
       AND product_id='f7777777-7777-4777-8777-777777777703'
       AND is_base=true) <> 1
    OR (SELECT name FROM public.product_uoms
        WHERE company_id='f2222222-2222-4222-8222-222222222222'
          AND product_id='f7777777-7777-4777-8777-777777777703'
          AND is_base=true) <> 'piece' THEN
  RAISE EXCEPTION 'PRODUCT_UOM_BASE_TRIGGER_FAILED: a new product must receive exactly one correctly named base UoM';
 END IF;
 IF (SELECT quantity FROM public.product_stock WHERE company_id='f2222222-2222-4222-8222-222222222222' AND product_id='f7777777-7777-4777-8777-777777777703' AND warehouse_id='f7777777-7777-4777-8777-777777777701')<>10
 OR (SELECT quantity FROM public.item_warehouse_stock WHERE product_id='f7777777-7777-4777-8777-777777777703' AND warehouse_id='f7777777-7777-4777-8777-777777777701')<>10
 OR (SELECT quantity FROM public.branch_inventory WHERE branch_id='f3333333-3333-4333-8333-333333333333' AND product_id='f7777777-7777-4777-8777-777777777703' AND warehouse_id='f7777777-7777-4777-8777-777777777701')<>10 THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_FIXTURE_FAILED: initial stock caches are not 10';
 END IF;
 IF (SELECT count(*) FROM public.stock_movement_batch_allocations WHERE stock_movement_id IN (
   SELECT id FROM public.stock_movements WHERE movement_number IN ('MV-TRF-FIXTURE-1','MV-TRF-FIXTURE-2')
 ) AND direction='in' AND batch_id IS NOT NULL)<>2 THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_FIXTURE_FAILED: source batches were not allocated';
 END IF;
END
$assert$;
COMMIT;
