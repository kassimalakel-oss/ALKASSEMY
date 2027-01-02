# Supabase migration-history reconciliation

Status: **Five missing historical SQL bodies recovered from Supabase migration ledger; clean-from-empty replay remains blocked by the missing bootstrap baseline**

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


## Full repository-to-production inventory audit (2027-01-01)

Audited against branch `windows-github-ui-redesign-2026-12-31` at
`73665ea3336b7b8127fa33b0278625910291cf2a` and the read-only Supabase
migration inventory for project `llrgiomzyryyswzxtfan`.

- Repository migration files: **246**.
- Production migration ledger rows: **250**.
- Unique migration names in the repository: **245**.
- Unique migration names in the production ledger: **247**.
- Unique names present in both places but with different version prefixes: **87**.
- Production migration names with no matching repository file: **3**:
  - `integration_dispatcher_vault_worker_token` (`20261227064813`)
  - `integration_worker_role_claim_compatibility` (`20261227065007`)
  - `secure_post_journal_entry_v3_authenticated_access` (`20261228201343`)
- Repository-only migration: `20270101120000_align_balance_sheet_rpc_period_scope.sql`.
- Duplicate production migration names:
  - `atomic_sales_invoice_cancellation`: `20261223204229`, `20261223204242`
  - `return_stock_generated_column_fix`: `20261224194508`, `20261225210144`
  - `return_party_ledger_sync`: `20261224194803`, `20261225210147`
- The repository currently has no duplicate migration version prefixes. It has two
  distinct `atomic_sales_invoice_cancellation` files; the two return migration
  names each have only one source file.

The Database Integration workflow currently references 94 migration files and
all referenced paths exist. Some workflow and contract-test references are tied
to the repository's current filenames. Any future filename reconciliation must
update those references in the same commit; renaming files alone is known to
break the test workflow.

### Production catalog evidence for the three absent migration records

A read-only catalog inspection confirms:
- `integration_private.api_worker_schedule_cron()` currently creates/reuses the
  Vault secret `integration-dispatcher-token` and schedules the dispatcher with
  the `x-integration-worker-token` header.
- `integration_private.api_schedule_inbound_worker()` uses that same Vault
  token and the inbound worker schedule exists.
- The live worker RPC definitions are callable by `service_role`; the inspected
  worker functions no longer depend on a client-supplied JWT role-claim guard.
- `public.post_journal_entry_v3(...)` currently grants EXECUTE to
  `authenticated` and `service_role`.

This verifies selected live effects, not the complete original SQL bodies of the
three missing migrations. In particular, the production migration inventory
does not expose SQL checksums or historical bodies. Do not fabricate the
missing originals or claim full equivalence based only on these catalog facts.

### Single-path release decision

Until the 87 version drifts and the three absent historical bodies are resolved:
1. Keep all work on this Windows branch; do not create a second migration branch.
2. Do not run `supabase db push`, `migration repair`, or any production DDL.
3. Do not bulk-rename the 87 files solely by matching migration names.
4. Resolve each version drift by comparing the migration SQL with its actual
   production catalog effects, then update filenames, workflow references and
   contract-test references together in one reviewed change.
5. Reconstruct the three missing effects as one clearly named forward recovery
   migration only after the full affected object set and required grants are
   verified. It must be safe both on a fresh database and on production where
   the effects already exist.

No production schema, data, RLS policy, migration-history row, or cron job was
changed during this audit.


## Canonical migration filename reconciliation (2027-01-01)

On branch `windows-github-ui-redesign-2026-12-31` at base commit `1db3dd9977b7eca995748be5025a7842a6db4655`, the 87 repository filenames whose version prefixes differed from the Supabase ledger were mapped to the exact recorded production versions by their unique migration names. The SQL blob for each file is preserved byte-for-byte; only its path/version prefix changes. No target version collides with another repository migration version.

Four filename-order inversions are corrected by restoring the actual production order:
- `reassert_purchase_revision_inventory_debit` (185809) precedes `product_inventory_integrity_batch_tracking` (185814).
- `atomic_pos_sale_accounting_posting` (25210154) precedes `remove_remaining_yer_currency_fallbacks` (26173653).
- `atomic_pos_transaction_cancellation` (25210200) precedes `registration_selected_base_currency_atomic` (26155056).
- `company_backup_storage` (30063207) precedes `company_backup_permissions` (30063253).

Read-only catalog/content verification at this audit point:
- 53/53 targeted function names from the drifted migration set are present in the live catalog.
- 15/15 key indexes are present, along with the expected stock/POS/UoM/audit/branch trigger families.
- All inspected tenant-facing tables in scope have RLS enabled; the company-backup Storage bucket is non-public and its three intended Storage policies exist.
- Data invariants checked for the affected data migrations hold: no eligible unlinked duplicate POS or purchase movements remain without a compensating reversal; no posted journal entry remains without a period; every product has exactly one base UoM; all five transaction-line tables have the four selected-unit snapshot columns.

The migration ledger exposes names and versions but no historical SQL checksum/body. This is therefore an effects-and-catalog verification, not a cryptographic proof that every historical SQL byte sequence equals the originally deployed file. Repository SQL blobs are preserved exactly during the rename. The four order inversions are corrected to match the ledger. No production migration, data mutation, RLS change, or migration-history repair was performed here.

### Exact version mapping for the 87 reconciled files

