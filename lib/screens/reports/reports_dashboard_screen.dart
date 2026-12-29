// lib/screens/reports/reports_dashboard_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/financial_report_service.dart';
import '../../models/financial_report_model.dart';
import '../../utils/responsive_helper.dart';
import '../../widgets/reports/report_card_widget.dart';
import '../../widgets/reports/financial_chart_widget.dart';
import '../../widgets/reports/period_selector_widget.dart';
import 'trial_balance_screen.dart';
import 'income_statement_screen.dart';
import 'balance_sheet_screen.dart';
import 'cash_flow_screen.dart';
import 'general_ledger_screen.dart';
import 'account_statement_screen.dart';
// ✅ تقارير المخازن
import 'warehouse_inventory_screen.dart';
import 'warehouse_stock_card_screen.dart';
import 'warehouse_valuation_screen.dart';

import 'package:easy_localization/easy_localization.dart';
import '../../widgets/common/responsive_page_content.dart';
class ReportsDashboardScreen extends StatefulWidget {
  const ReportsDashboardScreen({super.key});

  @override
  State<ReportsDashboardScreen> createState() => _ReportsDashboardScreenState();
}

class _ReportsDashboardScreenState extends State<ReportsDashboardScreen> {
  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _endDate = DateTime.now();
  bool _isLoading = false;
  IncomeStatement? _incomeStatement;
  BalanceSheet? _balanceSheet;

