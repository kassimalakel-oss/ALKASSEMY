// lib/screens/dashboard/widgets/dashboard_drawer.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../providers/company_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/permission_provider.dart';
import '../../../providers/subscription_provider.dart';
import '../../../services/auth_service.dart';
import '../../../widgets/usage_limits_widget.dart';
import '../../accounts/add_account_screen.dart';
import '../../journal/add_journal_entry_screen.dart';
import '../../customers/add_customer_screen.dart';
import '../../suppliers/add_supplier_screen.dart';
import '../../products/add_product_screen.dart';
import '../../products/barcode_scanner_screen.dart';
import '../../products/barcode_search_screen.dart';
import '../../products/barcode_management_screen.dart';
import '../../warehouses/add_warehouse_screen.dart';
import '../../employees/add_employee_screen.dart';
import '../../employees/employees_list_screen.dart';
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
import '../../reports/warehouse_inventory_screen.dart';
import '../../reports/warehouse_stock_card_screen.dart';
import '../../reports/warehouse_valuation_screen.dart';
import '../../reports/purchase_report_screen.dart';
import '../../reports/sales_report_screen.dart';
import '../../reports/payroll_report_screen.dart';
import '../../reports/party_statement_screen.dart';
import '../../admin/admin_dashboard_screen.dart';
import '../../admin/manage_companies_screen.dart';
import '../../admin/manage_subscriptions_screen.dart';
import '../../admin/manage_plans_screen.dart';
import '../../subscriptions/subscription_plans_screen.dart';
import '../../settings/settings_screen.dart';
// شاشات الفترات المالية
import '../../accounts/period_management_screen.dart';
import '../../accounts/closing_screen.dart';
import '../../accounts/closing_management_screen.dart';

// شاشات الصناديق
import '../../cash_boxes/cash_boxes_list_screen.dart';
import '../../cash_boxes/add_cash_box_screen.dart';
import '../../cash_boxes/edit_cash_box_screen.dart';
import '../../cash_boxes/cash_box_details_screen.dart';

// شاشات مراكز التكلفة
import '../../cost_centers/cost_centers_list_screen.dart';
import '../../cost_centers/cost_center_form_screen.dart';

class DashboardDrawer extends StatelessWidget {
  final int selectedIndex;
  final Function(int) onItemSelected;
  final bool isCompact;
  final double drawerWidth;
  final void Function(Widget screen, String title)? onOpenWorkspace;

  const DashboardDrawer({
    super.key,
    required this.selectedIndex,
    required this.onItemSelected,
    required this.drawerWidth,
    this.isCompact = false,
    this.onOpenWorkspace,
  });