| Previous repository filename prefix | Recorded production version | Migration name |
|---|---:|---|
| `20261225215500_reassert_purchase_revision_inventory_debit.sql` | `20261225185809` | `reassert_purchase_revision_inventory_debit` |
| `20261225214200_product_inventory_integrity_batch_tracking.sql` | `20261225185814` | `product_inventory_integrity_batch_tracking` |
| `20261225223200_fifo_fefo_stock_batch_allocations.sql` | `20261225210135` | `fifo_fefo_stock_batch_allocations` |
| `20261225224500_reverse_proven_duplicate_stock_movements.sql` | `20261225210138` | `reverse_proven_duplicate_stock_movements` |
| `20261226183000_atomic_pos_sale_accounting_posting.sql` | `20261225210154` | `atomic_pos_sale_accounting_posting` |
| `20261226200000_atomic_pos_transaction_cancellation.sql` | `20261225210200` | `atomic_pos_transaction_cancellation` |
| `20261226210000_atomic_pos_return_cancellation.sql` | `20261225210203` | `atomic_pos_return_cancellation` |
| `20261226220000_atomic_pos_session_closing.sql` | `20261225210207` | `atomic_pos_session_closing` |
| `20261226230000_restore_original_stock_batch_allocations_on_reversal.sql` | `20261225210210` | `restore_original_stock_batch_allocations_on_reversal` |
| `20261226231500_restore_pos_return_source_batches.sql` | `20261225210214` | `restore_pos_return_source_batches` |
| `20261226233000_restore_invoice_and_purchase_return_batches.sql` | `20261225210216` | `restore_invoice_and_purchase_return_batches` |
| `20261226240000_guard_pos_return_source_values.sql` | `20261225210219` | `guard_pos_return_source_values` |
| `20261226250000_guard_atomic_sales_purchase_return_cancellation.sql` | `20261225210222` | `guard_atomic_sales_purchase_return_cancellation` |
| `20261226270000_restore_return_inventory_cogs_accounting.sql` | `20261225215217` | `restore_return_inventory_cogs_accounting` |
| `20261226280000_return_revision_reversal_integrity.sql` | `20261225220229` | `return_revision_reversal_integrity` |
| `20261226290000_reporting_ledger_trial_balance_integrity.sql` | `20261225222321` | `reporting_ledger_trial_balance_integrity` |
| `20261226300000_fix_reporting_trial_balance_sql_ambiguity.sql` | `20261225222430` | `fix_reporting_trial_balance_sql_ambiguity` |
| `20261226310000_balance_sheet_natural_balances_and_posted_parents.sql` | `20261225222541` | `balance_sheet_natural_balances_and_posted_parents` |
| `20261226320000_fix_balance_sheet_net_income_sign.sql` | `20261225222619` | `fix_balance_sheet_net_income_sign` |
| `20261226330000_cumulative_opening_and_ytd_balance_sheet.sql` | `20261225222751` | `cumulative_opening_and_ytd_balance_sheet` |
| `20261226340000_include_unassigned_period_lines_and_contra_sign.sql` | `20261225222949` | `include_unassigned_period_lines_and_contra_sign` |
| `20261226350000_party_scoped_account_ledger.sql` | `20261225223126` | `party_scoped_account_ledger` |
| `20261226360000_trial_balance_normal_balance_by_type.sql` | `20261225223430` | `trial_balance_normal_balance_by_type` |
| `20261226370000_enforce_journal_posting_period.sql` | `20261225233738` | `enforce_journal_posting_period` |
| `20261226380000_reconcile_posted_journal_periods.sql` | `20261225233810` | `reconcile_posted_journal_periods` |
| `20261226390000_harden_company_rbac_authority.sql` | `20261226095331` | `harden_company_rbac_authority` |
| `20261226400000_harden_company_branch_membership.sql` | `20261226103239` | `harden_company_branch_membership` |
| `20261226410000_harden_platform_identity_branch_defaults.sql` | `20261226103715` | `harden_platform_identity_branch_defaults` |
| `20261226420000_enable_companies_rls.sql` | `20261226103741` | `enable_companies_rls` |
| `20261226430000_complete_company_user_branch_service_contract.sql` | `20261226104542` | `complete_company_user_branch_service_contract` |
| `20261226431000_fix_headquarters_deactivation_order.sql` | `20261226104641` | `fix_headquarters_deactivation_order` |
| `20261226432000_normalize_platform_identity_and_orphan_branches.sql` | `20261226105005` | `normalize_platform_identity_and_orphan_branches` |
| `20261226433000_lock_platform_profile_tenant_scope.sql` | `20261226105111` | `lock_platform_profile_tenant_scope` |
| `20261226434000_enforce_branch_delegation_and_preserve_access.sql` | `20261226105405` | `enforce_branch_delegation_and_preserve_access` |
| `20261226435000_allow_safe_inactive_branch_cleanup.sql` | `20261226105502` | `allow_safe_inactive_branch_cleanup` |
| `20261226436000_protect_self_and_principal_branch_assignments.sql` | `20261226105605` | `protect_self_and_principal_branch_assignments` |
| `20261226437000_fix_branch_actor_self_guard.sql` | `20261226105651` | `fix_branch_actor_self_guard` |
| `20261226438000_restrict_company_rbac_table_grants.sql` | `20261226105930` | `restrict_company_rbac_table_grants` |
| `20261226439000_immutable_branch_identity.sql` | `20261226110308` | `immutable_branch_identity` |
| `20261226440000_secure_user_metadata_sync_rpc.sql` | `20261226110844` | `secure_user_metadata_sync_rpc` |
| `20261226441000_guard_company_owner_identity.sql` | `20261226111213` | `guard_company_owner_identity` |
| `20261226442000_guard_company_principal_tenant_membership.sql` | `20261226111411` | `guard_company_principal_tenant_membership` |
| `20261226443000_scope_branch_reads_and_revoke_hard_delete.sql` | `20261226111549` | `scope_branch_reads_and_revoke_hard_delete` |
| `20261226444000_atomic_branch_create_and_hq_authority.sql` | `20261226112118` | `atomic_branch_create_and_hq_authority` |
| `20261226445000_secure_branch_serial_trigger.sql` | `20261226112222` | `secure_branch_serial_trigger` |
| `20261226446000_protect_branch_financial_identity.sql` | `20261226112413` | `protect_branch_financial_identity` |
| `20261226447000_generate_branch_code_server_side.sql` | `20261226112938` | `generate_branch_code_server_side` |
| `20261226448000_scope_user_metadata_batch_lookup.sql` | `20261226113311` | `scope_user_metadata_batch_lookup` |
| `20261226184700_registration_selected_base_currency_atomic.sql` | `20261226155056` | `registration_selected_base_currency_atomic` |
| `20261226174000_remove_legacy_yer_currency_defaults.sql` | `20261226173539` | `remove_legacy_yer_currency_defaults` |
| `20261226174500_remove_remaining_yer_currency_fallbacks.sql` | `20261226173653` | `remove_remaining_yer_currency_fallbacks` |
| `20261227065211_integration_delivery_stale_recovery.sql` | `20261227065156` | `integration_delivery_stale_recovery` |
| `20261227065630_integration_webhook_endpoint_management_read_api.sql` | `20261227065438` | `integration_webhook_endpoint_management_read_api` |
| `20261227220000_idempotent_offline_stock_adjustment_sync.sql` | `20261228060019` | `idempotent_offline_stock_adjustment_sync` |
| `20261227233000_atomic_idempotent_stock_transfer.sql` | `20261228060026` | `atomic_idempotent_stock_transfer` |
| `20261227234500_register_initial_balance_movement_direction.sql` | `20261228060031` | `register_initial_balance_movement_direction` |
| `20261227235000_scope_return_batch_trigger_to_return_movements.sql` | `20261228060038` | `scope_return_batch_trigger_to_return_movements` |
| `20261227235500_register_stock_transfer_movement_directions.sql` | `20261228060043` | `register_stock_transfer_movement_directions` |
| `20261229010000_atomic_idempotent_party_opening_balance.sql` | `20261228223207` | `atomic_idempotent_party_opening_balance` |
| `20261229011000_private_atomic_party_opening_balance.sql` | `20261228223303` | `private_atomic_party_opening_balance` |
| `20261229012000_fix_party_opening_balance_chart_account_validation.sql` | `20261228223350` | `fix_party_opening_balance_chart_account_validation` |
| `20261229013000_scope_voucher_party_role_to_voucher_kind.sql` | `20261229131232` | `scope_voucher_party_role_to_voucher_kind` |
| `20261229014000_fix_pos_party_ledger_identity.sql` | `20261229131621` | `fix_pos_party_ledger_identity` |
| `20261229015000_validate_pos_customer_party_role.sql` | `20261229132204` | `validate_pos_customer_party_role` |
| `20261229016000_require_active_pos_customer_party.sql` | `20261229132214` | `require_active_pos_customer_party` |
| `20261230100000_enable_row_level_audit_logging.sql` | `20261229222341` | `enable_row_level_audit_logging` |
| `20261230101000_deduplicate_audit_triggers_and_correct_actor_attribution.sql` | `20261229222359` | `deduplicate_audit_triggers_and_correct_actor_attribution` |
| `20261230102000_restrict_audit_trigger_function_execution.sql` | `20261229222414` | `restrict_audit_trigger_function_execution` |
| `20261230110000_complete_audit_actor_device_and_ip_attribution.sql` | `20261229225556` | `complete_audit_actor_device_and_ip_attribution` |
| `20261230120000_company_wide_default_role_provisioning.sql` | `20261229231817` | `company_wide_default_role_provisioning` |
| `20261230121000_complete_default_role_permission_sets.sql` | `20261229231828` | `complete_default_role_permission_sets` |
| `20261230122000_role_permission_templates_least_privilege.sql` | `20261229232002` | `role_permission_templates_least_privilege` |
| `20261230143000_company_backup_storage.sql` | `20261230063207` | `company_backup_storage` |
| `20261230133000_company_backup_permissions.sql` | `20261230063253` | `company_backup_permissions` |
| `20261230160000_product_units_and_line_unit_snapshots.sql` | `20261231134925` | `product_units_and_line_unit_snapshots` |
| `20261230183000_product_uom_atomic_create_snapshots.sql` | `20261231134928` | `product_uom_atomic_create_snapshots` |
| `20261230190000_product_uom_revision_return_snapshots.sql` | `20261231134934` | `product_uom_revision_return_snapshots` |
| `20261230200000_product_uom_pos_return_snapshots.sql` | `20261231134937` | `product_uom_pos_return_snapshots` |
| `20261230210000_product_uom_offline_master_sync.sql` | `20261231134940` | `product_uom_offline_master_sync` |
| `20261230213000_product_uom_base_trigger_idempotency.sql` | `20261231134942` | `product_uom_base_trigger_idempotency` |
| `20261230214000_product_uom_historical_snapshot_semantics.sql` | `20261231134945` | `product_uom_historical_snapshot_semantics` |
| `20261230220000_product_uom_cross_barcode_integrity.sql` | `20261231134953` | `product_uom_cross_barcode_integrity` |
| `20261231100000_fix_purchase_revision_uom_snapshot_loop.sql` | `20261231134956` | `fix_purchase_revision_uom_snapshot_loop` |
| `20261231103000_reassert_purchase_revision_uom_line_binding.sql` | `20261231134959` | `reassert_purchase_revision_uom_line_binding` |
| `20261231110000_persist_purchase_revision_uom_payload_snapshot.sql` | `20261231135002` | `persist_purchase_revision_uom_payload_snapshot` |
| `20261231120000_persist_sales_revision_uom_payload_snapshot.sql` | `20261231135005` | `persist_sales_revision_uom_payload_snapshot` |
| `20261231130000_persist_return_uom_payload_snapshots.sql` | `20261231135008` | `persist_return_uom_payload_snapshots` |


