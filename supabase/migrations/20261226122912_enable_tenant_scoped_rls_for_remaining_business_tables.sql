
-- Tenant- and branch-scoped RLS for the remaining business tables.
-- Public reference catalogs remain readable only for active rows; all tenant
-- data is protected by the authenticated user's assigned permissions.
DO $$
DECLARE
  t text;
  p record;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'cash_boxes','chart_of_accounts','company_settings','company_subscriptions',
    'cost_centers','currencies','invoices','parties','payment_vouchers',
    'payments','receipt_vouchers','subscription_plans','wallet_payments','warehouses'
  ] LOOP
    FOR p IN SELECT polname FROM pg_policy WHERE polrelid = format('public.%I',t)::regclass LOOP
      EXECUTE format('DROP POLICY %I ON public.%I',p.polname,t);
    END LOOP;
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  END LOOP;
END $$;

-- Cash boxes: account visibility plus payment/voucher selection access.
CREATE POLICY cash_boxes_select_scoped ON public.cash_boxes
FOR SELECT TO authenticated
USING (
  private.has_company_permission(company_id,'accounts','view')
  OR private.has_company_permission(company_id,'payments','view')
  OR private.has_company_permission(company_id,'payments','create')
  OR private.has_company_permission(company_id,'receipt_vouchers','create')
  OR private.has_company_permission(company_id,'payment_vouchers','create')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id))
);
-- Ensure branch predicate applies to every allowed permission path.
DROP POLICY cash_boxes_select_scoped ON public.cash_boxes;
CREATE POLICY cash_boxes_select_scoped ON public.cash_boxes
FOR SELECT TO authenticated
USING (
  (private.has_company_permission(company_id,'accounts','view')
   OR private.has_company_permission(company_id,'payments','view')
   OR private.has_company_permission(company_id,'payments','create')
   OR private.has_company_permission(company_id,'receipt_vouchers','create')
   OR private.has_company_permission(company_id,'payment_vouchers','create'))
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id))
);
CREATE POLICY cash_boxes_insert_scoped ON public.cash_boxes
FOR INSERT TO authenticated
WITH CHECK (
  private.has_company_permission(company_id,'accounts','create')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id))
);
CREATE POLICY cash_boxes_update_scoped ON public.cash_boxes
FOR UPDATE TO authenticated
USING (private.has_company_permission(company_id,'accounts','update')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)))
WITH CHECK (private.has_company_permission(company_id,'accounts','update')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY cash_boxes_delete_scoped ON public.cash_boxes
FOR DELETE TO authenticated
USING (private.has_company_permission(company_id,'accounts','delete')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));

-- Chart of accounts.
CREATE POLICY chart_of_accounts_select_scoped ON public.chart_of_accounts
FOR SELECT TO authenticated USING (private.has_company_permission(company_id,'accounts','view'));
CREATE POLICY chart_of_accounts_insert_scoped ON public.chart_of_accounts
FOR INSERT TO authenticated WITH CHECK (private.has_company_permission(company_id,'accounts','create'));
CREATE POLICY chart_of_accounts_update_scoped ON public.chart_of_accounts
FOR UPDATE TO authenticated
USING (private.has_company_permission(company_id,'accounts','update'))
WITH CHECK (private.has_company_permission(company_id,'accounts','update'));
CREATE POLICY chart_of_accounts_delete_scoped ON public.chart_of_accounts
FOR DELETE TO authenticated USING (private.has_company_permission(company_id,'accounts','delete'));

-- Company settings.
CREATE POLICY company_settings_select_scoped ON public.company_settings
FOR SELECT TO authenticated USING (private.has_company_permission(company_id,'settings','view'));
CREATE POLICY company_settings_insert_scoped ON public.company_settings
FOR INSERT TO authenticated WITH CHECK (
  private.has_company_permission(company_id,'settings','manage_company')
  OR private.has_company_permission(company_id,'settings','update')
);
CREATE POLICY company_settings_update_scoped ON public.company_settings
FOR UPDATE TO authenticated
USING (private.has_company_permission(company_id,'settings','manage_company')
  OR private.has_company_permission(company_id,'settings','update'))
WITH CHECK (private.has_company_permission(company_id,'settings','manage_company')
  OR private.has_company_permission(company_id,'settings','update'));

-- Company subscription records are tenant-scoped; billing mutations are restricted.
CREATE POLICY company_subscriptions_select_scoped ON public.company_subscriptions
FOR SELECT TO authenticated USING (private.has_company_permission(company_id,'subscriptions','view'));
CREATE POLICY company_subscriptions_insert_scoped ON public.company_subscriptions
FOR INSERT TO authenticated WITH CHECK (
  private.has_company_permission(company_id,'subscriptions','manage')
  OR private.has_company_permission(company_id,'subscriptions','upgrade'));