  String _workspaceTitle(Widget screen) {
    final className = screen.runtimeType.toString().replaceFirst('Screen', '');
    final key = className
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (match) => '${match[1]}_${match[2]}',
        )
        .toLowerCase();
    final translated = key.tr();
    return translated == key
        ? className.replaceAllMapped(
            RegExp(r'([a-z0-9])([A-Z])'),
            (match) => '${match[1]} ${match[2]}',
          )
        : translated;
  }

  void _navigateTo(BuildContext context, Widget screen) {
    Navigator.pop(context);
    if (onOpenWorkspace != null) {
      onOpenWorkspace!(screen, _workspaceTitle(screen));
      return;
    }
    Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute(builder: (_) => screen));
  }

  void _navigateToSubscriptionPlans(BuildContext context) {
    final authService = Provider.of<AuthService>(context, listen: false);
    Navigator.pop(context);
    final screen = SubscriptionPlansScreen(
      companyId: authService.companyId ?? '',
      userId: authService.currentUser?.id ?? '',
    );
    if (onOpenWorkspace != null) {
      onOpenWorkspace!(screen, _workspaceTitle(screen));
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => screen),
      );
    }
  }

  Color _getPlanColor(String code) {
    switch (code.toLowerCase()) {
      case 'bronze':
        return const Color(0xFFCD7F32);
      case 'silver':
        return const Color(0xFFA8B2B8);
      case 'gold':
        return const Color(0xFFFFB800);
      case 'diamond':
        return const Color(0xFF4A90D9);
      default:
        return Colors.grey;
    }
  }

  Widget _getPlanIcon(String code) {
    IconData icon;
    switch (code.toLowerCase()) {
      case 'bronze':
        icon = Icons.workspace_premium;
        break;
      case 'silver':
        icon = Icons.stars;
        break;
      case 'gold':
        icon = Icons.diamond;
        break;
      case 'diamond':
        icon = Icons.diamond_outlined;
        break;
      default:
        icon = Icons.auto_awesome;
    }
    return Icon(icon, color: _getPlanColor(code), size: 16);
  }

  String _getCompanyId(BuildContext context) {
    final authService = Provider.of<AuthService>(context, listen: false);
    return authService.companyId ?? '';
  }

  String _getUserId(BuildContext context) {
    final authService = Provider.of<AuthService>(context, listen: false);
    return authService.currentUser?.id ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final companyProvider = Provider.of<CompanyProvider>(context);
    final settings = context.watch<SettingsProvider>();
    final permissionProvider = Provider.of<PermissionProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface),
      child: Column(children: [
        _buildDrawerHeader(context, authService, companyProvider, settings, isDark),
        Consumer<SubscriptionProvider>(builder: (context, sub, _) {
          final plan = sub.subscriptionCheck?.plan;
          final limits = sub.limitsCheck;
          final needsAttention = sub.subscriptionCheck?.needsAttention ?? false;
          if (plan == null && limits == null) return const SizedBox.shrink();
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                border: needsAttention
                    ? Border.all(
                        color: const Color(0xFF8C959F).withValues(alpha: 0.4), width: 1)
                    : null),
            child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  leading: Icon(
                      needsAttention
                          ? Icons.warning_amber_rounded
                          : Icons.workspace_premium,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      size: 20),
                  title: isCompact
                      ? const SizedBox.shrink()
                      : Text(plan?.displayName ?? 'subscription'.tr(),
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                  subtitle: isCompact
                      ? const SizedBox.shrink()
                      : Text(
                          sub.subscriptionCheck?.daysRemaining != null
                              ? '${'subscription_remaining'.tr()}: ${sub.subscriptionCheck!.daysRemaining} ${'day'.tr()}'
                              : sub.subscriptionCheck?.message ?? '',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontSize: 10)),
                  initiallyExpanded: false,
                  children: [
                    if (limits != null)
                      UsageLimitsWidget(limitsResult: limits, compact: true),
                    if (needsAttention)
                      Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                  onPressed: () =>
                                      _navigateToSubscriptionPlans(context),
                                  icon: const Icon(Icons.upgrade, size: 14),
                                  label: isCompact
                                      ? const SizedBox.shrink()
                                      : Text('upgrade'.tr(),
                                          style: const TextStyle(fontSize: 11)),
                                  style: ElevatedButton.styleFrom(
                                      backgroundColor: Theme.of(context).colorScheme.primary,
                                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(8)))))),
                  ],
                )),
          );
        }),
        const SizedBox(height: 4),
        Expanded(
            child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: _buildDrawerMenuItems(
                    context, permissionProvider, authService, isDark))),
      ]),
    );
  }

  Widget _buildDrawerHeader(
      BuildContext context,
      AuthService authService,
      CompanyProvider companyProvider,
      SettingsProvider settings,
      bool isDark) {
    final isVeryCompact = drawerWidth < 120;
    final iconSize = isVeryCompact ? 32.0 : (isCompact ? 40.0 : 50.0);
    final fontSize = isVeryCompact ? 10.0 : (isCompact ? 12.0 : 14.0);
    final padding = isVeryCompact ? 8.0 : (isCompact ? 12.0 : 16.0);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(padding),
      child: Column(children: [
        if (!isVeryCompact || drawerWidth > 80)
          Container(
              width: iconSize,
              height: iconSize,
              decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                  borderRadius: BorderRadius.circular(isCompact ? 14 : 18),
                  boxShadow: [
                    BoxShadow(
                        color:
                            Colors.black.withValues(alpha: isDark ? 0.3 : 0.2),
                        blurRadius: 10,
                        offset: const Offset(0, 5))
                  ]),
              child: Icon(Icons.account_balance,
                  size: iconSize * 0.6, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        if (!isVeryCompact) const SizedBox(height: 8),
        if (!isVeryCompact)
          Text(
              companyProvider.companyName.isNotEmpty
                  ? companyProvider.companyName
                  : 'ALQASEMYSOFT',
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: fontSize,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2)),
        if (!isVeryCompact) const SizedBox(height: 4),
        if (!isVeryCompact && authService.isOwner)
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(10)),
              child: Text('role_owner'.tr(),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                      fontSize: 10,
                      fontWeight: FontWeight.bold))),
        if (!isVeryCompact) const SizedBox(height: 6),
        if (!isVeryCompact)
          Consumer<SubscriptionProvider>(builder: (context, sub, _) {
            final plan = sub.subscriptionCheck?.plan;
            if (plan == null) return const SizedBox.shrink();
            return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: _getPlanColor(plan.code).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color:
                            _getPlanColor(plan.code).withValues(alpha: 0.4))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _getPlanIcon(plan.code),
                  const SizedBox(width: 6),
                  Text(plan.displayName,
                      style: TextStyle(
                          color: _getPlanColor(plan.code),
                          fontSize: 11,
                          fontWeight: FontWeight.bold))
                ]));
          }),
      ]),
    );
  }

  List<Widget> _buildDrawerMenuItems(BuildContext context,
      PermissionProvider pp, AuthService auth, bool isDark) {
    final items = <Widget>[];
    if (auth.isOwner) {
      items.add(_buildDrawerSection(context, 'tr_local_38388a'.tr(), [
        _buildDrawerItem(context, Icons.dashboard_customize, 'admin_dashboard'.tr(),
            () => _navigateTo(context, const AdminDashboardScreen())),
        _buildDrawerItem(context, Icons.business, 'manage_companies'.tr(),
            () => _navigateTo(context, const ManageCompaniesScreen())),
        _buildDrawerItem(context, Icons.subscriptions, 'manage_subscriptions'.tr(),
            () => _navigateTo(context, const ManageSubscriptionsScreen())),
        _buildDrawerItem(context, Icons.workspace_premium, 'manage_plans'.tr(),
            () => _navigateTo(context, const ManagePlansScreen())),
      ]));
      items.add(Divider(color: Theme.of(context).colorScheme.outlineVariant));
    }
    items.add(_buildDrawerSection(context, 'home'.tr(), [
      _buildDrawerItem(context, Icons.dashboard_outlined, 'dashboard'.tr(), 0)
    ]));
    items.add(_buildDrawerSection(context, 'subscription'.tr(), [
      _buildDrawerItem(
          context,
          Icons.workspace_premium,
          'subscription_plans'.tr(),
          () => _navigateTo(
              context,
              SubscriptionPlansScreen(
                  companyId: auth.companyId ?? '',
                  userId: auth.currentUser?.id ?? '')))
    ]));

    if (pp.hasPermission('accounts.view')) {
      final acc = <Widget>[
        _buildDrawerItem(context, Icons.account_balance_outlined,
            'chart_of_accounts'.tr(), 1)
      ];
      if (pp.hasPermission('accounts.create')) {
        acc.add(_buildDrawerItem(
            context,
            Icons.add_circle_outline,
            'add_account'.tr(),
            () => _navigateTo(context, const AddAccountScreen())));
      }
      if (pp.hasPermission('journals.view')) {
        acc.add(_buildDrawerItem(
            context, Icons.receipt_outlined, 'journal_entries'.tr(), 2));
      }
      if (pp.hasPermission('journals.create')) {
        acc.add(_buildDrawerItem(
            context,
            Icons.add_circle_outline,
            'add_journal_entry'.tr(),
            () => _navigateTo(context, const AddJournalEntryScreen())));
      }
      // Period administration is part of accounting access. Keep period
      // creation visible to accounting users even when legacy role data does
      // not yet contain the dedicated periods.view permission.
      if (pp.hasPermission('periods.view') ||
          pp.hasPermission('accounts.view')) {
        acc.add(_buildDrawerItem(
            context,
            Icons.calendar_month,
            'tr_local_f9f750'.tr(),
            () => _navigateTo(
                context,
                PeriodManagementScreen(
                    companyId: _getCompanyId(context),
                    userId: _getUserId(context)))));
      }
      // Closing is privileged and remains behind the dedicated permission.
      if (pp.hasPermission('periods.view')) {
        acc.add(_buildDrawerItem(
            context,
            Icons.lock,
            'tr_local_47a63b'.tr(),
            () => _navigateTo(
                context,
                ClosingManagementScreen(
                    companyId: _getCompanyId(context),
                    userId: _getUserId(context)))));
        acc.add(_buildDrawerItem(
            context,
            Icons.lock_outline,
            'tr_local_869065'.tr(),
            () => _navigateTo(
                context,
                ClosingScreen(
                    companyId: _getCompanyId(context),
                    userId: _getUserId(context)))));
      }
      items.add(_buildDrawerSection(context, 'accounting'.tr(), acc));
    }

    // ✅ إضافة قسم مراكز التكلفة
    if (pp.hasPermission('cost_centers.view')) {
      final costCenterItems = <Widget>[
        _buildDrawerItem(
          context,
          Icons.account_tree,
          'tr_local_dae72b'.tr(),
          () => _navigateTo(context, const CostCentersListScreen()),
        ),
      ];
      if (pp.hasPermission('cost_centers.create')) {
        costCenterItems.add(_buildDrawerItem(
          context,
          Icons.add_circle_outline,
          'tr_local_d10410'.tr(),
          () => _navigateTo(context, const CostCenterFormScreen()),
        ));
      }
      items.add(_buildDrawerSection(context, 'tr_local_dae72b'.tr(), costCenterItems));
    }

    if (pp.hasPermission('reports.view')) {
      items.add(_buildDrawerSection(context, 'accounting_reports'.tr(), [
        _buildDrawerItem(context, Icons.balance, 'trial_balance'.tr(),
            () => _navigateTo(context, const TrialBalanceScreen())),
        _buildDrawerItem(context, Icons.book, 'general_ledger'.tr(),
            () => _navigateTo(context, const GeneralLedgerScreen())),
        _buildDrawerItem(context, Icons.receipt_long, 'account_statement'.tr(),
            () => _navigateTo(context, const AccountStatementScreen())),
        _buildDrawerItem(context, Icons.account_balance, 'balance_sheet'.tr(),
            () => _navigateTo(context, const BalanceSheetScreen())),
        _buildDrawerItem(context, Icons.trending_up, 'income_statement'.tr(),
            () => _navigateTo(context, const IncomeStatementScreen())),
        _buildDrawerItem(context, Icons.payments, 'payroll_report'.tr(),
            () => _navigateTo(context, const PayrollReportScreen())),
      ]));
      items.add(_buildDrawerSection(context, 'sales_reports'.tr(), [
        _buildDrawerItem(context, Icons.trending_up, '_pdf_dynamic_label_0183'.tr(),
            () => _navigateTo(context, const SalesReportScreen())),
        _buildDrawerItem(
            context,
            Icons.person,
            '_pdf_fragment_0156'.tr(),
            () => _navigateTo(
                context,
                const PartyStatementScreen(
                    initialType: StatementType.customer))),
      ]));
      items.add(_buildDrawerSection(context, 'purchase_reports'.tr(), [
        _buildDrawerItem(context, Icons.shopping_cart, '_pdf_dynamic_label_0184'.tr(),
            () => _navigateTo(context, const PurchaseReportScreen())),
        _buildDrawerItem(
            context,
            Icons.business,
            '_pdf_fragment_0157'.tr(),
            () => _navigateTo(
                context,
                const PartyStatementScreen(
                    initialType: StatementType.supplier))),
      ]));
      items.add(_buildDrawerSection(context, 'warehouse_reports'.tr(), [
        _buildDrawerItem(context, Icons.inventory_2, 'warehouse_inventory'.tr(),
            () => _navigateTo(context, const WarehouseInventoryScreen())),
        _buildDrawerItem(context, Icons.receipt, '_pdf_dynamic_label_0157'.tr(),
            () => _navigateTo(context, const WarehouseStockCardScreen())),
        _buildDrawerItem(context, Icons.assessment, 'warehouse_valuation'.tr(),
            () => _navigateTo(context, const WarehouseValuationScreen())),
      ]));
    }

    final vouch = <Widget>[];
    if (pp.hasPermission('receipt_vouchers.create')) {
      vouch.add(_buildDrawerItem(context, Icons.receipt, 'receipt_voucher'.tr(),
          () => _navigateTo(context, const AddReceiptVoucherScreen())));
    }
    if (pp.hasPermission('payment_vouchers.create')) {
      vouch.add(_buildDrawerItem(
          context,
          Icons.payments,
          'payment_voucher'.tr(),
          () => _navigateTo(context, const AddPaymentVoucherScreen())));
    }
    if (pp.hasPermission('receipt_vouchers.view') ||
        pp.hasPermission('payment_vouchers.view')) {
      vouch.add(_buildDrawerItem(context, Icons.list_alt, 'vouchers'.tr(),
          () => _navigateTo(context, const VouchersListScreen())));
    }
    if (vouch.isNotEmpty) {
      items.add(_buildDrawerSection(context, 'vouchers'.tr(), vouch));
    }

    final parties = <Widget>[];
    if (pp.hasPermission('customers.view')) {
      parties.add(
          _buildDrawerItem(context, Icons.people_outline, 'customers'.tr(), 3));
    }
    if (pp.hasPermission('customers.create')) {
      parties.add(_buildDrawerItem(
          context,
          Icons.person_add,
          'add_customer'.tr(),
          () => _navigateTo(context, const AddCustomerScreen())));
    }
    if (pp.hasPermission('suppliers.view')) {
      parties.add(_buildDrawerItem(
          context, Icons.business_outlined, 'suppliers'.tr(), 4));
    }
    if (pp.hasPermission('suppliers.create')) {
      parties.add(_buildDrawerItem(
          context,
          Icons.add_business,
          'add_supplier'.tr(),
          () => _navigateTo(context, const AddSupplierScreen())));
    }
    if (parties.isNotEmpty) {
      items.add(_buildDrawerSection(context, 'parties'.tr(), parties));
    }

    final inv = <Widget>[];
    if (pp.hasPermission('products.view')) {
      inv.add(_buildDrawerItem(
          context, Icons.inventory_outlined, 'products'.tr(), 5));
      inv.add(_buildDrawerItem(
          context,
          Icons.qr_code_scanner,
          'barcode_scanner'.tr(),
          () => _navigateTo(context, const BarcodeScannerScreen())));
      inv.add(_buildDrawerItem(context, Icons.search, 'barcode_search'.tr(),
          () => _navigateTo(context, const BarcodeSearchScreen())));
      inv.add(_buildDrawerItem(
          context,
          Icons.qr_code_2,
          'barcode_management'.tr(),
          () => _navigateTo(context, const BarcodeManagementScreen())));
    }
    if (pp.hasPermission('products.create')) {
      inv.add(_buildDrawerItem(context, Icons.add_box, 'add_product'.tr(),
          () => _navigateTo(context, const AddProductScreen())));
    }
    if (pp.hasPermission('inventory.view')) {
      inv.add(_buildDrawerItem(
          context, Icons.warehouse_outlined, 'warehouses'.tr(), 6));
    }
    if (pp.hasPermission('inventory.create')) {
      inv.add(_buildDrawerItem(
          context,
          Icons.add_business,
          'add_warehouse'.tr(),
          () => _navigateTo(context, const AddWarehouseScreen())));
    }
    if (pp.hasPermission('inventory.view')) {
      inv.add(_buildDrawerItem(
          context,
          Icons.move_to_inbox_outlined,
          'stock_movements'.tr(),
          () => _navigateTo(context, const StockMovementsListScreen())));
    }
    if (inv.isNotEmpty) items.add(_buildDrawerSection(context, 'inventory'.tr(), inv));

    // Cash-box shortcuts remain grouped beside inventory.
    final cashBoxes = <Widget>[];
    if (pp.hasPermission('cash_boxes.view')) {
      cashBoxes.add(_buildDrawerItem(
        context,
        Icons.account_balance_wallet_outlined,
        'cash_boxes'.tr(),
        () => _navigateTo(context, const CashBoxesListScreen()),
      ));
    }
    if (pp.hasPermission('cash_boxes.create')) {
      cashBoxes.add(_buildDrawerItem(
        context,
        Icons.add_circle_outline,
        'add_cash_box'.tr(),
        () => _navigateTo(context, const AddCashBoxScreen()),
      ));
    }
    if (pp.hasPermission('cash_boxes.edit')) {
      cashBoxes.add(_buildDrawerItem(
        context,
        Icons.edit_outlined,
        'edit_cash_box'.tr(),
        () => _navigateTo(context, const EditCashBoxByIdScreen()),
      ));
    }
    if (pp.hasPermission('cash_boxes.view')) {
      cashBoxes.add(_buildDrawerItem(
        context,
        Icons.info_outline,
        'cash_box_details'.tr(),
        () => _navigateTo(context, const CashBoxDetailsByIdScreen()),
      ));
    }
    if (cashBoxes.isNotEmpty) {
      items.add(_buildDrawerSection(context, 'cash_boxes'.tr(), cashBoxes));
    }

    final hr = <Widget>[];
    if (pp.hasPermission('employees.view')) {
      hr.add(
          _buildDrawerItem(context, Icons.badge_outlined, 'employees'.tr(), 7));
      hr.add(_buildDrawerItem(
          context,
          Icons.people_outline,
          'employees_list'.tr(),
          () => _navigateTo(context, const EmployeesListScreen())));
    }
    if (pp.hasPermission('employees.create')) {
      hr.add(_buildDrawerItem(context, Icons.person_add, 'add_employee'.tr(),
          () => _navigateTo(context, const AddEmployeeScreen())));
    }
    if (pp.hasPermission('employees.view')) {
      hr.add(_buildDrawerItem(context, Icons.receipt_long, 'payroll'.tr(),
          () => _navigateTo(context, const PayrollReportScreen())));
    }
    if (pp.hasPermission('branches.view')) {
      hr.add(_buildDrawerItem(context, Icons.storefront_outlined,
          'branches'.tr(), () => _navigateTo(context, const BranchesScreen())));
      hr.add(_buildDrawerItem(context, Icons.add_business, 'add_branch'.tr(),
          () => _navigateTo(context, const BranchFormScreen())));
    }
    if (hr.isNotEmpty) {
      items.add(_buildDrawerSection(context, 'human_resources'.tr(), hr));
    }

    final pur = <Widget>[];
    if (pp.hasPermission('purchases.view')) {
      pur.add(_buildDrawerItem(
          context, Icons.shopping_cart_outlined, 'purchases'.tr(), 8));
    }
    if (pp.hasPermission('purchases.create')) {
      pur.add(_buildDrawerItem(
          context,
          Icons.add_circle_outline,
          'add_purchase'.tr(),
          () => _navigateTo(context, const AddPurchaseScreen())));
    }
    if (pp.hasPermission('purchases.view')) {
      pur.add(_buildDrawerItem(
          context,
          Icons.undo_outlined,
          'purchase_return'.tr(),
          () => _navigateTo(context, const PurchaseReturnsListScreen())));
    }
    if (pur.isNotEmpty) items.add(_buildDrawerSection(context, 'purchases'.tr(), pur));

    final sal = <Widget>[];
    if (pp.hasPermission('sales.view')) {
      sal.add(_buildDrawerItem(context, Icons.sell_outlined, 'sales'.tr(), 9));
    }
    if (pp.hasPermission('sales.create')) {
      sal.add(_buildDrawerItem(
          context,
          Icons.add_circle_outline,
          'add_sale'.tr(),
          () => _navigateTo(context, const AddSalesInvoiceScreen())));
    }
    if (pp.hasPermission('sales.view')) {
      sal.add(_buildDrawerItem(
          context,
          Icons.undo_outlined,
          'sales_return'.tr(),
          () => _navigateTo(context, const SalesReturnsListScreen())));
    }
    if (sal.isNotEmpty) items.add(_buildDrawerSection(context, 'sales'.tr(), sal));

    if (pp.hasPermission('payments.view')) {
      items.add(_buildDrawerSection(context, 'payments'.tr(), [
        _buildDrawerItem(context, Icons.payment_outlined, 'payments'.tr(), 10),
        _buildDrawerItem(
            context,
            Icons.receipt_long_outlined,
            'payment_transactions'.tr(),
            () => _navigateTo(context, const PaymentTransactionsScreen()))
      ]));
    }

    final setts = <Widget>[];
    if (pp.hasPermission('settings.view')) {
      setts.add(_buildDrawerItem(
          context,
          Icons.settings_outlined,
          'all_settings'.tr(),
          () => _navigateTo(
              context, const SettingsScreen()))); // <-- تم الإصلاح هنا
    }
    setts.add(_buildDrawerItem(
        context,
        isDark ? Icons.light_mode : Icons.dark_mode,
        'appearance'.tr(),
        () => _navigateTo(context, const AppearanceScreen())));
    if (pp.hasPermission('settings.manage_users')) {
      setts.add(_buildDrawerItem(
          context,
          Icons.people_outline,
          'user_management'.tr(),
          () => _navigateTo(context, const UserManagementScreen())));
    }
    if (pp.hasPermission('settings.manage_roles')) {
      setts.add(_buildDrawerItem(
          context,
          Icons.admin_panel_settings_outlined,
          'roles_permissions'.tr(),
          () => _navigateTo(context, const RolePermissionsScreen())));
    }
    if (pp.hasPermission('settings.manage_company')) {
      setts.add(_buildDrawerItem(
          context,
          Icons.business_outlined,
          'company_settings'.tr(),
          () => _navigateTo(context, const CompanySettingsScreen())));
    }
    if (pp.hasPermission('settings.manage_currency')) {
      setts.add(_buildDrawerItem(
          context,
          Icons.currency_exchange,
          'currency_settings'.tr(),
          () => _navigateTo(context, const CurrencySettingsScreen())));
    }
    if (pp.hasPermission('settings.manage_tax')) {
      setts.add(_buildDrawerItem(
          context,
          Icons.receipt_long_outlined,
          'tax_settings'.tr(),
          () => _navigateTo(context, const TaxSettingsScreen())));
    }
    if (pp.hasPermission('settings.view_audit_logs')) {
      setts.add(_buildDrawerItem(context, Icons.history, 'audit_logs'.tr(),
          () => _navigateTo(context, const AuditLogsScreen())));
    }
    if (setts.isNotEmpty) {
      items.add(_buildDrawerSection(context, 'settings'.tr(), setts));
    }

    items.add(const SizedBox(height: 20));
    items.add(Divider(color: Theme.of(context).colorScheme.outlineVariant));
    items.add(
        _buildDrawerItem(context, Icons.person_outline, 'profile'.tr(), 14));
    items.add(_buildDrawerItem(context, Icons.logout, 'logout'.tr(), null,
        isLogout: true));
    items.add(const SizedBox(height: 30));
    return items;
  }

  Widget _buildDrawerSection(BuildContext context, String title, List<Widget> items) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!isCompact)
        Padding(
            padding: const EdgeInsetsDirectional.only(start: 16, top: 16, bottom: 8),
            child: Text(title,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.8))),
      ...items,
    ]);
  }

  Widget _buildDrawerItem(
      BuildContext context, IconData icon, String title, dynamic onTap,
      {bool isLogout = false}) {
    final authService = Provider.of<AuthService>(context, listen: false);
    final isSelected = onTap is int && selectedIndex == onTap;
    final isRtl = Directionality.of(context).toString().toLowerCase().contains('rtl');
    return ListTile(
      dense: true,
      minVerticalPadding: 8,
      selected: isSelected,
      selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
      selectedColor: Theme.of(context).colorScheme.onSecondaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
      ),
      contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
      leading: Icon(
        icon,
        color: isLogout
            ? const Color(0xFFFF8A80)
            : (isSelected ? Theme.of(context).colorScheme.onSecondaryContainer : Theme.of(context).colorScheme.onSurfaceVariant),
        size: isCompact ? 24.0 : 21.0,
      ),
      title: isCompact
          ? null
          : Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isSelected ? Theme.of(context).colorScheme.onSecondaryContainer : Theme.of(context).colorScheme.onSurface,
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
      trailing: isCompact
          ? null
          : Icon(
              isRtl ? Icons.chevron_left : Icons.chevron_right,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              size: 18,
            ),
      onTap: () {
        if (isLogout) {
          Navigator.pop(context);
          authService.signOut().then((_) {
            if (context.mounted) {
              Navigator.pushReplacementNamed(context, '/login');
            }
          });
        } else if (onTap is int) {
          onItemSelected(onTap);
          Navigator.pop(context);
        } else if (onTap is VoidCallback) {
          onTap();
        }
      },
    );
  }

  // ============================================================
  // 🔥 القائمة الثابتة (لسطح المكتب والتابلت)
  // ============================================================
  Widget buildAsPermanentPanel(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final companyProvider = Provider.of<CompanyProvider>(context);
    final settings = context.watch<SettingsProvider>();
    final permissionProvider = Provider.of<PermissionProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface),
      child: Column(children: [
        _buildDrawerHeader(context, authService, companyProvider, settings, isDark),
        Consumer<SubscriptionProvider>(builder: (context, sub, _) {
          final plan = sub.subscriptionCheck?.plan;
          final limits = sub.limitsCheck;
          final needsAttention = sub.subscriptionCheck?.needsAttention ?? false;
          if (plan == null && limits == null) return const SizedBox.shrink();
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                border: needsAttention
                    ? Border.all(
                        color: const Color(0xFF8C959F).withValues(alpha: 0.4), width: 1)
                    : null),
            child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  leading: Icon(
                      needsAttention
                          ? Icons.warning_amber_rounded
                          : Icons.workspace_premium,
                      color: needsAttention ? const Color(0xFF8C959F) : Theme.of(context).colorScheme.onSurfaceVariant,
                      size: 20),
                  title: isCompact
                      ? const SizedBox.shrink()
                      : Text(plan?.displayName ?? 'subscription'.tr(),
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                  subtitle: isCompact
                      ? const SizedBox.shrink()
                      : Text(
                          sub.subscriptionCheck?.daysRemaining != null
                              ? '${'subscription_remaining'.tr()}: ${sub.subscriptionCheck!.daysRemaining} ${'day'.tr()}'
                              : sub.subscriptionCheck?.message ?? '',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontSize: 10)),
                  initiallyExpanded: false,
                  children: [
                    if (limits != null)
                      UsageLimitsWidget(limitsResult: limits, compact: true),
                    if (needsAttention)
                      Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                  onPressed: () {
                                    final a = Provider.of<AuthService>(context,
                                        listen: false);
                                    final screen = SubscriptionPlansScreen(
                                      companyId: a.companyId ?? '',
                                      userId: a.currentUser?.id ?? '',
                                    );
                                    if (onOpenWorkspace != null) {
                                      onOpenWorkspace!(
                                          screen, _workspaceTitle(screen));
                                    } else {
                                      Navigator.of(context, rootNavigator: true)
                                          .push(MaterialPageRoute(
                                              builder: (_) => screen));
                                    }
                                  },
                                  icon: const Icon(Icons.upgrade, size: 14),
                                  label: isCompact
                                      ? const SizedBox.shrink()
                                      : Text('upgrade'.tr(),
                                          style: const TextStyle(fontSize: 11)),
                                  style: ElevatedButton.styleFrom(
                                      backgroundColor: Theme.of(context).colorScheme.primary,
                                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(8)))))),
                  ],
                )),
          );
        }),
        const SizedBox(height: 4),
        Expanded(
            child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: _buildDrawerMenuItemsPermanent(
                    context, permissionProvider, authService, isDark))),
      ]),
    );
  }

  List<Widget> _buildDrawerMenuItemsPermanent(BuildContext context,
      PermissionProvider pp, AuthService auth, bool isDark) {
    final items = <Widget>[];
    if (auth.isOwner) {
      items.add(_buildDrawerSectionPermanent(context, 'tr_local_38388a'.tr(), [
        _buildDrawerItemPermanent(
            context,
            Icons.dashboard_customize,
            'admin_dashboard'.tr(),
            () => _navigatePermanent(context, const AdminDashboardScreen())),
        _buildDrawerItemPermanent(context, Icons.business, 'manage_companies'.tr(),
            () => _navigatePermanent(context, const ManageCompaniesScreen())),
        _buildDrawerItemPermanent(
            context,
            Icons.subscriptions,
            'manage_subscriptions'.tr(),
            () =>
                _navigatePermanent(context, const ManageSubscriptionsScreen())),
        _buildDrawerItemPermanent(
            context,
            Icons.workspace_premium,
            'manage_plans'.tr(),
            () => _navigatePermanent(context, const ManagePlansScreen())),
      ]));
      items.add(Divider(color: Theme.of(context).colorScheme.outlineVariant));
    }
    items.add(_buildDrawerSectionPermanent(context, 'home'.tr(), [
      _buildDrawerItemPermanent(
          context, Icons.dashboard_outlined, 'dashboard'.tr(), 0)
    ]));
    items.add(_buildDrawerSectionPermanent(context, 'subscription'.tr(), [
      _buildDrawerItemPermanent(
          context, Icons.workspace_premium, 'subscription_plans'.tr(), () {
        final a = Provider.of<AuthService>(context, listen: false);
        _navigatePermanent(
            context,
            SubscriptionPlansScreen(
                companyId: a.companyId ?? '', userId: a.currentUser?.id ?? ''));
      })
    ]));

    if (pp.hasPermission('accounts.view')) {
      final acc = <Widget>[
        _buildDrawerItemPermanent(context, Icons.account_balance_outlined,
            'chart_of_accounts'.tr(), 1)
      ];
      if (pp.hasPermission('accounts.create')) {
        acc.add(_buildDrawerItemPermanent(
            context,
            Icons.add_circle_outline,
            'add_account'.tr(),
            () => _navigatePermanent(context, const AddAccountScreen())));
      }
      if (pp.hasPermission('journals.view')) {
        acc.add(_buildDrawerItemPermanent(
            context, Icons.receipt_outlined, 'journal_entries'.tr(), 2));
      }
      if (pp.hasPermission('journals.create')) {
        acc.add(_buildDrawerItemPermanent(
            context,
            Icons.add_circle_outline,
            'add_journal_entry'.tr(),
            () => _navigatePermanent(context, const AddJournalEntryScreen())));
      }
      if (pp.hasPermission('periods.view')) {
        acc.add(_buildDrawerItemPermanent(
            context,
            Icons.calendar_month,
            'tr_local_f9f750'.tr(),
            () => _navigatePermanent(
                context,
                PeriodManagementScreen(
                    companyId: _getCompanyId(context),
                    userId: _getUserId(context)))));
        acc.add(_buildDrawerItemPermanent(
            context,
            Icons.lock,
            'tr_local_47a63b'.tr(),
            () => _navigatePermanent(
                context,
                ClosingManagementScreen(
                    companyId: _getCompanyId(context),
                    userId: _getUserId(context)))));
        acc.add(_buildDrawerItemPermanent(
            context,
            Icons.lock_outline,
            'tr_local_869065'.tr(),
            () => _navigatePermanent(
                context,
                ClosingScreen(
                    companyId: _getCompanyId(context),
                    userId: _getUserId(context)))));
      }
      items.add(_buildDrawerSectionPermanent(context, 'accounting'.tr(), acc));
    }

    // ✅ إضافة قسم مراكز التكلفة (القائمة الثابتة)
    if (pp.hasPermission('cost_centers.view')) {
      final costCenterItems = <Widget>[
        _buildDrawerItemPermanent(
          context,
          Icons.account_tree,
          'tr_local_dae72b'.tr(),
          () => _navigatePermanent(context, const CostCentersListScreen()),
        ),
      ];
      if (pp.hasPermission('cost_centers.create')) {
        costCenterItems.add(_buildDrawerItemPermanent(
          context,
          Icons.add_circle_outline,
          'tr_local_d10410'.tr(),
          () => _navigatePermanent(context, const CostCenterFormScreen()),
        ));
      }
      items.add(_buildDrawerSectionPermanent(context, 'tr_local_dae72b'.tr(), costCenterItems));
    }

    if (pp.hasPermission('reports.view')) {
      items.add(_buildDrawerSectionPermanent(context, 'accounting_reports'.tr(), [
        _buildDrawerItemPermanent(context, Icons.balance, 'trial_balance'.tr(),
            () => _navigatePermanent(context, const TrialBalanceScreen())),
        _buildDrawerItemPermanent(context, Icons.book, 'general_ledger'.tr(),
            () => _navigatePermanent(context, const GeneralLedgerScreen())),
        _buildDrawerItemPermanent(
            context,
            Icons.receipt_long,
            'account_statement'.tr(),
            () => _navigatePermanent(context, const AccountStatementScreen())),
        _buildDrawerItemPermanent(
            context,
            Icons.account_balance,
            'balance_sheet'.tr(),
            () => _navigatePermanent(context, const BalanceSheetScreen())),
        _buildDrawerItemPermanent(
            context,
            Icons.trending_up,
            'income_statement'.tr(),
            () => _navigatePermanent(context, const IncomeStatementScreen())),
        _buildDrawerItemPermanent(
            context,
            Icons.payments,
            'payroll_report'.tr(),
            () => _navigatePermanent(context, const PayrollReportScreen())),
      ]));
      items.add(_buildDrawerSectionPermanent(context, 'sales_reports'.tr(), [
        _buildDrawerItemPermanent(context, Icons.trending_up, '_pdf_dynamic_label_0183'.tr(),
            () => _navigatePermanent(context, const SalesReportScreen())),
        _buildDrawerItemPermanent(
            context,
            Icons.person,
            '_pdf_fragment_0156'.tr(),
            () => _navigatePermanent(
                context,
                const PartyStatementScreen(
                    initialType: StatementType.customer))),
      ]));
      items.add(_buildDrawerSectionPermanent(context, 'purchase_reports'.tr(), [
        _buildDrawerItemPermanent(
            context,
            Icons.shopping_cart,
            '_pdf_dynamic_label_0184'.tr(),
            () => _navigatePermanent(context, const PurchaseReportScreen())),
        _buildDrawerItemPermanent(
            context,
            Icons.business,
            '_pdf_fragment_0157'.tr(),
            () => _navigatePermanent(
                context,
                const PartyStatementScreen(
                    initialType: StatementType.supplier))),
      ]));
      items.add(_buildDrawerSectionPermanent(context, 'warehouse_reports'.tr(), [
        _buildDrawerItemPermanent(
            context,
            Icons.inventory_2,
            'warehouse_inventory'.tr(),
            () =>
                _navigatePermanent(context, const WarehouseInventoryScreen())),
        _buildDrawerItemPermanent(
            context,
            Icons.receipt,
            '_pdf_dynamic_label_0157'.tr(),
            () =>
                _navigatePermanent(context, const WarehouseStockCardScreen())),
        _buildDrawerItemPermanent(
            context,
            Icons.assessment,
            'warehouse_valuation'.tr(),
            () =>
                _navigatePermanent(context, const WarehouseValuationScreen())),
      ]));
    }

    final vouch = <Widget>[];
    if (pp.hasPermission('receipt_vouchers.create')) {
      vouch.add(_buildDrawerItemPermanent(
          context,
          Icons.receipt,
          'receipt_voucher'.tr(),
          () => _navigatePermanent(context, const AddReceiptVoucherScreen())));
    }
    if (pp.hasPermission('payment_vouchers.create')) {
      vouch.add(_buildDrawerItemPermanent(
          context,
          Icons.payments,
          'payment_voucher'.tr(),
          () => _navigatePermanent(context, const AddPaymentVoucherScreen())));
    }
    if (pp.hasPermission('receipt_vouchers.view') ||
        pp.hasPermission('payment_vouchers.view')) {
      vouch.add(_buildDrawerItemPermanent(
          context,
          Icons.list_alt,
          'vouchers'.tr(),
          () => _navigatePermanent(context, const VouchersListScreen())));
    }
    if (vouch.isNotEmpty) {
      items.add(_buildDrawerSectionPermanent(context, 'vouchers'.tr(), vouch));
    }

    final parties = <Widget>[];
    if (pp.hasPermission('customers.view')) {
      parties.add(_buildDrawerItemPermanent(
          context, Icons.people_outline, 'customers'.tr(), 3));
    }
    if (pp.hasPermission('customers.create')) {
      parties.add(_buildDrawerItemPermanent(
          context,
          Icons.person_add,
          'add_customer'.tr(),
          () => _navigatePermanent(context, const AddCustomerScreen())));
    }
    if (pp.hasPermission('suppliers.view')) {
      parties.add(_buildDrawerItemPermanent(
          context, Icons.business_outlined, 'suppliers'.tr(), 4));
    }
    if (pp.hasPermission('suppliers.create')) {
      parties.add(_buildDrawerItemPermanent(
          context,
          Icons.add_business,
          'add_supplier'.tr(),
          () => _navigatePermanent(context, const AddSupplierScreen())));
    }
    if (parties.isNotEmpty) {
      items.add(_buildDrawerSectionPermanent(context, 'parties'.tr(), parties));
    }

    final inv = <Widget>[];
    if (pp.hasPermission('products.view')) {
      inv.add(_buildDrawerItemPermanent(
          context, Icons.inventory_outlined, 'products'.tr(), 5));
      inv.add(_buildDrawerItemPermanent(
          context,
          Icons.qr_code_scanner,
          'barcode_scanner'.tr(),
          () => _navigatePermanent(context, const BarcodeScannerScreen())));
      inv.add(_buildDrawerItemPermanent(
          context,
          Icons.search,
          'barcode_search'.tr(),
          () => _navigatePermanent(context, const BarcodeSearchScreen())));
      inv.add(_buildDrawerItemPermanent(
          context,
          Icons.qr_code_2,
          'barcode_management'.tr(),
          () => _navigatePermanent(context, const BarcodeManagementScreen())));
    }
    if (pp.hasPermission('products.create')) {
      inv.add(_buildDrawerItemPermanent(
          context,
          Icons.add_box,
          'add_product'.tr(),
          () => _navigatePermanent(context, const AddProductScreen())));
    }
    if (pp.hasPermission('inventory.view')) {
      inv.add(_buildDrawerItemPermanent(
          context, Icons.warehouse_outlined, 'warehouses'.tr(), 6));
    }
    if (pp.hasPermission('inventory.create')) {
      inv.add(_buildDrawerItemPermanent(
          context,
          Icons.add_business,
          'add_warehouse'.tr(),
          () => _navigatePermanent(context, const AddWarehouseScreen())));
    }
    if (pp.hasPermission('inventory.view')) {
      inv.add(_buildDrawerItemPermanent(
          context,
          Icons.move_to_inbox_outlined,
          'stock_movements'.tr(),
          () => _navigatePermanent(context, const StockMovementsListScreen())));
    }
    if (inv.isNotEmpty) {
      items.add(_buildDrawerSectionPermanent(context, 'inventory'.tr(), inv));
    }

    // Cash-box shortcuts remain grouped beside inventory.
    final cashBoxesPermanent = <Widget>[];
    if (pp.hasPermission('cash_boxes.view')) {
      cashBoxesPermanent.add(_buildDrawerItemPermanent(
        context,
        Icons.account_balance_wallet_outlined,
        'cash_boxes'.tr(),
        () => _navigatePermanent(context, const CashBoxesListScreen()),
      ));
    }
    if (pp.hasPermission('cash_boxes.create')) {
      cashBoxesPermanent.add(_buildDrawerItemPermanent(
        context,
        Icons.add_circle_outline,
        'add_cash_box'.tr(),
        () => _navigatePermanent(context, const AddCashBoxScreen()),
      ));
    }
    if (pp.hasPermission('cash_boxes.edit')) {
      cashBoxesPermanent.add(_buildDrawerItemPermanent(
        context,
        Icons.edit_outlined,
        'edit_cash_box'.tr(),
        () => _navigatePermanent(context, const EditCashBoxByIdScreen()),
      ));
    }
    if (pp.hasPermission('cash_boxes.view')) {
      cashBoxesPermanent.add(_buildDrawerItemPermanent(
        context,
        Icons.info_outline,
        'cash_box_details'.tr(),
        () => _navigatePermanent(context, const CashBoxDetailsByIdScreen()),
      ));
    }
    if (cashBoxesPermanent.isNotEmpty) {
      items.add(_buildDrawerSectionPermanent(context, 'cash_boxes'.tr(), cashBoxesPermanent));
    }

    final hr = <Widget>[];
    if (pp.hasPermission('employees.view')) {
      hr.add(_buildDrawerItemPermanent(
          context, Icons.badge_outlined, 'employees'.tr(), 7));
      hr.add(_buildDrawerItemPermanent(
          context,
          Icons.people_outline,
          'employees_list'.tr(),
          () => _navigatePermanent(context, const EmployeesListScreen())));
    }
    if (pp.hasPermission('employees.create')) {
      hr.add(_buildDrawerItemPermanent(
          context,
          Icons.person_add,
          'add_employee'.tr(),
          () => _navigatePermanent(context, const AddEmployeeScreen())));
    }
    if (pp.hasPermission('employees.view')) {
      hr.add(_buildDrawerItemPermanent(
          context,
          Icons.receipt_long,
          'payroll'.tr(),
          () => _navigatePermanent(context, const PayrollReportScreen())));
    }
    if (pp.hasPermission('branches.view')) {
      hr.add(_buildDrawerItemPermanent(
          context,
          Icons.storefront_outlined,
          'branches'.tr(),
          () => _navigatePermanent(context, const BranchesScreen())));
      hr.add(_buildDrawerItemPermanent(
          context,
          Icons.add_business,
          'add_branch'.tr(),
          () => _navigatePermanent(context, const BranchFormScreen())));
    }
    if (hr.isNotEmpty) {
      items.add(_buildDrawerSectionPermanent(context, 'human_resources'.tr(), hr));
    }

    final pur = <Widget>[];
    if (pp.hasPermission('purchases.view')) {
      pur.add(_buildDrawerItemPermanent(
          context, Icons.shopping_cart_outlined, 'purchases'.tr(), 8));
    }
    if (pp.hasPermission('purchases.create')) {
      pur.add(_buildDrawerItemPermanent(
          context,
          Icons.add_circle_outline,
          'add_purchase'.tr(),
          () => _navigatePermanent(context, const AddPurchaseScreen())));
    }
    if (pp.hasPermission('purchases.view')) {
      pur.add(_buildDrawerItemPermanent(
          context,
          Icons.undo_outlined,
          'purchase_return'.tr(),
          () =>
              _navigatePermanent(context, const PurchaseReturnsListScreen())));
    }
    if (pur.isNotEmpty) {
      items.add(_buildDrawerSectionPermanent(context, 'purchases'.tr(), pur));
    }

    final sal = <Widget>[];
    if (pp.hasPermission('sales.view')) {
      sal.add(_buildDrawerItemPermanent(
          context, Icons.sell_outlined, 'sales'.tr(), 9));
    }
    if (pp.hasPermission('sales.create')) {
      sal.add(_buildDrawerItemPermanent(
          context,
          Icons.add_circle_outline,
          'add_sale'.tr(),
          () => _navigatePermanent(context, const AddSalesInvoiceScreen())));
    }
    if (pp.hasPermission('sales.view')) {
      sal.add(_buildDrawerItemPermanent(
          context,
          Icons.undo_outlined,
          'sales_return'.tr(),
          () => _navigatePermanent(context, const SalesReturnsListScreen())));
    }
    if (sal.isNotEmpty) {
      items.add(_buildDrawerSectionPermanent(context, 'sales'.tr(), sal));
    }

    if (pp.hasPermission('payments.view')) {
      items.add(_buildDrawerSectionPermanent(context, 'payments'.tr(), [
        _buildDrawerItemPermanent(
            context, Icons.payment_outlined, 'payments'.tr(), 10),
        _buildDrawerItemPermanent(
            context,
            Icons.receipt_long_outlined,
            'payment_transactions'.tr(),
            () =>
                _navigatePermanent(context, const PaymentTransactionsScreen()))
      ]));
    }

    // ✅ تم تصحيح هذا القسم بالكامل (إضافة final setts وتصحيح اسم الدالة)
    final setts = <Widget>[];
    if (pp.hasPermission('settings.view')) {
      setts.add(_buildDrawerItemPermanent(
          context,
          Icons.settings_outlined,
          'all_settings'.tr(),
          () => _navigatePermanent(
              context, const SettingsScreen()))); // <-- تم الإصلاح هنا
    }
    setts.add(_buildDrawerItemPermanent(
        context,
        isDark ? Icons.light_mode : Icons.dark_mode,
        'appearance'.tr(),
        () => _navigatePermanent(context, const AppearanceScreen())));
    if (pp.hasPermission('settings.manage_users')) {
      setts.add(_buildDrawerItemPermanent(
          context,
          Icons.people_outline,
          'user_management'.tr(),
          () => _navigatePermanent(context, const UserManagementScreen())));
    }
    if (pp.hasPermission('settings.manage_roles')) {
      setts.add(_buildDrawerItemPermanent(
          context,
          Icons.admin_panel_settings_outlined,
          'roles_permissions'.tr(),
          () => _navigatePermanent(context, const RolePermissionsScreen())));
    }
    if (pp.hasPermission('settings.manage_company')) {
      setts.add(_buildDrawerItemPermanent(
          context,
          Icons.business_outlined,
          'company_settings'.tr(),
          () => _navigatePermanent(context, const CompanySettingsScreen())));
    }
    if (pp.hasPermission('settings.manage_currency')) {
      setts.add(_buildDrawerItemPermanent(
          context,
          Icons.currency_exchange,
          'currency_settings'.tr(),
          () => _navigatePermanent(context, const CurrencySettingsScreen())));
    }
    if (pp.hasPermission('settings.manage_tax')) {
      setts.add(_buildDrawerItemPermanent(
          context,
          Icons.receipt_long_outlined,
          'tax_settings'.tr(),
          () => _navigatePermanent(context, const TaxSettingsScreen())));
    }
    if (pp.hasPermission('settings.view_audit_logs')) {
      setts.add(_buildDrawerItemPermanent(
          context,
          Icons.history,
          'audit_logs'.tr(),
          () => _navigatePermanent(context, const AuditLogsScreen())));
    }
    if (setts.isNotEmpty) {
      items.add(_buildDrawerSectionPermanent(context, 'settings'.tr(), setts));
    }

    items.add(const SizedBox(height: 20));
    items.add(Divider(color: Theme.of(context).colorScheme.outlineVariant));
    items.add(_buildDrawerItemPermanent(
        context, Icons.person_outline, 'profile'.tr(), 13));
    items.add(_buildDrawerItemPermanent(
        context, Icons.logout, 'logout'.tr(), null,
        isLogout: true));
    items.add(const SizedBox(height: 30));
    return items;
  }

  Widget _buildDrawerSectionPermanent(BuildContext context, String title, List<Widget> items) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!isCompact)
        Padding(
            padding: const EdgeInsets.only(left: 16, top: 16, bottom: 8),
            child: Text(title,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.8))),
      ...items,
    ]);
  }

  Widget _buildDrawerItemPermanent(
      BuildContext context, IconData icon, String title, dynamic onTap,
      {bool isLogout = false}) {
    final authService = Provider.of<AuthService>(context, listen: false);
    final isSelected = onTap is int && selectedIndex == onTap;
    final isRtl = Directionality.of(context).toString().toLowerCase().contains('rtl');
    return ListTile(
      selected: isSelected,
      selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      leading: Icon(icon,
          color: isSelected ? Theme.of(context).colorScheme.onSecondaryContainer : Theme.of(context).colorScheme.onSurface,
          size: isCompact ? 24.0 : 22.0),
      title: isCompact
          ? null
          : Text(title,
              style: TextStyle(
                  color: isSelected ? Theme.of(context).colorScheme.onSecondaryContainer : Theme.of(context).colorScheme.onSurface,
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400)),
      trailing: isCompact
          ? null
          : Icon(isRtl ? Icons.chevron_left : Icons.chevron_right,
              color: Theme.of(context).colorScheme.onSurfaceVariant, size: 18),
      onTap: () {
        if (isLogout) {
          authService.signOut().then((_) {
            if (context.mounted) {
              Navigator.pushReplacementNamed(context, '/login');
            }
          });
        } else if (onTap is int) {
          onItemSelected(onTap);
        } else if (onTap is VoidCallback) {
          onTap();
        }
      },
    );
  }

  void _navigatePermanent(BuildContext context, Widget screen) {
    if (onOpenWorkspace != null) {
      onOpenWorkspace!(screen, _workspaceTitle(screen));
      return;
    }
    Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute(builder: (_) => screen));
  }
}

