"""Regression tests for migration-vs-live PostgreSQL SQL normalization."""

import unittest

from compare_migration_ledger import EXPECTED_REPO_ONLY, OVERLOAD_SIGNATURES, compact_sql_fragment, extract_function_blocks, find_later_function_drop_candidates, find_later_function_rewrite_candidates, function_identity_arguments, normalize_function_definition, normalize_sql


class NormalizeSqlTests(unittest.TestCase):
    def test_all_intentional_forward_migrations_are_allowlisted(self):
        self.assertEqual(
            EXPECTED_REPO_ONLY,
            {
                "20270101120000_align_balance_sheet_rpc_period_scope",
                "20270101130000_reconcile_missing_worker_and_journal_migration_effects",
                "20270102010000_require_configured_base_currency_for_ledger_reports",
                "20270102020000_reconcile_live_zakat_acl_and_audit_comment",
                "20270102030000_reconcile_live_trial_balance_currency_guard",
            },
        )

    def test_overloaded_function_identity_arguments_are_parsed_independently(self):
        legacy = """CREATE OR REPLACE FUNCTION public.convert_currency(
          p_amount numeric,
          p_from_currency_code text,
          p_to_currency_code text
        ) RETURNS numeric LANGUAGE plpgsql AS $ BEGIN RETURN p_amount; END; $;"""
        company = """CREATE OR REPLACE FUNCTION public.convert_currency(
          p_company_id uuid,
          p_amount numeric,
          p_from_currency_code text,
          p_to_currency_code text,
          p_effective_at timestamptz DEFAULT now()
        ) RETURNS numeric LANGUAGE plpgsql AS $ BEGIN RETURN p_amount; END; $;"""
        trial_range = """CREATE OR REPLACE FUNCTION public.get_trial_balance(
          p_company_id uuid,
          p_start_date date DEFAULT NULL::date,
          p_end_date date DEFAULT NULL::date
        ) RETURNS TABLE(account_id uuid) LANGUAGE plpgsql AS $ BEGIN RETURN; END; $;"""
        self.assertEqual(
            function_identity_arguments(legacy),
            "p_amount numeric, p_from_currency_code text, p_to_currency_code text",
        )
        self.assertEqual(
            function_identity_arguments(company),
            "p_company_id uuid, p_amount numeric, p_from_currency_code text, p_to_currency_code text, p_effective_at timestamp with time zone",
        )
        self.assertEqual(
            function_identity_arguments(trial_range),
            "p_company_id uuid, p_start_date date, p_end_date date",
        )
        self.assertIn("public.convert_currency", OVERLOAD_SIGNATURES)
        self.assertIn("public.get_trial_balance", OVERLOAD_SIGNATURES)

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
  p_rate_type text DEFAULT 'SPOT',
  p_subscribed_events text[] DEFAULT '{}'
)
RETURNS numeric
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $fx$
BEGIN
  RETURN 1;