CREATE POLICY company_subscriptions_update_scoped ON public.company_subscriptions
FOR UPDATE TO authenticated
USING (private.has_company_permission(company_id,'subscriptions','manage')
  OR private.has_company_permission(company_id,'subscriptions','upgrade'))
WITH CHECK (private.has_company_permission(company_id,'subscriptions','manage')
  OR private.has_company_permission(company_id,'subscriptions','upgrade'));

-- Cost centers follow budget permissions and branch membership.
CREATE POLICY cost_centers_select_scoped ON public.cost_centers
FOR SELECT TO authenticated USING (
  private.has_company_permission(company_id,'budget','view')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY cost_centers_insert_scoped ON public.cost_centers
FOR INSERT TO authenticated WITH CHECK (
  private.has_company_permission(company_id,'budget','create')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY cost_centers_update_scoped ON public.cost_centers
FOR UPDATE TO authenticated
USING (private.has_company_permission(company_id,'budget','update')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)))
WITH CHECK (private.has_company_permission(company_id,'budget','update')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY cost_centers_delete_scoped ON public.cost_centers
FOR DELETE TO authenticated USING (
  private.has_company_permission(company_id,'budget','delete')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));

-- Currencies are a shared reference catalog. Only platform administrators mutate it.
CREATE POLICY currencies_read_active ON public.currencies
FOR SELECT TO anon, authenticated USING (is_active IS TRUE);
CREATE POLICY currencies_platform_manage ON public.currencies
FOR ALL TO authenticated
USING (private.is_platform_admin())
WITH CHECK (private.is_platform_admin());

-- Invoices: company and branch isolation with sales/purchase permissions.
CREATE POLICY invoices_select_scoped ON public.invoices
FOR SELECT TO authenticated USING (
  (private.has_company_permission(company_id,'sales','view')
   OR private.has_company_permission(company_id,'purchases','view')
   OR private.has_company_permission(company_id,'payments','view'))
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY invoices_insert_scoped ON public.invoices
FOR INSERT TO authenticated WITH CHECK (
  (private.has_company_permission(company_id,'sales','create')
   OR private.has_company_permission(company_id,'purchases','create'))
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY invoices_update_scoped ON public.invoices
FOR UPDATE TO authenticated
USING ((private.has_company_permission(company_id,'sales','update')
   OR private.has_company_permission(company_id,'purchases','update'))
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)))
WITH CHECK ((private.has_company_permission(company_id,'sales','update')
   OR private.has_company_permission(company_id,'purchases','update'))
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY invoices_delete_scoped ON public.invoices
FOR DELETE TO authenticated USING (
  (private.has_company_permission(company_id,'sales','delete')
   OR private.has_company_permission(company_id,'purchases','delete'))
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));

-- Parties: generic party permission, or type-matched customer/supplier permission.
CREATE POLICY parties_select_scoped ON public.parties
FOR SELECT TO authenticated USING (
  private.has_company_permission(company_id,'parties','view')
  OR (lower(party_type) IN ('customer','client') AND private.has_company_permission(company_id,'customers','view'))
  OR (lower(party_type) IN ('supplier','vendor') AND private.has_company_permission(company_id,'suppliers','view')));
CREATE POLICY parties_insert_scoped ON public.parties
FOR INSERT TO authenticated WITH CHECK (
  private.has_company_permission(company_id,'parties','manage')
  OR (lower(party_type) IN ('customer','client') AND private.has_company_permission(company_id,'customers','create'))
  OR (lower(party_type) IN ('supplier','vendor') AND private.has_company_permission(company_id,'suppliers','create')));
CREATE POLICY parties_update_scoped ON public.parties
FOR UPDATE TO authenticated
USING (
  private.has_company_permission(company_id,'parties','manage')
  OR (lower(party_type) IN ('customer','client') AND private.has_company_permission(company_id,'customers','update'))
  OR (lower(party_type) IN ('supplier','vendor') AND private.has_company_permission(company_id,'suppliers','update')))
WITH CHECK (
  private.has_company_permission(company_id,'parties','manage')
  OR (lower(party_type) IN ('customer','client') AND private.has_company_permission(company_id,'customers','update'))
  OR (lower(party_type) IN ('supplier','vendor') AND private.has_company_permission(company_id,'suppliers','update')));
CREATE POLICY parties_delete_scoped ON public.parties
FOR DELETE TO authenticated USING (
  private.has_company_permission(company_id,'parties','manage')
  OR (lower(party_type) IN ('customer','client') AND private.has_company_permission(company_id,'customers','delete'))
  OR (lower(party_type) IN ('supplier','vendor') AND private.has_company_permission(company_id,'suppliers','delete')));

