DO $test$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='payments' AND column_name='date')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='payments' AND column_name='payment_date') THEN
    RAISE EXCEPTION 'payments date compatibility columns are missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_sync_flutter_payment_date_columns' AND tgrelid='public.payments'::regclass AND NOT tgisinternal) THEN
    RAISE EXCEPTION 'payments date compatibility trigger is missing';
  END IF;
END;
$test$;
