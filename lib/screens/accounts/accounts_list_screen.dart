// lib/screens/accounts/accounts_list_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:alqasemysoft/providers/settings_provider.dart';
import 'package:alqasemysoft/providers/currency_provider.dart';
import 'package:alqasemysoft/providers/permission_provider.dart';
import 'package:alqasemysoft/providers/accounting_provider.dart';
import 'package:alqasemysoft/services/auth_service.dart';
import 'package:alqasemysoft/services/notification_service.dart';
import 'package:alqasemysoft/services/accounting_service.dart';
import 'package:alqasemysoft/services/exchange_rate_service.dart';
import 'package:alqasemysoft/models/account_model.dart';
import 'package:alqasemysoft/utils/app_strings.dart';
import 'package:alqasemysoft/utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'add_account_screen.dart';
import 'account_details_screen.dart';
import '../notifications/notifications_screen.dart';

class AccountsListScreen extends StatefulWidget {
  const AccountsListScreen({super.key});

  @override
  State<AccountsListScreen> createState() => _AccountsListScreenState();
}

class _AccountsListScreenState extends State<AccountsListScreen>
    with WidgetsBindingObserver {
  List<AccountModel> _filteredAccounts = [];
  Map<String, double> _accountBalances = {};
  bool _isLoadingBalances = false;
  String? _error;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  String _selectedType = 'all';

  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  Map<String, double> _statistics = {
    'totalBalance': 0.0,
    'totalAssets': 0.0,
    'totalLiabilities': 0.0,
    'totalEquity': 0.0,
    'totalRevenue': 0.0,
    'totalExpenses': 0.0,
  };

  // العملة المعروضة وسعر الصرف
  String _displayCurrency = 'YER';
  double _displayExchangeRate = 1.0;
  String? _companyId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // ✅ تأجيل التحميل لضمان سرعة بناء الواجهة الأولى
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    await _loadBaseCurrency();
    await _loadAccounts(forceRefresh: forceRefresh);
  }

  Future<void> _loadBaseCurrency() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final currencyProvider =
          Provider.of<CurrencyProvider>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();
      if (_companyId != null) {
        await currencyProvider.initialize(companyId: _companyId);
        final baseCurrency = currencyProvider.baseCurrency;
        if (baseCurrency != null) {
          _displayCurrency = baseCurrency.code;
        }
      }
    } catch (e) {
      debugPrint('Error loading base currency: $e');
    }
  }

  // ✅ دالة التحميل الذكية (تستخدم الـ Cache وتجلب الأرصدة في الخلفية)
  Future<void> _loadAccounts({bool forceRefresh = false}) async {
    if (_companyId == null) return;

    final accountingProvider =
        Provider.of<AccountingProvider>(context, listen: false);

    try {
      // 1. استدعاء الموفر (سيستخدم الذاكرة تلقائياً إذا كانت ممتلئة ولم نطلب تحديثاً إجبارياً)
      await accountingProvider.loadAccounts(_companyId!,
          forceRefresh: forceRefresh);

      if (accountingProvider.accountsError != null) {
        if (mounted) setState(() => _error = accountingProvider.accountsError);
        return;
      }

      // 2. تحديث قائمة العرض فوراً للواجهة (Instant Render)
      _filterAccounts();

      // 3. جلب الأرصدة في الخلفية دون إيقاف الواجهة
      if (mounted) {
        _loadAllBalancesInBackground(accountingProvider.accounts);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  // ✅ دالة التحديث الإجباري (عند السحب للتحديث)
  Future<void> _refreshAccounts() async {
    await _loadData(forceRefresh: true);
  }

  // 🚀 جلب الأرصدة بشكل متوازي (Parallel) لزيادة السرعة 10 أضعاف
  Future<void> _loadAllBalancesInBackground(List<AccountModel> accounts) async {
    if (accounts.isEmpty) return;

    setState(() => _isLoadingBalances = true);

    try {
      if (_companyId != null) {
        final rate = await _exchangeRateService.getExchangeRateValue(
          fromCurrencyCode: 'USD',
          toCurrencyCode: _displayCurrency,
          companyId: _companyId,
        );
        if (rate != null && rate > 0) {
          _displayExchangeRate = rate;
        }
      }

      final accountingService = AccountingService();
      final Map<String, double> newBalances = {};

      // تقسيم الحسابات إلى دفعات (Chunks) وإرسالها متوازية لمنع اختناق السيرفر
      const chunkSize = 20;
      for (var i = 0; i < accounts.length; i += chunkSize) {
        final chunk = accounts.skip(i).take(chunkSize).toList();

        final futures = chunk.where((a) => a.id != null).map((account) async {
          final balance =
              await accountingService.getAccountBalance(accountId: account.id!);
          return MapEntry(account.id!, balance);
        });

        // انتظار هذه الدفعة فقط
        final results = await Future.wait(futures);
        for (var entry in results) {
          newBalances[entry.key] = entry.value;
        }
      }

      // حساب الإجماليات
      double totalBalance = 0;
      double totalAssets = 0, totalLiabilities = 0, totalEquity = 0;
      double totalRevenue = 0, totalExpenses = 0;

      for (var account in accounts) {
        if (account.id != null && newBalances.containsKey(account.id)) {
          final balance = newBalances[account.id]!;
          final convertedBalance = _convertBalance(balance);

          switch (account.type) {
            case 'asset':
              totalAssets += convertedBalance.abs();
              totalBalance += convertedBalance.abs();
              break;
            case 'liability':
              totalLiabilities += convertedBalance.abs();
              totalBalance += convertedBalance.abs();
              break;
            case 'equity':
              totalEquity += convertedBalance.abs();
              totalBalance += convertedBalance.abs();
              break;
            case 'revenue':
              totalRevenue += convertedBalance.abs();
              totalBalance += convertedBalance.abs();
              break;
            case 'expense':
              totalExpenses += convertedBalance.abs();
              totalBalance += convertedBalance.abs();
              break;
          }
        }
      }

      if (mounted) {
        setState(() {
          _accountBalances = newBalances;
          _statistics = {
            'totalBalance': totalBalance,
            'totalAssets': totalAssets,
            'totalLiabilities': totalLiabilities,
            'totalEquity': totalEquity,
            'totalRevenue': totalRevenue,
            'totalExpenses': totalExpenses,
          };
          _isLoadingBalances = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingBalances = false);
    }
  }

  // تحويل الرصيد إلى العملة المعروضة
  double _convertBalance(double balance) {
    if (_displayCurrency == 'USD' || _displayExchangeRate <= 0) return balance;
    return balance * _displayExchangeRate;
  }

  double _getAccountBalance(AccountModel account) {
    if (account.id == null) return 0;
    final balance = _accountBalances[account.id!] ?? 0;
    return _convertBalance(balance).abs();
  }

  String _getBalancePrefix(AccountModel account) {
    final balance = _accountBalances[account.id!] ?? 0;
    final convertedBalance = _convertBalance(balance);
    if (account.type == 'asset' || account.type == 'expense') {
      return convertedBalance >= 0 ? 'debit'.tr() : 'credit'.tr();
    } else {
      return convertedBalance >= 0 ? 'credit'.tr() : 'debit'.tr();
    }
  }

  // ⚡ فلترة سريعة محلياً دون انتظار قاعدة البيانات
  void _filterAccounts() {
    final accountingProvider =
        Provider.of<AccountingProvider>(context, listen: false);
    final accounts = accountingProvider.accounts;

    setState(() {
      _filteredAccounts = accounts.where((account) {
        if (_selectedType != 'all' && account.type != _selectedType) {
          return false;
        }
        if (_searchQuery.isNotEmpty) {
          final query = _searchQuery.toLowerCase();
          return account.name.toLowerCase().contains(query) ||
              account.nameAr.toLowerCase().contains(query) ||
              account.code.toLowerCase().contains(query);
        }
        return true;
      }).toList();
    });
  }

  void _onSearchChanged(String value) {
    _searchQuery = value;
    _filterAccounts();
  }

  void _clearAccountSearch() {
    _searchController.clear();
    _searchQuery = '';
    _filterAccounts();
  }

  void _clearAccountFilters() {
    _searchController.clear();
    _searchQuery = '';
    _selectedType = 'all';
    _filterAccounts();
  }

  void _onTypeFilterChanged(String? value) {
    _selectedType = value ?? 'all';
    _filterAccounts();
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('permission_denied'.tr()),
        backgroundColor: Colors.red,
      ),
    );
  }

  void _navigateToAddAccount() {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('accounts.create')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(const AddAccountScreen(), 'accounts'.tr(), onClosed: () {
        if (mounted) _loadData(forceRefresh: true);
      });
      return;
    }
    Navigator.push(context,
            MaterialPageRoute(builder: (context) => const AddAccountScreen()))
        .then((_) => _loadData(forceRefresh: true));
  }

  void _navigateToAccountDetails(AccountModel account) {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('accounts.view')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    final screen = AccountDetailsScreen(account: account);
    if (workspace != null) {
      workspace.openPage(screen, 'accounts'.tr(), onClosed: () {
        if (mounted) _loadData(forceRefresh: true);
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadData(forceRefresh: true));
  }

  // ============================================================
  // 🏆 دوال الاستجابة للأجهزة المختلفة
  // ============================================================

  double _getResponsiveFontSize(double small, double medium, double large) {
    final width = MediaQuery.of(context).size.width;
    if (width < 600) return small;
    if (width < 1200) return medium;
    return large;
  }

  SettingsProvider get _settings => context.watch<SettingsProvider>();

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final currencyProvider = context.watch<CurrencyProvider>();
    final accountingProvider = context.watch<AccountingProvider>();

    final baseCurrency = currencyProvider.baseCurrency;
    final currencySymbol = baseCurrency?.symbol ?? settings.currencySymbol;

    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 1200;

    final canView = permissionProvider.hasPermission('accounts.view') ||
        permissionProvider.isAdmin;
    final canCreate = permissionProvider.hasPermission('accounts.create') ||
        permissionProvider.isAdmin;

    if (!canView) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: WorkspaceNavigationScope.maybeOf(context) == null ? AppBar(
          title: Text('accounts'.tr()),
          centerTitle: false,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
        ) : null,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline,
                  size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
              const SizedBox(height: 16),
              Text('permission_denied_page'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54)),
              const SizedBox(height: 8),
              Text('permission_denied_message'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.grey[500] : Colors.grey[600])),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: WorkspaceNavigationScope.maybeOf(context) == null ? AppBar(
        title: Text('accounts'.tr()),
        centerTitle: false,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          Consumer<NotificationService>(
            builder: (context, ns, _) => Stack(
              children: [
                IconButton(
                  icon: Icon(
                    ns.unreadCount > 0
                        ? Icons.notifications_active
                        : Icons.notifications_outlined,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const NotificationsScreen()),
                  ).then((_) => ns.getUnreadCount()),
                ),
                if (ns.unreadCount > 0)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                          color: Colors.red, shape: BoxShape.circle),
                      constraints:
                          const BoxConstraints(minWidth: 18, minHeight: 18),
                      child: Text(
                        ns.unreadCount > 99 ? '99+' : ns.unreadCount.toString(),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _refreshAccounts,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ) : null,
      body: ResponsivePageContent(child: RefreshIndicator(
        onRefresh: _refreshAccounts,
        color: primaryColor,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                children: [
                  if (WorkspaceNavigationScope.maybeOf(context) != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'accounts'.tr(),
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'refresh'.tr(),
                            onPressed: _refreshAccounts,
                            icon: const Icon(Icons.refresh),
                          ),
                          if (canCreate)
                            IconButton(
                              tooltip: 'add_account'.tr(),
                              onPressed: _navigateToAddAccount,
                              icon: Icon(Icons.add, color: primaryColor),
                            ),
                        ],
                      ),
                    ),
                  _buildCompactHeader(settings, currencySymbol, isDark,
                      primaryColor, secondaryColor, isDesktop),
                  _buildQuickStatsCards(
                      settings, currencySymbol, isDark, screenWidth),
                  _buildSearchAndFilterBar(isDark, primaryColor, screenWidth),

                  // مؤشر تحميل الأرصدة (يظهر بشكل غير مزعج أسفل الفلاتر)
                  if (_isLoadingBalances)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: primaryColor)),
                          const SizedBox(width: 8),
                          Text('updating_balances'.tr(),
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey[600])),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (accountingProvider.isLoadingAccounts &&
                _filteredAccounts.isEmpty)
              const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()))
            else if (_error != null && _filteredAccounts.isEmpty)
              SliverFillRemaining(child: _buildErrorWidget(isDark))
            else if (_filteredAccounts.isEmpty)
              SliverFillRemaining(
                  child: _buildEmptyWidget(canCreate, isDark, primaryColor))
            else
              SliverPadding(
                padding: EdgeInsets.symmetric(
                    horizontal: isDesktop ? 24 : 12, vertical: 8),
                sliver: SliverList.builder(
                  itemCount: _filteredAccounts.length,
                  itemBuilder: (context, index) {
                    final account = _filteredAccounts[index];
                    final balance = _getAccountBalance(account);
                    final balancePrefix = _getBalancePrefix(account);

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      elevation: 0,
                      color: Theme.of(context).cardColor,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      child: ListTile(
                        contentPadding: EdgeInsets.symmetric(
                            horizontal: isDesktop ? 20 : 16, vertical: 4),
                        leading: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(account.typeIcon,
                              color: Theme.of(context).colorScheme.onSurfaceVariant, size: 22),
                        ),
                        title: Text(
                          '${account.code} - ${account.getDisplayName(context)}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: _getResponsiveFontSize(14, 15, 16),
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(6)),
                              child: Text(account.getTypeName(context),
                                  style: TextStyle(
                                      fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              account.isDebitNormal
                                  ? 'debit_balance'.tr()
                                  : 'credit_balance'.tr(),
                              style: TextStyle(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600]),
                            ),
                          ],
                        ),
                        trailing: SizedBox(
                          width: isDesktop ? 180 : 120,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                settings.formatMoney(balance),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: _getResponsiveFontSize(13, 14, 15),
                                  color:
                                      balance >= 0 ? Colors.green : Colors.red,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                balancePrefix,
                                style: TextStyle(
                                    fontSize: 10,
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey[600]),
                              ),
                              if (account.isParent)
                                Container(
                                  margin: const EdgeInsets.only(top: 4),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.orange
                                        .withValues(alpha: isDark ? 0.3 : 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text('parent'.tr(),
                                      style: const TextStyle(
                                          fontSize: 9, color: Colors.orange)),
                                ),
                            ],
                          ),
                        ),
                        onTap: canView
                            ? () => _navigateToAccountDetails(account)
                            : null,
                      ),
                    );
                  },
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 80)),
          ],
        ),
      )),
      floatingActionButton: canCreate &&
              WorkspaceNavigationScope.maybeOf(context) == null
          ? FloatingActionButton(
              onPressed: () => _navigateToAddAccount(),
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  Widget _buildCompactHeader(
    SettingsProvider settings,
    String currencySymbol,
    bool isDark,
    Color primaryColor,
    Color secondaryColor,
    bool isDesktop,
  ) {
    final totalBalance = _statistics['totalBalance'] ?? 0;

    final paddingHorizontal = isDesktop ? 32.0 : 20.0;
    final paddingVertical = isDesktop ? 20.0 : 16.0;
    final iconSize = isDesktop ? 28.0 : 24.0;
    final titleSize = isDesktop ? 22.0 : 20.0;
    final balanceSize = isDesktop ? 18.0 : 16.0;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
          horizontal: paddingHorizontal, vertical: paddingVertical),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: Border(
          bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(24), bottomRight: Radius.circular(24)),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(isDesktop ? 12 : 10),
            decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.account_balance,
                color: Theme.of(context).colorScheme.onSurfaceVariant, size: iconSize),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('chart_of_accounts'.tr(),
                    style: TextStyle(
                        fontSize: titleSize,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface)),
                const SizedBox(height: 4),
                Text(
                  '${_filteredAccounts.length} ${'accounts'.tr()} $currencySymbol',
                  style: TextStyle(
                      fontSize: isDesktop ? 14 : 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 20 : 14, vertical: isDesktop ? 14 : 10),
            decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                Text('total_balance'.tr(),
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: isDesktop ? 12 : 11)),
                const SizedBox(height: 4),
                Text(
                  settings.formatMoney(totalBalance),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: balanceSize,
                      fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStatsCards(SettingsProvider settings, String currencySymbol,
      bool isDark, double screenWidth) {
    final isDesktop = screenWidth >= 1200;
    final isTablet = screenWidth >= 600 && screenWidth < 1200;

    int cardsPerRow = isDesktop ? 5 : (isTablet ? 3 : 2);
    final cardWidth = (screenWidth - (cardsPerRow + 1) * 12) / cardsPerRow;
    final cardHeight = isDesktop ? 90.0 : 85.0;

    final List<QuickStatCard> cards = [
      QuickStatCard(
          title: 'total_assets'.tr(),
          value: _statistics['totalAssets'] ?? 0,
          icon: Icons.account_balance_wallet,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest),
      QuickStatCard(
          title: 'total_liabilities'.tr(),
          value: _statistics['totalLiabilities'] ?? 0,
          icon: Icons.credit_card,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest),
      QuickStatCard(
          title: 'total_equity'.tr(),
          value: _statistics['totalEquity'] ?? 0,
          icon: Icons.account_balance,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest),
      QuickStatCard(
          title: 'total_revenue'.tr(),
          value: _statistics['totalRevenue'] ?? 0,
          icon: Icons.trending_up,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest),
      QuickStatCard(
          title: 'total_expenses'.tr(),
          value: _statistics['totalExpenses'] ?? 0,
          icon: Icons.trending_down,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest),
    ];

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: cards.map((card) {
          return SizedBox(
            width: cardWidth,
            height: cardHeight,
            child: Card(
              elevation: isDark ? 2 : 1,
              color: isDark ? ThemeHelper.darkCard : Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                              color: card.backgroundColor,
                              borderRadius: BorderRadius.circular(8)),
                          child: Icon(card.icon, color: card.color, size: 16),
                        ),
                        const Spacer(),
                        Text(card.title,
                            style: TextStyle(
                                fontSize: 10,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[600])),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      settings.formatMoney(card.value),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: card.color),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSearchAndFilterBar(
      bool isDark, Color primaryColor, double screenWidth) {
    final isDesktop = screenWidth >= 1200;

    return Container(
      margin:
          EdgeInsets.symmetric(horizontal: isDesktop ? 24 : 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchController,
              style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontSize: isDesktop ? 15 : 14),
              decoration: InputDecoration(
                hintText: 'search_accounts'.tr(),
                hintStyle: TextStyle(
                    color: isDark ? Colors.grey[500] : Colors.grey[400],
                    fontSize: isDesktop ? 14 : 13),
                prefixIcon: Icon(Icons.search,
                    size: 20, color: isDark ? Colors.grey[400] : null),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear,
                            size: 18, color: isDark ? Colors.grey[400] : null),
                        onPressed: _clearAccountSearch)
                    : null,
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                      color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: primaryColor, width: 2),
                ),
                filled: true,
                fillColor: isDark ? ThemeHelper.darkCard : Colors.white,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                isDense: true,
              ),
              onChanged: _onSearchChanged,
            ),
          ),
          const SizedBox(width: 12),
          Container(
            decoration: BoxDecoration(
              color: _selectedType != 'all'
                  ? primaryColor
                  : (isDark ? ThemeHelper.darkCard : Colors.white),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: isDark ? Colors.grey[700]! : Colors.grey.shade300),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedType,
                icon: Icon(Icons.filter_list,
                    size: 20,
                    color: _selectedType != 'all'
                        ? Colors.white
                        : (isDark ? Colors.grey[400] : Colors.grey)),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
                style: TextStyle(
                    color: _selectedType != 'all'
                        ? Colors.white
                        : (isDark ? Colors.white : Colors.black87),
                    fontSize: isDesktop ? 14 : 13),
                items: [
                  DropdownMenuItem(
                      value: 'all', child: Text('all_types'.tr())),
                  ...AppStrings.accountTypesList.map((type) => DropdownMenuItem(
                      value: type,
                      child: Text(AppStrings.getAccountTypeName(type)))),
                ],
                onChanged: _onTypeFilterChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorWidget(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(_error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => _loadData(forceRefresh: true),
            style: ElevatedButton.styleFrom(
                backgroundColor: ThemeHelper.primaryColor),
            child: Text('retry'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyWidget(bool canCreate, bool isDark, Color primaryColor) {
    final hasActiveFilters = _searchQuery.trim().isNotEmpty || _selectedType != 'all';
    if (_filteredAccounts.isEmpty &&
        Provider.of<AccountingProvider>(context, listen: false).accounts.isNotEmpty &&
        hasActiveFilters) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.search_off, size: 56,
              color: isDark ? Colors.grey[500] : Colors.grey[400]),
          const SizedBox(height: 12),
          Text('no_results_found'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54,
                  fontSize: 17, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text('try_different_search'.tr(),
              style: TextStyle(color: isDark ? Colors.grey[500] : Colors.grey[600])),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () {
              _clearAccountFilters();
            },
            icon: const Icon(Icons.clear_all),
            label: Text('clear_filters'.tr()),
          ),
        ]),
      );
    }
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.account_balance,
              size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
          const SizedBox(height: 16),
          Text('no_accounts'.tr(),
              style:
                  TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          if (canCreate) ...[
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => _navigateToAddAccount(),
              style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor, foregroundColor: Colors.white),
              child: Text('add_account'.tr()),
            ),
          ],
        ],
      ),
    );
  }
}

class QuickStatCard {
  final String title;
  final double value;
  final IconData icon;
  final Color color;
  final Color backgroundColor;

  QuickStatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.backgroundColor,
  });
}
