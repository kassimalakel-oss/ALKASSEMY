-- The opening-stock screen emits the legacy initial_balance movement type.
-- Register it in the canonical direction map without rewriting historical rows.
INSERT INTO public.movement_type_direction(type,direction)
SELECT 'initial_balance','in'
WHERE NOT EXISTS (
  SELECT 1 FROM public.movement_type_direction
  WHERE type='initial_balance'
);

DO $guard$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.movement_type_direction
    WHERE type='initial_balance' AND direction IS DISTINCT FROM 'in'
  ) THEN
    RAISE EXCEPTION 'initial_balance movement must have canonical inbound direction';
  END IF;
END
$guard$;
