// lib/providers/permission_provider.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../services/auth_service.dart';
import '../services/permission_service.dart';
import '../services/role_service.dart';

class PermissionProvider extends ChangeNotifier {
  final AuthService _authService;
  final SupabaseClient _supabase = SupabaseConfig.client;

  List<String> _userPermissions = [];
  String? _currentUserId;
  bool _isLoading = false;
  String? _userRole;
  String? _userRoleId;
  String? _companyId;

  List<String> get userPermissions => _userPermissions;
  bool get isLoading => _isLoading;

  String? get userRole => _authService.userRole ?? _userRole;
  String? get userRoleId => _userRoleId;
  String? get companyId => _companyId;

  // Company administrator status is distinct from platform administration.
  // Admin users receive only the permissions explicitly assigned to their role.
  bool get isAdmin => _authService.isAdmin;

  // The platform account is identified by the trusted profile classification,
  // never by the company role name "admin".
  bool get isSuperAdmin => _authService.isSuperAdmin || _authService.isOwner;

  bool hasPermission(String permissionKey) {
    if (isSuperAdmin) return true;
    return _userPermissions.contains(permissionKey);
  }

  bool hasScreenPermission(String module, String action) {
    final key = '$module.$action';
    return hasPermission(key);
  }

  // ============================================================
  // 📊 لوحة التحكم
  // ============================================================
  bool get canViewDashboard => hasPermission('dashboard.view');

  // ============================================================
  // 📚 الحسابات
  // ============================================================
  bool get canViewAccounts => hasPermission('accounts.view');
  bool get canCreateAccount => hasPermission('accounts.create');
  bool get canUpdateAccount => hasPermission('accounts.update');
  bool get canDeleteAccount => hasPermission('accounts.delete');

  // ============================================================
  // 📝 القيود المحاسبية
  // ============================================================
  bool get canViewJournal => hasPermission('journals.view');
  bool get canCreateJournal => hasPermission('journals.create');
  bool get canUpdateJournal => hasPermission('journals.edit');
  bool get canDeleteJournal => hasPermission('journals.delete');
  bool get canApproveJournal => hasPermission('journals.approve');

  // ============================================================
  // 🆕 سندات القيد
  // ============================================================
  bool get canViewJournalVouchers => hasPermission('journal_vouchers.view');
  bool get canCreateJournalVoucher => hasPermission('journal_vouchers.create');

  // ============================================================
  // 🛒 المبيعات
  // ============================================================
  bool get canViewSales => hasPermission('sales.view');
  bool get canCreateSale => hasPermission('sales.create');
  bool get canUpdateSale => hasPermission('sales.update');
  bool get canDeleteSale => hasPermission('sales.delete');

  // ============================================================
  // 🆕 مرتجعات المبيعات
  // ============================================================
  bool get canViewSalesReturns => hasPermission('sales_returns.view');
  bool get canCreateSalesReturn => hasPermission('sales_returns.create');
  bool get canDeleteSalesReturn => hasPermission('sales_returns.delete');

  // ============================================================
  // 📦 المشتريات
  // ============================================================
  bool get canViewPurchases => hasPermission('purchases.view');
  bool get canCreatePurchase => hasPermission('purchases.create');
  bool get canUpdatePurchase => hasPermission('purchases.update');
  bool get canDeletePurchase => hasPermission('purchases.delete');

  // ============================================================
  // 🆕 مرتجعات المشتريات
  // ============================================================
  bool get canViewPurchaseReturns => hasPermission('purchase_returns.view');
  bool get canCreatePurchaseReturn => hasPermission('purchase_returns.create');
  bool get canDeletePurchaseReturn => hasPermission('purchase_returns.delete');

  // ============================================================
  // 📦 المنتجات
  // ============================================================
  bool get canViewProducts => hasPermission('products.view');
  bool get canCreateProduct => hasPermission('products.create');
  bool get canUpdateProduct => hasPermission('products.update');
  bool get canDeleteProduct => hasPermission('products.delete');

  // ============================================================
  // 👥 العملاء
  // ============================================================
  bool get canViewCustomers => hasPermission('customers.view');
  bool get canCreateCustomer => hasPermission('customers.create');
  bool get canUpdateCustomer => hasPermission('customers.update');
  bool get canDeleteCustomer => hasPermission('customers.delete');

