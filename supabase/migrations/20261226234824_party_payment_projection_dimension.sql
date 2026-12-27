-- Keep invoice-payment projection party_id tied to its source document.
CREATE OR REPLACE FUNCTION private.enforce_payment_party_dimension()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','private','pg_temp'
AS $function$
DECLARE
  v_company_id uuid;
  v_party_id uuid;
  v_legacy_id uuid;
BEGIN
  IF NEW.invoice_id IS NOT NULL AND NEW.purchase_id IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا يمكن ربط الدفعة بفاتورة بيع وشراء معاً';
  END IF;
  IF NEW.invoice_id IS NOT NULL THEN
    SELECT si.company_id,si.party_id,si.customer_id
      INTO v_company_id,v_party_id,v_legacy_id
    FROM public.sales_invoices si WHERE si.id=NEW.invoice_id;
    IF NOT FOUND OR v_company_id IS DISTINCT FROM NEW.company_id THEN
      RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='فاتورة البيع المرتبطة بالدفعة غير موجودة في الشركة نفسها';
    END IF;
    IF NEW.payment_type IS DISTINCT FROM 'receipt' THEN
      RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='دفعة فاتورة البيع يجب أن تكون من نوع receipt';
    END IF;
    IF NEW.party_id IS NOT NULL AND NEW.party_id IS DISTINCT FROM v_party_id THEN
      RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='party_id للدفعة لا يطابق العميل المسجل على فاتورة البيع';
    END IF;
    NEW.party_id := v_party_id;
    NEW.customer_id := COALESCE(NEW.customer_id,v_legacy_id);
  ELSIF NEW.purchase_id IS NOT NULL THEN
    SELECT pu.company_id,pu.party_id,pu.supplier_id
      INTO v_company_id,v_party_id,v_legacy_id
    FROM public.purchases pu WHERE pu.id=NEW.purchase_id;
    IF NOT FOUND OR v_company_id IS DISTINCT FROM NEW.company_id THEN
      RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='فاتورة الشراء المرتبطة بالدفعة غير موجودة في الشركة نفسها';
    END IF;
    IF NEW.payment_type IS DISTINCT FROM 'payment' THEN
      RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='دفعة فاتورة الشراء يجب أن تكون من نوع payment';
    END IF;
    IF NEW.party_id IS NOT NULL AND NEW.party_id IS DISTINCT FROM v_party_id THEN
      RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='party_id للدفعة لا يطابق المورد المسجل على فاتورة الشراء';
    END IF;
    NEW.party_id := v_party_id;
    NEW.supplier_id := COALESCE(NEW.supplier_id,v_legacy_id);
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_payment_party_dimension ON public.payments;
CREATE TRIGGER trg_payment_party_dimension
BEFORE INSERT OR UPDATE OF company_id,payment_type,invoice_id,purchase_id,party_id,customer_id,supplier_id
ON public.payments
FOR EACH ROW EXECUTE FUNCTION private.enforce_payment_party_dimension();

REVOKE ALL ON FUNCTION private.enforce_payment_party_dimension() FROM PUBLIC,anon,authenticated;

-- Deterministic backfill from the referenced invoice only; no amounts or journals are changed.
UPDATE public.payments p
SET party_id=si.party_id,customer_id=COALESCE(p.customer_id,si.customer_id)
FROM public.sales_invoices si
WHERE p.invoice_id=si.id AND p.company_id=si.company_id
  AND p.party_id IS NULL AND si.party_id IS NOT NULL;

UPDATE public.payments p
SET party_id=pu.party_id,supplier_id=COALESCE(p.supplier_id,pu.supplier_id)
FROM public.purchases pu
WHERE p.purchase_id=pu.id AND p.company_id=pu.company_id
  AND p.party_id IS NULL AND pu.party_id IS NOT NULL;
