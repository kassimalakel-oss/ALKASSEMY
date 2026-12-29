// lib/screens/dashboard/tabs/home_tab.dart
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../providers/company_provider.dart';
import '../../../providers/subscription_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/inventory_provider.dart';
import '../../../providers/chart_provider.dart';
import '../../../services/auth_service.dart';
import '../../../services/role_service.dart';
import '../../reports/warehouse_inventory_screen.dart';
import '../../../utils/theme_helper.dart';
import '../../../screens/subscriptions/subscription_plans_screen.dart';
import '../widgets/sales_chart_card.dart';
import '../widgets/expenses_chart_card.dart';
import '../widgets/stats_summary_card.dart';
import '../widgets/quick_access_grid.dart';
import '../widgets/recent_activities_list.dart';
import '../../../models/fiscal_period_model.dart';
import '../../../models/cash_box_model.dart';
import '../../../models/branch_model.dart';
import '../../../models/cost_center_model.dart';
import 'profile_tab.dart';

class HomeTab extends StatefulWidget {
  final FiscalPeriodModel? period;
  final CashBoxModel? cashBox;
  final BranchModel? branch;
  final CostCenterModel? costCenter;

  const HomeTab({
    super.key,
    this.period,
    this.cashBox,
    this.branch,
    this.costCenter,
  });

  @override
  HomeTabState createState() => HomeTabState();
}