## Authoritative status after canonical filename reconciliation and CI verification (2027-01-01)

This section supersedes earlier planning/status statements in this document wherever they conflict with the current branch state.

- Working branch: `windows-github-ui-redesign-2026-12-31`.
- Verified branch HEAD at review: `f5d6197c5d302fc78b13219c9720e08ad07fb170`.
- Repository migration files: **247**.
- Supabase migration ledger rows (read-only inventory): **250**.
- Repository migration version prefixes: **no duplicates**.
- The 87 filename/version drifts have been reconciled to the recorded versions; their SQL blobs were preserved byte-for-byte during renaming.
- Production ledger still contains duplicate historical names: `atomic_sales_invoice_cancellation`, `return_stock_generated_column_fix`, and `return_party_ledger_sync`. These rows are historical evidence and have not been modified.
- The two repository `atomic_sales_invoice_cancellation` files have distinct SQL bodies/contracts. The migration ledger cannot prove which body was applied at each duplicate historical version.
- The repository has one source file for each of the two return migration names, while the production ledger records each name twice. The repository history available to this audit contains no later per-version source bodies that prove the second application. The shared return SQL body must not be treated as proof of both historical bodies.
- Three original production migration names still have no corresponding original source files in the repository: `integration_dispatcher_vault_worker_token`, `integration_worker_role_claim_compatibility`, and `secure_post_journal_entry_v3_authenticated_access`. The new forward-recovery migration `20270101130000_reconcile_missing_worker_and_journal_migration_effects.sql` reconstructs selected required effects from verified live catalog definitions; it is not represented as the original historical SQL.
- Four repository-only migrations remain pending against the production ledger: `20270101120000_align_balance_sheet_rpc_period_scope.sql`, `20270101130000_reconcile_missing_worker_and_journal_migration_effects.sql`, and `20270102010000_require_configured_base_currency_for_ledger_reports.sql`.
- Latest verification: Flutter Analyze run `53188681913` and Database Integration run `53188681900` both completed successfully on the same HEAD above. The Flutter run passed analyzer and unit tests. The isolated database run passed the selected database contracts, including the consolidated worker/journal recovery contract.

