-- Reapply the cancellation RPC ACL after schema-only CI restores.
-- pg_dump --no-privileges intentionally omits stored ACLs, and PostgreSQL
-- grants EXECUTE on newly created functions to PUBLIC by default.
REVOKE ALL ON FUNCTION public.cancel_sales_invoice_v1(uuid, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_sales_invoice_v1(uuid, text)
  TO authenticated;
