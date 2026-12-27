DO $verify$
DECLARE v_source numeric; v_destination numeric; v_transfer_count integer; v_movement_count integer; v_inbox_count integer;
BEGIN
 SELECT quantity INTO v_source FROM public.product_stock
 WHERE company_id='f2222222-2222-4222-8222-222222222222'
 AND product_id='f7777777-7777-4777-8777-777777777703'
 AND warehouse_id='f7777777-7777-4777-8777-777777777701';
 SELECT quantity INTO v_destination FROM public.product_stock
 WHERE company_id='f2222222-2222-4222-8222-222222222222'
 AND product_id='f7777777-7777-4777-8777-777777777703'
 AND warehouse_id='f7777777-7777-4777-8777-777777777702';
 SELECT count(*) INTO v_transfer_count FROM public.stock_transfers
 WHERE operation_id='f8888888-8888-4888-8888-888888888813';
 SELECT count(*) INTO v_movement_count FROM public.stock_movements
 WHERE reference_type='transfer' AND reference_id IN (
  SELECT id FROM public.stock_transfers
  WHERE operation_id='f8888888-8888-4888-8888-888888888813'
 );
 SELECT count(*) INTO v_inbox_count FROM public.offline_operation_inbox
 WHERE operation_id='f8888888-8888-4888-8888-888888888813'
 AND status='completed';
 IF abs(v_source-2)>0.000001 OR abs(v_destination-8)>0.000001
    OR v_transfer_count<>1 OR v_movement_count<>2 OR v_inbox_count<>1 THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_SAME_ID_RACE_FAILED: source %, destination %, headers %, movements %, completed inbox %',
   v_source,v_destination,v_transfer_count,v_movement_count,v_inbox_count;
 END IF;
 IF (SELECT count(*) FROM public.stock_movement_batch_allocations a
     JOIN public.stock_movements m ON m.id=a.stock_movement_id
     WHERE m.reference_type='transfer' AND m.type='transfer_out'
       AND m.reference_id IN (SELECT id FROM public.stock_transfers WHERE operation_id='f8888888-8888-4888-8888-888888888813')
       AND a.direction='out')=0
 OR (SELECT count(*) FROM public.stock_movement_batch_allocations a
     JOIN public.stock_movements m ON m.id=a.stock_movement_id
     WHERE m.reference_type='transfer' AND m.type='transfer_in'
       AND m.reference_id IN (SELECT id FROM public.stock_transfers WHERE operation_id='f8888888-8888-4888-8888-888888888813')
       AND a.direction='in')=0 THEN
  RAISE EXCEPTION 'STOCK_TRANSFER_SAME_ID_RACE_FAILED: winning transfer is missing batch allocations';
 END IF;
END
$verify$;
DROP TRIGGER IF EXISTS zz_test_pause_stock_transfer_out ON public.stock_movements;
DROP FUNCTION IF EXISTS public.test_pause_stock_transfer_out_v1();
SELECT 'atomic stock transfer same-operation concurrent replay: PASS' AS result;
