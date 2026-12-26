INSERT INTO public.movement_type_direction(type,direction)
SELECT 'in','in'
WHERE NOT EXISTS(
 SELECT 1 FROM public.movement_type_direction WHERE type='in'
);
