// lib/screens/dashboard/widgets/stats_summary_card.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../providers/company_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/filter_provider.dart';
import '../../../services/sales_service.dart';
import '../../../services/purchase_service.dart';
import '../../../services/accounting_service.dart';
import '../../../utils/theme_helper.dart';

class StatsSummaryCard extends StatefulWidget {
  final String? periodId;
  final String? cashBoxId;
  final String? branchId;
  final String? costCenterId;

  const StatsSummaryCard({
    super.key,
    this.periodId,
    this.cashBoxId,
    this.branchId,
    this.costCenterId,
  });

  @override
  State<StatsSummaryCard> createState() => _StatsSummaryCardState();
}

class _StatsSummaryCardState extends State<StatsSummaryCard> {
  double _totalSales = 0;
  double _totalPurchases = 0;
  double _cashBalance = 0;
  double _netProfit = 0;
  bool _isLoading = true;
  String? _error;

  final SalesService _salesService = SalesService();
  final PurchaseService _purchaseService = PurchaseService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadStats();
    });
  }

  @override
  void didUpdateWidget(StatsSummaryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.periodId != widget.periodId ||
        oldWidget.cashBoxId != widget.cashBoxId ||
        oldWidget.branchId != widget.branchId ||
        oldWidget.costCenterId != widget.costCenterId) {
      _loadStats();
    }
  }

  Future<void> _loadStats() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final cp = Provider.of<CompanyProvider>(context, listen: false);
      final companyId = cp.currentCompanyId;

      if (companyId == null || companyId.isEmpty) {
        setState(() {
          _isLoading = false;
          _error = 'company_logo_no_company'.tr();
        });
        return;
      }

      final filterProvider =
          Provider.of<FilterProvider>(context, listen: false);

      final periodId = widget.periodId ?? filterProvider.selectedPeriod?.id;
      final cashBoxId = widget.cashBoxId ?? filterProvider.selectedCashBox?.id;
      final branchId = widget.branchId ?? filterProvider.selectedBranch?.id;
      final costCenterId =
          widget.costCenterId ?? filterProvider.selectedCostCenter?.id;

      final accounting = Provider.of<AccountingService>(context, listen: false);

      // 1. جلب المبيعات والمشتريات
      final salesStats = await _salesService.getSalesStats(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      final purchaseStats = await _purchaseService.getPurchasesStats(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      final totalSalesBase =
          salesStats['totalBaseSales'] ?? salesStats['totalSales'] ?? 0.0;
      final totalPurchasesBase = purchaseStats['totalBasePurchases'] ??
          purchaseStats['totalPurchases'] ??
          0.0;

      // 2. جلب ملخص الحسابات (الصندوق والربح الفعلي)
      final summary = await accounting.getDashboardSummary(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      // ✅ إصلاح مفاتيح رصيد الصندوق (دعم snake_case و camelCase)
      final cashBalance = (summary['cash_balance'] ??
              summary['cashBalance'] ??
              summary['total_cash'] ??
              0)
          .toDouble();

      // ✅ جلب صافي الربح الحقيقي من قاعدة البيانات بدلاً من طرح المشتريات
      final netProfit = (summary['net_profit'] ??
              summary['netProfit'] ??
              summary['profit'] ??
              0)
          .toDouble();

      if (mounted) {
        setState(() {
          _totalSales = (totalSalesBase as num).toDouble();
          _totalPurchases = (totalPurchasesBase as num).toDouble();
          _cashBalance = cashBalance;
          _netProfit = netProfit; // تم التصحيح هنا
          _isLoading = false;
          _error = null;
        });
      }
    } catch (e) {
      debugPrint('❌ StatsSummaryCard error: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'tr_local_9bb660'.tr();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;
    final isTablet = screenWidth >= 600 && screenWidth < 1200;
    final isDesktop = screenWidth >= 1200;

    int crossAxisCount = isDesktop ? 4 : 2;
    double titleFontSize = isMobile ? 12 : 14;
    double valueFontSize = isMobile ? 16 : (isTablet ? 18 : 20);

    if (_isLoading) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: _buildDecoration(isDark),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: primaryColor),
              const SizedBox(height: 12),
              Text(
                'loading_statistics'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_error != null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: _buildDecoration(isDark),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                color: Colors.orange,
                size: 32,
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  fontSize: 12,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _loadStats,
                icon: const Icon(Icons.refresh, size: 16),
                label: Text('retry'.tr()),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final displaySales = _totalSales;
    final displayPurchases = _totalPurchases;
    final displayCash = _cashBalance;
    final displayProfit = _netProfit;

    return Container(
      decoration: _buildDecoration(isDark),
      // ✅ التعديل الجذري: استخدام GridView مع GridDelegate للتحكم الدقيق في الارتفاع
      child: GridView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.all(isMobile ? 12 : 16),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: isMobile ? 8 : 12,
          mainAxisSpacing: isMobile ? 8 : 12,
          // ✅ إعطاء ارتفاع ثابت للبطاقة يمنع انهيارها في الشاشات الصغيرة (95 بيكسل للموبايل)
          mainAxisExtent: isMobile ? 95 : 110,
        ),
        children: [
          _buildStatItem(
            title: 'total_sales'.tr(),
            value: displaySales,
            icon: Icons.trending_up,
            color: Colors.green,
            titleFontSize: titleFontSize,
            valueFontSize: valueFontSize,
            isMobile: isMobile,
            isDark: isDark,
            showTrendIcon: true,
            settings: settings,
          ),
          _buildStatItem(
            title: 'total_purchases'.tr(),
            value: displayPurchases,
            icon: Icons.shopping_cart,
            color: Colors.orange,
            titleFontSize: titleFontSize,
            valueFontSize: valueFontSize,
            isMobile: isMobile,
            isDark: isDark,
            showTrendIcon: false,
            settings: settings,
          ),
          _buildStatItem(
            title: 'cash_balance'.tr(),
            value: displayCash,
            icon: Icons.account_balance_wallet,
            color: Colors.blue,
            titleFontSize: titleFontSize,
            valueFontSize: valueFontSize,
            isMobile: isMobile,
            isDark: isDark,
            showTrendIcon: false,
            settings: settings,
          ),
          _buildStatItem(
            title: 'net_profit'.tr(),
            value: displayProfit,
            icon: Icons.assessment,
            color: _netProfit >= 0 ? Colors.purple : Colors.red,
            titleFontSize: titleFontSize,
            valueFontSize: valueFontSize,
            isMobile: isMobile,
            isDark: isDark,
            showTrendIcon: _netProfit > 0,
            settings: settings,
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem({
    required String title,
    required double value,
    required IconData icon,
    required Color color,
    required double titleFontSize,
    required double valueFontSize,
    required bool isMobile,
    required bool isDark,
    required bool showTrendIcon,
    required SettingsProvider settings,
  }) {
    return Container(
      padding: EdgeInsets.all(isMobile ? 10 : 16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(isMobile ? 8 : 10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.25 : 0.15),
              borderRadius: BorderRadius.circular(isMobile ? 10 : 12),
            ),
            child: Icon(icon, color: color, size: isMobile ? 20 : 24),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment:
                  MainAxisAlignment.center, // ✅ توسيط المحتوى عمودياً
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: titleFontSize,
                    color: isDark ? Colors.grey[400] : Colors.grey.shade600,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow:
                      TextOverflow.ellipsis, // ✅ إضافة النقاط إذا طال النص
                ),
                const SizedBox(height: 4),
                // ✅ استخدام FittedBox لحماية الرقم من التجاوز الأفقي
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Row(
                    children: [
                      Text(
                        settings.formatMoneyWithDisplayCurrency(value),
                        style: TextStyle(
                          fontSize: valueFontSize,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                      if (showTrendIcon && value != 0) ...[
                        const SizedBox(width: 4),
                        Icon(
                          value > 0 ? Icons.trending_up : Icons.trending_down,
                          color: value > 0 ? Colors.green : Colors.red,
                          size: isMobile ? 16 : 18,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _buildDecoration(bool isDark) {
    return BoxDecoration(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }
}
