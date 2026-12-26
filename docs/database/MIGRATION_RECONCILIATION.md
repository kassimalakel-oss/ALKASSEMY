# Supabase migration-history reconciliation

Status: **19 unique historical filenames aligned; 3 ambiguous migration files intentionally held**

This report compares migration filenames on `pre-rls-hardening-2026-12-25`
with the versions/names returned by the Supabase migration inventory for
project `llrgiomzyryyswzxtfan`.

## Filename/version mapping observed

| Git migration file | Supabase recorded version | Supabase recorded name |
|---|---:|---|
| `20261223110315_wallet_account_id_store_wallet_number_as_text.sql` | `20261223110315` | `wallet_account_id_store_wallet_number_as_text` |
| `20261223145920_post_journal_entry_v3_idempotency_guard.sql` | `20261223145920` | `post_journal_entry_v3_idempotency_guard` |
| `20261224193600_flutter_return_schema_compatibility.sql` | `20261224193600` | `flutter_return_schema_compatibility` |
| `20261224193615_flutter_payment_date_compatibility.sql` | `20261224193615` | `flutter_payment_date_compatibility` |
| `20261224193602_return_item_product_fk.sql` | `20261224193602` | `return_item_product_fk` |
| `20261224193618_sales_invoice_cancellation_rpc_acl.sql` | `20261224193618` | `sales_invoice_cancellation_rpc_acl` |
| `20261224193621_atomic_purchase_invoice_sync.sql` | `20261224193621` | `atomic_purchase_invoice_sync` |
| `20261224193606_return_source_item_links.sql` | `20261224193606` | `return_source_item_links` |
| `20261224193609_return_source_quantity_cost_guard.sql` | `20261224193609` | `return_source_quantity_cost_guard` |
| `20261224193612_concurrency_safe_return_numbers.sql` | `20261224193612` | `concurrency_safe_return_numbers` |
| `20261224193624_atomic_return_sync.sql` | `20261224193624` | `atomic_return_sync` |
| `20261224193628_return_posting_links_and_atomic_cancel.sql` | `20261224193628` | `return_posting_links_and_atomic_cancel` |
| `20261224193638_atomic_voucher_sync_and_cancel.sql` | `20261224193638` | `atomic_voucher_sync_and_cancel` |
| `20261224193641_voucher_cancellation_role_permissions.sql` | `20261224193641` | `voucher_cancellation_role_permissions` |
| `20261224194403_enable_invoice_number_triggers.sql` | `20261224194403` | `enable_invoice_number_triggers` |
| `20261226150000_return_stock_generated_column_fix.sql` | `20261224194508` | `return_stock_generated_column_fix` |
| `20261224194759_sales_party_ledger_and_generated_stock_fix.sql` | `20261224194759` | `sales_party_ledger_and_generated_stock_fix` |
| `20261226170000_return_party_ledger_sync.sql` | `20261224194803` | `return_party_ledger_sync` |
| `20261224194857_sales_item_schema_compatibility.sql` | `20261224194857` | `sales_item_schema_compatibility` |
| `20261224223024_atomic_invoice_installment_vouchers.sql` | `20261224223024` | `atomic_invoice_installment_vouchers` |
| `20261224223028_guard_invoice_linked_voucher_cancellation.sql` | `20261224223028` | `guard_invoice_linked_voucher_cancellation` |

Two additional recorded rows have the same migration name:
- `20261223204229 / atomic_sales_invoice_cancellation`
- `20261223204242 / atomic_sales_invoice_cancellation`

The Git repository also contains two files with that same migration name and
matching versions, but their SQL bodies are not identical: the first defines
`cancel_sales_invoice_v1(p_operation_id, p_invoice_id, p_reason)`, while the
second defines `cancel_sales_invoice_v1(p_invoice_id, p_reason)` and uses a
different idempotency strategy. A later migration,
`20261223204339_sales_invoice_cancellation_single_rpc.sql`, further changes
the cancellation contract. The migration inventory cannot identify which body
was recorded at either historical version. These entries must not be renamed or
deleted without reconstructing the exact applied sequence.

## Reconciliation decision

The Supabase migration inventory exposes version and name, not the original
SQL body or a checksum. Therefore a filename/name match is not proof that the
SQL bodies are identical, and a timestamp mismatch alone is not proof that
the database is missing a migration.

No migration-history rows were rewritten, deleted, inserted, or replayed.
No production migration was applied as part of this investigation.

Before any `db push` or migration-history repair, the remaining safe procedure
is to:
1. Compare each candidate migration's effects with the live catalog
   (columns, constraints, indexes, triggers, function definitions and grants).
2. Replay the repository migration sequence against a disposable database
   restored from a schema-only production snapshot.
3. Produce a per-migration equivalence result and identify any drift.
4. Only then prepare a reviewed, explicit history-repair plan. Do not use
   `migration repair` to conceal schema drift.

## Revision foundation

