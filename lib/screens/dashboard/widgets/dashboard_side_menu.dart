// lib/screens/dashboard/widgets/dashboard_side_menu.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../providers/company_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/auth_service.dart';
import '../../../utils/theme_helper.dart';
import '../../accounts/add_account_screen.dart';
import '../../journal/add_journal_entry_screen.dart';
import '../../customers/add_customer_screen.dart';
import '../../suppliers/add_supplier_screen.dart';
import '../../products/add_product_screen.dart';
import '../../warehouses/add_warehouse_screen.dart';
import '../../employees/add_employee_screen.dart';
import '../../company/branches_screen.dart';
import '../../company/branch_form_screen.dart';
import '../../stock_movements/stock_movements_list_screen.dart';
import '../../purchases/add_purchase_screen.dart';
import '../../sales/add_sales_invoice_screen.dart';
import '../../sales_returns/sales_returns_list_screen.dart';
import '../../purchase_returns/purchase_returns_list_screen.dart';
import '../../vouchers/vouchers_list_screen.dart';
import '../../vouchers/add_receipt_voucher_screen.dart';
import '../../vouchers/add_payment_voucher_screen.dart';
import '../../settings/company_settings_screen.dart';
import '../../settings/user_management_screen.dart';
import '../../settings/role_permissions_screen.dart';
import '../../settings/currency_settings_screen.dart';
import '../../settings/tax_settings_screen.dart';
import '../../settings/audit_logs_screen.dart';
import '../../settings/payment_transactions_screen.dart';
import '../../settings/appearance_screen.dart';
import '../../reports/trial_balance_screen.dart';
import '../../reports/general_ledger_screen.dart';
import '../../reports/account_statement_screen.dart';
import '../../reports/balance_sheet_screen.dart';
import '../../reports/income_statement_screen.dart';
import '../../subscriptions/subscription_plans_screen.dart';

class DashboardSideMenu extends StatelessWidget {
  final int selectedIndex;
  final Function(int) onItemSelected;
  final bool isCompact;

  const DashboardSideMenu({
    super.key,
    required this.selectedIndex,
    required this.onItemSelected,
    this.isCompact = false,
  });

