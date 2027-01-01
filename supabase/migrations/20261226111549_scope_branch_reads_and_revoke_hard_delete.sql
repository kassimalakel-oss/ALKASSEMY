-- Enforce branch-level visibility and prevent hard deletion through PostgREST.
-- Company-wide branch management remains explicit through branches.view/manage_company.
DROP POLICY IF EXISTS rbac_company_members_read_branches ON public.company_branches;
CREATE POLICY rbac_company_members_read_accessible_branches
ON public.company_branches FOR SELECT TO authenticated
USING (
  private.is_platform_admin()
  OR private.is_company_admin(company_id)
  OR private.has_company_permission(company_id,'settings','manage_company')
  OR private.has_company_permission(company_id,'branches','view')
  OR private.can_access_branch(company_id,id)
);

DROP POLICY IF EXISTS rbac_company_admin_update_branches ON public.company_branches;
CREATE POLICY rbac_company_admin_update_branches
ON public.company_branches FOR UPDATE TO authenticated
USING (
  private.is_company_admin(company_id)
  OR private.has_company_permission(company_id,'settings','manage_company')
  OR (
    private.has_company_permission(company_id,'branches','update')
    AND private.can_access_branch(company_id,id)
  )
)
WITH CHECK (
  private.is_company_admin(company_id)
  OR private.has_company_permission(company_id,'settings','manage_company')
  OR (
    private.has_company_permission(company_id,'branches','update')
    AND private.can_access_branch(company_id,id)
  )
);

DROP POLICY IF EXISTS rbac_company_admin_delete_branches ON public.company_branches;
REVOKE DELETE ON TABLE public.company_branches FROM PUBLIC, anon, authenticated;
