-- Make all exposed public views honor the querying user's grants and base-table RLS.
DO $$ DECLARE v record; BEGIN
 FOR v IN SELECT c.relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind='v'
 LOOP
   EXECUTE format('ALTER VIEW public.%I SET (security_invoker = true)',v.relname);
   EXECUTE format('REVOKE ALL PRIVILEGES ON TABLE public.%I FROM anon',v.relname);
 END LOOP;
END $$;
