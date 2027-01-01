// lib/screens/dashboard/widgets/quick_access_grid.dart

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../services/auth_service.dart';
import '../../../providers/permission_provider.dart';
import '../../../utils/theme_helper.dart';
import '../tabs/models/quick_access_item.dart';
import '../../vouchers/add_receipt_voucher_screen.dart';
import '../../vouchers/add_payment_voucher_screen.dart';
import '../../vouchers/vouchers_list_screen.dart';
import '../../journal/add_journal_entry_screen.dart';
import '../../sales/add_sales_invoice_screen.dart';
import '../../products/add_product_screen.dart';
import '../../customers/add_customer_screen.dart';
import '../../suppliers/add_supplier_screen.dart';
import '../../purchases/add_purchase_screen.dart';
import '../../settings/payment_transactions_screen.dart';
import '../../settings/settings_screen.dart';
import '../../company/branch_form_screen.dart';
import '../../reports/general_ledger_screen.dart';
import '../../reports/reports_hub_screen.dart';
import '../../pos/pos_screen.dart';
import '../../stock_movements/stock_movements_list_screen.dart';
import '../../subscriptions/subscription_plans_screen.dart';
import '../../admin/admin_dashboard_screen.dart';
import '../../admin/manage_companies_screen.dart';
import '../../admin/manage_subscriptions_screen.dart';
import '../../admin/manage_plans_screen.dart';
import '../../ai_chat/ai_chat_screen.dart';

class QuickAccessGrid extends StatelessWidget {
  final bool isMobile;
  final bool isTablet;
  final bool isDesktop;

  const QuickAccessGrid({
    super.key,
    required this.isMobile,
    required this.isTablet,
    required this.isDesktop,
  });

