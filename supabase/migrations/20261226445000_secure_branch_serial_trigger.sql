-- The branch serial trigger must work from SECURITY DEFINER RPCs with an
-- empty search_path and must calculate serials across the whole company.
CREATE OR REPLACE FUNCTION public.generate_branch_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $branch_serial$
DECLARE
  v_max_serial integer;
BEGIN
  IF NEW.code IS NULL OR btrim(NEW.code)='' THEN
    NEW.code:='BR'||lpad(
      nextval('public.branch_code_seq'::regclass)::text,3,'0'
    );
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('company-branch-serial:'||NEW.company_id::text,0)
  );

  SELECT COALESCE(MAX(b.serial_number),0)+1
  INTO v_max_serial
  FROM public.company_branches b
  WHERE b.company_id=NEW.company_id;

  NEW.serial_number:=v_max_serial;
  RETURN NEW;
END;
$branch_serial$;

REVOKE ALL ON FUNCTION public.generate_branch_code() FROM PUBLIC,anon,authenticated;
