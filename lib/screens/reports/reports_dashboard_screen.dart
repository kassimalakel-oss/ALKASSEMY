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

import 'package:easy_localization/easy_localization.dart';
import 'reports_hub_screen.dart';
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
            backgroundColor: Theme.of(context).colorScheme.surface,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            actions: [
              if (sp.currencyCode.isNotEmpty)
                Container(
                  margin: const EdgeInsetsDirectional.only(end: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
                  child: Text(sp.currencyCode,
                      style:
                          Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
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

                              _buildSectionTitle(
                                  'reportsHub'.tr(), Icons.auto_awesome_mosaic_rounded),
                              const SizedBox(height: 12),
                              Card(
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: BorderSide(
                                    color: Theme.of(context).dividerColor,
                                  ),
                                ),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 18, vertical: 8,
                                  ),
                                  leading: Container(
                                    width: 46,
                                    height: 46,
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Icon(
                                      Icons.grid_view_rounded,
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  title: Text(
                                    'reports_hub'.tr(),
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  subtitle: Text('reports_hub_description'.tr()),
                                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 17),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const ReportsHubScreen(),
                                    ),
                                  ),
                                ),
                              ),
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
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 20),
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
      childAspectRatio: isDesktop ? 1.85 : 1.35,
      children: [
        ReportCardWidget(
            title: '_pdf_dynamic_label_0017'.tr(),
            value: totalRevenue,
            icon: Icons.trending_up,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            prefix: '',
            suffix: sp.currencySymbol),
        ReportCardWidget(
            title: '_pdf_dynamic_label_0031'.tr(),
            value: totalExpenses,
            icon: Icons.trending_down,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            prefix: '',
            suffix: sp.currencySymbol),
        ReportCardWidget(
            title: '_pdf_dynamic_label_0261'.tr(),
            value: netIncome.abs(),
            icon: Icons.account_balance,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            prefix: netIncome >= 0 ? '' : '-',
            suffix: sp.currencySymbol),
        ReportCardWidget(
            title: '_pdf_dynamic_label_0014'.tr(),
            value: totalAssets,
            icon: Icons.account_balance_wallet,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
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

}
