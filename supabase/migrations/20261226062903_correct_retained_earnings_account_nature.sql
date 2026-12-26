-- Retained earnings is an equity account with a credit normal balance.
-- This migration corrects existing active 3200 accounts without changing balances or journal entries.
UPDATE public.chart_of_accounts
SET normal_balance = 'credit',
    updated_at = now()
WHERE code = '3200'
  AND type = 'equity'
  AND COALESCE(is_active, true) = true
  AND COALESCE(is_contra, false) = false
  AND normal_balance IS DISTINCT FROM 'credit';
