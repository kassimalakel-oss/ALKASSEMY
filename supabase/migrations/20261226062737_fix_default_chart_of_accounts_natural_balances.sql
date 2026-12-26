-- Ensure every newly created company's default chart of accounts receives its natural balance.
-- Contra accounts use the opposite normal balance. Existing balances and journal entries are untouched.
CREATE OR REPLACE FUNCTION public.setup_company_default_accounts()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    -- إدخال كافة الحسابات الافتراضية للشركة الجديدة (NEW.id)
    INSERT INTO public.chart_of_accounts 
    (id, company_id, code, name, name_ar, type, is_parent, is_contra, is_active)
    VALUES 
    (gen_random_uuid(), NEW.id, '1', 'Assets', 'الأصول', 'asset', true, false, true),
    (gen_random_uuid(), NEW.id, '11', 'Current Assets', 'الأصول المتداولة', 'asset', true, false, true),
    (gen_random_uuid(), NEW.id, '1100', 'Cash', 'الصندوق', 'asset', false, false, true),
    (gen_random_uuid(), NEW.id, '1110', 'Bank', 'البنك', 'asset', false, false, true),
    (gen_random_uuid(), NEW.id, '1120', 'Petty Cash', 'عهدة نقدية', 'asset', false, false, true),
    (gen_random_uuid(), NEW.id, '1200', 'Inventory', 'المخزون', 'asset', false, false, true),
    (gen_random_uuid(), NEW.id, '1300', 'Accounts Receivable', 'العملاء', 'asset', false, false, true),
    (gen_random_uuid(), NEW.id, '1400', 'Prepaid Expenses', 'مصاريف مدفوعة مقدماً', 'asset', false, false, true),
    (gen_random_uuid(), NEW.id, '15', 'Fixed Assets', 'الأصول الثابتة', 'asset', true, false, true),
    (gen_random_uuid(), NEW.id, '1510', 'Land', 'الأراضي', 'asset', false, false, true),
    (gen_random_uuid(), NEW.id, '1520', 'Buildings', 'المباني', 'asset', false, false, true),
    (gen_random_uuid(), NEW.id, '1530', 'Equipment', 'المعدات', 'asset', false, false, true),
    (gen_random_uuid(), NEW.id, '1540', 'Vehicles', 'المركبات', 'asset', false, false, true),
    (gen_random_uuid(), NEW.id, '1590', 'Accumulated Depreciation', 'مجمع الإهلاك', 'asset', false, true, true),
    (gen_random_uuid(), NEW.id, '2', 'Liabilities', 'الخصوم', 'liability', true, false, true),
    (gen_random_uuid(), NEW.id, '21', 'Current Liabilities', 'الخصوم المتداولة', 'liability', true, false, true),
    (gen_random_uuid(), NEW.id, '2100', 'Accounts Payable', 'الموردين', 'liability', false, false, true),
    (gen_random_uuid(), NEW.id, '2110', 'Notes Payable', 'أوراق دفع', 'liability', false, false, true),
    (gen_random_uuid(), NEW.id, '2120', 'Accrued Expenses', 'مصاريف مستحقة', 'liability', false, false, true),
    (gen_random_uuid(), NEW.id, '2130', 'Salaries Payable', 'رواتب مستحقة', 'liability', false, false, true),
    (gen_random_uuid(), NEW.id, '2140', 'Tax Payable', 'ضرائب مستحقة', 'liability', false, false, true),
    (gen_random_uuid(), NEW.id, '25', 'Long-term Liabilities', 'الخصوم طويلة الأجل', 'liability', true, false, true),
    (gen_random_uuid(), NEW.id, '2510', 'Long-term Loans', 'قروض طويلة الأجل', 'liability', false, false, true),
    (gen_random_uuid(), NEW.id, '3', 'Equity', 'حقوق الملكية', 'equity', true, false, true),
    (gen_random_uuid(), NEW.id, '3100', 'Capital', 'رأس المال', 'equity', false, false, true),
    (gen_random_uuid(), NEW.id, '3200', 'Retained Earnings', 'الأرباح المحتجزة', 'equity', false, false, true),
    (gen_random_uuid(), NEW.id, '3300', 'Drawings', 'مسحوبات شخصية', 'equity', false, true, true),
    (gen_random_uuid(), NEW.id, '3400', 'Current Year Profit/Loss', 'أرباح/خسائر العام الحالي', 'equity', false, false, true),
    (gen_random_uuid(), NEW.id, '4', 'Revenues', 'الإيرادات', 'revenue', true, false, true),
    (gen_random_uuid(), NEW.id, '4000', 'Sales Revenue', 'إيرادات المبيعات', 'revenue', false, false, true),
    (gen_random_uuid(), NEW.id, '4010', 'Sales Returns', 'مرتجع المبيعات', 'revenue', false, true, true),
    (gen_random_uuid(), NEW.id, '4020', 'Sales Discounts', 'خصم المبيعات', 'revenue', false, true, true),
    (gen_random_uuid(), NEW.id, '4100', 'Service Revenue', 'إيرادات الخدمات', 'revenue', false, false, true),
    (gen_random_uuid(), NEW.id, '4200', 'Other Revenue', 'إيرادات أخرى', 'revenue', false, false, true),
    (gen_random_uuid(), NEW.id, '5', 'Expenses', 'المصروفات', 'expense', true, false, true),
    (gen_random_uuid(), NEW.id, '5000', 'Cost of Goods Sold', 'تكلفة البضاعة المباعة', 'expense', false, false, true),
    (gen_random_uuid(), NEW.id, '5010', 'Purchase Returns', 'مرتجع المشتريات', 'expense', false, true, true),
    (gen_random_uuid(), NEW.id, '5100', 'Salaries and Wages', 'الرواتب والأجور', 'expense', false, false, true),
    (gen_random_uuid(), NEW.id, '5200', 'Rent Expense', 'مصاريف الإيجار', 'expense', false, false, true),
    (gen_random_uuid(), NEW.id, '5300', 'Utilities', 'المرافق (كهرباء، ماء)', 'expense', false, false, true),
    (gen_random_uuid(), NEW.id, '5400', 'Office Supplies', 'لوازم مكتبية', 'expense', false, false, true),
    (gen_random_uuid(), NEW.id, '5500', 'Maintenance', 'صيانة', 'expense', false, false, true),
    (gen_random_uuid(), NEW.id, '5600', 'Insurance', 'تأمين', 'expense', false, false, true),
    (gen_random_uuid(), NEW.id, '5700', 'Depreciation Expense', 'مصاريف الإهلاك', 'expense', false, false, true),
    (gen_random_uuid(), NEW.id, '5800', 'Marketing', 'تسويق وإعلان', 'expense', false, false, true),
    (gen_random_uuid(), NEW.id, '5900', 'Other Expenses', 'مصاريف أخرى', 'expense', false, false, true);


    -- Apply the natural balance to every default account, including contra accounts.
    UPDATE public.chart_of_accounts
    SET normal_balance = CASE
        WHEN type IN ('asset', 'expense') THEN
            CASE WHEN COALESCE(is_contra, false) THEN 'credit' ELSE 'debit' END
        WHEN type IN ('liability', 'equity', 'revenue') THEN
            CASE WHEN COALESCE(is_contra, false) THEN 'debit' ELSE 'credit' END
        ELSE 'debit'
    END,
    updated_at = now()
    WHERE company_id = NEW.id;

    RETURN NEW;
END;
$function$