### What this verification does and does not establish

The CI success establishes that the Flutter checks and the database contracts currently wired into the workflow pass. The database workflow first exports the current production schema only (no rows) and restores it into an isolated PostgreSQL service, then applies/tests selected migration files and contract scripts. It does **not** recreate a clean Supabase baseline and replay all 247 repository migrations in order from the beginning. No full-chain replay result is claimed here.

Therefore the repository is not yet certified as a single clean, end-to-end production migration chain. Before that claim or any production push is considered, the remaining work is:

1. Recover or conclusively account for the distinct historical bodies behind the duplicate production migration rows, using trusted pre-existing source archives if available. Do not fabricate or merge historical SQL.
2. Obtain a schema-only production snapshot (without production data/secrets) and replay the complete repository sequence in a disposable PostgreSQL database, in strict version order.
3. Compare the replayed schema, function definitions, triggers, indexes, grants, RLS state and required data invariants against the read-only production catalog.
4. Resolve any replay failures or schema drift with new forward-only migrations and contract tests. Do not rewrite production migration history to make the replay appear clean.

No production migration, production data change, RLS change, cron change, or migration-history repair was performed during this review.


## Clean replay feasibility check (2027-01-01)

A further source-history and baseline audit was performed before attempting a destructive/meaningless replay:

- Checked the migration directories on `Alqasemysoft-erp`, `offline-first-payments-release-2026-12-27`, and `windows-github-ui-redesign-2026-12-31`. They contain 223, 245, and 247 SQL files respectively, but all three start at the same incremental migration `20261223110315_wallet_account_id_store_wallet_number_as_text.sql`.
- The first migration alters the pre-existing `public.wallet_payments` table. It does not create the application schema. Therefore these 247 files are an incremental upgrade stream, not a self-contained initial schema/bootstrap.
- The repository has no `supabase/config.toml`, `supabase/seed.sql`, or `supabase/schemas/` baseline in the inspected branches. A clean empty PostgreSQL database cannot apply the chain as-is because the starting application tables and Supabase objects are not created by this migration set.
- Checked the exact GitHub path history for each of the five missing production ledger version/name pairs. GitHub returned no commits for those paths. The three historical branches inspected also do not contain those exact files.
- Consequently, the five missing historical source bodies cannot be restored from the currently accessible repository history. Do not synthesize files under the old versions: doing so would create false historical provenance.

### Safe replay boundary

The valid next automated test is an **upgrade replay**, not a clean-from-zero replay: restore a schema-only snapshot of the current production database into a disposable PostgreSQL/Supabase-compatible environment, verify the baseline fingerprint, apply only the four repository migrations absent from the production ledger in version order, run their contracts, and compare the resulting schema against the expected forward changes. This tests the pending production upgrade without replaying already-applied migrations over their own effects.

A true clean-from-zero replay remains blocked until an authoritative pre-`20261223110315` schema/bootstrap baseline and the five missing historical SQL bodies (or an approved, documented disposition for each) are supplied. This check performed no production writes.


## Backup discovery and durable schema evidence (2027-01-01)

A targeted backup search was completed before choosing a recovery baseline:

- The accessible ChatGPT Library contains no PostgreSQL/SQL dump, Supabase database backup, or schema baseline for this project. The project ZIP artifact found there is an application/web bundle, not a database backup.
- The accessible GitHub Actions artifacts were inspected. They contain application/test artifacts (for example PDF visual samples and dependency lock snapshots), not PostgreSQL dumps or database snapshots.
- The Supabase project currently exposes only its default development-branch record; it is marked `MIGRATIONS_FAILED` and `with_data=false`. It is not a usable historical database backup and must not be treated as one.
- The repository has no pre-migration SQL bootstrap/baseline. The first migration still assumes pre-existing application tables, so the migration directory cannot initialize a clean database.

