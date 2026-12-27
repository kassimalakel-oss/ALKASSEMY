-- Register the legacy generic inbound movement and opening-stock movement
-- types in the canonical direction map. Existing historical rows are untouched.
INSERT INTO public.movement_type_direction(type,direction)
SELECT types.type,'in'
FROM (VALUES ('in'),('initial_balance')) AS types(type)
WHERE NOT EXISTS (
  SELECT 1 FROM public.movement_type_direction current_direction
  WHERE current_direction.type=types.type
);

DO $guard$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.movement_type_direction
    WHERE type IN ('in','initial_balance') AND direction IS DISTINCT FROM 'in'
  ) THEN
    RAISE EXCEPTION 'Legacy inbound movement direction conflicts with canonical inbound mapping';
  END IF;
END
$guard$;