  void _navigateTo(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    final permissionProvider = Provider.of<PermissionProvider>(context);
    final items = _getItems(context).where((item) => item.requireAnyPermission ? item.requiredPermissions.any(permissionProvider.hasPermission) : item.requiredPermissions.every(permissionProvider.hasPermission)).toList();

    int crossAxisCount;
    double mainAxisExtent;
    double spacing;

    if (isMobile) {
      if (w < 360) {
        crossAxisCount = 3;
        mainAxisExtent = 104;
        spacing = 6.0;
      } else {
        crossAxisCount = 4; // النمط القياسي لشاشات الجوال في الـ ERP
        mainAxisExtent = 100;
        spacing = 8.0;
      }
    } else if (isTablet) {
      crossAxisCount = w < 900 ? 5 : 6;
      mainAxisExtent = 116;
      spacing = 10.0;
    } else {
      if (w < 1400) {
        crossAxisCount = 6;
        mainAxisExtent = 124;
        spacing = 12.0;
      } else if (w < 1800) {
        crossAxisCount = 8;
        mainAxisExtent = 128;
        spacing = 14.0;
      } else {
        crossAxisCount = 10;
        mainAxisExtent = 132;
        spacing = 16.0;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              Container(
                width: 3.5,
                height: 18,
                decoration: BoxDecoration(
                  color: primaryColor,
                  borderRadius: const BorderRadius.all(Radius.circular(2)),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'quick_access'.tr(),
                style: TextStyle(
                  fontSize: isMobile ? 14 : 16,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            mainAxisExtent: mainAxisExtent,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            return _buildQuickAccessCard(
              context: context,
              item: item,
              isDark: isDark,
              primaryColor: primaryColor,
              isMobile: isMobile,
            );
          },
        ),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _buildQuickAccessCard({
    required BuildContext context,
    required QuickAccessItem item,
    required bool isDark,
    required Color primaryColor,
    required bool isMobile,
  }) {
    final iconSize = isMobile ? 19.0 : 22.0;
    final fontSize = isMobile ? 10.0 : 11.5;
    final iconPadding = isMobile ? 7.0 : 9.0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: item.onTap,
        borderRadius: BorderRadius.circular(10),
        splashColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
        highlightColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.04),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
              width: 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: EdgeInsets.all(iconPadding),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  item.icon,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  size: iconSize,
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  item.label,
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                    height: 1.15,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<QuickAccessItem> _getItems(BuildContext context) {
    final authService = Provider.of<AuthService>(context, listen: false);
    final isOwner = authService.isOwner;

    final items = <QuickAccessItem>[
      QuickAccessItem(
        icon: Icons.auto_awesome,
        label: 'smart_assistant'.tr(),
        requiredPermissions: const ['ai.view'],
        color: const Color(0xFF7C3AED),
        onTap: () => _navigateTo(context, const AIChatScreen()),
      ),
      QuickAccessItem(
        icon: Icons.point_of_sale,
        label: 'pos'.tr(),
        requiredPermissions: const ['pos.view'],
        color: const Color(0xFFE91E63),
        onTap: () => _navigateTo(context, const PosScreen()),
      ),
      QuickAccessItem(
        icon: Icons.sell,
        label: 'add_sale'.tr(),
        requiredPermissions: const ['sales.create'],
        color: Colors.green,
        onTap: () => _navigateTo(context, const AddSalesInvoiceScreen()),
      ),
      QuickAccessItem(
        icon: Icons.shopping_cart,
        label: 'add_purchase'.tr(),
        requiredPermissions: const ['purchases.create'],
        color: Colors.deepOrange,
        onTap: () => _navigateTo(context, const AddPurchaseScreen()),
      ),
      QuickAccessItem(
        icon: Icons.receipt,
        label: 'receipt_voucher'.tr(),
        requiredPermissions: const ['receipt_vouchers.create'],
        color: Colors.teal,
        onTap: () => _navigateTo(context, const AddReceiptVoucherScreen()),
      ),
      QuickAccessItem(
        icon: Icons.payments,
        label: 'payment_voucher'.tr(),
        requiredPermissions: const ['payment_vouchers.create'],
        color: Colors.deepPurple,
        onTap: () => _navigateTo(context, const AddPaymentVoucherScreen()),
      ),
      QuickAccessItem(
        icon: Icons.list_alt,
        label: 'vouchers'.tr(),
        requiredPermissions: const ['receipt_vouchers.view','payment_vouchers.view'],
        requireAnyPermission: true,
        color: Colors.indigo,
        onTap: () => _navigateTo(context, const VouchersListScreen()),
      ),
      QuickAccessItem(
        icon: Icons.receipt_long,
        label: 'add_journal_entry'.tr(),
        requiredPermissions: const ['journals.create'],
        color: Colors.purple,
        onTap: () => _navigateTo(context, const AddJournalEntryScreen()),
      ),
      QuickAccessItem(
        icon: Icons.production_quantity_limits,
        label: 'add_product'.tr(),
        requiredPermissions: const ['products.create'],
        color: Colors.blue,
        onTap: () => _navigateTo(context, const AddProductScreen()),
      ),
      QuickAccessItem(
        icon: Icons.person_add,
        label: 'add_customer'.tr(),
        requiredPermissions: const ['customers.create'],
        color: Colors.cyan,
        onTap: () => _navigateTo(context, const AddCustomerScreen()),
      ),
      QuickAccessItem(
        icon: Icons.add_business,
        label: 'add_supplier'.tr(),
        requiredPermissions: const ['suppliers.create'],
        color: Colors.orange,
        onTap: () => _navigateTo(context, const AddSupplierScreen()),
      ),
      QuickAccessItem(
        icon: Icons.inventory,
        label: 'stock_movements'.tr(),
        requiredPermissions: const ['stock_movements.view'],
        color: const Color(0xFF4CAF50),
        onTap: () => _navigateTo(context, const StockMovementsListScreen()),
      ),
      QuickAccessItem(
        icon: Icons.book,
        label: 'general_ledger'.tr(),
        requiredPermissions: const ['reports.view'],
        color: const Color(0xFF795548),
        onTap: () => _navigateTo(context, const GeneralLedgerScreen()),
      ),
      QuickAccessItem(
        icon: Icons.assessment,
        label: 'financial_reports'.tr(),
        requiredPermissions: const ['reports.view'],
        color: Colors.red,
        onTap: () => _navigateTo(context, const ReportsHubScreen()),
      ),
      QuickAccessItem(
        icon: Icons.account_balance_wallet,
        label: 'payment_transactions'.tr(),
        requiredPermissions: const ['payments.view'],
        color: const Color(0xFF00695C),
        onTap: () => _navigateTo(context, const PaymentTransactionsScreen()),
      ),
      QuickAccessItem(
        icon: Icons.storefront_outlined,
        label: 'add_branch'.tr(),
        requiredPermissions: const ['branches.create'],
        color: Colors.brown,
        onTap: () => _navigateTo(context, const BranchFormScreen()),
      ),
      QuickAccessItem(
        icon: Icons.settings,
        label: 'settings'.tr(),
        requiredPermissions: const ['settings.view'],
        color: Colors.blueGrey,
        onTap: () => _navigateTo(context, const SettingsScreen()),
      ),
    ];

    if (isOwner) {
      final companyId = authService.companyId ?? '';
      final userId = authService.currentUser?.id ?? '';

      items.addAll([
        QuickAccessItem(
          icon: Icons.dashboard_customize,
          label: 'tr_local_18a5e3'.tr(),
        requiredPermissions: const ['system.owner'],
          color: Colors.amber.shade700,
          onTap: () => _navigateTo(context, const AdminDashboardScreen()),
        ),
        QuickAccessItem(
          icon: Icons.business,
          label: 'companies'.tr(),
        requiredPermissions: const ['system.owner'],
          color: Colors.blueGrey,
          onTap: () => _navigateTo(context, const ManageCompaniesScreen()),
        ),
        QuickAccessItem(
          icon: Icons.subscriptions,
          label: 'tr_local_8d527f'.tr(),
        requiredPermissions: const ['system.owner'],
          color: Colors.purple.shade700,
          onTap: () => _navigateTo(context, const ManageSubscriptionsScreen()),
        ),
        QuickAccessItem(
          icon: Icons.workspace_premium,
          label: 'tr_local_4a6ff6'.tr(),
        requiredPermissions: const ['system.owner'],
          color: Colors.deepOrange.shade700,
          onTap: () => _navigateTo(context, const ManagePlansScreen()),
        ),
        QuickAccessItem(
          icon: Icons.workspace_premium_outlined,
          label: 'tr_local_fd4347'.tr(),
        requiredPermissions: const ['system.owner'],
          color: Colors.teal.shade700,
          onTap: () => _navigateTo(
            context,
            SubscriptionPlansScreen(
              companyId: companyId,
              userId: userId,
            ),
          ),
        ),
      ]);
    }

    return items;
  }
}