-- Enable RLS only after scoped company policies passed authenticated
-- tenant-isolation checks in a rollback-only transaction.
ALTER TABLE public.companies ENABLE ROW LEVEL SECURITY;