  // ============================================================
  // 🚚 الموردين
  // ============================================================
  bool get canViewSuppliers => hasPermission('suppliers.view');
  bool get canCreateSupplier => hasPermission('suppliers.create');
  bool get canUpdateSupplier => hasPermission('suppliers.update');
  bool get canDeleteSupplier => hasPermission('suppliers.delete');

  // ============================================================
  // 🏭 المخازن
  // ============================================================
  bool get canViewWarehouses => hasPermission('warehouses.view');
  bool get canCreateWarehouse => hasPermission('warehouses.create');
  bool get canUpdateWarehouse => hasPermission('warehouses.update');
  bool get canDeleteWarehouse => hasPermission('warehouses.delete');

  // ============================================================
  // 🆕 المخزون والجرد
  // ============================================================
  bool get canViewInventory => hasPermission('inventory.view');
  bool get canViewInventoryCounts => hasPermission('inventory_counts.view');
  bool get canCreateInventoryCount => hasPermission('inventory_counts.create');
  bool get canUpdateInventoryCount => hasPermission('inventory_counts.update');
  bool get canApproveInventoryCount =>
      hasPermission('inventory_counts.approve');
  bool get canViewStockMovements => hasPermission('stock_movements.view');
  bool get canExportStockMovements => hasPermission('stock_movements.export');

  // ============================================================
  // 👔 الموظفين
  // ============================================================
  bool get canViewEmployees => hasPermission('employees.view');
  bool get canCreateEmployee => hasPermission('employees.create');
  bool get canUpdateEmployee => hasPermission('employees.update');
  bool get canDeleteEmployee => hasPermission('employees.delete');

  // ============================================================
  // 🆕 سلف الموظفين
  // ============================================================
  bool get canViewEmployeeAdvances => hasPermission('employees.view_advances');
  bool get canCreateEmployeeAdvance =>
      hasPermission('employees.create_advances');
  bool get canApproveEmployeeAdvance =>
      hasPermission('employees.approve_advances');

  // ============================================================
  // 🆕 الرواتب
  // ============================================================
  bool get canViewPayroll => hasPermission('employees.view_payroll');
  bool get canProcessPayroll => hasPermission('employees.process_payroll');
  bool get canViewEmployeeStatement =>
      hasPermission('employees.view_statement');

  // ============================================================
  // 🆕 الفروع
  // ============================================================
  bool get canViewBranches => hasPermission('branches.view');
  bool get canCreateBranch => hasPermission('branches.create');
  bool get canUpdateBranch => hasPermission('branches.update');
  bool get canDeleteBranch => hasPermission('branches.delete');
  bool get canManageBranches =>
      canCreateBranch || canUpdateBranch || canDeleteBranch;

  // ============================================================
  // 🆕 الجهات الموحدة
  // ============================================================
  bool get canViewParties => hasPermission('parties.view');
  bool get canManageParties => hasPermission('parties.manage');

  // ============================================================
  // 🆕 الاشتراكات
  // ============================================================
  bool get canViewSubscriptions => hasPermission('subscriptions.view');
  bool get canManageSubscriptions => hasPermission('subscriptions.manage');
  bool get canUpgradeSubscription => hasPermission('subscriptions.upgrade');
  bool get canViewSubscriptionPlans =>
      hasPermission('subscriptions.view_plans');
  bool get canViewSubscriptionInvoices =>
      hasPermission('subscriptions.view_invoices');

  // ============================================================
  // 📊 التقارير
  // ============================================================
  bool get canViewReports => hasPermission('reports.view');
  bool get canExportReports => hasPermission('reports.export');
  bool get canPrintReports => hasPermission('reports.print');
  bool get canViewPayrollReport => hasPermission('reports.view_payroll');

  // ============================================================
  // ⚙️ الإعدادات
  // ============================================================
  bool get canViewSettings => hasPermission('settings.view');
  bool get canUpdateSettings => hasPermission('settings.update');
  bool get canManageUsers => hasPermission('settings.manage_users');
  bool get canManageRoles => hasPermission('settings.manage_roles');
  bool get canManageTax => hasPermission('settings.manage_tax');
  bool get canManageOpeningBalances =>
      hasPermission('settings.manage_opening_balances');
  bool get canViewAuditLogs => hasPermission('settings.view_audit_logs');