// ============================================================
// 🆕 شاشات وسيطة لطلب المعرف (ID) من المستخدم
// ============================================================

/// شاشة وسيطة لتعديل صندوق عن طريق إدخال معرفه
class EditCashBoxByIdScreen extends StatelessWidget {
  const EditCashBoxByIdScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _IdInputScreen(
      title: 'lbl_تعديل_صندوق'.tr(),
      label: 'tr_local_dd408f'.tr(),
      onSubmitted: (id) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => EditCashBoxScreen(cashBoxId: id)),
        );
      },
    );
  }
}

/// شاشة وسيطة لعرض تفاصيل صندوق عن طريق إدخال معرفه
class CashBoxDetailsByIdScreen extends StatelessWidget {
  const CashBoxDetailsByIdScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _IdInputScreen(
      title: 'lbl_تفاصيل_الصندوق'.tr(),
      label: 'tr_local_dd408f'.tr(),
      onSubmitted: (id) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
              builder: (_) => CashBoxDetailsScreen(cashBoxId: id)),
        );
      },
    );
  }
}

/// ويدجت عامة لإدخال معرف والانتقال إلى شاشة أخرى
class _IdInputScreen extends StatefulWidget {
  final String title;
  final String label;
  final Function(String) onSubmitted;

  const _IdInputScreen({
    required this.title,
    required this.label,
    required this.onSubmitted,
  });

  @override
  State<_IdInputScreen> createState() => _IdInputScreenState();
}

class _IdInputScreenState extends State<_IdInputScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('enter_label_to_continue'.tr(args: [widget.label]),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              decoration: InputDecoration(
                labelText: widget.label,
                border: const OutlineInputBorder(),
                hintText: 'lbl_مثال_12345'.tr(),
              ),
              keyboardType: TextInputType.text,
              autofocus: true,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                final id = _controller.text.trim();
                if (id.isNotEmpty) {
                  widget.onSubmitted(id);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('please_enter_label'.tr(args: [widget.label]))),
                  );
                }
              },
              child: Text('continue'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
