// lib/screens/dashboard/widgets/stats_summary_card.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../providers/company_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../data/offline/dashboard_snapshot_cache.dart';
import '../../../services/sales_service.dart';
import '../../../services/purchase_service.dart';
import '../../../services/accounting_service.dart';
import '../../../services/auth_service.dart';
import '../../../utils/theme_helper.dart';

class StatsSummaryCard extends StatefulWidget {
  final String? companyId;
  final String? periodId;
  final String? cashBoxId;
  final String? branchId;
  final String? costCenterId;

  const StatsSummaryCard({
    super.key,
    this.companyId,
    this.periodId,
    this.cashBoxId,
    this.branchId,
    this.costCenterId,
  });

  @override
  State<StatsSummaryCard> createState() => StatsSummaryCardState();
}

class StatsSummaryCardState extends State<StatsSummaryCard> {
  double _totalSales = 0;
  double _totalPurchases = 0;
  double _cashBalance = 0;
  double _netProfit = 0;
  bool _isLoading = true;
  String? _error;

  final SalesService _salesService = SalesService();
  final PurchaseService _purchaseService = PurchaseService();
  final DashboardSnapshotCache _snapshotCache = DashboardSnapshotCache();
  int _loadGeneration = 0;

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
    if (oldWidget.companyId != widget.companyId ||
        oldWidget.periodId != widget.periodId ||
        oldWidget.cashBoxId != widget.cashBoxId ||
        oldWidget.branchId != widget.branchId ||
        oldWidget.costCenterId != widget.costCenterId) {
      _loadStats();
    }
  }

  Future<void> refresh() => _loadStats();

  Future<void> _loadStats() async {
    if (!mounted) return;
    final generation = ++_loadGeneration;
    final cp = Provider.of<CompanyProvider>(context, listen: false);
    var companyId = widget.companyId ?? cp.currentCompanyId;
    if (companyId == null || companyId.isEmpty) {
      companyId = await Provider.of<AuthService>(context, listen: false)
          .getCurrentCompanyId()
          .timeout(const Duration(seconds: 4), onTimeout: () => null);
    }

    if (companyId == null || companyId.isEmpty) {
      setState(() {
        _isLoading = false;
        _error = 'company_logo_no_company'.tr();
      });
      return;
    }

    // Dashboard defaults are company-wide. Only explicitly supplied filters
    // may narrow these figures; FilterProvider's auto-selected defaults must
    // never hide opening balances.
    final periodId = widget.periodId;
    final cashBoxId = widget.cashBoxId;
    final branchId = widget.branchId;
    final costCenterId = widget.costCenterId;

    Map<String, dynamic>? cached;
    try {
      cached = await _snapshotCache.read(
        entityType: 'dashboard_summary_v1',
        companyId: companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
    } catch (e) {
      debugPrint('Dashboard local snapshot unavailable: $e');
    }
    if (!mounted || generation != _loadGeneration) return;

    if (cached != null) {
      final localSnapshot = cached;
      setState(() {
        _totalSales = (localSnapshot['total_sales'] as num?)?.toDouble() ?? 0;
        _totalPurchases =
            (localSnapshot['total_purchases'] as num?)?.toDouble() ?? 0;
        _cashBalance = (localSnapshot['cash_balance'] as num?)?.toDouble() ?? 0;
        _netProfit = (localSnapshot['net_profit'] as num?)?.toDouble() ?? 0;
        _isLoading = false;
        _error = null;
      });
    } else {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final accounting = Provider.of<AccountingService>(context, listen: false);
      final results = await Future.wait([
        _salesService.getSalesStats(
          companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
        ).timeout(const Duration(seconds: 12)),
        _purchaseService.getPurchasesStats(
          companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
        ).timeout(const Duration(seconds: 12)),
        accounting.getDashboardSummary(
          companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
          throwOnError: true,
        ).timeout(const Duration(seconds: 12)),
      ]);

      final salesStats = results[0] as Map<String, dynamic>;
      final purchaseStats = results[1] as Map<String, dynamic>;
      final summary = results[2] as Map<String, dynamic>;
      final totalSales = ((salesStats['totalBaseSales'] ??
              salesStats['totalSales'] ?? 0) as num).toDouble();
      final totalPurchases = ((purchaseStats['totalBasePurchases'] ??
              purchaseStats['totalPurchases'] ?? 0) as num).toDouble();
      final cashBalance = ((summary['cashBalance'] ??
              summary['cash_balance'] ?? summary['total_cash'] ?? 0) as num)
          .toDouble();
      final netProfit = ((summary['netProfit'] ??
              summary['net_profit'] ?? summary['profit'] ?? 0) as num)
          .toDouble();

      final snapshot = <String, dynamic>{
        'total_sales': totalSales,
        'total_purchases': totalPurchases,
        'cash_balance': cashBalance,
        'net_profit': netProfit,
      };
      try {
        await _snapshotCache.write(
          entityType: 'dashboard_summary_v1',
          companyId: companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
          costCenterId: costCenterId,
          payload: snapshot,
        );
      } catch (e) {
        debugPrint('Dashboard local snapshot write failed: $e');
      }

      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _totalSales = totalSales;
        _totalPurchases = totalPurchases;
        _cashBalance = cashBalance;
        _netProfit = netProfit;
        _isLoading = false;
        _error = null;
      });
    } catch (e) {
      debugPrint('Dashboard stats refresh failed; keeping local snapshot: $e');
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoading = false;
        _error = cached == null ? 'tr_local_9bb660'.tr() : null;
      });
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
