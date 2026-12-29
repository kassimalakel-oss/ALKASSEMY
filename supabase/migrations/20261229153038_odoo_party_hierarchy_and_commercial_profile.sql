-- Odoo-inspired partner identity and contact hierarchy.
-- Adds commercial entity metadata and parent/contact relationships to the
-- existing unified parties table. No historical values or accounting entries
-- are rewritten, and existing RLS policies are left untouched.

ALTER TABLE public.parties
  ADD COLUMN IF NOT EXISTS entity_kind text NOT NULL DEFAULT 'person',
  ADD COLUMN IF NOT EXISTS parent_party_id uuid NULL,
  ADD COLUMN IF NOT EXISTS contact_type text NOT NULL DEFAULT 'contact',
  ADD COLUMN IF NOT EXISTS website text NULL;

DO $constraints$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'parties_entity_kind_check'
      AND conrelid = 'public.parties'::regclass
  ) THEN
    ALTER TABLE public.parties
      ADD CONSTRAINT parties_entity_kind_check
      CHECK (entity_kind IN ('person','company'));
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'parties_contact_type_check'
      AND conrelid = 'public.parties'::regclass
  ) THEN
    ALTER TABLE public.parties
      ADD CONSTRAINT parties_contact_type_check
      CHECK (contact_type IN ('contact','invoice','delivery','other'));
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'parties_parent_party_id_fkey'
      AND conrelid = 'public.parties'::regclass
  ) THEN
    ALTER TABLE public.parties
      ADD CONSTRAINT parties_parent_party_id_fkey
      FOREIGN KEY (parent_party_id) REFERENCES public.parties(id)
      ON DELETE RESTRICT;
  END IF;
END
$constraints$;

CREATE INDEX IF NOT EXISTS idx_parties_parent_party_company
  ON public.parties(company_id, parent_party_id)
  WHERE parent_party_id IS NOT NULL;

CREATE OR REPLACE FUNCTION private.validate_party_parent_relationship()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO pg_catalog, public, private, pg_temp
AS $function$
DECLARE
  v_parent_company uuid;
  v_cycle_found boolean := false;
BEGIN
  IF NEW.parent_party_id IS NULL THEN RETURN NEW; END IF;
  IF NEW.parent_party_id = NEW.id THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='A party cannot be its own parent';
  END IF;
  SELECT company_id INTO v_parent_company
  FROM public.parties
  WHERE id = NEW.parent_party_id AND is_active = true;
  IF v_parent_company IS NULL OR v_parent_company <> NEW.company_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='Parent party must be active and belong to the same company';
  END IF;
  WITH RECURSIVE ancestors(id, parent_party_id, path) AS (
    SELECT p.id, p.parent_party_id, ARRAY[p.id]
    FROM public.parties p WHERE p.id = NEW.parent_party_id
    UNION ALL
    SELECT parent.id, parent.parent_party_id, a.path || parent.id
    FROM ancestors a JOIN public.parties parent ON parent.id = a.parent_party_id
    WHERE NOT parent.id = ANY(a.path)
  )
  SELECT EXISTS (SELECT 1 FROM ancestors WHERE id = NEW.id) INTO v_cycle_found;
  IF v_cycle_found THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='Party relationship would create a hierarchy cycle';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_validate_party_parent_relationship ON public.parties;
CREATE TRIGGER trg_validate_party_parent_relationship
BEFORE INSERT OR UPDATE OF company_id, parent_party_id
ON public.parties
FOR EACH ROW EXECUTE FUNCTION private.validate_party_parent_relationship();

COMMENT ON COLUMN public.parties.entity_kind IS 'Odoo-style contact kind: person or company.';
COMMENT ON COLUMN public.parties.parent_party_id IS 'Parent company/partner for a child contact or related business contact.';
COMMENT ON COLUMN public.parties.contact_type IS 'Purpose of a child contact: contact, invoice, delivery, or other.';
COMMENT ON COLUMN public.parties.website IS 'Commercial website URL for the partner.';
