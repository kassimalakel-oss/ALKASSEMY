// lib/config/supabase_config.dart
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  // 🔐 مفاتيح Supabase
  static const String supabaseUrl = 'https://llrgiomzyryyswzxtfan.supabase.co';
  static const String supabaseAnonKey =
      'sb_publishable_jx0bAjAHlGiKcNJLpU19ww_KXKbAc9n';

  // ✅ اختصار للـ URL
  static String get url => supabaseUrl;

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabaseAnonKey,
    );
  }

  static SupabaseClient get client => Supabase.instance.client;

  static const String tableUsers =
      'users'; // TODO_MISSING: لا يوجد "public.users" (يوجد auth.users خارج public)
  static const String tableUserProfiles = 'user_profiles';
  static const String tableCompanies = 'companies';
  static const String tableBranches = 'company_branches';
  static const String tableUserBranches = 'user_branches';
  static const String tableUserCompanies = 'companies'; // alias لجدول companies
  static const String tableCompanySettings = 'company_settings';
  static const String tableBranchSettings =
      'branch_settings'; // TODO_MISSING: لا يوجد public.branch_settings

  // ✅ جداول الأدوار والصلاحيات
  static const String tableRoles = 'roles';
  static const String tablePermissions = 'permissions';
  static const String tableRolePermissions = 'role_permissions';
  static const String tableUserRoles =
      'user_roles'; // TODO_MISSING: لا يوجد public.user_roles ضمن النتائج الحالية

  // ✅ جداول المشتريات
  static const String tablePurchases = 'purchases';
  static const String tablePurchaseItems = 'purchase_items';
  static const String tablePurchaseReturns =
      'purchase_returns'; // TODO_MISSING؟: ظهر "purchase_returns" موجود فعلاً
  static const String tablePurchaseReturnItems =
      'purchase_return_items'; // TODO_MISSING: لا يوجد public.purchase_return_items
  static const String tableSuppliers = 'suppliers';

  // ✅ جداول المبيعات
  static const String tableSalesInvoices = 'sales_invoices';
  static const String tableSalesInvoiceItems = 'sales_invoice_items';
  static const String tableSalesReturns =
      'sales_returns'; // TODO_MISSING؟: ظهر "sales_returns" موجود فعلاً
  static const String tableSalesReturnItems =
      'sales_return_items'; // TODO_MISSING: لا يوجد public.sales_return_items
  static const String tableCustomers = 'customers';

  // ✅ جداول المخزون
  static const String tableWarehouses = 'warehouses';
  static const String tableProducts = 'products';
  static const String tableProductUoms = 'product_uoms';
  static const String tableUnits =
      'units'; // TODO_MISSING: لا يوجد public.units
  static const String tableStockMovements = 'stock_movements';
  static const String tableInventoryCounts = 'inventory_counts'; // TODO_MISSING
  static const String tableInventoryCountItems =
      'inventory_count_items'; // TODO_MISSING
  static const String tableBranchInventory = 'branch_inventory';

  // ملاحظة: توجد أيضًا جداول مشابهة في قاعدة البيانات قد تكون جزء من المخزون:
  // - opening_stock
  // - ledger_entries
  // - warehouse_inventory
  // - product_stock
  // - stock_transfers
  // لكنها ليست ضمن أسماء الكود الحالية لديك.

  // ✅ جداول المحاسبة
  static const String tableChartOfAccounts = 'chart_of_accounts';
  static const String tableJournalEntries = 'journal_entries';
  static const String tableJournalEntryDetails =
      'journal_details'; // ✅ تصحيح (كان: journal_entry_details)
  static const String tableJournalDetails =
      'journal_details'; // ملاحظة: لدي جدول واحد للتفاصيل journal_details

  // 🆕 جداول الفترات المالية
  static const String tableFiscalPeriods = 'fiscal_periods';
  static const String tableFiscalPeriodSettings =
      'fiscal_period_settings'; // TODO_MISSING
  static const String tableClosingEntries = 'closing_entries'; // TODO_MISSING

  // 🆕 جداول الصناديق (Cash Boxes)
  static const String tableCashBoxes = 'cash_boxes';
  static const String tableCashBoxTransactions = 'cash_box_transactions';
  static const String tableCashBoxClosing =
      'cash_box_closings'; // ✅ تصحيح (كان: cash_box_closing)
  static const String tableCashBoxSettings =
      'cash_box_settings'; // TODO_MISSING

  // 🆕 جداول مراكز التكلفة (Cost Centers)
  static const String tableCostCenters = 'cost_centers';
  static const String tableCostCenterTransactions =
      'cost_center_transactions'; // TODO_MISSING
  static const String tableCostCenterBudget =
      'cost_center_budget'; // TODO_MISSING

  // 🆕 جداول الفروع المتقدمة (Branches)
  static const String tableBranchCostCenters =
      'branch_cost_centers'; // TODO_MISSING
  static const String tableBranchCashBoxes =
      'branch_cash_boxes'; // TODO_MISSING

  // ✅ جداول السندات
  static const String tableReceiptVouchers = 'receipt_vouchers';
  static const String tableReceiptVoucherDetails =
      'receipt_voucher_details'; // TODO_MISSING: لا يوجد public.receipt_voucher_details ضمن النتائج الحالية
  static const String tablePaymentVouchers = 'payment_vouchers';
  static const String tablePaymentVoucherDetails =
      'payment_voucher_details'; // TODO_MISSING؟ (لم يظهر public.payment_voucher_details في list_tables)
  static const String tableJournalVouchers = 'journal_vouchers'; // TODO_MISSING
  static const String tableJournalVoucherDetails =
      'journal_voucher_details'; // TODO_MISSING

  // ✅ جداول المدفوعات والخزائن
  static const String tablePayments = 'payments';
  static const String tablePaymentTransactions = 'payment_transactions';
  static const String tableCashRegisters = 'cash_registers'; // TODO_MISSING
  static const String tableBankAccounts = 'bank_accounts'; // TODO_MISSING
  static const String tableChecks = 'checks'; // TODO_MISSING

  // ✅ جداول الموارد البشرية
  static const String tableEmployees = 'employees';
  static const String tableDepartments =
      'departments'; // TODO_MISSING: لم يظهر public.departments
  static const String tablePositions =
      'positions'; // TODO_MISSING: لم يظهر public.positions
  static const String tableAttendance =
      'attendance'; // TODO_MISSING: لم يظهر public.attendance
  static const String tablePayroll = 'payrolls'; // ✅ تصحيح (كان: payroll)
  // ملاحظة: توجد payroll_details و payrolls لدي:
  // - payroll_details
  // إن أردتها:
  static const String tablePayrollDetails = 'payroll_details';

  // ✅ جداول الإعدادات
  static const String tableCurrencies = 'currencies';
  static const String tableTaxSettings = 'tax_settings';
  static const String tablePaymentMethods = 'payment_methods'; // TODO_MISSING
  static const String tableDocumentNumbering =
      'document_numbering'; // TODO_MISSING

  // 🆕 جداول العملات (نظام العملات الاحترافي)
  static const String tableCompanyExchangeRates = 'company_exchange_rates';
  static const String tableExchangeRateHistory = 'exchange_rate_history';
  static const String tableExchangeRateTypes =
      'exchange_rate_types'; // TODO_MISSING
  static const String tableExchangeRateProviders =
      'exchange_rate_providers'; // TODO_MISSING
  static const String tableCompanyCurrencySettings =
      'company_currency_settings'; // TODO_MISSING

  // ✅ جداول التدقيق والأمان
  static const String tableAuditLogs = 'audit_logs';
  static const String tableUserActivities = 'user_activities'; // TODO_MISSING
  static const String tableLoginAttempts = 'login_attempts'; // TODO_MISSING
  static const String tableUserSessions = 'user_sessions'; // TODO_MISSING

  // ✅ جداول الإشعارات والبريد
  static const String tableEmailLogs = 'email_logs'; // TODO_MISSING
  static const String tableVerificationTokens =
      'verification_tokens'; // TODO_MISSING
  static const String tableUserInvitations = 'user_invitations'; // TODO_MISSING
  static const String tableNotifications = 'notifications';
  static const String tableUserNotifications =
      'user_notifications'; // TODO_MISSING

  // ✅ جداول النسخ الاحتياطي
  static const String tableBackupHistory = 'backup_history'; // TODO_MISSING
  static const String tableSystemLogs = 'system_logs';

  // 🆕 جداول الاشتراكات
  static const String tableSubscriptionPlans = 'subscription_plans';
  static const String tableCompanySubscriptions = 'company_subscriptions';
  static const String tableSubscriptionInvoices =
      'subscription_invoices'; // TODO_MISSING
  static const String tableSubscriptionHistory =
      'subscription_history'; // TODO_MISSING (الموجود: subscription_history موجود حسب النتائج لكن كـ rls_enabled true و rows 0)
  // إذا أردت الاسم مطابقًا لما ظهر لدي:
  static const String tableSubscriptionHistoryActual = 'subscription_history';

  static const String tableSubscriptionNotifications =
      'subscription_notifications'; // TODO_MISSING
  static const String tableSubscriptionPayments = 'subscription_payments';

  // ============================================================
  // أسماء دوال RPC (Stored Procedures)
  // ============================================================

  // دوال المستخدمين والصلاحيات
  static const String rpcGetUserCompanies = 'get_user_companies';
  static const String rpcGetUserBranches = 'get_user_branches';
  static const String rpcGetUserPermissions = 'get_user_permissions';
  static const String rpcSwitchCompany = 'switch_company';
  static const String rpcSwitchBranch = 'switch_branch';

  // دوال التقارير
  static const String rpcGetTrialBalance = 'get_trial_balance';
  static const String rpcGetProfitLoss = 'get_profit_loss';
  static const String rpcGetBalanceSheet = 'get_balance_sheet';
  static const String rpcGetInventoryReport = 'get_inventory_report';

  // 🆕 دوال العملات (نظام العملات الاحترافي)
  static const String rpcGetExchangeRate = 'get_exchange_rate';
  static const String rpcConvertCurrency = 'convert_currency';
  static const String rpcSyncExchangeRateFromHistory =
      'sync_currency_exchange_rate_from_history';
  static const String rpcGetCompanyBaseCurrency = 'get_company_base_currency';

  // 🆕 دوال الصناديق (Cash Boxes)
  static const String rpcGetCashBoxBalance = 'get_cash_box_balance';
  static const String rpcGetCashBoxTransactions = 'get_cash_box_transactions';
  static const String rpcCloseCashBox = 'close_cash_box';
  static const String rpcReopenCashBox = 'reopen_cash_box';

  // 🆕 دوال الفترات المالية
  static const String rpcGetPeriodSummary = 'get_period_summary';
  static const String rpcGetPeriodTransactions = 'get_period_transactions';
  static const String rpcClosePeriod = 'close_period';
  static const String rpcReopenPeriod = 'reopen_period';

  // ============================================================
  // إعدادات التخزين (Storage Buckets)
  // ============================================================

  static const String bucketCompanyLogos = 'company_logos';
  static const String bucketProductImages = 'product_images';
  static const String bucketUserAvatars = 'user_avatars';
  static const String bucketDocuments = 'documents';
  static const String bucketBackups = 'backups';
  static const String bucketCompanyBackups = 'company-backups';

  // ============================================================
  // حالات النظام
  // ============================================================

  // حالات المستخدم
  static const String userStatusActive = 'active';
  static const String userStatusInactive = 'inactive';
  static const String userStatusSuspended = 'suspended';
  static const String userStatusPending = 'pending';

  // حالات الشركة
  static const String companyStatusActive = 'active';
  static const String companyStatusInactive = 'inactive';
  static const String companyStatusSuspended = 'suspended';
  static const String companyStatusTrial = 'trial';
  static const String companyStatusExpired = 'expired';

  // حالات الفرع
  static const String branchStatusActive = 'active';
  static const String branchStatusInactive = 'inactive';
  static const String branchStatusClosed = 'closed';

  // حالات الصندوق
  static const String cashBoxStatusActive = 'active';
  static const String cashBoxStatusClosed = 'closed';
  static const String cashBoxStatusSuspended = 'suspended';

  // حالات الفترة المالية
  static const String periodStatusOpen = 'open';
  static const String periodStatusClosed = 'closed';
  static const String periodStatusLocked = 'locked';

  // 🆕 أنواع العملات وأنواع الأسعار
  static const String rateTypeSpot = 'SPOT';
  static const String rateTypeBuy = 'BUY';
  static const String rateTypeSell = 'SELL';
  static const String rateTypeAverage = 'AVERAGE';
  static const String rateTypeManual = 'MANUAL';
  static const String rateTypeClosing = 'CLOSING';

  static const String currencySourceManual = 'MANUAL';
  static const String currencySourceECB = 'ECB';
  static const String currencySourceExchangeRateAPI = 'EXCHANGE_RATE_API';
  static const String currencySourceOpenERAPI = 'OPEN_ER_API';

  // أنواع الصناديق
  static const String cashBoxTypeMain = 'main';
  static const String cashBoxTypeSecondary = 'secondary';
  static const String cashBoxTypePOS = 'pos';
  static const String cashBoxTypePetty = 'petty';

  // أنواع الفترات المالية
  static const String periodTypeMonthly = 'monthly';
  static const String periodTypeQuarterly = 'quarterly';
  static const String periodTypeYearly = 'yearly';
  static const String periodTypeCustom = 'custom';

  // أنواع مراكز التكلفة
  static const String costCenterTypeOperational = 'operational';
  static const String costCenterTypeProject = 'project';
  static const String costCenterTypeDepartment = 'department';
  static const String costCenterTypeService = 'service';
}