### Professional fallback selected

The database integration workflow now archives the exact schema-only production export that it already uses for its isolated upgrade tests. For each successful schema-export step it records:
- `alqasemy-schema.sql`: definitions only for `auth`, `public`, `private`, `integration_private`, and `zakat_private`; no table rows.
- `alqasemy-schema.sha256`: SHA-256 integrity checksum.
- `alqasemy-schema-metadata.txt`: repository, branch, commit, workflow run, UTC capture time, PostgreSQL major version, schema list, and explicit no-rows declaration.

The workflow uploads this evidence as a GitHub Actions artifact named by commit SHA, with a 30-day retention period. It is a reproducible schema baseline for isolated migration-upgrade tests and drift comparison, **not** a full production backup, not a data restore point, and not a replacement for Supabase managed backups/PITR. Its artifact must be downloaded and preserved in an approved durable backup location if long-term retention is required.

### Safety boundary

- The export is read-only against production and does not include application table rows.
- No production migration, data mutation, RLS change, migration-ledger repair, or Supabase restore/reset action was run.
- Do not attempt a clean-from-zero replay using this current-state schema snapshot as if it were the original pre-2026-12-23 baseline.
- Full historical replay remains blocked by the missing bootstrap baseline and five missing historical migration bodies/pairs described above. The schema artifact supports safe upgrade replay from the current production state while those provenance gaps remain unresolved.


## Historical SQL body recovery from the Supabase migration ledger (2027-01-01)

A read-only inspection of `supabase_migrations.schema_migrations` found that the
production ledger retains the applied SQL in its `statements text[]` column.
This supersedes the earlier assumption that the migration inventory contained
only version/name metadata.

The five versions previously missing from the repository have now been
reconstructed from the exact stored SQL statement for each recorded version:

| Recovered version | Recorded migration name | Stored SQL bytes |
|---|---|---:|
| `20261225210144` | `return_stock_generated_column_fix` | 34309 |
| `20261225210147` | `return_party_ledger_sync` | 34309 |
| `20261227064813` | `integration_dispatcher_vault_worker_token` | 2566 |
| `20261227065007` | `integration_worker_role_claim_compatibility` | 8111 |
| `20261228201343` | `secure_post_journal_entry_v3_authenticated_access` | 4491 |

The two return migrations at versions `20261225210144` and
`20261225210147` contain byte-for-byte identical SQL strings in the
production ledger. Both also match the existing repository return migration
body (the two earlier repository files have the same Git blob). This explains
the repeated names and body, but both recorded versions are retained as
separate historical entries.

The three other SQL statements were recovered directly from their corresponding
production ledger rows. This is stronger evidence than reconstructing their
effects from the live catalog. The recovered files preserve the SQL statement
text stored by Supabase; they do not recreate the original Git commit metadata
or prove the original source-file byte encoding outside that stored statement.

Recovery was read-only against production. No migration was applied, and no
migration-history row, production data, grant, or RLS policy was changed.

### Remaining verification boundary

The repository now contains the five missing historical versions. This repairs
the source-file gap, but does not by itself prove a full replay from an empty
database. The repository still lacks a trusted initial schema/bootstrap
baseline: its earliest migration assumes pre-existing application tables.
The safe next validation is a deterministic ordered replay in an isolated
database from a verified pre-migration baseline if one can be recovered, plus
the existing production-schema upgrade replay for forward migrations. Do not
claim clean-from-empty replay readiness until that baseline and replay pass.


## Function-level migration and live-catalog audit (2027-01-02)

The read-only production audit on branch
`windows-github-ui-redesign-2026-12-31`, commit
`535681743a388baa2bfbe05f0bb07c2e62b0caa0`, reports:

- 250 production migration-ledger rows and 252 repository migration files.
- Structural inventory passes: zero missing repository files, zero filename/name
  mismatches, zero duplicate repository versions, and two expected repository-only
  forward migrations.
- Three duplicate migration names remain in the production ledger; the historical
  entries were not deleted or merged.
- 204 migration bodies match after SQL normalization; 43 migration bodies still
  require historical-source review, with three additional order/layout-only
  candidates.
- 235 live function overloads were exported for the audit; all 235 have an
  explicit `search_path` configuration.
- Function comparison: 195 fully consistent; 29 definitions explained by later
  migration rewrite candidates; two worker-secret functions intentionally dropped
  by the recovery migration; one forward repository definition matches the live
  catalog; one repository-only balance-sheet change remains pending; four
  overload/source cases remain ambiguous.
- No unexplained live function-definition drift remains in this comparison.
  Three repository-vs-ledger function text differences were manually inspected:
  identical CASE branches, optional `AS` on a derived-table alias, and an
  equivalent negated boolean comparison. They are text differences, not a
  confirmed accounting-behavior divergence.

The audit is structural and function-focused, not proof that every table,
constraint, trigger, RLS policy, or storage policy matches every historical SQL
statement. Its overall content status therefore remains
`review_required`; do not declare the migration chain fully reconciled.

### Selected historical migration reapplication diff

The first comparison was captured after selected historical migrations were
reapplied to a schema snapshot that already contained their production effects.
It produced a 172,696-byte diff (3,095 lines), including older function bodies
and search-path settings. These changes occurred only in the disposable
`alqasemy_test` database; they are evidence that reapplying selected historical
migrations against the current production schema can regress later changes.
This artifact is retained as
`alqasemy-selected-migration-reapplication-diff-<commit>`, but it is not a
valid forward-upgrade result and must not be interpreted as production drift.

The workflow now removes the sales-revision concurrency fixture trigger,
function, and table before taking this historical-reapplication dump. The
PostgreSQL service is pinned to 17.11 to match the production server minor
version observed in the snapshot.

### Forward-only schema upgrade comparison

