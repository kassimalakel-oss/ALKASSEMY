// lib/screens/reports/reports_hub_screen.dart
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
import 'purchase_report_screen.dart';
import 'party_statement_screen.dart';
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
  List<ReportSection> _getReportSections() {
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
          ReportItem(
            title: 'customer_statement'.tr(),
            icon: Icons.person,
            color: Colors.blue,
            screen:
                const PartyStatementScreen(initialType: StatementType.customer),
            description: 'customer_statement_desc'.tr(),
            category: 'tr_local_abacf5'.tr(),
          ),
          ReportItem(
            title: 'supplier_statement'.tr(),
            icon: Icons.business,
            color: Colors.orange,
            screen:
                const PartyStatementScreen(initialType: StatementType.supplier),
            description: 'supplier_statement_desc'.tr(),
            category: 'tr_local_49562b'.tr(),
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
    final reportSections = _getReportSections();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('reports_hub'.tr()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: const TextStyle(fontSize: 11, color: Colors.white),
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
          final double cardExtent = width >= 800 ? 248 : width >= 520 ? 220 : 204;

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
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  pc.withValues(alpha: 0.9),
                  ThemeHelper.secondaryColor.withValues(alpha: 0.9)
                ]
              : [pc, ThemeHelper.secondaryColor],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: pc.withValues(alpha: isDark ? 0.3 : 0.2),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.analytics_outlined,
                color: Colors.white, size: 32),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'reports_hub'.tr(),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  'reports_hub_description'.tr(),
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
          if (MediaQuery.of(context).size.width >= 600)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(BuildContext context, bool isDark,
      {required String title, required IconData icon}) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: ThemeHelper.primaryColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: ThemeHelper.primaryColor, size: 20),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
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
    return Card(
      elevation: isDark ? 3 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                color.withValues(alpha: isDark ? 0.1 : 0.05),
                color.withValues(alpha: isDark ? 0.2 : 0.15),
              ],
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.3 : 0.1),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                        color: color.withValues(alpha: isDark ? 0.3 : 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 3)),
                  ],
                ),
                child: Icon(icon, color: color, size: 30),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : color),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.grey[400] : Colors.grey[600]),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                    color: color.withValues(alpha: isDark ? 0.3 : 0.1),
                    borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('open_report'.tr(),
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: color)),
                  const SizedBox(width: 4),
                  Icon(Icons.arrow_forward, size: 14, color: color),
                ]),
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
