-- Fix POS session close when a session was opened without a cash box.
-- Such sessions use the company's configured base currency (rate 1).
-- A configured cash box with a missing currency remains an explicit error.
DO $migration$
DECLARE
  v_definition text;
  v_old text := $old$
  IF v_base_currency IS NULL OR btrim(v_base_currency) = '' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Company base currency is not configured';
  END IF;
  IF v_cash_currency=v_base_currency AND abs(v_rate-1)>0.000001 THEN
$old$;
  v_new text := $new$
  IF v_base_currency IS NULL OR btrim(v_base_currency) = '' THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='Company base currency is not configured';
  END IF;

  -- Sessions opened without an assigned cash box are denominated in the
  -- company's configured base currency. Do not pass NULL into currency rounding.
  IF v_cash_box IS NULL THEN
    v_cash_currency := v_base_currency;
    v_rate := 1;
  ELSIF v_cash_currency IS NULL OR btrim(v_cash_currency) = '' THEN
    RAISE EXCEPTION USING ERRCODE='22023',
      MESSAGE='عملة صندوق جلسة POS غير مهيأة';
  END IF;

  IF v_cash_currency=v_base_currency AND abs(v_rate-1)>0.000001 THEN
$new$;
BEGIN
  SELECT pg_get_functiondef(
    'public.close_pos_session_v1(uuid,numeric,uuid,text)'::regprocedure
  ) INTO v_definition;

  IF position(v_new IN v_definition) > 0 THEN
    RETURN;
  END IF;

  IF position(v_old IN v_definition) = 0 THEN
    RAISE EXCEPTION
      'Expected close_pos_session_v1 currency validation block was not found; refusing unsafe patch';
  END IF;

  v_definition := replace(v_definition, v_old, v_new);
  EXECUTE v_definition;
END;
$migration$;