END;
$fx$;"""
        live = """CREATE OR REPLACE FUNCTION private.fx(p_effective_at timestamp with time zone DEFAULT now(), p_rate_type text DEFAULT 'SPOT'::text, p_subscribed_events text[] DEFAULT '{}'::text[])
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

    def test_function_extraction_accepts_adjacent_functions_without_semicolons(self):
        source = (
            "CREATE OR REPLACE FUNCTION public.fx() RETURNS integer LANGUAGE sql "
            "AS $fx$ SELECT 1 $fx$\n"
            "CREATE OR REPLACE FUNCTION public.gx() RETURNS integer LANGUAGE sql "
            "AS $gx$ SELECT 2 $gx$"
        )
        blocks, residual = extract_function_blocks(source)
        self.assertEqual(sum(blocks.values()), 2)
        self.assertEqual(residual, "")

    def test_function_extraction_handles_revoke_after_unterminated_dollar_body(self):
        source = (
            "CREATE OR REPLACE FUNCTION public.fx() RETURNS integer LANGUAGE sql "
            "AS $fx$ SELECT 1 $fx$\n"
            "REVOKE ALL ON FUNCTION public.fx() FROM PUBLIC;"
        )
        blocks, residual = extract_function_blocks(source)
        self.assertEqual(sum(blocks.values()), 1)
        self.assertIn("revoke all on function public.fx()", residual.lower())

    def test_migration_function_normalization_preserves_search_path(self):
        first = (
            "CREATE OR REPLACE FUNCTION public.fx() RETURNS integer LANGUAGE sql "
            "SET search_path = '' AS $fx$ SELECT 1 $fx$;"
        )
        second = first.replace("SET search_path = ''", "SET search_path TO 'public'")
        first_blocks, _ = extract_function_blocks(first)
        second_blocks, _ = extract_function_blocks(second)
        self.assertNotEqual(first_blocks, second_blocks)

    def test_migration_function_normalization_handles_catalog_deparse_equivalence(self):
        first = (
            "CREATE OR REPLACE FUNCTION public.fx(p_at timestamptz, p_kind text DEFAULT 'SPOT') "
            "RETURNS integer LANGUAGE sql SET search_path = '' AS $fx$ SELECT 1 $fx$;"
        )
        second = (
            "CREATE OR REPLACE FUNCTION public.fx(p_at timestamp with time zone, "
            "p_kind text DEFAULT 'SPOT'::text) RETURNS integer LANGUAGE sql "
            "SET search_path TO '' AS $function$ SELECT 1 $function$;"
        )
        first_blocks, _ = extract_function_blocks(first)
        second_blocks, _ = extract_function_blocks(second)
        self.assertEqual(first_blocks, second_blocks)

    def test_later_function_rewrite_detects_regprocedure_reference(self):
        ledger = {
            "20261231134956": {
                "name": "fix_purchase_revision_uom_snapshot_loop",
                "sql": b"SELECT pg_get_functiondef('public.sync_purchase_invoice_update_internal_v1(uuid,jsonb)'::regprocedure);",
            }
        }
        self.assertEqual(
            find_later_function_rewrite_candidates(
                "public.sync_purchase_invoice_update_internal_v1",
                "20261231134934",
                ledger,
            ),
            [{
                "version": "20261231134956",
                "name": "fix_purchase_revision_uom_snapshot_loop",
                "match": "explicit_function_reference",
            }],
        )

    def test_function_extraction_accepts_valid_end_of_file_body(self):
        source = "CREATE OR REPLACE FUNCTION public.fx() RETURNS integer LANGUAGE sql AS $fx$ SELECT 1 $fx$"
        blocks, residual = extract_function_blocks(source)
        self.assertEqual(sum(blocks.values()), 1)
        self.assertEqual(residual, "")

    def test_compact_sql_fragment_ignores_formatting_but_preserves_literal_spaces(self):
        self.assertEqual(
            compact_sql_fragment("SELECT a, 'two words'"),
            compact_sql_fragment(" select a,'two words' "),
        )
        self.assertNotEqual(
            compact_sql_fragment("SELECT a, 'two words'"),
            compact_sql_fragment("SELECT a, 'twowords'"),
        )

    def test_generic_pg_get_functiondef_replacement_is_detected(self):
        ledger = {
            "20261226173539": {
                "name": "remove_legacy_yer_currency_defaults",
                "sql": (
                    b"DO $ BEGIN v_definition := pg_get_functiondef(p.oid); v_definition := replace(v_definition, "
                    b"'COALESCE(NULLIF(cs.base_currency_code, ''''), cur.code, ''YER'')', "
                    b"'COALESCE(NULLIF(cs.base_currency_code, ''''), cur.code)'); END $;"
                ),
            }
        }
        repository = "create function public.fx() as$dollar$ select coalesce(nullif(cs.base_currency_code, ''), cur.code, 'YER') $dollar$"
        historical = repository
        live = "create function public.fx() as$dollar$ select coalesce(nullif(cs.base_currency_code, ''), cur.code) $dollar$"
        candidates = find_later_function_rewrite_candidates(
            "public.fx",
            "20261225223430",
            ledger,
            repository_definition=repository,
            historical_definition=historical,
            live_definition=live,
        )
        self.assertEqual(candidates[0]["version"], "20261226173539")
        self.assertEqual(candidates[0]["match"], "applied_definition_replacement")

    def test_generic_audit_context_injection_is_detected(self):
        ledger = {
            "20261229225556": {
                "name": "complete_audit_actor_device_and_ip_attribution",
                "sql": (
                    b"DO $ BEGIN v_definition := pg_get_functiondef(p.oid); "
                    b"v_injection := 'app.device_id app.operation_id'; "
                    b"EXECUTE v_definition; END $;"
                ),
            }
        }
        repository = (
            "create function public.fx(p_operation_id uuid,p_payload jsonb) "
            "as$dollar$ begin null; end $dollar$"
        )
        live = (
            "create function public.fx(p_operation_id uuid,p_payload jsonb) "
            "as$dollar$ begin perform set_config('app.device_id','d',true); "
            "perform set_config('app.operation_id','o',true); end $dollar$"
        )
        candidates = find_later_function_rewrite_candidates(
            "public.fx",
            "20261228060019",
            ledger,
            repository_definition=repository,
            historical_definition=repository,
            live_definition=live,
        )
        self.assertEqual(candidates[0]["match"], "generic_audit_context_injection")

    def test_later_function_drop_is_classified_from_applied_migration(self):
        ledger = {
            "20270101130000": {
                "name": "reconcile_missing_worker_and_journal_migration_effects",
                "sql": b"DROP FUNCTION IF EXISTS public.integration_worker_store_scheduler_secret(text);",
            }
        }
        self.assertEqual(
            find_later_function_drop_candidates(
                "public.integration_worker_store_scheduler_secret",
                "20261227064416",
                ledger,
            ),
            [{
                "version": "20270101130000",
                "name": "reconcile_missing_worker_and_journal_migration_effects",
            }],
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
