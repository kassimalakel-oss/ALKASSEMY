"""Regression tests for migration-vs-live PostgreSQL SQL normalization."""

import unittest

from compare_migration_ledger import normalize_function_definition, normalize_sql


class NormalizeSqlTests(unittest.TestCase):
    def test_postgres_function_deparse_equivalences(self):
        migration = """CREATE OR REPLACE FUNCTION private.guard_company_role()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
SET row_security='off'
AS $rbac$
BEGIN
  RAISE EXCEPTION USING ERRCODE='42501',
    MESSAGE='SECURITY INVOKER';
END;
$rbac$;"""
        live = """CREATE OR REPLACE FUNCTION private.guard_company_role()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
 SET row_security TO 'off'
AS $function$
BEGIN
  RAISE EXCEPTION USING ERRCODE = '42501',
    MESSAGE = 'SECURITY INVOKER';
END;
$function$;"""
        self.assertEqual(normalize_sql(migration), normalize_sql(live))

    def test_function_comparison_ignores_catalog_search_path_and_deparser_aliases(self):
        migration = """CREATE OR REPLACE FUNCTION private.fx(
  p_effective_at timestamptz DEFAULT now(),
  p_rate_type text DEFAULT 'SPOT'
)
RETURNS numeric
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'auth'
AS $fx$
BEGIN
  RETURN 1;
END;
$fx$;"""
        live = """CREATE OR REPLACE FUNCTION private.fx(p_effective_at timestamp with time zone DEFAULT now(), p_rate_type text DEFAULT 'SPOT'::text)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
AS $function$
BEGIN
  RETURN 1;
END;
$function$;"""
        self.assertEqual(
            normalize_function_definition(migration),
            normalize_function_definition(live),
        )
        self.assertNotEqual(
            normalize_function_definition(migration),
            normalize_function_definition(live.replace("RETURN 1", "RETURN 2")),
        )

    def test_quoted_literal_content_remains_significant(self):
        self.assertNotEqual(
            normalize_sql("SELECT 'customer balance';"),
            normalize_sql("SELECT 'supplier balance';"),
        )

    def test_comments_and_formatting_are_ignored_outside_literals(self):
        self.assertEqual(
            normalize_sql("SELECT 1; -- comment\nSELECT 2;"),
            normalize_sql("select 1; select 2;"),
        )


if __name__ == "__main__":
    unittest.main()
