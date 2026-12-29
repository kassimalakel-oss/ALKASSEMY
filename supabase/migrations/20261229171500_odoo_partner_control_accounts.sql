-- Odoo-style partner accounting defaults.
-- New customer/vendor roles use shared company control accounts and keep
-- partner identity on journal_details.party_id / party_type. Existing explicit
-- per-partner account links are preserved as overrides; no historical rows,
-- journal lines, balances, or RLS policies are changed.

CREATE OR REPLACE FUNCTION private.assign_party_control_accounts()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO pg_catalog, public, private, pg_temp
AS $function$
DECLARE
  v_roles text[] := COALESCE(NEW.roles, ARRAY[]::text[]);
  v_account_id uuid;
BEGIN
  IF NEW.company_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '22004',
      MESSAGE = 'Party company_id is required before assigning accounting defaults';
  END IF;

  IF (NEW.party_type = 'customer' OR 'customer' = ANY(v_roles))
     AND NEW.customer_account_id IS NULL THEN
    SELECT coa.id INTO v_account_id
    FROM public.chart_of_accounts coa
    WHERE coa.company_id = NEW.company_id
      AND coa.code = '1300'
      AND coa.type = 'asset'
      AND COALESCE(coa.is_active, true)
      AND COALESCE(coa.is_postable, true)
    ORDER BY coa.created_at NULLS FIRST, coa.id
    LIMIT 1;

    IF v_account_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = '23514',
        MESSAGE = 'Customer receivable control account 1300 is missing or not postable for this company';
    END IF;
    NEW.customer_account_id := v_account_id;
  END IF;

  IF (NEW.party_type = 'supplier' OR 'supplier' = ANY(v_roles))
     AND NEW.supplier_account_id IS NULL THEN
    SELECT coa.id INTO v_account_id
    FROM public.chart_of_accounts coa
    WHERE coa.company_id = NEW.company_id
      AND coa.code = '2100'
      AND coa.type = 'liability'
      AND COALESCE(coa.is_active, true)
      AND COALESCE(coa.is_postable, true)
    ORDER BY coa.created_at NULLS FIRST, coa.id
    LIMIT 1;

    IF v_account_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = '23514',
        MESSAGE = 'Supplier payable control account 2100 is missing or not postable for this company';
    END IF;
    NEW.supplier_account_id := v_account_id;
  END IF;

  -- Employee role intentionally does not create a customer/vendor account.
  -- Never clear an existing explicit partner-level account override.
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_assign_party_control_accounts ON public.parties;

CREATE TRIGGER trg_assign_party_control_accounts
BEFORE INSERT OR UPDATE OF
  company_id, party_type, roles, customer_account_id, supplier_account_id
ON public.parties
FOR EACH ROW
EXECUTE FUNCTION private.assign_party_control_accounts();

COMMENT ON FUNCTION private.assign_party_control_accounts() IS
  'Assigns shared company receivable/payable control accounts to new or newly-role-enabled partners; preserves explicit account overrides and historical postings.';
