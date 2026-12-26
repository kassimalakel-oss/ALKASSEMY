-- Read-only inventory of the voucher posting schema restored into disposable PostgreSQL.
-- This file is diagnostic: it reads catalog metadata only and never reads business rows.
\echo '=== ALL PUBLIC RELATIONS ==='
SELECT n.nspname AS schema_name, c.relname AS relation_name,
       CASE c.relkind WHEN 'r' THEN 'table' WHEN 'p' THEN 'partitioned table'
         WHEN 'v' THEN 'view' WHEN 'm' THEN 'materialized view' ELSE c.relkind::text END AS relation_kind
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind IN ('r','p','v','m')
ORDER BY c.relname;

\echo '=== VOUCHER TABLE COLUMN INVENTORY ==='
SELECT table_name, ordinal_position, column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN (
    'receipt_vouchers', 'payment_vouchers', 'journal_entries',
    'journal_entry_details', 'journal_details', 'cash_boxes',
    'cash_box_transactions', 'party_transactions', 'offline_operation_inbox',
    'chart_of_accounts', 'fiscal_periods', 'parties', 'user_profiles',
    'company_branches', 'cost_centers'
  )
ORDER BY table_name, ordinal_position;

\echo '=== POSTING FUNCTION SIGNATURES ==='
SELECT p.oid::regprocedure AS signature,
       pg_get_function_identity_arguments(p.oid) AS identity_arguments,
       pg_get_function_result(p.oid) AS result_type,
       p.prosecdef AS security_definer,
       pg_get_functiondef(p.oid) AS definition
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN (
    'post_journal_entry_v2', 'post_journal_entry_v3',
    'cancel_sales_invoice_v1', 'cancel_return_v1'
  )
ORDER BY p.proname, p.oid::regprocedure::text;

\echo '=== EXISTING VOUCHER CONSTRAINTS AND INDEXES ==='
SELECT c.relname AS table_name, con.conname, con.contype,
       pg_get_constraintdef(con.oid) AS definition
FROM pg_constraint con
JOIN pg_class c ON c.oid = con.conrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relname IN ('receipt_vouchers', 'payment_vouchers',
                    'journal_entries', 'cash_box_transactions',
                    'party_transactions', 'offline_operation_inbox')
ORDER BY c.relname, con.conname;

SELECT tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename IN ('receipt_vouchers', 'payment_vouchers',
                    'journal_entries', 'cash_box_transactions',
                    'party_transactions', 'offline_operation_inbox')
ORDER BY tablename, indexname;
