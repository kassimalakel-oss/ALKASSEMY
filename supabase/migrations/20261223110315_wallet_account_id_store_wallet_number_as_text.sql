-- Store the destination wallet account number as text.
-- Applied to Supabase project llrgiomzyryyswzxtfan.
-- The Flutter payment dialog sends account numbers such as One Cash numbers,
-- not UUID identifiers for rows in a wallet_accounts table.
ALTER TABLE public.wallet_payments
  ALTER COLUMN wallet_account_id TYPE text
  USING wallet_account_id::text;