  void _navigateTo(BuildContext context, Widget screen) {
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final companyProvider = Provider.of<CompanyProvider>(context);
    final authService = Provider.of<AuthService>(context);
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;

    return Container(
      width: isCompact ? 280 : 320,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: BorderDirectional(
          end: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: Column(children: [
        _buildHeader(context, companyProvider, authService, settings, isDark,
            primaryColor),
        Expanded(
          child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                // 🏠 الرئيسية
                _buildMenuSection(title: 'home'.tr(), items: [
                  _buildMenuItem(
                      context: context,
                      icon: Icons.dashboard_outlined,
                      selectedIcon: Icons.dashboard,
                      title: 'dashboard'.tr(),
                      index: 0)
                ]),

                const SizedBox(height: 8),
                // 💎 الاشتراك
                _buildMenuSection(title: 'subscription'.tr(), items: [
                  _buildSubMenuItem(
                    context: context,
                    icon: Icons.workspace_premium,
                    title: 'subscription_plans'.tr(),
                    onTap: () {
                      _navigateTo(
                        context,
                        SubscriptionPlansScreen(
                          companyId: authService.companyId ?? '',
                          userId: authService.currentUser?.id ?? '',
                        ),
                      );
                    },
                  ),
                ]),

                const SizedBox(height: 8),
                // 📊 المحاسبة
                _buildMenuSection(title: 'accounting'.tr(), items: [
                  _buildMenuItem(
                      context: context,
                      icon: Icons.account_balance_outlined,
                      selectedIcon: Icons.account_balance,
                      title: 'chart_of_accounts'.tr(),
                      index: 1),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.add_circle_outline,
                      title: 'add_account'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AddAccountScreen())),
                  _buildMenuItem(
                      context: context,
                      icon: Icons.receipt_outlined,
                      selectedIcon: Icons.receipt,
                      title: 'journal_entries'.tr(),
                      index: 2),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.add_circle_outline,
                      title: 'add_journal_entry'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AddJournalEntryScreen())),
                ]),

                const SizedBox(height: 8),
                // 📋 التقارير المحاسبية
                _buildMenuSection(title: 'accounting_reports'.tr(), items: [
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.balance,
                      title: 'trial_balance'.tr(),
                      onTap: () =>
                          _navigateTo(context, const TrialBalanceScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.book,
                      title: 'general_ledger'.tr(),
                      onTap: () =>
                          _navigateTo(context, const GeneralLedgerScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.receipt_long,
                      title: 'account_statement'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AccountStatementScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.account_balance,
                      title: 'balance_sheet'.tr(),
                      onTap: () =>
                          _navigateTo(context, const BalanceSheetScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.trending_up,
                      title: 'income_statement'.tr(),
                      onTap: () =>
                          _navigateTo(context, const IncomeStatementScreen())),
                ]),

                const SizedBox(height: 8),
                // 🧾 السندات
                _buildMenuSection(title: 'vouchers'.tr(), items: [
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.receipt,
                      title: 'receipt_voucher'.tr(),
                      onTap: () => _navigateTo(
                          context, const AddReceiptVoucherScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.payments,
                      title: 'payment_voucher'.tr(),
                      onTap: () => _navigateTo(
                          context, const AddPaymentVoucherScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.list_alt,
                      title: 'vouchers'.tr(),
                      onTap: () =>
                          _navigateTo(context, const VouchersListScreen())),
                ]),

                const SizedBox(height: 8),
                // 👥 الأطراف
                _buildMenuSection(title: 'parties'.tr(), items: [
                  _buildMenuItem(
                      context: context,
                      icon: Icons.people_outline,
                      selectedIcon: Icons.people,
                      title: 'customers'.tr(),
                      index: 3),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.person_add,
                      title: 'add_customer'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AddCustomerScreen())),
                  _buildMenuItem(
                      context: context,
                      icon: Icons.business_outlined,
                      selectedIcon: Icons.business,
                      title: 'suppliers'.tr(),
                      index: 4),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.add_business,
                      title: 'add_supplier'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AddSupplierScreen())),
                ]),

                const SizedBox(height: 8),
                // 📦 المخزون
                _buildMenuSection(title: 'inventory'.tr(), items: [
                  _buildMenuItem(
                      context: context,
                      icon: Icons.inventory_outlined,
                      selectedIcon: Icons.inventory,
                      title: 'products'.tr(),
                      index: 5),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.add_box,
                      title: 'add_product'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AddProductScreen())),
                  _buildMenuItem(
                      context: context,
                      icon: Icons.warehouse_outlined,
                      selectedIcon: Icons.warehouse,
                      title: 'warehouses'.tr(),
                      index: 6),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.add_business,
                      title: 'add_warehouse'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AddWarehouseScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.move_to_inbox_outlined,
                      title: 'stock_movements'.tr(),
                      onTap: () => _navigateTo(
                          context, const StockMovementsListScreen())),
                ]),

                const SizedBox(height: 8),
                // 👤 الموارد البشرية
                _buildMenuSection(title: 'human_resources'.tr(), items: [
                  _buildMenuItem(
                      context: context,
                      icon: Icons.badge_outlined,
                      selectedIcon: Icons.badge,
                      title: 'employees'.tr(),
                      index: 7),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.person_add,
                      title: 'add_employee'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AddEmployeeScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.storefront_outlined,
                      title: 'branches'.tr(),
                      onTap: () =>
                          _navigateTo(context, const BranchesScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.add_business,
                      title: 'add_branch'.tr(),
                      onTap: () =>
                          _navigateTo(context, const BranchFormScreen())),
                ]),

                const SizedBox(height: 8),
                // 🛒 المشتريات
                _buildMenuSection(title: 'purchases'.tr(), items: [
                  _buildMenuItem(
                      context: context,
                      icon: Icons.shopping_cart_outlined,
                      selectedIcon: Icons.shopping_cart,
                      title: 'purchases'.tr(),
                      index: 8),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.add_circle_outline,
                      title: 'add_purchase'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AddPurchaseScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.undo_outlined,
                      title: 'purchase_return'.tr(),
                      onTap: () => _navigateTo(
                          context, const PurchaseReturnsListScreen())),
                ]),

                const SizedBox(height: 8),
                // 💰 المبيعات
                _buildMenuSection(title: 'sales'.tr(), items: [
                  _buildMenuItem(
                      context: context,
                      icon: Icons.sell_outlined,
                      selectedIcon: Icons.sell,
                      title: 'sales'.tr(),
                      index: 9),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.add_circle_outline,
                      title: 'add_sale'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AddSalesInvoiceScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.undo_outlined,
                      title: 'sales_return'.tr(),
                      onTap: () =>
                          _navigateTo(context, const SalesReturnsListScreen())),
                ]),

                const SizedBox(height: 8),
                // 💳 المدفوعات
                _buildMenuSection(title: 'payments'.tr(), items: [
                  _buildMenuItem(
                      context: context,
                      icon: Icons.payment_outlined,
                      selectedIcon: Icons.payment,
                      title: 'payments'.tr(),
                      index: 10),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.receipt_long_outlined,
                      title: 'payment_transactions'.tr(),
                      onTap: () => _navigateTo(
                          context, const PaymentTransactionsScreen())),
                ]),

                const SizedBox(height: 8),
                // ⚙️ الإعدادات
                _buildMenuSection(title: 'settings'.tr(), items: [
                  _buildMenuItem(
                      context: context,
                      icon: Icons.settings_outlined,
                      selectedIcon: Icons.settings,
                      title: 'all_settings'.tr(),
                      index: 13),
                  _buildSubMenuItem(
                      context: context,
                      icon: isDark ? Icons.light_mode : Icons.dark_mode,
                      title: 'appearance'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AppearanceScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.people_outline,
                      title: 'user_management'.tr(),
                      onTap: () =>
                          _navigateTo(context, const UserManagementScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.admin_panel_settings_outlined,
                      title: 'roles_permissions'.tr(),
                      onTap: () =>
                          _navigateTo(context, const RolePermissionsScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.business_outlined,
                      title: 'company_settings'.tr(),
                      onTap: () =>
                          _navigateTo(context, const CompanySettingsScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.currency_exchange,
                      title: 'currency_settings'.tr(),
                      onTap: () =>
                          _navigateTo(context, const CurrencySettingsScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.receipt_long_outlined,
                      title: 'tax_settings'.tr(),
                      onTap: () =>
                          _navigateTo(context, const TaxSettingsScreen())),
                  _buildSubMenuItem(
                      context: context,
                      icon: Icons.history,
                      title: 'audit_logs'.tr(),
                      onTap: () =>
                          _navigateTo(context, const AuditLogsScreen())),
                ]),

                const SizedBox(height: 16),
                _buildMenuItem(
                    context: context,
                    icon: Icons.person_outline,
                    selectedIcon: Icons.person,
                    title: 'profile'.tr(),
                    index: 14),
                _buildLogoutItem(context, isDark),
                const SizedBox(height: 20),
              ]),
        ),
      ]),
    );
  }

  Widget _buildHeader(
      BuildContext context,
      CompanyProvider companyProvider,
      AuthService authService,
      SettingsProvider settings,
      bool isDark,
      Color primaryColor) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(children: [
        Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.account_balance_outlined,
                size: 30, color: colors.onSurfaceVariant)),
        const SizedBox(height: 12),
        Text(
            companyProvider.companyName.isNotEmpty
                ? companyProvider.companyName
                : 'ALQASEMYSOFT',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: colors.onSurface, fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis),
        const SizedBox(height: 4),
        if (settings.currencyCode.isNotEmpty)
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20)),
              child: Text(
                  '${settings.currencyCode} (${settings.currencySymbol})',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant))),
        const SizedBox(height: 12),
        FutureBuilder<Map<String, dynamic>?>(
            future: authService.getUserProfile(),
            builder: (context, snapshot) {
              if (snapshot.hasData && snapshot.data != null) {
                final data = snapshot.data!;
                return Column(children: [
                  Text(data['full_name'] ?? '',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w500),
                      textAlign: TextAlign.center),
                  const SizedBox(height: 2),
                  Text(data['email'] ?? '',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                      textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12)),
                      child: Text(
                          data['role'] == 'admin'
                              ? 'admin'.tr()
                              : 'viewer'.tr(),
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant))),
                ]);
              }
              return const SizedBox.shrink();
            }),
      ]),
    );
  }

  Widget _buildMenuSection(
      {required String title, required List<Widget> items}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 8, top: 10, bottom: 5),
        child: Text(
          title,
          style: const TextStyle(
            color: Color(0xFF57606A),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      ...items,
    ]);
  }

  Widget _buildMenuItem({
    required BuildContext context,
    required IconData icon,
    required IconData selectedIcon,
    required String title,
    required int index,
  }) {
    final isSelected = selectedIndex == index;
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 2),
      decoration: BoxDecoration(
        color: isSelected ? colors.surfaceContainerHighest : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: isSelected
            ? BorderDirectional(
                start: BorderSide(color: colors.onSurfaceVariant, width: 2),
              )
            : null,
      ),
      child: ListTile(
        leading: Icon(
          isSelected ? selectedIcon : icon,
          color: colors.onSurfaceVariant,
          size: 20,
        ),
        title: Text(
          title,
          style: TextStyle(
            color: colors.onSurface,
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
        selected: isSelected,
        selectedTileColor: colors.surfaceContainerHighest,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        onTap: () => onItemSelected(index),
      ),
    );
  }

  Widget _buildSubMenuItem({
    required BuildContext context,
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsetsDirectional.only(start: 8, bottom: 2),
      child: ListTile(
        leading: Icon(icon, color: colors.onSurfaceVariant, size: 18),
        title: Text(
          title,
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
        ),
        dense: true,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        onTap: onTap,
      ),
    );
  }

  Widget _buildLogoutItem(BuildContext context, bool isDark) {
    final authService = Provider.of<AuthService>(context, listen: false);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
          border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.1)))),
      child: ListTile(
        leading: Icon(Icons.logout, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 20),
        title: Text('logout'.tr(),
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 14)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        onTap: () async {
          final confirm = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                    backgroundColor:
                        isDark ? ThemeHelper.darkCard : Colors.white,
                    title: Text('logout'.tr(),
                        style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87)),
                    content: Text('confirm_logout'.tr(),
                        style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black54)),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text('cancel'.tr())),
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text('logout'.tr(),
                              style: TextStyle(color: Theme.of(ctx).colorScheme.onSurface))),
                    ],
                  ));
          if (confirm == true) {
            await authService.signOut();
            if (context.mounted) {
              Navigator.pushReplacementNamed(context, '/login');
            }
          }
        },
      ),
    );
  }
}