The additive migration
`20261225153825_financial_document_revision_audit.sql` is new and is not
recorded in production. It is wired into the isolated Database Integration
workflow only. It adds monotonically increasing document revisions and
append-only before/after snapshots for invoices, purchases, returns and
vouchers. It does **not** yet provide stale-write rejection: callers must be
moved to version-aware command RPCs before optimistic concurrency can be
claimed complete.

## Revision context hardening follow-up

The follow-up migration
`20261225153828_financial_document_revision_context_hardening.sql`
corrects two audit/version integrity gaps in the initial foundation:
- The database now forces the initial `document_version` to exactly `1`,
  regardless of a client-supplied insert value, and guards integer overflow.
- Audit snapshots now capture a transaction-local `app.operation_id` UUID
  when a command RPC sets it, allowing revision rows to correlate to durable
  outbox/inbox operations. Invalid non-empty values fail closed.

The isolated contract test covers initial-version normalization, revision
increments, operation correlation, attempted revision mutation, and TRUNCATE
rejection. This still does **not** implement stale-write rejection: all update
commands must compare a caller-provided `expected_version` while holding the
aggregate row lock, and the Flutter/outbox callers must carry that version.


## Applied migrations: exact filename/version alignment

The seven migrations introduced by the financial-document lifecycle change
were applied to project `llrgiomzyryyswzxtfan`. Their SQL migration names
matched the production history names exactly, but the repository timestamps
initially differed. The repository filenames have now been renamed to match
the exact recorded versions, without changing any SQL body and without
replaying or repairing production history:

| Repository migration filename (aligned) | Supabase recorded version |
|---|---:|
| `20261225153746_guard_source_item_quantity_against_returns.sql` | `20261225153746` |
| `20261225153825_financial_document_revision_audit.sql` | `20261225153825` |
| `20261225153828_financial_document_revision_context_hardening.sql` | `20261225153828` |
| `20261225153832_atomic_purchase_invoice_update.sql` | `20261225153832` |
| `20261225153835_atomic_purchase_invoice_cancellation.sql` | `20261225153835` |
| `20261225153839_atomic_sales_document_revision.sql` | `20261225153839` |
| `20261225153843_serialize_sales_return_with_invoice_revision.sql` | `20261225153843` |

This is a repository filename correction only. The migration SQL bodies and
live database objects are unchanged. The production migration history was
not edited and no migration was re-applied.

The 19 unique migration files above have now been renamed to their exact recorded Supabase versions. Their SQL blob contents were preserved byte-for-byte; the isolated Database Integration workflow paths were updated accordingly. No production SQL was replayed and no migration-history row was edited.

Four historical files remain deliberately unchanged pending exact-body recovery:
- `20261223204229_atomic_sales_invoice_cancellation.sql` and `20261223204242_atomic_sales_invoice_cancellation.sql`: same migration name but distinct function signatures and idempotency contracts; migration inventory cannot identify which body was applied at each version.
- `20261226150000_return_stock_generated_column_fix.sql` and `20261226170000_return_party_ledger_sync.sql`: these two repository paths currently point to the exact same Git blob (same SHA), despite different recorded migration names. The shared body defines return create/cancel RPCs and party-ledger reversal behavior; it is not safe to assume it is the original body for the generated-column migration. The live catalog confirms `stock_movements.movement_type` is generated, but this alone does not reconstruct the historical SQL.

Do not rename, delete, or replay these ambiguous files until their original applied bodies are recovered from trusted Git history or a database schema/migration archive and compared.


## Additional item and inventory migrations (2026-12-25)

The following migrations are applied to Supabase project `llrgiomzyryyswzxtfan`. Their repository filenames are aligned to the exact versions recorded by Supabase; SQL contents were preserved during the filename reconciliation.

| Applied version | Migration | Purpose |
|---|---|---|
| `20261225180053` | `add_reliable_inventory_valuation_summary` | Warehouse moving-average valuation summary and unresolved-position reporting. |
| `20261225180541` | `create_product_and_opening_stock_atomically` | Atomic product creation, batch metadata, and opening movements across selected warehouses. |
| `20261225180923` | `register_legacy_inbound_movement_direction` | Registers the legacy `in` movement as inbound for cache rebuilds. |
| `20261225181007` | `persist_pos_transaction_base_currency_totals` | Persists POS subtotal, tax, discount, total, and cost in base currency. |
| `20261225181300` | `fix_purchase_revision_inventory_debit_allocation` | Computes the purchase revision inventory debit after base total and tax are known. |
| `20261225181345` | `pos_authoritative_warehouse_average_cost_and_tax_validation` | Uses warehouse moving average for POS COGS and validates tax inputs. |
| `20261225181609` | `expose_inventory_valuation_positions_for_warehouse_reports` | Exposes each product/warehouse valuation and unresolved positions to reports. |

The backfill migration restores missing POS sale movements from completed POS source lines and fills historical purchase cost snapshots only where the source invoice line can be uniquely identified. It deliberately leaves orphaned purchase movements and negative stock balances for reconciliation rather than inventing cost or quantity values.
