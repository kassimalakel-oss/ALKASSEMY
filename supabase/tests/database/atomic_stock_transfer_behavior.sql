-- Behavioral tests for atomic transfer, exact batch/cost carry-over, replay,
-- insufficient-stock rollback, and rollback when the destination insert fails.
-- Runs only against the disposable PostgreSQL service. Every test mutation rolls back.
BEGIN;
DO $test$
DECLARE
 v_actor uuid:='f1111111-1111-4111-8111-111111111111';
 v_company uuid:='f2222222-2222-4222-8222-222222222222';
 v_product uuid:='f7777777-7777-4777-8777-777777777703';
 v_source uuid:='f7777777-7777-4777-8777-777777777701';
 v_destination uuid:='f7777777-7777-4777-8777-777777777702';
 v_period uuid:='f4444444-4444-4444-8444-444444444444';
 v_operation uuid:='f8888888-8888-4888-8888-888888888801';
 v_short_operation uuid:='f8888888-8888-4888-8888-888888888802';
 v_destination_failure_operation uuid:='f8888888-8888-4888-8888-888888888803';
 v_payload jsonb;
 v_result jsonb;
 v_transfer_id uuid;
 v_out_id uuid;
 v_in_id uuid;
 v_count_before integer;
 v_count_after integer;
 v_source_qty numeric;
 v_destination_qty numeric;
 v_product_qty numeric;
 v_alloc_qty numeric;
 v_alloc_value numeric;
 v_cost numeric;
 v_expected_failure boolean;
 v_error text;