  final FinancialReportService _reportService = FinancialReportService();

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId != null) {
        final results = await Future.wait([
          _reportService.getIncomeStatement(
              companyId: companyId, startDate: _startDate, endDate: _endDate),
          _reportService.getBalanceSheet(
              companyId: companyId, asOfDate: _endDate),
        ]);

        if (mounted) {
          setState(() {
            _incomeStatement = results[0] as IncomeStatement?;
            _balanceSheet = results[1] as BalanceSheet?;
          });
        }
      }
    } catch (e) {
      debugPrint('Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onPeriodChanged(DateTime startDate, DateTime endDate) {
    setState(() {
      _startDate = startDate;
      _endDate = endDate;
    });
    _loadDashboardData();
  }

  double _getCurrentAssetsTotal() {
    if (_balanceSheet == null || _balanceSheet!.currentAssets.isEmpty) return 0;
    return _balanceSheet!.currentAssets
        .fold(0, (sum, item) => sum + item.netClosingBalance.abs());
  }

  double _getFixedAssetsTotal() {
    if (_balanceSheet == null || _balanceSheet!.fixedAssets.isEmpty) return 0;
    return _balanceSheet!.fixedAssets.fold(0, (sum, item) => sum + item.amount);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SettingsProvider>(
      builder: (context, sp, child) {
        final isDesktop = MediaQuery.of(context).size.width > 900;
        final screenPadding = ResponsiveHelper.getScreenPadding(context);

        return Scaffold(
          appBar: AppBar(
            title: Text('lbl_لوحة_التقارير_المالية'.tr()),
            centerTitle: false,
            backgroundColor: const Color(0xFF1A237E),
            foregroundColor: Colors.white,
            actions: [
              if (sp.currencyCode.isNotEmpty)
                Container(
                  margin: const EdgeInsetsDirectional.only(end: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12)),
                  child: Text(sp.currencyCode,
                      style:
                          const TextStyle(fontSize: 12, color: Colors.white)),
                ),
              IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: _loadDashboardData),
            ],
          ),
          body: ResponsivePageContent(
        maxWidth: 1440,
        child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      padding: screenPadding,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                              maxWidth:
                                  isDesktop ? 1200 : constraints.maxWidth),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              PeriodSelectorWidget(
                                  startDate: _startDate,
                                  endDate: _endDate,
                                  onPeriodChanged: _onPeriodChanged),
                              const SizedBox(height: 24),

                              // ✅ المؤشرات المالية
                              _buildSectionTitle(
                                  'tr_local_163650'.tr(), Icons.dashboard),
                              const SizedBox(height: 12),
                              _buildKPICards(sp, isDesktop),
                              const SizedBox(height: 24),

                              // ✅ الرسوم البيانية (سطح مكتب فقط)
                              if (isDesktop) ...[
                                _buildSectionTitle(
                                    'tr_local_8e6cd9'.tr(), Icons.bar_chart),
                                const SizedBox(height: 12),
                                _buildChartsRow(),
                                const SizedBox(height: 24),
                              ],

                              // ✅ التقارير المالية
                              _buildSectionTitle(
                                  'reportsHub'.tr(), Icons.analytics_outlined),
                              const SizedBox(height: 12),
                              _buildFinancialReportsList(isDesktop),
                              const SizedBox(height: 24),

                              // ✅ تقارير المخازن
                              _buildSectionTitle(
                                  'warehouse_reports'.tr(), Icons.warehouse),
                              const SizedBox(height: 12),
                              _buildWarehouseReportsList(isDesktop),
                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
      ),
        );
      },
    );
  }

  // ✅ عنوان قسم
  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF1A237E).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: const Color(0xFF1A237E), size: 20),
        ),
        const SizedBox(width: 12),
        Text(title,
            style: TextStyle(
                fontSize: ResponsiveHelper.getFontSize(context, 18),
                fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildKPICards(SettingsProvider sp, bool isDesktop) {
    final totalRevenue = _incomeStatement?.totalRevenues ?? 0;
    final totalExpenses = _incomeStatement?.totalExpenses ?? 0;
    final netIncome = _incomeStatement?.netIncome ?? 0;
    final totalAssets = _balanceSheet?.totalAssets ?? 0;

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: isDesktop ? 4 : 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      // KPI cards include an icon, title and monetary value.
      childAspectRatio: isDesktop ? 1.7 : 1.0,
      children: [
        ReportCardWidget(
            title: '_pdf_dynamic_label_0017'.tr(),
            value: totalRevenue,
            icon: Icons.trending_up,
            color: Colors.green,
            prefix: '',
            suffix: sp.currencySymbol),
        ReportCardWidget(
            title: '_pdf_dynamic_label_0031'.tr(),
            value: totalExpenses,
            icon: Icons.trending_down,
            color: Colors.red,
            prefix: '',
            suffix: sp.currencySymbol),
        ReportCardWidget(
            title: '_pdf_dynamic_label_0261'.tr(),
            value: netIncome.abs(),
            icon: Icons.account_balance,
            color: netIncome >= 0 ? Colors.green : Colors.red,
            prefix: netIncome >= 0 ? '' : '-',
            suffix: sp.currencySymbol),
        ReportCardWidget(
            title: '_pdf_dynamic_label_0014'.tr(),
            value: totalAssets,
            icon: Icons.account_balance_wallet,
            color: Colors.blue,
            prefix: '',
            suffix: sp.currencySymbol),
      ],
    );
  }

  Widget _buildChartsRow() {
    final totalRevenue = _incomeStatement?.totalRevenues ?? 0;
    final totalExpenses = _incomeStatement?.totalExpenses ?? 0;
    final currentAssets = _getCurrentAssetsTotal();
    final fixedAssets = _getFixedAssetsTotal();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
            child: FinancialChartWidget(
                title: 'lbl_الإيرادات_vs_المصروفات'.tr(),
                chartType: FinancialChartType.bar,
                data: {'lbl_الإيرادات'.tr(): totalRevenue, 'lbl_المصروفات'.tr(): totalExpenses})),
        const SizedBox(width: 16),
        Expanded(
            child: FinancialChartWidget(
                title: 'lbl_توزيع_الأصول'.tr(),
                chartType: FinancialChartType.pie,
                data: {
              'lbl_الأصول_المتداولة'.tr(): currentAssets,
              'lbl_الأصول_الثابتة'.tr(): fixedAssets
            })),
      ],
    );
  }

  // ============================================================
  // ✅ قائمة التقارير المالية
  // ============================================================
  Widget _buildFinancialReportsList(bool isDesktop) {
    final reports = [
      {
        'title': '_pdf_dynamic_label_0359'.tr(),
        'icon': Icons.account_balance,
        'color': Colors.blue,
        'description': 'tr_local_56280d'.tr(),
        'screen': const TrialBalanceScreen()
      },
      {
        'title': '_pdf_dynamic_label_0291'.tr(),
        'icon': Icons.trending_up,
        'color': Colors.green,
        'description': 'income_statement_desc'.tr(),
        'screen': const IncomeStatementScreen()
      },
      {
        'title': '_pdf_dynamic_label_0149'.tr(),
        'icon': Icons.account_balance_wallet,
        'color': Colors.purple,
        'description': 'balance_sheet_desc'.tr(),
        'screen': const BalanceSheetScreen()
      },
      {
        'title': 'tr_local_42dfc5'.tr(),
        'icon': Icons.attach_money,
        'color': Colors.orange,
        'description': 'tr_local_77eaa4'.tr(),
        'screen': const CashFlowScreen()
      },
      {
        'title': 'ledger'.tr(),
        'icon': Icons.book,
        'color': Colors.teal,
        'description': 'tr_local_136110'.tr(),
        'screen': const GeneralLedgerScreen()
      },
      {
        'title': '_pdf_dynamic_label_0295'.tr(),
        'icon': Icons.receipt_long,
        'color': Colors.indigo,
        'description': 'tr_local_065d73'.tr(),
        'screen': const AccountStatementScreen()
      },
    ];

    return _buildReportGrid(reports, isDesktop);
  }

  // ============================================================
  // ✅ قائمة تقارير المخازن
  // ============================================================
  Widget _buildWarehouseReportsList(bool isDesktop) {
    final reports = [
      {
        'title': 'warehouse_inventory'.tr(),
        'icon': Icons.inventory_2,
        'color': Colors.indigo,
        'description': 'tr_local_8dbc17'.tr(),
        'screen': const WarehouseInventoryScreen()
      },
      {
        'title': '_pdf_dynamic_label_0157'.tr(),
        'icon': Icons.receipt,
        'color': Colors.cyan,
        'description': 'tr_local_91d50b'.tr(),
        'screen': const WarehouseStockCardScreen()
      },
      {
        'title': 'warehouse_valuation'.tr(),
        'icon': Icons.assessment,
        'color': Colors.deepPurple,
        'description': 'tr_local_b40f26'.tr(),
        'screen': const WarehouseValuationScreen()
      },
    ];

    return _buildReportGrid(reports, isDesktop);
  }

  // ============================================================
  // ✅ شبكة التقارير (دالة مشتركة)
  // ============================================================
  Widget _buildReportGrid(List<Map<String, dynamic>> reports, bool isDesktop) {
    final crossAxisCount = isDesktop ? 2 : 1;

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: crossAxisCount,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      // Horizontal report rows need enough height for two text lines and padding.
      childAspectRatio: isDesktop ? 4.5 : 3.0,
      children: reports
          .map((r) => _buildReportRow(
                title: r['title'] as String,
                icon: r['icon'] as IconData,
                color: r['color'] as Color,
                description: r['description'] as String,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => r['screen'] as Widget),
                  ).then((_) => _loadDashboardData());
                },
              ))
          .toList(),
    );
  }

  // ============================================================
  // ✅ بطاقة تقرير أفقية مستطيلة
  // ============================================================
  Widget _buildReportRow({
    required String title,
    required IconData icon,
    required Color color,
    required String description,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 1,
      shadowColor: Colors.black12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border(left: BorderSide(color: color, width: 3)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF2C3E50))),
                    const SizedBox(height: 3),
                    Text(description,
                        style: TextStyle(
                            fontSize: 11, color: Colors.grey.shade600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(6)),
                child: Icon(Icons.arrow_forward_ios,
                    color: color.withValues(alpha: 0.6), size: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
