DROP POLICY IF EXISTS parties_select_scoped ON public.parties;
CREATE POLICY parties_select_scoped ON public.parties FOR SELECT TO authenticated USING (
 private.has_company_permission(company_id,'parties','view')
 OR (lower(party_type) IN ('customer','client','all') AND private.has_company_permission(company_id,'customers','view'))
 OR (lower(party_type) IN ('supplier','vendor','all') AND private.has_company_permission(company_id,'suppliers','view'))
 OR (lower(party_type) IN ('employee','staff') AND private.has_company_permission(company_id,'employees','view'))
);
DROP POLICY IF EXISTS parties_insert_scoped ON public.parties;
CREATE POLICY parties_insert_scoped ON public.parties FOR INSERT TO authenticated WITH CHECK (
 private.has_company_permission(company_id,'parties','manage')
 OR (lower(party_type) IN ('customer','client','all') AND private.has_company_permission(company_id,'customers','create'))
 OR (lower(party_type) IN ('supplier','vendor','all') AND private.has_company_permission(company_id,'suppliers','create'))
 OR (lower(party_type) IN ('employee','staff') AND private.has_company_permission(company_id,'employees','create'))
);
DROP POLICY IF EXISTS parties_update_scoped ON public.parties;
CREATE POLICY parties_update_scoped ON public.parties FOR UPDATE TO authenticated
USING (
 private.has_company_permission(company_id,'parties','manage')
 OR (lower(party_type) IN ('customer','client','all') AND private.has_company_permission(company_id,'customers','update'))
 OR (lower(party_type) IN ('supplier','vendor','all') AND private.has_company_permission(company_id,'suppliers','update'))
 OR (lower(party_type) IN ('employee','staff') AND private.has_company_permission(company_id,'employees','update'))
)
WITH CHECK (
 private.has_company_permission(company_id,'parties','manage')
 OR (lower(party_type) IN ('customer','client','all') AND private.has_company_permission(company_id,'customers','update'))
 OR (lower(party_type) IN ('supplier','vendor','all') AND private.has_company_permission(company_id,'suppliers','update'))
 OR (lower(party_type) IN ('employee','staff') AND private.has_company_permission(company_id,'employees','update'))
);
DROP POLICY IF EXISTS parties_delete_scoped ON public.parties;
CREATE POLICY parties_delete_scoped ON public.parties FOR DELETE TO authenticated USING (
 private.has_company_permission(company_id,'parties','manage')
 OR (lower(party_type) IN ('customer','client','all') AND private.has_company_permission(company_id,'customers','delete'))
 OR (lower(party_type) IN ('supplier','vendor','all') AND private.has_company_permission(company_id,'suppliers','delete'))
 OR (lower(party_type) IN ('employee','staff') AND private.has_company_permission(company_id,'employees','delete'))
);
DROP POLICY IF EXISTS company_subscriptions_select_scoped ON public.company_subscriptions;
CREATE POLICY company_subscriptions_select_scoped ON public.company_subscriptions FOR SELECT TO authenticated USING (
 private.has_company_permission(company_id,'subscriptions','view')
 OR private.has_company_permission(company_id,'subscriptions','upgrade')
 OR private.has_company_permission(company_id,'subscriptions','manage')
);
