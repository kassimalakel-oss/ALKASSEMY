// lib/screens/sales/sales_invoices_list_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/currency_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/auth_service.dart';
import '../../services/sales_service.dart';
import '../../services/notification_service.dart';
import '../../services/subscription_service.dart';
import '../../services/branch_service.dart';
import '../../models/sales_invoice_model.dart';
import '../../models/branch_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import '../subscriptions/subscription_plans_screen.dart';
import 'add_sales_invoice_screen.dart';
import 'sales_invoice_details_screen.dart';
import '../notifications/notifications_screen.dart';

class SalesInvoicesListScreen extends StatefulWidget {
  const SalesInvoicesListScreen({super.key});

  @override
  State<SalesInvoicesListScreen> createState() =>
      _SalesInvoicesListScreenState();
}

class _SalesInvoicesListScreenState extends State<SalesInvoicesListScreen>
    with WidgetsBindingObserver {
  List<SalesInvoiceModel> _invoices = [];
  Map<String, BranchModel> _branchesCache = {};
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  String _filterStatus = 'all'; // all, paid, unpaid, partial

  final SalesService _salesService = SalesService();
  final SubscriptionService _subscriptionService = SubscriptionService();
  final BranchService _branchService = BranchService();

  bool _canCreateInvoice = true;
  String? _subscriptionMessage;
  int _invoiceLimit = 0;
  int _invoiceCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadInvoices();
    _checkSubscriptionLimits();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  // ============================================================
  // تحميل البيانات
  // ============================================================
  Future<void> _checkSubscriptionLimits() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId == null) return;

      final canCreate = await _salesService.checkCanCreateInvoice(companyId);
      final message =
          await _salesService.getSubscriptionErrorMessage(companyId);

      final limits = await _subscriptionService.getCurrentLimits(companyId);
      if (limits != null) {
        _invoiceLimit = (limits['max_invoices'] ?? 500) as int;
        _invoiceCount = (limits['invoices_used'] ?? 0) as int;
      }

      if (mounted) {
        setState(() {
          _canCreateInvoice = canCreate;
          _subscriptionMessage = message;
        });
      }
    } catch (e) {
      // تجاهل الأخطاء
    }
  }

  Future<void> _loadInvoices() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final invoices = await _salesService.getSalesInvoices(companyId);

        final Set<String> branchIds = {};
        for (var inv in invoices) {
          if (inv.branchId != null && inv.branchId!.isNotEmpty) {
            branchIds.add(inv.branchId!);
          }
        }

        final Map<String, BranchModel> branches = {};
        for (var branchId in branchIds) {
          try {
            final branch = await _branchService.getBranch(branchId);
            branches[branchId] = branch!;
          } catch (e) {
            debugPrint('Error loading branch $branchId: $e');
          }
        }

        if (mounted) {
          setState(() {
            _invoices = invoices;
            _branchesCache = branches;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshData() async {
    await _loadInvoices();
    await _checkSubscriptionLimits();
  }

  // ============================================================
  // دوال التصفية والبحث
  // ============================================================
  List<SalesInvoiceModel> get _filteredInvoices {
    var filtered = _invoices;
    
    // تصفية حسب حالة الدفع
    if (_filterStatus != 'all') {
      filtered = filtered.where((i) => i.paymentStatus == _filterStatus).toList();
    }
    
    // تصفية حسب البحث
    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where((i) =>
              i.invoiceNumber
                  .toLowerCase()
                  .contains(_searchQuery.toLowerCase()) ||
              (i.party?.displayName
                      .toLowerCase()
                      .contains(_searchQuery.toLowerCase()) ??
                  false))
          .toList();
    }
    
    return filtered;
  }

  String? _getBranchName(String? branchId) {
    if (branchId == null) return null;
    return _branchesCache[branchId]?.displayName;
  }

  // ============================================================
  // دوال الإجراءات
  // ============================================================
  Future<void> _deleteInvoice(SalesInvoiceModel inv) async {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('sales.delete')) {
      _showPermissionDeniedMessage();
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
              title: Text('remove_sales_invoice'.tr(),
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87)),
              content: Text(
                  '${'confirm_remove_sales_invoice'.tr()}\n"${inv.invoiceNumber}"',
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text('cancel'.tr(),
                        style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black54))),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                    child: Text('remove_sales_invoice'.tr())),
              ],
            ));
    if (confirm == true) {
      final ok = await _salesService.deleteSalesInvoice(inv.id!);
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'sales_invoice_processed'.tr()}: "${inv.invoiceNumber}"'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating));
        _loadInvoices();
      }
    }
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('permission_denied_action'.tr()),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating));
  }

  void _navigateToAddInvoice() {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('sales.create')) {
      _showPermissionDeniedMessage();
      return;
    }

    if (!_canCreateInvoice) {
      _showSubscriptionLimitDialog();
      return;
    }

    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(const AddSalesInvoiceScreen(), 'sales'.tr(),
          onClosed: () {
        if (!mounted) return;
        _loadInvoices();
        _checkSubscriptionLimits();
      });
      return;
    }
    Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AddSalesInvoiceScreen()))
        .then((_) {
      _loadInvoices();
      _checkSubscriptionLimits();
    });
  }

  void _showSubscriptionLimitDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          const SizedBox(width: 8),
          Text('subscription_limit_reached'.tr(),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _subscriptionMessage ?? 'subscription_upgrade_required'.tr(),
              style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54, height: 1.5),
            ),
            if (_invoiceLimit > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[800] : Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(children: [
                  const Icon(Icons.receipt, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    '${'subscription_invoices_limit'.tr()}: $_invoiceCount / $_invoiceLimit',
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                ]),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('close'.tr()),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _navigateToSubscriptionPlans();
            },
            icon: const Icon(Icons.upgrade, size: 18),
            label: Text('upgrade'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: ThemeHelper.primaryColor,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  void _navigateToSubscriptionPlans() {
    final authService = Provider.of<AuthService>(context, listen: false);
    final companyId = authService.companyId ?? '';
    final userId = authService.currentUser?.id ?? '';
    final screen = SubscriptionPlansScreen(companyId: companyId, userId: userId);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'subscription_plans'.tr(),
          onClosed: () { if (mounted) _checkSubscriptionLimits(); });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _checkSubscriptionLimits());
  }

  void _navigateToDetails(SalesInvoiceModel inv) {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('sales.view')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    final screen = SalesInvoiceDetailsScreen(invoiceId: inv.id!);
    if (workspace != null) {
      workspace.openPage(screen, 'sales'.tr(), onClosed: () {
        if (mounted) _loadInvoices();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  // ============================================================
  // دوال حساب الإحصائيات
  // ============================================================
  Map<String, double> _calcStats() => {
        'total': _invoices.fold(0.0, (s, i) => s + i.baseAmount),
        'paid': _invoices.fold(0.0, (s, i) => s + i.basePaidAmount),
        'remaining': _invoices.fold(0.0, (s, i) => s + i.baseRemainingAmount),
      };

  SettingsProvider get _settings => context.settingsProvider;

  // ============================================================
  // بناء الواجهة الرئيسية
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final currencyProvider = context.watch<CurrencyProvider>();
    final baseCurrency = currencyProvider.baseCurrency;
    final currencySymbol = baseCurrency?.symbol ?? settings.currencySymbol;
    final currencyCode = baseCurrency?.code ?? settings.currencyCode;

    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final stats = _calcStats();

    // Company administrators remain subject to their assigned role grants.
    // Only the platform owner bypasses checks inside PermissionProvider.
    final canView = permissionProvider.hasPermission('sales.view');
    final canCreate = permissionProvider.hasPermission('sales.create');
    final canDelete = permissionProvider.hasPermission('sales.delete');

    if (!canView) {
      return _buildPermissionDenied(isDark, pc);
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _buildAppBar(pc, currencySymbol, currencyCode, isDark),
      body: Column(children: [
        if (WorkspaceNavigationScope.maybeOf(context) != null)
          _workspaceActions(pc, canCreate, isDark),
        Expanded(child: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildError(pc)
              : _invoices.isEmpty
                  ? _buildEmpty(canCreate, pc, isDark)
                  : _filteredInvoices.isEmpty
                      ? _buildNoResults(isDark, pc)
                      : RefreshIndicator(
                      onRefresh: _refreshData,
                      color: pc,
                      backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
                      child: Column(children: [
                        // شريط التصفية
                        _buildFilterBar(isDark, pc),
                        // تحذير الاشتراك
                        if (!_canCreateInvoice)
                          _buildLimitWarningBanner(isDark),
                        if (_canCreateInvoice &&
                            _invoiceCount >= _invoiceLimit * 0.8 &&
                            _invoiceLimit > 0)
                          _buildLimitWarningBanner(isDark, isWarning: true),
                        // الإحصائيات
                        _buildStats(stats, settings, isDark),
                        // القائمة
                        Expanded(
                            child: _buildList(settings, canView, canDelete, isDark, pc)),
                      ]),
                    )),
      ]),
      floatingActionButton: canCreate && WorkspaceNavigationScope.maybeOf(context) == null
          ? _buildFloatingActionButton(pc)
          : null,
    );
  }

  Widget _buildNoResults(bool isDark, Color color) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.search_off, size: 56,
              color: isDark ? Colors.grey[500] : Colors.grey[400]),
          const SizedBox(height: 12),
          Text('no_results_found'.tr(),
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.black54)),
          const SizedBox(height: 6),
          Text('try_different_search'.tr(),
              style: TextStyle(color: isDark ? Colors.grey[500] : Colors.grey[600])),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => setState(() {
              _searchQuery = '';
              _filterStatus = 'all';
            }),
            icon: const Icon(Icons.clear_all),
            label: Text('clear_filters'.tr()),
          ),
        ]),
      );

  Widget _workspaceActions(Color color, bool canCreate, bool isDark) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          Expanded(child: Text('sales'.tr(), style: const TextStyle(fontWeight: FontWeight.w600))),
          IconButton(tooltip: 'search'.tr(), onPressed: () => _showSearchDialog(isDark), icon: const Icon(Icons.search)),
          if (_searchQuery.isNotEmpty || _filterStatus != 'all')
            IconButton(
              tooltip: 'clear_filters'.tr(),
              onPressed: () => setState(() {
                _searchQuery = '';
                _filterStatus = 'all';
              }),
              icon: const Icon(Icons.filter_alt_off_outlined),
            ),
          IconButton(tooltip: 'refresh'.tr(), onPressed: _refreshData, icon: const Icon(Icons.refresh)),
          if (canCreate && _canCreateInvoice) IconButton(tooltip: 'add'.tr(), onPressed: _navigateToAddInvoice, icon: Icon(Icons.add, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      );

  // ============================================================
  // دوال بناء الواجهة
  // ============================================================
  PreferredSizeWidget? _buildAppBar(Color pc, String currencySymbol, String currencyCode, bool isDark) {
    if (WorkspaceNavigationScope.maybeOf(context) != null) return null;
    return AppBar(
      title: Text('sales'.tr()),
      centerTitle: false,
      backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      elevation: 0,
      actions: [
        // عرض العملة
        Container(
          margin: const EdgeInsets.only(right: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                currencySymbol,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                currencyCode,
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        // الإشعارات
        Consumer<NotificationService>(
          builder: (_, ns, __) => Stack(
            children: [
              IconButton(
                icon: Icon(
                  ns.unreadCount > 0
                      ? Icons.notifications_active
                      : Icons.notifications_outlined,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const NotificationsScreen(),
                  ),
                ).then((_) => ns.getUnreadCount()),
              ),
              if (ns.unreadCount > 0)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    child: Text(
                      ns.unreadCount > 99 ? '99+' : ns.unreadCount.toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          icon: Icon(Icons.search, color: Theme.of(context).colorScheme.onSurface),
          onPressed: () => _showSearchDialog(isDark),
          tooltip: 'search'.tr(),
        ),
        IconButton(
          icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurface),
          onPressed: _refreshData,
          tooltip: 'refresh'.tr(),
        ),
      ],
    );
  }

  Widget _buildPermissionDenied(bool isDark, Color pc) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: WorkspaceNavigationScope.maybeOf(context) == null ? AppBar(
        title: Text('sales'.tr()),
        centerTitle: false,
        backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
      ) : null,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.lock_outline,
              size: 64,
              color: isDark ? Colors.grey[400] : Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              'permission_denied_page'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'permission_denied_message'.tr(),
              style: TextStyle(
                color: isDark ? Colors.grey[500] : Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingActionButton(Color pc) {
    return FloatingActionButton(
      onPressed: _navigateToAddInvoice,
      backgroundColor: _canCreateInvoice ? pc : Colors.grey,
      tooltip: _canCreateInvoice
          ? 'add_sale'.tr()
          : 'subscription_limit_reached'.tr(),
      child: Icon(
        Icons.add,
        color: _canCreateInvoice ? Colors.white : Colors.white70,
      ),
    );
  }

  // ============================================================
  // شريط التصفية
  // ============================================================
  Widget _buildFilterBar(bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[800] : Colors.grey[100],
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  _buildFilterChip('all', 'all'.tr(), isDark, pc),
                  _buildFilterChip('unpaid', 'unpaid'.tr(), isDark, pc),
                  _buildFilterChip('partial', 'partial'.tr(), isDark, pc),
                  _buildFilterChip('paid', 'paid'.tr(), isDark, pc),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String value, String label, bool isDark, Color pc) {
    final isSelected = _filterStatus == value;
    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() {
            _filterStatus = value;
          });
        },
        child: Container(
          height: 32,
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            color: isSelected
                ? pc.withValues(alpha: 0.2)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? pc
                  : isDark
                      ? Colors.grey[700]!
                      : Colors.grey[300]!,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: isSelected
                    ? pc
                    : isDark
                        ? Colors.grey[400]
                        : Colors.grey[600],
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // تحذير الاشتراك
  // ============================================================
  Widget _buildLimitWarningBanner(bool isDark, {bool isWarning = false}) {
    final percent = _invoiceLimit > 0 ? (_invoiceCount / _invoiceLimit) : 0.0;
    final remaining = _invoiceLimit - _invoiceCount;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isWarning
            ? Colors.orange.withValues(alpha: isDark ? 0.2 : 0.1)
            : Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isWarning
              ? Colors.orange.withValues(alpha: 0.3)
              : Colors.red.withValues(alpha: 0.3),
        ),
      ),
      child: Row(children: [
        Icon(
          isWarning ? Icons.warning_amber : Icons.error_outline,
          color: isWarning ? Colors.orange : Colors.red,
          size: 20,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isWarning
                    ? '${'subscription_remaining'.tr()}: $remaining ${'invoice'.tr()}'
                    : _subscriptionMessage ?? 'subscription_limit_reached'.tr(),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                value: percent.clamp(0.0, 1.0),
                backgroundColor: (isWarning ? Colors.orange : Colors.red)
                    .withValues(alpha: 0.1),
                valueColor: AlwaysStoppedAnimation<Color>(
                    isWarning ? Colors.orange : Colors.red),
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
              ),
              const SizedBox(height: 2),
              Text(
                '$_invoiceCount / $_invoiceLimit',
                style: TextStyle(
                  fontSize: 10,
                  color: isDark ? Colors.grey[500] : Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
        if (!isWarning)
          TextButton(
            onPressed: _navigateToSubscriptionPlans,
            child: Text('upgrade'.tr(),
                style:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }

  // ============================================================
  // الإحصائيات
  // ============================================================
  Widget _buildStats(Map<String, double> stats, SettingsProvider settings, bool isDark) {
    return Container(
      height: 90,
      margin: const EdgeInsets.all(12),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _buildStatCard(
            'total_invoices'.tr(),
            '${_invoices.length}',
            Icons.receipt,
            Colors.blue,
            isDark,
          ),
          const SizedBox(width: 8),
          _buildStatCard(
            'total_sales'.tr(),
            settings.formatMoney(stats['total']!),
            Icons.trending_up,
            Colors.green,
            isDark,
          ),
          const SizedBox(width: 8),
          _buildStatCard(
            'paid'.tr(),
            settings.formatMoney(stats['paid']!),
            Icons.check_circle,
            Colors.green.shade700,
            isDark,
          ),
          const SizedBox(width: 8),
          _buildStatCard(
            'remaining'.tr(),
            settings.formatMoney(stats['remaining']!),
            Icons.pending,
            Colors.orange,
            isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color, bool isDark) {
    return Container(
      width: 140,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 5,
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.3 : 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    color: isDark ? Colors.grey[400] : Colors.grey,
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // قائمة الفواتير
  // ============================================================
  Widget _buildList(SettingsProvider settings, bool canView, bool canDelete, bool isDark, Color pc) {
    final filtered = _filteredInvoices;
    
    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off,
              size: 48,
              color: isDark ? Colors.grey[600] : Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              'no_matching_invoices'.tr(),
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ],
        ),
      );
    }

    return ResponsivePageContent(
      child: ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemCount: filtered.length,
      itemBuilder: (_, i) {
        final inv = filtered[i];
        final branchName = _getBranchName(inv.branchId);

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          color: Theme.of(context).cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: InkWell(
            onTap: canView ? () => _navigateToDetails(inv) : null,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // أيقونة الفاتورة
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: pc.withValues(alpha: isDark ? 0.3 : 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.receipt, color: pc, size: 28),
                  ),
                  const SizedBox(width: 16),
                  // معلومات الفاتورة
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // رقم الفاتورة والعملة
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                inv.invoiceNumber,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),
                            if (!inv.isBaseCurrency)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.orange
                                      .withValues(alpha: isDark ? 0.3 : 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  inv.currency,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: Colors.orange,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        // اسم العميل
                        Text(
                          inv.party?.displayName ?? 'no_customer'.tr(),
                          style: TextStyle(
                            fontSize: 14,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 4),
                        // التاريخ والفرع
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today,
                              size: 12,
                              color: isDark ? Colors.grey[400] : Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatDate(inv.date),
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.grey[400] : Colors.grey,
                              ),
                            ),
                            if (branchName != null) ...[
                              const SizedBox(width: 12),
                              Icon(
                                Icons.store,
                                size: 12,
                                color: isDark ? Colors.grey[400] : Colors.grey,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                branchName,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? Colors.grey[400] : Colors.grey,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  // المبلغ والحالة
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        inv.formattedTotal,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      if (!inv.isBaseCurrency)
                        Text(
                          inv.formattedBaseAmount,
                          style: TextStyle(
                            fontSize: 10,
                            color: isDark ? Colors.grey[500] : Colors.grey,
                          ),
                        ),
                      const SizedBox(height: 4),
                      if (inv.paidAmount > 0)
                        Text(
                          '${'paid_amount'.tr()}: ${inv.formattedPaid}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.green,
                          ),
                        ),
                      if (inv.remainingAmount > 0)
                        Text(
                          '${'remaining_amount'.tr()}: ${inv.formattedRemaining}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.orange,
                          ),
                        ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: inv.paymentStatusColor
                              .withValues(alpha: isDark ? 0.3 : 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          inv.paymentStatusName,
                          style: TextStyle(
                            fontSize: 12,
                            color: inv.paymentStatusColor,
                          ),
                        ),
                      ),
                      if (canDelete)
                        IconButton(
                          icon: const Icon(
                            Icons.delete,
                            size: 18,
                            color: Colors.red,
                          ),
                          onPressed: () => _deleteInvoice(inv),
                          tooltip: 'delete'.tr(),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
      ),
    );  }

  // ============================================================
  // الشاشات الفارغة والأخطاء
  // ============================================================
  Widget _buildEmpty(bool canCreate, Color pc, bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.receipt,
            size: 64,
            color: isDark ? Colors.grey[400] : Colors.grey,
          ),
          const SizedBox(height: 16),
          Text(
            'no_sales'.tr(),
            style: TextStyle(
              fontSize: 18,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          if (canCreate) ...[
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _navigateToAddInvoice,
              icon: const Icon(Icons.add),
              label: Text('add_sale'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildError(Color pc) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(_error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _loadInvoices,
            style: ElevatedButton.styleFrom(backgroundColor: pc),
            child: Text('retry'.tr()),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // دوال مساعدة
  // ============================================================
  String _formatDate(DateTime d) {
    final locale = context.locale;
    if (locale.languageCode == 'ar') {
      final months = [
        'tr_local_268db6'.tr(),
        'tr_local_00c75a'.tr(),
        'tr_local_1b4c6e'.tr(),
        'tr_local_be5752'.tr(),
        'tr_local_12b6fc'.tr(),
        'tr_local_168bed'.tr(),
        'tr_local_081d25'.tr(),
        'tr_local_ad5310'.tr(),
        'tr_local_827210'.tr(),
        'tr_local_be1964'.tr(),
        'tr_local_4f4173'.tr(),
        'tr_local_fcbc1f'.tr()
      ];
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  void _showSearchDialog(bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text(
          'search_invoice'.tr(),
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: TextField(
          autofocus: true,
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
          decoration: InputDecoration(
            hintText: 'search_by_invoice_customer'.tr(),
            hintStyle: TextStyle(
              color: isDark ? Colors.grey[500] : Colors.grey,
            ),
            prefixIcon: Icon(
              Icons.search,
              color: isDark ? Colors.grey[400] : null,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
              ),
            ),
            filled: true,
            fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
          ),
          onChanged: (v) => setState(() => _searchQuery = v),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => _searchQuery = '');
              Navigator.pop(ctx);
            },
            child: Text(
              'clear'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : null),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'close'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : null),
            ),
          ),
        ],
      ),
    );
  }
}