A separate `alqasemy_upgrade` database is restored from the production
schema-only snapshot. It receives only the two repository migrations absent
from the production ledger, in version order:

1. `20270101120000_align_balance_sheet_rpc_period_scope.sql`
2. `20270101130000_reconcile_missing_worker_and_journal_migration_effects.sql`
3. `20270102010000_require_configured_base_currency_for_ledger_reports.sql`

The workflow runs the reporting and worker-recovery contracts against this
forward-only database, then exports its schema and compares it with the
production snapshot. The artifact is
`alqasemy-forward-upgrade-schema-diff-<commit>`; it contains both schema
dumps, checksums, the unified diff, and a scope manifest. Differences are
retained for review rather than treated as automatic failure.

This is an upgrade replay from the current production schema, not a clean
replay from an empty database. The verified pre-migration bootstrap schema
remains unavailable, so the complete historical chain cannot yet be rebuilt
from zero. Both databases are isolated, schema-only, and perform no production
writes, data changes, or RLS changes.


The selected-migration reapplication diff is a diagnostic of historical
migration non-idempotence against a current schema snapshot. It is intentionally
separate from the forward-only artifact, which is the gate for evaluating the
two pending migrations.


## Strict base-currency guards for ledger reports (2027-01-02)

The forward-only reporting contract exposed a hardcoded YER fallback in
`get_party_ledger` (and the same fallback in `get_account_ledger`,
`rpc_get_party_balance`, and the pending balance-sheet correction). The
contract also contained a stale alias assertion for `e.pid`; the production
party-ledger definition uses `e.period_id`. The assertion now accepts either
period alias where historical reapplication differs, while the forward-only
base-currency contract verifies the current definitions explicitly.

The pending balance-sheet migration `20270101120000` now raises a clear
constraint-style error when the company base currency is missing instead of
silently substituting YER. The new forward migration
`20270102010000_require_configured_base_currency_for_ledger_reports.sql`
applies the same rule to account ledger, party ledger, and party balance RPC.
These changes preserve existing function signatures, security modes, search
paths, and grants; they do not alter historical migrations already recorded in
production, table data, or RLS.

The forward-only upgrade database now applies three pending migrations and
runs a dedicated `party_ledger_base_currency_guard_contract.sql` against all
four ledger/report functions before generating the schema diff. No production
migration has been applied.


### Historical function source reconciliation (2027-01-02)

A live-catalog comparison found three repository function bodies that differed from both the retained production migration statement and the current production function definition. The production definitions matched the retained historical statements. The repository migration files were therefore corrected at the function-block level to restore the recorded historical SQL for:

- `integration_private.api_company_set_webhook_endpoint_enabled` in migration `20261227064416`;
- `private.ensure_company_default_roles_v1` in migration `20261229232002`;
- `public.post_voucher_header_core_v1` in migration `20261226234722`.

No production function, data, schema, or RLS policy was changed. The forward migration `20270102010000_require_configured_base_currency_for_ledger_reports.sql` is explicitly allowlisted as a pending repository-only migration and is included in the isolated forward-upgrade workflow; it has not been applied to production.


### Preserve production grants in isolated schema replay (2027-01-02)

The schema-only snapshot and both isolated schema exports now retain PostgreSQL ACLs and default privileges instead of using `pg_dump --no-privileges`. The isolated databases create the Supabase roles referenced by those grants before restoring the snapshot. This is necessary for permission contracts to reflect production: the production catalog confirms `get_income_statement` and `get_cash_flow` deny `anon` and grant execution to `authenticated` and `service_role`. The previous schema-only export omitted those ACLs and therefore produced a false contract failure in the disposable database. This correction affects only CI's isolated environment and does not change production grants or RLS.


### Forward reconciliation of live permission and audit metadata (2027-01-02)

Read-only production catalog checks found two live states that were newer than their original migration records: `public.create_company_zakat_calculation(jsonb,jsonb)` is executable by `service_role` only (not `anon` or `authenticated`), and the live comment on `public.audit_log_trigger()` includes device/operation context and PostgREST request IP/user-agent context. The historical migration source was restored to the recorded SQL, and a new idempotent forward migration `20270102020000_reconcile_live_zakat_acl_and_audit_comment.sql` records those live states. Its isolated contract checks all three role permissions and the exact comment. No production function, ACL, comment, data, or RLS policy was changed during this work.

### Migration statement capture limitation

The production ledger row for `20261227133000_fix_purchase_return_historical_cost_snapshot` stores only a 69-byte function declaration, not the function body. It is not safe to replace the repository file with that truncated ledger value. The repository function definition was instead checked against the live PostgreSQL catalog and retained as the verified source representation; the historical body remains unavailable from the ledger. This is one of the explicit limitations preventing a claim of full clean replay.

### Schema comparison boundary

The production schema archive retains ACLs so isolated permission contracts can verify the real grants. Structural schema diffs are now generated from a same-server restored baseline and exclude ACLs, which are checked separately by the security contracts. This avoids false differences caused by owner rendering and the Supabase-versus-Debian PostgreSQL 17.11 catalog deparser. The forward-upgrade diff is expected to contain the reporting RPC changes from the pending ledger/currency migrations and the audit metadata reconciliation; it is not a full empty-database replay.


## Exact historical SQL reconciliation after ledger recovery (2027-01-02)

The full production migration statement comparison was rerun on branch
windows-github-ui-redesign-2026-12-31 after restoring the historical source
bodies. The source of truth was the read-only
supabase_migrations.schema_migrations.statements value for each applied
version. For each recovered file, both SHA-256 and the Git blob SHA were
verified against the statement retained in the production ledger.

Commit cefbb0169a1c5d2e837fb5f4f984b0588cd6db0e restores exactly 27 historical
migration files. No new migration version was created, no existing version
was renamed, and no production ledger row was changed.

