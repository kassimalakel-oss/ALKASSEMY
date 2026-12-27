BEGIN;

INSERT INTO public.movement_type_direction(type,direction)
SELECT expected.type,expected.direction
FROM (VALUES ('transfer_out','out'),('transfer_in','in')) AS expected(type,direction)
WHERE NOT EXISTS (
  SELECT 1 FROM public.movement_type_direction existing
  WHERE existing.type=expected.type
);

DO $guard$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM public.movement_type_direction actual
    JOIN (VALUES ('transfer_out','out'),('transfer_in','in')) AS expected(type,direction)
      ON expected.type=actual.type
    WHERE actual.direction IS DISTINCT FROM expected.direction
  ) THEN
    RAISE EXCEPTION 'Stock transfer movement direction conflicts with canonical direction map';
  END IF;
END
$guard$;

COMMIT;
