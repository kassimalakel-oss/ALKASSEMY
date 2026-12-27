# Inbound integration processing

The inbound webhook receiver persists signed events. A separate worker claims durable jobs every minute.

## Canonical master-data event types

- `customer.created`, `customer.updated`, `customer.upsert`
- `crm.customer.created`, `crm.customer.updated`
- `supplier.created`, `supplier.updated`, `supplier.upsert`
- `crm.supplier.created`, `crm.supplier.updated`
- `product.created`, `product.updated`, `product.upsert`
- `catalog.product.created`, `catalog.product.updated`

The entity is read from `payload.data`, then `payload.object`, then the payload root. It must include a stable `external_id` (or `id`), a company-local `code` (products may use `sku`), and `name` (or `display_name`).

Only descriptive fields are mapped. Customer/supplier balances and credit balances are never imported. Product quantity, stock movements, and purchase cost are never imported through this adapter; stock must flow through inventory receipt/adjustment paths.

External identity is linked by integration + entity type + external ID. Company scope is checked at every step. Replays are idempotent. The adapter never merges an unlinked local record merely because its code matches; a code collision is rejected for explicit mapping rather than overwriting local master data.

## Financial events

Invoice, return, and voucher events are captured in `integration_private.inbound_financial_documents`. Staging is idempotent by both event ID and (integration, document kind, external document ID).

### Purchase invoice adapter

Purchase invoices have an explicit, user-approved import path:

1. An integration manager configures the integration's default active branch and warehouse, with an optional cash box.
2. The provider sends a canonical object under `payload.data` (or `payload.object`) containing:
   - `external_document_id`
   - `supplier_external_id`
   - `date` (ISO date), optional `due_date`
   - `currency` (three-letter code; defaults to the company's base currency)
   - optional `discount_percent`, `bonus_percent`, `bonus_amount`, `tax_rate`, `paid_amount`, `payment_method`, `notes`
   - `items[]` with `external_product_id`, stable `external_line_id`, `quantity`, `unit_price`, optional `discount_percent`, `discount_amount`, `tax_rate`, `expiry_date`
3. Supplier and product external IDs must already resolve through `external_object_links`; suppliers must also have their unified `parties` dimension.
4. A user with the company's purchase-create permission explicitly imports the staged invoice from the integration screen.
5. The server resolves the company's exchange rate, recomputes all line/header discounts, bonus, tax and totals, builds the canonical payload, then calls `sync_purchase_invoice_create_v1` using the current authenticated actor and the staged document UUID as its idempotency key.
6. The purchase, stock movement, and journal posting happen in the same atomic database transaction. A failure rolls back all effects and leaves the inbound document unposted. Successful imports are marked posted and replay safely returns the stored result.

Imported ERP writes set a transaction-local source-integration ID. Master-data, financial-document, and stock-movement events are suppressed only for that source integration; other subscribed integrations can still receive the resulting ERP event. This prevents echo loops without blocking cross-provider fan-out.

### Sales invoice adapter

Sales invoices are imported through `integration_import_financial_document_v2` and the existing atomic `sync_sales_invoice_create_v1` path.

- Canonical fields: `external_document_id`, `customer_external_id`, `date`, optional `due_date`, `currency`, `discount_percent`, `bonus_percent`, `bonus_amount`, `tax_rate`, `paid_amount`, `payment_method`, `notes`; each `items[]` entry requires `external_product_id`, a stable `external_line_id`, `quantity`, and `unit_price`.
- Customer and product IDs must resolve through the company's provider-scoped master mappings. Every line ID is stored as a document-scoped key (`external_document_id:external_line_id`) and persisted on the ERP line for future return matching.
- Before posting, the adapter locks product/warehouse balances and previews the same FEFO batch sequence used by the stock movement allocator. It calculates the line's weighted historical base-currency cost from the actual remaining batch allocations, including preceding lines for repeated products. The ERP core then posts those snapshots, stock movements, COGS and journal in one transaction. The provider cannot submit or override cost.
- The adapter refuses any line whose quantity cannot be fully covered by known batch allocations. It does not silently price legacy/untracked stock. It currently accepts sales documents dated today only: the stock movement ledger does not yet expose an independent effective-date dimension for reconstructing a reliable historical warehouse state for arbitrary backdated imports.
- Payment allocation is explicit: `credit` requires no cash account; `cash` requires the configured default cashbox; `bank` uses the company's active/postable bank account mapping (code `1110`). A paid document without a supported method/account is rejected.

### Return adapters

Sales and purchase returns are now importable only against a previously imported source document and its exact source line identity.

- Canonical header requires `external_document_id` and `original_external_document_id` (purchase providers may use `purchase_external_document_id`); `items[]` requires `external_line_id` and positive `quantity`.
- The adapter resolves the source document and line through the private external-document link table, derives unit price, discount and tax from the original line, and calls the existing atomic sales/purchase return core.
- The source-line guard serializes concurrent returns, enforces the remaining quantity ceiling, and restores/consumes historical inventory cost through the existing batch-aware stock engine. Sales return COGS reversal and purchase return inventory-asset reduction remain part of the same atomic transaction.
- A return without a mapped source line, a cross-document line, or a quantity above the remaining source quantity is rejected. Return vouchers are credited to the source party; no arbitrary cash refund is inferred.

### Receipt and payment voucher adapters

Receipt and payment vouchers are importable only when tied to a mapped customer or supplier.

- Canonical fields: `external_document_id`, `customer_external_id` for receipts or `supplier_external_id` for payments, `date`, positive `amount`, `currency`, and explicit `payment_method`; optional `reference_number`, `bank_name`, and `notes`.
- Party counter-account is resolved from the ERP party/account configuration. Cash requires the configured cashbox; bank/check/card methods use the company's configured bank posting path. The atomic voucher core enforces create/approve permissions, branch/fiscal-period rules, balance, party projection and journal linkage.
- Non-party vouchers requiring a free-form counter-account are intentionally not importable until an explicit per-integration account mapping is configured. The adapter never guesses one.

### Atomicity, retries and idempotency

All six financial kinds (purchase invoice, sales invoice, sales return, purchase return, receipt voucher, payment voucher) use the staged document UUID as the ERP operation ID. The import RPC is authenticated-user only; the webhook worker never posts financial documents. ERP document, journal, stock movement, party transaction, source-line mapping and staged-document status changes commit or roll back together. Replaying a completed import returns the stored result with `duplicate=true`. A reused provider document/line identity cannot silently be rebound to another ERP row.

## Runtime and security

- Edge Function: `integration-inbound-worker`
- Cron: every minute, separate from the outbound dispatcher
- Worker auth: private random Vault token, never a client key
- Internal RPCs: service_role only
- Private tables: RLS enabled, no direct anon/authenticated grants or policies