### Post-recovery inventory result

- Production migration ledger rows: 250.
- Repository migration files: 254.
- Byte-exact file/ledger matches: 177.
- SQL-normalized matches: 239 (including the byte-exact matches).
- Function-object/order-layout-only candidates: 10. These have the same
  function object set and residual SQL; only ordering/layout differs.
- Unresolved SQL body differences: 0.
- Structural inventory: pass.
- Missing repository files: 0.
- Filename/name mismatches: 0.
- Duplicate repository version prefixes: 0.
- Unexpected repository-only migrations: 0.
- Four repository-only migrations remain as pending forward changes:
  - 20270101120000_align_balance_sheet_rpc_period_scope
  - 20270101130000_reconcile_missing_worker_and_journal_migration_effects
  - 20270102010000_require_configured_base_currency_for_ledger_reports
  - 20270102020000_reconcile_live_zakat_acl_and_audit_comment

Three duplicate migration names remain in the production ledger, each at its
recorded distinct versions. These historical rows were not deleted, merged,
or renamed.

### One documented historical-body limitation

The ledger row for
20261227133000_fix_purchase_return_historical_cost_snapshot contains only a
69-byte function declaration, not the original function body. The repository
file is 6,104 bytes and its current function definition matches the live
production catalog. The file was deliberately not replaced with the truncated
ledger declaration, and no missing historical SQL was fabricated.

### Live function comparison

The current catalog comparison classifies 235 function definitions as:
- 196 fully consistent with the latest repository and historical definitions.
- 30 explained by later migration rewrites.
- 2 intentional later drops documented by subsequent migrations.
- 4 pending repository function changes, represented by the four repository-only
  forward migrations above.
- 1 forward repository definition that matches the live catalog, associated
  with the incomplete historical statement described above.
- Two overload pairs were manually resolved at signature level and are
  protected by `migration_overload_signature_contract.sql`:
  - `public.convert_currency`: legacy 3-argument and company-scoped
    5-argument overloads, both defined in migration
    `20261226164315_company_scoped_currency_conversion_only`.
  - `public.get_trial_balance`: 6-argument as-of/period overload and
    3-argument date-range overload, both present in
    `20261225222321_reporting_ledger_trial_balance_integrity`; the
    3-argument overload is subsequently redefined by
    `20261225222430_fix_reporting_trial_balance_sql_ambiguity`.
  The live catalog contains exactly these signatures, with no unexpected
  overloads. The name-level report still labels them ambiguous because it
  groups by function name; the signature-level contract now closes that
  review item.

No unexplained live function-definition drift remains in this comparison.
The 10 order/layout-only migration candidates are not body differences and
were left unchanged.

### Verification and safety boundary

Database Integration run 53223233506 completed successfully on commit
cefbb0169a1c5d2e837fb5f4f984b0588cd6db0e. It passed the selected migration
contracts, transactional behavior tests, concurrency tests, and the
forward-only upgrade contracts from a schema-only production snapshot.
Flutter Analyze run 53223096777 also completed successfully on the parent
commit c5499323e0a7e3276b313c2005e716ab37efa73a; the subsequent commit changed
only SQL migration files, so no Dart source changed between those commits.

This remains a production-schema forward-upgrade test, not a clean-from-empty
rebuild. The repository still lacks an authoritative pre-2026-12-23 bootstrap
schema. The one truncated historical body and the two overload/source
ambiguities remain provenance/review limitations.

No production DDL, data, migration-history row, RLS policy, grant, or cron
configuration was changed during this reconciliation. The 27 file changes
were confined to repository source files and reproduce the exact SQL strings
already recorded in the production migration ledger.


## Signature-level overload reconciliation (2027-01-02)

The earlier signature-only SQL check counted the expected overloads but did not
compare each overload's body. It has been strengthened to verify each exact
identity signature independently, inspect the live function definition, and
assert the implementation and security/volatility attributes.

- `public.convert_currency`: the legacy three-argument overload and the
  company-scoped five-argument overload both match their latest repository
  definitions in `20261226172549_currency_rounding_policy.sql`. The company
  overload uses the company exchange-rate resolver and rounds in the target
  currency; the legacy overload refuses cross-currency conversion without
  company context.
- `public.get_trial_balance`: the six-argument as-of overload matches its
  historical definition. The three-argument date-range overload in the live
  catalog contains the strict configured-base-currency guard, while the
  historical ledger body in `20261225222430` predates that guard. The exact
  live catalog definition has therefore been recorded as the forward-only
  repository migration
  `20270102030000_reconcile_live_trial_balance_currency_guard.sql`.
- The isolated forward-upgrade workflow now applies that migration after the
  four previously pending forward migrations. The overload contract checks
  exact identity signatures, rejects unexpected extra overloads, and validates
  the key body invariants plus security/volatility attributes.
- The migration is repository-only pending work. It has not been applied to
  production. No production DDL, data, migration ledger row, grant, or RLS
  policy was changed.

The migration-ledger audit now compares the two overload sets by identity
signature instead of treating the function name as a single object. The
name-level summary may still report multiple overloads as ambiguous; the
signature-level result is the authoritative per-overload comparison.

### Rebuild gate remains closed

The overload work does not resolve the missing authoritative pre-migration
bootstrap schema or the truncated 69-byte historical statement for
`20261227133000`. The current production schema snapshot is suitable for
isolated forward-upgrade testing only. A clean-from-empty historical replay
must remain blocked until an authoritative baseline and a documented
disposition for the incomplete historical body are available and the replay
passes in a disposable database.


## Bootstrap baseline and truncated-body recovery (2027-01-02)

### Result: historical body recovered; pre-first-migration bootstrap baseline not found

This investigation separates two questions that must not be conflated:
1. Can the incomplete 69-byte ledger statement for migration
   `20261227133000_fix_purchase_return_historical_cost_snapshot` be
   reconstructed from independent source evidence?