BEGIN
 PERFORM set_config('request.jwt.claim.sub',v_actor::text,true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',v_actor::text,'role','authenticated')::text,true);
 v_payload:=jsonb_build_object(
  'company_id',v_company,'product_id',v_product,
  'from_warehouse_id',v_source,'to_warehouse_id',v_destination,
  'quantity',7,'period_id',v_period,'notes','behavior test'
 );

 -- 1. Successful transfer must move exact FEFO batch layers and their costs.
 v_result:=public.sync_stock_transfer_v1(v_operation,v_payload);
 IF COALESCE((v_result->>'success')::boolean,false) IS NOT TRUE
    OR COALESCE((v_result->>'duplicate')::boolean,false) IS TRUE THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: first transfer was not successful: %',v_result;
 END IF;
 v_transfer_id:=(v_result->>'transfer_id')::uuid;
 v_out_id:=(v_result->>'from_movement_id')::uuid;
 v_in_id:=(v_result->>'to_movement_id')::uuid;

 SELECT COALESCE(sum(quantity),0),COALESCE(sum(quantity*unit_cost),0),count(*)
 INTO v_alloc_qty,v_alloc_value,v_count_after
 FROM public.stock_movement_batch_allocations
 WHERE stock_movement_id=v_out_id AND direction='out' AND batch_id IS NOT NULL;
 IF abs(v_alloc_qty-7)>0.000001 OR abs(v_alloc_value-90)>0.000001 OR v_count_after<>2 THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: outbound FEFO allocation/cost mismatch qty %, value %, rows %',v_alloc_qty,v_alloc_value,v_count_after;
 END IF;

 IF NOT EXISTS(SELECT 1 FROM public.stock_movement_batch_allocations WHERE stock_movement_id=v_out_id AND direction='out' AND batch_id='f7777777-7777-4777-8777-777777777704' AND quantity=5 AND unit_cost=10)
 OR NOT EXISTS(SELECT 1 FROM public.stock_movement_batch_allocations WHERE stock_movement_id=v_out_id AND direction='out' AND batch_id='f7777777-7777-4777-8777-777777777705' AND quantity=2 AND unit_cost=20) THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: outbound batches were not allocated FEFO';
 END IF;

 IF EXISTS(
  (SELECT batch_id,quantity,unit_cost FROM public.stock_movement_batch_allocations WHERE stock_movement_id=v_out_id AND direction='out'
   EXCEPT
   SELECT batch_id,quantity,unit_cost FROM public.stock_movement_batch_allocations WHERE stock_movement_id=v_in_id AND direction='in')
  UNION ALL
  (SELECT batch_id,quantity,unit_cost FROM public.stock_movement_batch_allocations WHERE stock_movement_id=v_in_id AND direction='in'
   EXCEPT
   SELECT batch_id,quantity,unit_cost FROM public.stock_movement_batch_allocations WHERE stock_movement_id=v_out_id AND direction='out')
 ) THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: destination did not receive exact source batch/cost composition';
 END IF;
 IF EXISTS(SELECT 1 FROM public.stock_movement_batch_allocations WHERE stock_movement_id=v_in_id AND direction='in' AND batch_id IS NOT NULL AND allocation_method<>'transfer') THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: destination batch provenance is not transfer';
 END IF;

 SELECT unit_cost INTO v_cost FROM public.stock_movements WHERE id=v_out_id;
 IF abs(v_cost-(90.0/7.0))>0.000001
    OR abs((SELECT unit_cost FROM public.stock_movements WHERE id=v_in_id)-(90.0/7.0))>0.000001
    OR abs((v_result->>'transfer_value')::numeric-90)>0.01 THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: movement valuation does not match allocated historical batch cost';
 END IF;

 SELECT quantity INTO v_source_qty FROM public.product_stock WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_source;
 SELECT quantity INTO v_destination_qty FROM public.product_stock WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_destination;
 SELECT quantity INTO v_product_qty FROM public.products WHERE id=v_product;
 IF abs(v_source_qty-3)>0.000001 OR abs(v_destination_qty-7)>0.000001 OR abs(v_product_qty-10)>0.000001 THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: stock caches incorrect source %, destination %, product %',v_source_qty,v_destination_qty,v_product_qty;
 END IF;

 -- 2. Same operation ID + identical payload returns cached result without new rows.
 SELECT count(*) INTO v_count_before FROM public.stock_movements WHERE reference_type='transfer' AND reference_id=v_transfer_id;
 v_result:=public.sync_stock_transfer_v1(v_operation,v_payload);
 IF COALESCE((v_result->>'duplicate')::boolean,false) IS NOT TRUE
    OR v_result->>'transfer_id'<>v_transfer_id::text THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: replay did not return cached result: %',v_result;
 END IF;
 SELECT count(*) INTO v_count_after FROM public.stock_movements WHERE reference_type='transfer' AND reference_id=v_transfer_id;
 IF v_count_after<>v_count_before OR (SELECT count(*) FROM public.stock_transfers WHERE operation_id=v_operation)<>1 THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: replay duplicated transfer or movements';
 END IF;
 BEGIN
  PERFORM public.sync_stock_transfer_v1(v_operation,jsonb_set(v_payload,'{quantity}','6'::jsonb,true));
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: operation ID accepted a changed payload';
 EXCEPTION WHEN SQLSTATE '40001' THEN NULL;
 END;

 -- 3. Insufficient stock must roll back the inbox, header, and both movements.
 SELECT count(*) INTO v_count_before FROM public.stock_movements;
 v_expected_failure:=false;
 BEGIN
  PERFORM public.sync_stock_transfer_v1(v_short_operation,jsonb_set(v_payload,'{quantity}','100'::jsonb,true));
 EXCEPTION WHEN SQLSTATE 'P0001' THEN
  GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
  v_expected_failure:=v_error LIKE 'INSUFFICIENT_STOCK:%';
 END;
 IF NOT v_expected_failure THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: expected insufficient-stock rejection, got %',v_error;
 END IF;
 IF EXISTS(SELECT 1 FROM public.offline_operation_inbox WHERE operation_id=v_short_operation)
 OR EXISTS(SELECT 1 FROM public.stock_transfers WHERE operation_id=v_short_operation)
 OR (SELECT count(*) FROM public.stock_movements)<>v_count_before THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: insufficient-stock attempt left partial rows';
 END IF;

 -- 4. Force failure on the destination half. The already-created source half,
 -- its allocations and all stock cache changes must roll back with the RPC.
 CREATE OR REPLACE FUNCTION public.test_fail_transfer_destination_v1()
 RETURNS trigger LANGUAGE plpgsql AS $fn$
 BEGIN
  IF NEW.type='transfer_in' AND NEW.reference_type='transfer' THEN
   RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='TEST_DESTINATION_INSERT_FAILURE';
  END IF;
  RETURN NEW;
 END
 $fn$;
 CREATE TRIGGER zz_test_fail_transfer_destination
 BEFORE INSERT ON public.stock_movements
 FOR EACH ROW EXECUTE FUNCTION public.test_fail_transfer_destination_v1();

 SELECT count(*) INTO v_count_before FROM public.stock_movements;
 v_expected_failure:=false;
 BEGIN
  PERFORM public.sync_stock_transfer_v1(v_destination_failure_operation,jsonb_set(v_payload,'{quantity}','1'::jsonb,true));
 EXCEPTION WHEN SQLSTATE 'P0001' THEN
  GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
  v_expected_failure:=v_error='TEST_DESTINATION_INSERT_FAILURE';
 END;
 IF NOT v_expected_failure THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: expected injected destination failure, got %',v_error;
 END IF;
 DROP TRIGGER zz_test_fail_transfer_destination ON public.stock_movements;
 DROP FUNCTION public.test_fail_transfer_destination_v1();

 SELECT count(*) INTO v_count_after FROM public.stock_movements;
 SELECT quantity INTO v_source_qty FROM public.product_stock WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_source;
 SELECT quantity INTO v_destination_qty FROM public.product_stock WHERE company_id=v_company AND product_id=v_product AND warehouse_id=v_destination;
 IF v_count_after<>v_count_before
 OR EXISTS(SELECT 1 FROM public.offline_operation_inbox WHERE operation_id=v_destination_failure_operation)
 OR EXISTS(SELECT 1 FROM public.stock_transfers WHERE operation_id=v_destination_failure_operation)
 OR abs(v_source_qty-3)>0.000001 OR abs(v_destination_qty-7)>0.000001 THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_BEHAVIOR_FAILED: destination failure did not roll back the source movement and caches';
 END IF;
END
$test$;
ROLLBACK;
SELECT 'atomic stock transfer success, batch cost, replay and rollback behavior: PASS' AS result;