  // Company backup: manage/export/delete and destructive restore are separate.
  bool get canManageBackups => hasPermission('backup.manage');
  bool get canRestoreBackups => hasPermission('backup.restore');

  // ============================================================
  // 💰 المدفوعات
  // ============================================================
  bool get canViewPayments => hasPermission('payments.view');
  bool get canCreatePayment => hasPermission('payments.create');
  bool get canEditPayment => hasPermission('payments.edit');
  bool get canDeletePayment => hasPermission('payments.delete');
  bool get canApprovePayment => hasPermission('payments.approve');

  // ============================================================
  // 🏪 نقطة البيع POS
  // ============================================================
  bool get canViewPOS => hasPermission('pos.view');
  bool get canCreateSalePOS => hasPermission('pos.create');
  bool get canEditSalePOS => hasPermission('pos.edit');
  bool get canCancelSalePOS => hasPermission('pos.cancel');
  bool get canOpenPOSSession => hasPermission('pos.open_session');
  bool get canClosePOSSession => hasPermission('pos.close_session');

  // ============================================================
  // 🆕 السندات
  // ============================================================
  bool get canViewReceiptVouchers => hasPermission('receipt_vouchers.view');
  bool get canCreateReceiptVoucher => hasPermission('receipt_vouchers.create');
  bool get canDeleteReceiptVoucher => hasPermission('receipt_vouchers.delete');
  bool get canViewPaymentVouchers => hasPermission('payment_vouchers.view');
  bool get canCreatePaymentVoucher => hasPermission('payment_vouchers.create');
  bool get canEditPaymentVoucher => hasPermission('payment_vouchers.edit');

  // ============================================================
  // 🆕 العملات
  // ============================================================
  bool get canViewCurrencies => hasPermission('currencies.view');
  bool get canCreateCurrency => hasPermission('currencies.create');
  bool get canUpdateCurrency => hasPermission('currencies.update');
  bool get canDeleteCurrency => hasPermission('currencies.delete');

  // ============================================================
  // 🆕 الضرائب
  // ============================================================
  bool get canViewTaxes => hasPermission('taxes.view');
  bool get canCreateTax => hasPermission('taxes.create');
  bool get canUpdateTax => hasPermission('taxes.update');
  bool get canDeleteTax => hasPermission('taxes.delete');

  // ============================================================
  // 🆕 المستخدمين والأدوار
  // ============================================================
  bool get canViewUsers => hasPermission('users.view');
  bool get canCreateUser => hasPermission('users.create');
  bool get canUpdateUser => hasPermission('users.update');
  bool get canDeleteUser => hasPermission('users.delete');
  bool get canViewRoles => hasPermission('roles.view');
  bool get canCreateRole => hasPermission('roles.create');
  bool get canUpdateRole => hasPermission('roles.update');
  bool get canDeleteRole => hasPermission('roles.delete');

  // ============================================================
  // 🆕 الشركات
  // ============================================================
  bool get canViewCompanies => hasPermission('companies.view');
  bool get canCreateCompany => hasPermission('companies.create');
  bool get canUpdateCompany => hasPermission('companies.update');
  bool get canDeleteCompany => hasPermission('companies.delete');

  // ============================================================
  // 🆕 الإشعارات
  // ============================================================
  bool get canViewNotifications => hasPermission('notifications.view');
  bool get canDeleteNotifications => hasPermission('notifications.delete');

  PermissionProvider({
    required this._authService,
    required PermissionService permissionService,
    required RoleService roleService,
  });