class HomeTabState extends State<HomeTab> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  String? _companyId;
  bool _isInitialized = false;
  bool _isDataLoaded = false;
  bool _isLoading = true;
  String? _error;

  late PageController _pageController;
  final ValueNotifier<int> _currentPageNotifier = ValueNotifier<int>(0);
  final int _totalPages = 5;
  Timer? _autoPlayTimer;

  String _userName = '';
  String _userEmail = '';
  String _roleDisplayName = 'viewer'.tr();

  List<Widget> _pages = [];
  final GlobalKey<StatsSummaryCardState> _statsSummaryKey =
      GlobalKey<StatsSummaryCardState>();

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);
    _loadUserInfo();
    _loadRoleName();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final activeCompanyId =
        Provider.of<CompanyProvider>(context).currentCompanyId;
    if (_isInitialized &&
        activeCompanyId != null &&
        activeCompanyId.isNotEmpty &&
        activeCompanyId != _companyId) {
      _companyId = activeCompanyId;
      _isDataLoaded = false;
      unawaited(_loadDataWithFilters(forceRefresh: true));
    }
  }

  @override
  void didUpdateWidget(HomeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.period != oldWidget.period ||
        widget.cashBox != oldWidget.cashBox ||
        widget.branch != oldWidget.branch ||
        widget.costCenter != oldWidget.costCenter) {
      _loadDataWithFilters(forceRefresh: true);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _stopAutoPlay();
    _currentPageNotifier.dispose();
    super.dispose();
  }

  void _loadUserInfo() {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final user = authService.currentUser;

      if (user != null) {
        final metadata = user.userMetadata ?? {};
        final fullName = metadata['full_name']?.toString() ??
            metadata['fullName']?.toString() ??
            metadata['name']?.toString();

        final email = user.email ?? '';
        _userName = (fullName != null && fullName.trim().isNotEmpty)
            ? fullName.trim()
            : (email.isNotEmpty ? email.split('@').first : 'viewer'.tr());
        _userEmail = email;
      } else {
        _userName = 'viewer'.tr();
        _userEmail = '';
      }
    } catch (e) {
      _userName = 'viewer'.tr();
      _userEmail = '';
    }

    if (mounted) setState(() {});
  }

  Future<void> _loadRoleName() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final userProfile = await authService.getUserProfile();
      final roleId = userProfile?['role_id'] as String?;
      final companyId = await authService.getCurrentCompanyId();

      if (roleId != null && companyId != null) {
        try {
          final roleService = RoleService();
          final roles = await roleService.getRoles(companyId);
          final role = roles.firstWhere((r) => r.id == roleId);
          if (mounted) {
            setState(() {
              _roleDisplayName = role.displayName;
            });
          }
        } catch (_) {
          if (mounted) {
            setState(() {
              _roleDisplayName = userProfile?['role'] ?? 'default_user_name'.tr();
            });
          }
        }
      } else {
        if (mounted) {
          setState(() {
            _roleDisplayName = userProfile?['role'] ?? 'default_user_name'.tr();
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _roleDisplayName = 'viewer'.tr();
        });
      }
    }
  }

  void _stopAutoPlay() {
    _autoPlayTimer?.cancel();
    _autoPlayTimer = null;
  }

  Future<void> refreshData() async {
    await Future.wait([
      _loadDataWithFilters(forceRefresh: true),
      _statsSummaryKey.currentState?.refresh() ?? Future<void>.value(),
    ]);
  }

  void refreshDisplayCurrency() {
    if (!mounted) return;
    setState(_buildPages);
  }

  // ============================================================
  // تحميل البيانات الآمن دون تعليق
  // ============================================================
  Future<void> _loadData() async {
    if (_isDataLoaded && _isInitialized) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyProvider = Provider.of<CompanyProvider>(context, listen: false);

      _companyId = companyProvider.currentCompanyId;
      if (_companyId == null || _companyId!.isEmpty) {
        _companyId = await authService.getCurrentCompanyId().timeout(
          const Duration(seconds: 4),
          onTimeout: () => null,
        );
      }

      if (_companyId != null && _companyId!.isNotEmpty) {
        // Render immediately; providers hydrate their encrypted local snapshots
        // before refreshing the server in the background.
        unawaited(_loadDataWithFilters());
        _isDataLoaded = true;
      } else {
        _error = 'tr_local_3c5d7b'.tr();
      }
    } catch (e) {
      debugPrint('❌ Error loading HomeTab data: $e');
      _error = e.toString();
    } finally {
      if (mounted) {
        setState(() {
          _isInitialized = true;
          _isLoading = false;
          _buildPages();
        });
      }
    }
  }

  Future<void> _loadDataWithFilters({bool forceRefresh = false}) async {
    if (_companyId == null) return;

    try {
      final chartProvider = Provider.of<ChartProvider>(context, listen: false);
      final inventoryProvider = Provider.of<InventoryProvider>(context, listen: false);

      // استدعاء متوازي آمن لا يعلق إذا فشل أحدهما
      await Future.wait([
        chartProvider.loadChartData(
          companyId: _companyId!,
          periodId: widget.period?.id,
          cashBoxId: widget.cashBox?.id,
          branchId: widget.branch?.id,
          costCenterId: widget.costCenter?.id,
          forceRefresh: forceRefresh,
        ).catchError((err) => debugPrint('Chart load error: $err')),
        inventoryProvider.loadQuickSummary(
          companyId: _companyId!,
          periodId: widget.period?.id,
        ).catchError((err) => debugPrint('Inventory load error: $err')),
      ]);

      if (mounted) {
        Provider.of<SubscriptionProvider>(context, listen: false)
            .checkSubscriptionAndLimits(_companyId!);
      }
    } catch (e) {
      debugPrint('❌ Error loading data with filters: $e');
    }

    if (mounted) {
      setState(() {
        _buildPages();
      });
    }
  }

  void _buildPages() {
    final w = MediaQuery.of(context).size.width;
    final isMobile = w < 600;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chartProvider = Provider.of<ChartProvider>(context, listen: false);

    _pages = [
      _buildOverviewPage(chartProvider, isDark, isMobile),
      _buildSalesPage(chartProvider, isDark, isMobile),
      _buildExpensesPage(chartProvider, isDark, isMobile),
      _buildInventoryPage(chartProvider, isDark, isMobile),
      _buildQuickAccessPage(isDark, isMobile),
    ];
  }

  void _navigateToSubscriptionPlans() {
    final authService = Provider.of<AuthService>(context, listen: false);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SubscriptionPlansScreen(
          companyId: authService.companyId ?? '',
          userId: authService.currentUser?.id ?? '',
        ),
      ),
    );
  }

  Color _getPlanColor(String code) {
    switch (code.toLowerCase()) {
      case 'bronze':
        return const Color(0xFFCD7F32);
      case 'silver':
        return const Color(0xFFC0C0C0);
      case 'gold':
        return const Color(0xFFFFD700);
      case 'diamond':
        return const Color(0xFF00B0FF);
      default:
        return ThemeHelper.primaryColor;
    }
  }

  List<Color> _getPlanColors(String code) {
    final c = _getPlanColor(code);
    return [c.withValues(alpha: 0.9), c.withValues(alpha: 0.6)];
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'tr_local_e6bf98'.tr();
    return 'tr_local_1d7204'.tr();
  }

  void _navigateToProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileTab()),
    );
  }

  String _getCurrencySymbol() {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final selectedCurrency = settings.currencies.where(
      (currency) => currency.code == settings.displayCurrencyCode,
    );
    if (selectedCurrency.isNotEmpty) {
      return selectedCurrency.first.fullSymbol;
    }
    return settings.currencySymbol;
  }

  // ============================================================
  // بناء واجهة المستخدم الكاملة
  // ============================================================
  @override
  Widget build(BuildContext context) {
    super.build(context);

    final w = MediaQuery.of(context).size.width;
    final isMobile = w < 600;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    if (_isLoading && !_isInitialized) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: primaryColor),
            const SizedBox(height: 16),
            Text(
              'tr_local_2dae2f'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
          ],
        ),
      );
    }

    if (_error != null && !_isDataLoaded) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 56, color: Colors.red),
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: Colors.red, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () {
                  _isInitialized = false;
                  _isDataLoaded = false;
                  _loadData();
                },
                icon: const Icon(Icons.refresh),
                label: Text('retry'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_pages.isEmpty) {
      _buildPages();
    }

    return RefreshIndicator(
      onRefresh: () async {
        if (_companyId != null) {
          await _loadDataWithFilters(forceRefresh: true);
        }
      },
      color: primaryColor,
      backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          bottom: 28,
          left: isMobile ? 0 : 8,
          right: isMobile ? 0 : 8,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildUserCard(isDark, primaryColor, isMobile),
                _buildSubscriptionCard(isDark),
                const SizedBox(height: 8),

                // مساحة مرنة لبطاقات المؤشرات والرسوم على الشاشات الكبيرة.
                SizedBox(
                  height: isMobile ? 360 : (w >= 1200 ? 440 : 410),
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: (index) {
                      _currentPageNotifier.value = index;
                    },
                    children: _pages,
                  ),
                ),

                _buildPageIndicator(isDark),
                const SizedBox(height: 12),
                _buildRecentActivitiesSection(isDark, isMobile),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==================== قسم النشاطات الأخيرة ====================
  Widget _buildRecentActivitiesSection(bool isDark, bool isMobile) {
    return Container(
      height: isMobile ? 360 : 420, // مساحة ثابتة معتدلة داخل الصفحة الرئيسية
      margin: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 16),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.grey[850]! : Colors.grey[200]!,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: ThemeHelper.primaryColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.history,
                    size: 16,
                    color: ThemeHelper.primaryColor,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'tr_local_c91bd1'.tr(),
                  style: TextStyle(
                    fontSize: isMobile ? 13 : 15,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          const Expanded(
            child: RecentActivitiesList(),
          ),
        ],
      ),
    );
  }

  // ==================== بطاقة المستخدم ====================
  Widget _buildUserCard(bool isDark, Color primaryColor, bool isMobile) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            primaryColor.withValues(alpha: 0.9),
            ThemeHelper.secondaryColor.withValues(alpha: 0.9),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: isMobile ? 24 : 28,
            backgroundColor: Colors.white.withValues(alpha: 0.2),
            child: Icon(
              Icons.person,
              size: isMobile ? 26 : 32,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$_userName 👋',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  _userEmail.isNotEmpty ? _userEmail : 'tr_local_304852'.tr(),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 11,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.shield, size: 11, color: Colors.white.withValues(alpha: 0.9)),
                      const SizedBox(width: 4),
                      Text(
                        _roleDisplayName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (isMobile)
            Consumer<SettingsProvider>(
              builder: (context, settings, _) {
                final selectedCode = settings.displayCurrencyCode;
              return PopupMenuButton<String>(
                tooltip: 'display_currency'.tr(),
                onSelected: (code) async {
                  final messenger = ScaffoldMessenger.of(context);
                  final changed = await settings.changeDisplayCurrency(code);
                  if (!mounted) return;
                  if (changed) {
                    await refreshData();
                  } else {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text('no_exchange_rate_found'.tr()),
                        backgroundColor: Colors.orange,
                      ),
                    );
                  }
                },
                itemBuilder: (context) => settings
                    .getAvailableDisplayCurrencies()
                    .map(
                      (currency) => PopupMenuItem<String>(
                        value: currency.code,
                        child: Row(
                          children: [
                            if (currency.code == selectedCode)
                              const Icon(Icons.check, size: 18)
                            else
                              const SizedBox(width: 18),
                            const SizedBox(width: 8),
                            Expanded(child: Text(currency.displayName)),
                            const SizedBox(width: 8),
                            Text(currency.code),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.currency_exchange,
                          color: Colors.white, size: 18),
                      const SizedBox(width: 4),
                      Text(
                        selectedCode,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 4),
          IconButton(
            onPressed: _navigateToProfile,
            icon: Icon(
              Icons.arrow_forward_ios,
              color: Colors.white.withValues(alpha: 0.7),
              size: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionCard(bool isDark) {
    return Consumer<SubscriptionProvider>(
      builder: (context, sub, _) {
        final plan = sub.subscriptionCheck?.plan;
        final days = sub.subscriptionCheck?.daysRemaining;
        if (plan == null) return const SizedBox.shrink();

        return GestureDetector(
          onTap: _navigateToSubscriptionPlans,
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: _getPlanColors(plan.code),
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: _getPlanColor(plan.code).withValues(alpha: 0.2),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(Icons.workspace_premium, color: Colors.white, size: 16),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.displayName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (days != null)
                        Text(
                          '${'subscription_remaining'.tr()}: $days ${'day'.tr()}',
                          style: const TextStyle(color: Colors.white70, fontSize: 10),
                        ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: Colors.white.withValues(alpha: 0.7), size: 16),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==================== صفحة 1: نظرة عامة ====================
  Widget _buildOverviewPage(ChartProvider chartProvider, bool isDark, bool isMobile) {
    final greeting = _getGreeting();
    final today = DateFormat('yyyy-MM-dd', 'ar').format(DateTime.now());

    return Container(
      key: const PageStorageKey('overview_page'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  ThemeHelper.primaryColor.withValues(alpha: 0.8),
                  ThemeHelper.secondaryColor.withValues(alpha: 0.8),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$greeting، $_userName 👋',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: isMobile ? 15 : 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '📅 $today | ${'admin_dashboard'.tr()}',
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: StatsSummaryCard(
              key: _statsSummaryKey,
              companyId: _companyId,
              periodId: widget.period?.id,
              cashBoxId: widget.cashBox?.id,
              branchId: widget.branch?.id,
              costCenterId: widget.costCenter?.id,
            ),
          ),
        ],
      ),
    );
  }

  // ==================== صفحة 2: المبيعات ====================
  Widget _buildSalesPage(ChartProvider chartProvider, bool isDark, bool isMobile) {
    final currencySymbol = _getCurrencySymbol();

    return Container(
      key: const PageStorageKey('sales_page'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        children: [
          _buildWeeklySummary(
            chartProvider,
            isDark,
            'tr_local_dcb1b4'.tr(),
            chartProvider.weeklySales,
            isMobile,
            currencySymbol,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: chartProvider.weeklySales.isNotEmpty
                ? SalesChartCard(weeklySales: chartProvider.weeklySales)
                : Center(child: Text('no_data'.tr(), style: const TextStyle(color: Colors.grey))),
          ),
        ],
      ),
    );
  }

  // ==================== صفحة 3: المصروفات ====================
  Widget _buildExpensesPage(ChartProvider chartProvider, bool isDark, bool isMobile) {
    final currencySymbol = _getCurrencySymbol();

    return Container(
      key: const PageStorageKey('expenses_page'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        children: [
          _buildWeeklySummary(
            chartProvider,
            isDark,
            'tr_local_173d03'.tr(),
            chartProvider.weeklyExpenses,
            isMobile,
            currencySymbol,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: chartProvider.weeklyExpenses.isNotEmpty
                ? ExpensesChartCard(weeklyExpenses: chartProvider.weeklyExpenses)
                : Center(child: Text('no_data'.tr(), style: const TextStyle(color: Colors.grey))),
          ),
        ],
      ),
    );
  }

  // ==================== صفحة 4: المخزون ====================
  Widget _buildInventoryPage(ChartProvider chartProvider, bool isDark, bool isMobile) {
    return Container(
      key: const PageStorageKey('inventory_page'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Consumer<InventoryProvider>(
        builder: (context, inventoryProvider, child) {
          final summary = inventoryProvider.quickSummary;
          final totalProducts = summary?['total_products'] ?? chartProvider.totalProducts;
          final lowStock = summary?['low_stock'] ?? chartProvider.lowStockProducts;
          final outOfStock = summary?['out_of_stock'] ?? chartProvider.outOfStockProducts;
          final healthyStock = totalProducts - lowStock - outOfStock;
          final totalValue = summary?['total_stock_value'] ?? 0.0;
          final warehouses = summary?['total_warehouses'] ?? 0;

          return Column(
            children: [
              _buildInventoryCard(
                title: 'stockStatus'.tr(),
                icon: Icons.inventory,
                totalItems: totalProducts,
                lowStock: lowStock,
                outOfStock: outOfStock,
                healthyStock: healthyStock,
                totalValue: totalValue,
                warehouses: warehouses,
                isDark: isDark,
                isMobile: isMobile,
              ),
              const SizedBox(height: 8),
              _buildInventoryActionButton(isDark, isMobile),
            ],
          );
        },
      ),
    );
  }

  Widget _buildInventoryCard({
    required String title,
    required IconData icon,
    required int totalItems,
    required int lowStock,
    required int outOfStock,
    required int healthyStock,
    required double totalValue,
    required int warehouses,
    required bool isDark,
    required bool isMobile,
  }) {
    final primaryColor = ThemeHelper.primaryColor;
    final settings = Provider.of<SettingsProvider>(context, listen: false);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: primaryColor, size: isMobile ? 22 : 26),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: isMobile ? 15 : 17,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'warehouses_count_label'.tr(args: [warehouses.toString()]),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: primaryColor),
                ),
              ),
            ],
          ),
          const Divider(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildInventoryItem('tr_local_b35f79'.tr(), totalItems.toString(), Icons.inventory, Colors.blue, isDark, isMobile),
              _buildInventoryItem('_pdf_dynamic_label_0313'.tr(), healthyStock.toString(), Icons.check_circle, Colors.green, isDark, isMobile),
              _buildInventoryItem('_pdf_fragment_0193'.tr(), lowStock.toString(), Icons.warning_amber, Colors.orange, isDark, isMobile),
              _buildInventoryItem('tr_local_c505d9'.tr(), outOfStock.toString(), Icons.error_outline, Colors.red, isDark, isMobile),
            ],
          ),
          const Divider(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'tr_local_c66e5d'.tr(),
                style: TextStyle(fontSize: isMobile ? 12 : 13, color: Colors.grey),
              ),
              Text(
                settings.formatMoneyWithDisplayCurrency(totalValue),
                style: TextStyle(
                  fontSize: isMobile ? 16 : 18,
                  fontWeight: FontWeight.bold,
                  color: primaryColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInventoryItem(String label, String value, IconData icon, Color color, bool isDark, bool isMobile) {
    return Column(
      children: [
        Icon(icon, color: color, size: isMobile ? 18 : 22),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: isMobile ? 15 : 17,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: isMobile ? 9 : 11, color: Colors.grey),
        ),
      ],
    );
  }

  Widget _buildInventoryActionButton(bool isDark, bool isMobile) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const WarehouseInventoryScreen()),
          );
        },
        icon: const Icon(Icons.assessment, size: 18),
        label: Text('lbl_عرض_تقرير_المخزون_الكامل'.tr()),
        style: ElevatedButton.styleFrom(
          backgroundColor: ThemeHelper.primaryColor,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }

  // ==================== صفحة 5: الوصول السريع (قابلة للتمرير بالكامل) ====================
  Widget _buildQuickAccessPage(bool isDark, bool isMobile) {
    return Container(
      key: const PageStorageKey('quick_access_page'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  ThemeHelper.primaryColor.withValues(alpha: 0.85),
                  ThemeHelper.secondaryColor.withValues(alpha: 0.85),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(Icons.rocket_launch, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Text(
                  'tr_local_94635c'.tr(),
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          // ✅ تم ضبطها لتملأ الارتفاع المتاح وتسمح بتمرير الأيقونات بحرية
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: QuickAccessGrid(
                isMobile: isMobile,
                isTablet: false,
                isDesktop: false,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== مؤشر الصفحات ====================
  Widget _buildPageIndicator(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ValueListenableBuilder<int>(
        valueListenable: _currentPageNotifier,
        builder: (context, currentPage, child) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              _totalPages,
              (index) => Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: currentPage == index
                      ? ThemeHelper.primaryColor
                      : (isDark ? Colors.grey[700] : Colors.grey[300]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ==================== ملخص أسبوعي ====================
  Widget _buildWeeklySummary(
    ChartProvider chartProvider,
    bool isDark,
    String title,
    Map<String, double> data,
    bool isMobile,
    String currencySymbol,
  ) {
    final total = data.values.fold(0.0, (a, b) => a + b);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final displayTotal = settings.convertToDisplayCurrency(total);
    final primaryColor = ThemeHelper.primaryColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? Colors.grey[850]! : Colors.grey[200]!),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: isMobile ? 13 : 15,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          Text(
            '${NumberFormat('#,##0').format(displayTotal)} $currencySymbol',
            style: TextStyle(
              fontSize: isMobile ? 16 : 18,
              fontWeight: FontWeight.bold,
              color: primaryColor,
            ),
          ),
        ],
      ),
    );
  }
}