2. Is there an authoritative schema snapshot from before the first recorded
   migration on 2026-12-23, sufficient to replay all migrations from an empty
   database?

The first question now has a documented, corroborated source recovery. The
second remains unresolved and is the hard blocker for a clean-from-empty replay.

#### 1. Recovery of migration 20261227133000

The production migration ledger row contains only 69 bytes for this version.
The repository file is not a fabricated replacement: its Git history records
the complete evolution of the source:

| Commit | UTC time | Evidence |
|---|---|---|
| `2de712b6e2d2a51327c5c88a07e2346522964a9b` | 2026-12-27 13:33:20 | Adds the full 156-line migration and purchase-return historical base-cost trigger. |
| `8a85e30e373cd4ff5aed78638e7b30cfb566f269` | 2026-12-27 14:03:43 | Adds `SECURITY DEFINER` and hardens `search_path` to `pg_catalog, public, pg_temp`; the intermediate edit has an incomplete dollar-quote delimiter. |
| `23da431bc0b27234a97443480d11a2e9d3db01f9` | 2026-12-27 14:07:05 | Corrects the delimiter to `AS $$`, restoring valid SQL. |

The current repository file is 5,719 UTF-8 bytes and has Git blob SHA
`8a3dac590012f21a224e441643185d977e91e85d`. Its function definition was
compared with the read-only production catalog definition of
`public.guard_purchase_return_source_line()`: the function body, security
definer setting, and hardened search path agree. The live function retains the
same source-line linkage, company ownership validation, base-currency cost
snapshot preference, historical discount/bonus allocation fallback, and
over-return quantity guard.

Disposition:
- Keep the full repository migration file unchanged as the recovered source.
- Classify the 69-byte production ledger row as a truncated historical record,
  not as the original migration body.
- Record the Git commit provenance and live-catalog corroboration; do not claim
  that the production ledger itself has been repaired or now contains the full
  body.
- Do not insert, update, delete, or repair the production migration-history row.

This is strong source and live-effect corroboration, but the commits are
unsigned GitHub commits. It is not a cryptographic signature from Supabase
proving which complete SQL text was submitted at deployment time.

#### 2. Search for a pre-2026-12-23 bootstrap schema

No authoritative pre-first-migration baseline was found in the accessible
project and repository sources:

- Supabase project `ALQASEMYSOFT` was created on 2026-04-09. The production
  migration inventory begins at `20261223110315`; no earlier recorded
  migration is available to supply the initial schema.
- The repository's root commit is
  `1a5b6eae31df18d400c6da06edf5f68126f27c3a`, dated 2026-12-26, with no
  parent commit. It imports an application snapshot and the migration files;
  it does not preserve the repository's pre-2026-12-23 Git history.
- The initial repository tree contains no standalone bootstrap schema,
  pre-migration `pg_dump`, or schema-only baseline artifact. The original
  Database Integration workflow instead exported the then-live production
  schema with `pg_dump --schema-only` and restored that snapshot before
  testing selected migrations. That is a forward-upgrade fixture, not an
  empty-database bootstrap.
- The first recorded migration,
  `20261223110315_wallet_account_id_store_wallet_number_as_text`, executes
  `ALTER TABLE public.wallet_payments`. The next migration replaces an
  existing `public.post_journal_entry_v3` and references existing
  `user_profiles`, `company_branches`, `user_branches`,
  `journal_entries`, and `post_journal_entry_v2`. These are explicit
  dependencies on schema objects that predate the migration sequence.
- The only Supabase development branch exposed by the project is named
  `main`; its status is `MIGRATIONS_FAILED`, and it has
  `with_data=false`. It is not an authoritative bootstrap baseline and is
  not used as one.
- The earlier repository path `manastalnajah/ALQASEMY-SOFT` was not
  accessible through the connected GitHub account during this investigation;
  no baseline was inferred from that inaccessible location.

#### 3. Rebuild gate and required evidence

A clean-from-empty replay remains **BLOCKED**. Do not run a claimed full
historical replay by substituting the current production schema snapshot: that
would merely repeat the already-tested forward-upgrade scenario.

To unblock the rebuild, obtain one independently verifiable artifact created
before `20261223110315`, such as:
- a schema-only PostgreSQL dump of the project before the first recorded
  migration, with capture date and SHA-256;
- the original bootstrap DDL/source repository that created the initial
  Supabase schema; or
- a provider backup/export from a point before the first migration, restored
  into a disposable project and exported as schema-only.

The artifact must include the schemas, extensions, enum/domain types,
functions, triggers, constraints, indexes, and required Supabase role/auth
prerequisites needed by the migrations. Its provenance and capture time must
be documented. A current production dump, a branch marked
`MIGRATIONS_FAILED`, or a reconstructed schema inferred from today's catalog
does not satisfy this requirement.

Once an authoritative baseline is available, the clean replay must:
1. Initialize an empty disposable PostgreSQL/Supabase-compatible database
   with only the documented platform prerequisites.
2. Restore the verified bootstrap schema, then apply every repository
   migration in timestamp order, including the recovered
   `20261227133000` body and all later migrations.
3. Stop on the first migration failure; do not skip or manually patch a
   migration to make the replay appear successful.
4. Run the full accounting, inventory, currency, document-revision,
   idempotency, concurrency, RLS/grant, and function-signature contracts.
5. Compare the resulting schema with a separately captured production
   schema snapshot, classifying intentional forward-only changes separately
   from unexplained drift.
6. Archive the baseline checksum, migration-by-migration log, contract
   results, and structural comparison.

Until those conditions pass, production migration deployment and a
"migration chain fully safe" declaration remain prohibited. No production
DDL, data, migration-history row, RLS policy, grant, or cron configuration
was changed during this investigation.
