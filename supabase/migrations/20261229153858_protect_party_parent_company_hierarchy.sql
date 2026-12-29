CREATE OR REPLACE FUNCTION private.validate_party_parent_relationship()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO pg_catalog, public, private, pg_temp
AS $function$
DECLARE
  v_parent_company uuid;
  v_parent_kind text;
  v_cycle_found boolean := false;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.entity_kind IS DISTINCT FROM 'company'
       AND EXISTS (SELECT 1 FROM public.parties child
                   WHERE child.parent_party_id = NEW.id AND child.is_active = true) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='A company with active child contacts cannot be changed to a person';
    END IF;
    IF NEW.company_id IS DISTINCT FROM OLD.company_id
       AND EXISTS (SELECT 1 FROM public.parties child
                   WHERE child.parent_party_id = NEW.id
                     AND child.is_active = true
                     AND child.company_id IS DISTINCT FROM NEW.company_id) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='A parent company with child contacts cannot be moved to another company';
    END IF;
  END IF;

  IF NEW.parent_party_id IS NULL THEN RETURN NEW; END IF;
  IF NEW.parent_party_id = NEW.id THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='A party cannot be its own parent';
  END IF;
  SELECT company_id, entity_kind INTO v_parent_company, v_parent_kind
  FROM public.parties WHERE id = NEW.parent_party_id AND is_active = true;
  IF v_parent_company IS NULL OR v_parent_company <> NEW.company_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='Parent party must be active and belong to the same company';
  END IF;
  IF v_parent_kind IS DISTINCT FROM 'company' THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='Parent party must be a company contact';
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
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='Party relationship would create a hierarchy cycle';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_validate_party_parent_relationship ON public.parties;
CREATE TRIGGER trg_validate_party_parent_relationship
BEFORE INSERT OR UPDATE OF company_id, parent_party_id, entity_kind
ON public.parties
FOR EACH ROW EXECUTE FUNCTION private.validate_party_parent_relationship();