-- Payment vouchers.
CREATE POLICY payment_vouchers_select_scoped ON public.payment_vouchers
FOR SELECT TO authenticated USING (
  private.has_company_permission(company_id,'payment_vouchers','view')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY payment_vouchers_insert_scoped ON public.payment_vouchers
FOR INSERT TO authenticated WITH CHECK (
  private.has_company_permission(company_id,'payment_vouchers','create')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY payment_vouchers_update_scoped ON public.payment_vouchers
FOR UPDATE TO authenticated
USING (private.has_company_permission(company_id,'payment_vouchers','edit')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)))
WITH CHECK (private.has_company_permission(company_id,'payment_vouchers','edit')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY payment_vouchers_delete_scoped ON public.payment_vouchers
FOR DELETE TO authenticated USING (
  private.has_company_permission(company_id,'payment_vouchers','delete')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));

-- Receipt vouchers.
CREATE POLICY receipt_vouchers_select_scoped ON public.receipt_vouchers
FOR SELECT TO authenticated USING (
  private.has_company_permission(company_id,'receipt_vouchers','view')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY receipt_vouchers_insert_scoped ON public.receipt_vouchers
FOR INSERT TO authenticated WITH CHECK (
  private.has_company_permission(company_id,'receipt_vouchers','create')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY receipt_vouchers_update_scoped ON public.receipt_vouchers
FOR UPDATE TO authenticated
USING (private.has_company_permission(company_id,'receipt_vouchers','edit')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)))
WITH CHECK (private.has_company_permission(company_id,'receipt_vouchers','edit')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY receipt_vouchers_delete_scoped ON public.receipt_vouchers
FOR DELETE TO authenticated USING (
  private.has_company_permission(company_id,'receipt_vouchers','delete')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));

-- Payments are tenant/branch scoped. No generic PUBLIC or anon policy.
CREATE POLICY payments_select_scoped ON public.payments
FOR SELECT TO authenticated USING (
  private.has_company_permission(company_id,'payments','view')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY payments_insert_scoped ON public.payments
FOR INSERT TO authenticated WITH CHECK (
  private.has_company_permission(company_id,'payments','create')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY payments_update_scoped ON public.payments
FOR UPDATE TO authenticated
USING (private.has_company_permission(company_id,'payments','edit')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)))
WITH CHECK (private.has_company_permission(company_id,'payments','edit')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY payments_delete_scoped ON public.payments
FOR DELETE TO authenticated USING (
  private.has_company_permission(company_id,'payments','delete')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));

-- Subscription plans are a public active catalog; mutations are platform-only.
CREATE POLICY subscription_plans_read_active ON public.subscription_plans
FOR SELECT TO anon, authenticated USING (is_active IS TRUE);
CREATE POLICY subscription_plans_platform_manage ON public.subscription_plans
FOR ALL TO authenticated
USING (private.is_platform_admin())
WITH CHECK (private.is_platform_admin());

-- Wallet payment submissions are self-owned and company-scoped. Approval is platform-only.
CREATE POLICY wallet_payments_select_scoped ON public.wallet_payments
FOR SELECT TO authenticated USING (
  private.has_company_permission(company_id,'subscriptions','view')
  OR (user_id = (SELECT auth.uid())
      AND private.has_company_permission(company_id,'subscriptions','upgrade')));
CREATE POLICY wallet_payments_insert_self ON public.wallet_payments
FOR INSERT TO authenticated WITH CHECK (
  user_id = (SELECT auth.uid())
  AND private.has_company_permission(company_id,'subscriptions','upgrade')
  AND EXISTS (SELECT 1 FROM public.company_subscriptions cs
              WHERE cs.id = subscription_id AND cs.company_id = wallet_payments.company_id));
CREATE POLICY wallet_payments_platform_update ON public.wallet_payments
FOR UPDATE TO authenticated
USING (private.is_platform_admin())
WITH CHECK (private.is_platform_admin());

-- Warehouses follow inventory permissions and branch access.
CREATE POLICY warehouses_select_scoped ON public.warehouses
FOR SELECT TO authenticated USING (
  private.has_company_permission(company_id,'warehouses','view')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY warehouses_insert_scoped ON public.warehouses
FOR INSERT TO authenticated WITH CHECK (
  private.has_company_permission(company_id,'warehouses','create')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY warehouses_update_scoped ON public.warehouses
FOR UPDATE TO authenticated
USING (private.has_company_permission(company_id,'warehouses','update')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)))
WITH CHECK (private.has_company_permission(company_id,'warehouses','update')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));
CREATE POLICY warehouses_delete_scoped ON public.warehouses
FOR DELETE TO authenticated USING (
  private.has_company_permission(company_id,'warehouses','delete')
  AND (branch_id IS NULL OR private.can_access_branch(company_id,branch_id)));

-- Explicitly remove direct wallet-payment hard-delete and subscription hard-delete.
REVOKE DELETE ON public.wallet_payments, public.company_subscriptions FROM anon, authenticated;
