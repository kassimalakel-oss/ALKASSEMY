-- Reconcile production function permissions and audit trigger metadata with a forward migration.
-- The historical Zakat migration granted authenticated access; production is service_role-only.
REVOKE ALL ON FUNCTION public.create_company_zakat_calculation(jsonb, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_company_zakat_calculation(jsonb, jsonb) TO service_role;

-- Preserve the current production audit-trigger comment, which is newer than the original migration text.
COMMENT ON FUNCTION public.audit_log_trigger() IS
'Captures row changes, authenticated actor, device/operation context, and request IP/user-agent when exposed by PostgREST headers.';
