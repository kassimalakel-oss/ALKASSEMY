// lib/screens/reports/reports_hub_screen.dart
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../utils/theme_helper.dart';

// التقارير المالية
import 'trial_balance_screen.dart';
import 'general_ledger_screen.dart';
import 'account_statement_screen.dart';
import 'balance_sheet_screen.dart';
import 'income_statement_screen.dart';
import 'cash_flow_screen.dart';
import 'retained_earnings_screen.dart';
import 'sales_return_report_screen.dart';

// تقارير المخازن
import 'warehouse_inventory_screen.dart';
import 'warehouse_stock_card_screen.dart';
import 'warehouse_valuation_screen.dart';

// تقارير المبيعات والمشتريات
import 'sales_report_screen.dart';
import 'sales_analysis_report_screen.dart';
import 'item_sales_report_screen.dart';
import 'purchase_report_screen.dart';
import 'statement_reports_screen.dart';

// تقارير أخرى

// ============================================================
// 1. نماذج بيانات قوية النوع (Strongly Typed Models)
// ============================================================
class ReportItem {
  final String title;
  final IconData icon;
  final Color color;
  final Widget screen;
  final String description;
  final String category;

  const ReportItem({
    required this.title,
    required this.icon,
    required this.color,
    required this.screen,
    required this.description,
    required this.category,
  });
}

class ReportSection {
  final String title;
  final IconData icon;
  final List<ReportItem> reports;

  const ReportSection({
    required this.title,
    required this.icon,
    required this.reports,
  });
}

// ============================================================
// 2. واجهة العرض الرئيسية
// ============================================================
class ReportsHubScreen extends StatelessWidget {
  const ReportsHubScreen({super.key});

