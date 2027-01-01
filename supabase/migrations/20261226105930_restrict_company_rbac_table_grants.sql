-- Least-privilege table grants for the company/RBAC boundary.
-- Writes are routed through scoped RPCs except company profile and branch CRUD.
REVOKE ALL PRIVILEGES ON TABLE
  public.companies,
  public.company_branches,
  public.user_profiles,
  public.user_branches,
  public.roles,
  public.role_permissions,
  public.permissions
FROM PUBLIC,anon,authenticated;

GRANT SELECT,UPDATE ON TABLE public.companies TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON TABLE public.company_branches TO authenticated;
GRANT SELECT,UPDATE ON TABLE public.user_profiles TO authenticated;
GRANT SELECT ON TABLE
  public.user_branches,
  public.roles,
  public.role_permissions,
  public.permissions
TO authenticated;