  Future<void> loadUserPermissions(String userId) async {
    // Wait for AuthService to finish network revalidation or restore the
    // verified offline snapshot before deciding which permission source to use.
    await _authService.initialize();
    _currentUserId = userId;

    // AuthService only marks a session offline after restoring a previously
    // server-authorized snapshot from secure storage for this same user.
    // Reuse that snapshot instead of clearing it and making an RPC that cannot
    // succeed without a network connection. This does not grant new access:
    // it preserves the last permissions returned by the authorization RPC.
    if (_authService.isOfflineSession) {
      final cachedUserId = _authService.currentUser?.id;
      final cachedProfile = _authService.userProfile;
      final cachedCompanyId = _authService.companyId;
      if (cachedUserId != null &&
          cachedUserId == userId &&
          cachedCompanyId != null &&
          cachedCompanyId.isNotEmpty &&
          cachedProfile?['is_active'] == true &&
          cachedProfile?['company_id']?.toString() == cachedCompanyId) {
        _userPermissions = List<String>.from(
          _authService.userPermissions ?? const [],
        );
        _userRole = _authService.userRole;
        _companyId = cachedCompanyId;
        final cachedRoleId = cachedProfile?['role_id'];
        _userRoleId = cachedRoleId?.toString();
      } else {
        // Never reuse a permission snapshot across user identities.
        _userPermissions = [];
        _userRole = null;
        _userRoleId = null;
        _companyId = null;
      }
      _isLoading = false;
      notifyListeners();
      return;
    }

    // Fail closed while identity or role permissions are being refreshed.
    _userPermissions = [];
    _userRoleId = null;
    _userRole = null;
    _companyId = null;
    _isLoading = true;
    notifyListeners();

    try {
      final userProfile = await _supabase
          .from('user_profiles')
          .select('role_id, role, company_id, is_active')
          .eq('id', userId)
          .maybeSingle();

      if (userProfile == null || userProfile['is_active'] != true) {
        debugPrint('⚠️ Active user profile not found for permission load');
        return;
      }

      _userRoleId = userProfile['role_id'] as String?;
      _userRole = userProfile['role'] as String? ?? 'user';
      _companyId = userProfile['company_id'] as String?;

      // The database RPC is the single authority for effective permissions.
      // It verifies caller, tenant scope, active role and active catalog rows.
      // Company role names never grant platform capabilities or bypass grants.
      final response = await _supabase.rpc(
        'get_user_permissions',
        params: {'p_user_id': userId},
      );

      final permissions = <String>{};
      if (response is List) {
        for (final row in response) {
          if (row is Map) {
            final name = row['permission_name']?.toString();
            if (name != null && name.isNotEmpty && name != 'system.owner') {
              permissions.add(name);
            }
          }
        }
      }

      _userPermissions = permissions.toList()..sort();
      debugPrint(
        'Loaded database-authorized permissions: ${_userPermissions.length}',
      );
    } catch (e) {
      debugPrint('❌ Error loading database-authorized permissions: $e');

      // A transient transport failure after a successful online login must
      // not erase the last server-authorized permission snapshot. Ask
      // AuthService to re-resolve permissions; it owns the identity- and
      // company-bound secure offline snapshot and restores it only for
      // network failures. Authorization/RLS/profile errors remain fail-closed.
      var restored = false;
      if (_authService.currentUser?.id == userId) {
        try {
          await _authService.refreshPermissions();
          final profile = _authService.userProfile;
          final authCompanyId = _authService.companyId;
          final authUserId = _authService.currentUser?.id;
          final snapshot = _authService.userPermissions;
          if (authUserId == userId &&
              authCompanyId != null &&
              authCompanyId.isNotEmpty &&
              profile?['is_active'] == true &&
              profile?['company_id']?.toString() == authCompanyId &&
              snapshot != null) {
            _userPermissions = snapshot
                .where((value) =>
                    value.isNotEmpty && value != 'system.owner')
                .toSet()
                .toList()
              ..sort();
            _userRole = _authService.userRole;
            _companyId = authCompanyId;
            _userRoleId = profile?['role_id']?.toString();
            restored = true;
          }
        } catch (restoreError) {
          debugPrint(
            '❌ Unable to restore trusted offline permissions: $restoreError',
          );
        }
      }

      if (!restored) {
        _userPermissions = [];
        _userRole = null;
        _userRoleId = null;
        _companyId = null;
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshPermissions() async {
    if (_currentUserId != null) {
      await _authService.refreshPermissions();
      await loadUserPermissions(_currentUserId!);
    }
  }

  void clear() {
    _userPermissions = [];
    _currentUserId = null;
    _userRole = null;
    _userRoleId = null;
    _companyId = null;
    notifyListeners();
  }
}