  // تجميع التقارير في دالة منفصلة لمنع إعادة البناء العشوائي للبيانات
  List<ReportSection> _getReportSections(BuildContext context) {
    return [
      ReportSection(
        title: 'financial_reports'.tr(),
        icon: Icons.analytics_outlined,
        reports: [
          ReportItem(
            title: 'trial_balance'.tr(),
            icon: Icons.balance,
            color: Colors.blue,
            screen: const TrialBalanceScreen(),
            description: 'trial_balance_desc'.tr(),
            category: 'financial'.tr(),
          ),
          ReportItem(
            title: 'general_ledger'.tr(),
            icon: Icons.book,
            color: Colors.brown,
            screen: const GeneralLedgerScreen(),
            description: 'general_ledger_desc'.tr(),
            category: 'financial'.tr(),
          ),
          ReportItem(
            title: 'account_statement'.tr(),
            icon: Icons.receipt_long,
            color: Colors.teal,
            screen: const AccountStatementScreen(),
            description: 'account_statement_desc'.tr(),
            category: 'financial'.tr(),
          ),
          ReportItem(
            title: 'balance_sheet'.tr(),
            icon: Icons.account_balance,
            color: Colors.purple,
            screen: const BalanceSheetScreen(),
            description: 'balance_sheet_desc'.tr(),
            category: 'financial'.tr(),
          ),
          ReportItem(
            title: 'income_statement'.tr(),
            icon: Icons.trending_up,
            color: Colors.green,
            screen: const IncomeStatementScreen(),
            description: 'income_statement_desc'.tr(),
            category: 'financial'.tr(),
          ),
          ReportItem(
            title: 'cash_flow_statement'.tr(),
            icon: Icons.account_balance_wallet,
            color: Colors.orange,
            screen: const CashFlowScreen(),
            description: 'cash_flow_desc'.tr(),
            category: 'financial'.tr(),
          ),
          ReportItem(
            title: 'lbl_قائمة_الأرباح_المحتجزة'.tr(),
            icon: Icons.savings_outlined,
            color: Colors.deepPurple,
            screen: const RetainedEarningsScreen(),
            description: 'report_retained_desc'.tr(),
            category: 'financial'.tr(),
          ),
        ],
      ),
      ReportSection(
        title: 'sales_purchase_reports'.tr(),
        icon: Icons.receipt,
        reports: [
          ReportItem(
            title: 'sales_report'.tr(),
            icon: Icons.sell,
            color: Colors.green,
            screen: const SalesReportScreen(),
            description: 'sales_report_desc'.tr(),
            category: 'tr_local_035b54'.tr(),
          ),
          ReportItem(
            title: context.locale.languageCode == 'ar'
                ? 'تحليل المبيعات'
                : 'Sales analysis',
            icon: Icons.query_stats,
            color: Colors.blueGrey,
            screen: const SalesAnalysisReportScreen(),
            description: context.locale.languageCode == 'ar'
                ? 'تحليل اتجاه المبيعات والتحصيل والخصومات والضرائب'
                : 'Analyze sales trends, collections, discounts and tax',
            category: 'tr_local_035b54'.tr(),
          ),
          ReportItem(
            title: context.locale.languageCode == 'ar'
                ? 'مبيعات الأصناف'
                : 'Item sales',
            icon: Icons.inventory_2_outlined,
            color: Colors.teal,
            screen: const ItemSalesReportScreen(),
            description: context.locale.languageCode == 'ar'
                ? 'كميات وقيم الأصناف المباعة من الفواتير ونقاط البيع'
                : 'Item quantities and sales from invoices and POS',
            category: 'tr_local_035b54'.tr(),
          ),
          ReportItem(
            title: 'purchase_report'.tr(),
            icon: Icons.shopping_cart,
            color: Colors.orange,
            screen: const PurchaseReportScreen(),
            description: 'purchase_report_desc'.tr(),
            category: '_pdf_fragment_0173'.tr(),
          ),
          ReportItem(
            title: 'report_sales_returns'.tr(),
            icon: Icons.assignment_return,
            color: Colors.deepOrange,
            screen: const SalesReturnReportScreen(),
            description: 'report_sales_returns'.tr(),
            category: 'tr_local_035b54'.tr(),
          ),
          ReportItem(
            title: 'party_statements'.tr(),
            icon: Icons.people,
            color: Colors.purple,
            screen: const StatementReportsScreen(),
            description: 'party_statements_desc'.tr(),
            category: 'tr_local_fc1ffd'.tr(),
          ),
        ],
      ),
      ReportSection(
        title: 'warehouse_reports'.tr(),
        icon: Icons.warehouse,
        reports: [
          ReportItem(
            title: 'warehouse_inventory_report'.tr(),
            icon: Icons.inventory_2,
            color: Colors.indigo,
            screen: const WarehouseInventoryScreen(),
            description: 'warehouse_inventory_desc'.tr(),
            category: 'tr_local_bf0b9b'.tr(),
          ),
          ReportItem(
            title: 'stock_card'.tr(),
            icon: Icons.receipt,
            color: Colors.cyan,
            screen: const WarehouseStockCardScreen(),
            description: 'stock_card_desc'.tr(),
            category: 'tr_local_bf0b9b'.tr(),
          ),
          ReportItem(
            title: 'warehouse_valuation'.tr(),
            icon: Icons.assessment,
            color: Colors.deepPurple,
            screen: const WarehouseValuationScreen(),
            description: 'warehouse_valuation_desc'.tr(),
            category: 'tr_local_bf0b9b'.tr(),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context, listen: true);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    // جلب البيانات مرة واحدة فقط عند البناء
    final reportSections = _getReportSections(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('reports_hub'.tr()),
        centerTitle: false,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final int crossAxisCount = width >= 1200 ? 4 : width >= 800 ? 3 : width >= 520 ? 2 : 1;
          // Report cards contain an icon, title, description and action.
          // A fixed main-axis extent prevents vertical overflow on narrow phones.
          final double cardExtent = width >= 800 ? 132 : 116;

          return ResponsivePageContent(
            child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildWelcomeCard(context, isDark, pc, settings),
                const SizedBox(height: 24),
                ...reportSections.map((section) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionTitle(
                          context,
                          isDark,
                          title: section.title,
                          icon: section.icon,
                        ),
                        const SizedBox(height: 16),
                        _buildReportsGrid(
                          context: context,
                          reports: section.reports,
                          crossAxisCount: crossAxisCount,
                          mainAxisExtent: cardExtent,
                          isDark: isDark,
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 32),
              ],
            ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildReportsGrid({
    required BuildContext context,
    required List<ReportItem> reports,
    required int crossAxisCount,
    required double mainAxisExtent,
    required bool isDark,
  }) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        mainAxisExtent: mainAxisExtent,
      ),
      itemCount: reports.length,
      itemBuilder: (context, index) {
        final report = reports[index];
        return _buildReportCard(
          context,
          title: report.title,
          icon: report.icon,
          color: report.color,
          description: report.description,
          isDark: isDark,
          onTap: () => _navigateTo(context, report.screen),
        );
      },
    );
  }

  Widget _buildWelcomeCard(
    BuildContext context,
    bool isDark,
    Color pc,
    SettingsProvider settings,
  ) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.analytics_outlined,
                color: theme.colorScheme.onSurfaceVariant, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('reports_hub'.tr(),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    )),
                const SizedBox(height: 4),
                Text('reports_hub_description'.tr(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    )),
              ],
            ),
          ),
          if (MediaQuery.of(context).size.width >= 600)
            Text(
              '${settings.currencyCode} (${settings.currencySymbol})',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(BuildContext context, bool isDark,
      {required String title, required IconData icon}) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon,
              color: theme.colorScheme.onSurfaceVariant, size: 18),
        ),
        const SizedBox(width: 10),
        Text(title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            )),
      ],
    );
  }

  Widget _buildReportCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
    required String description,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon,
                    color: theme.colorScheme.onSurfaceVariant, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Directionality.of(context) == ui.TextDirection.rtl
                    ? Icons.arrow_back_ios_new_rounded
                    : Icons.arrow_forward_ios_rounded,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateTo(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }
}
