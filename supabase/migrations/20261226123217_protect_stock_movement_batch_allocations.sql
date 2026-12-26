ALTER TABLE public.stock_movement_batch_allocations ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS stock_movement_batch_allocations_select_scoped ON public.stock_movement_batch_allocations;
CREATE POLICY stock_movement_batch_allocations_select_scoped ON public.stock_movement_batch_allocations FOR SELECT TO authenticated USING (private.has_company_permission(company_id,'stock_movements','view'));
REVOKE ALL PRIVILEGES ON TABLE public.stock_movement_batch_allocations FROM anon;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER ON TABLE public.stock_movement_batch_allocations FROM authenticated;
GRANT SELECT ON TABLE public.stock_movement_batch_allocations TO authenticated;
