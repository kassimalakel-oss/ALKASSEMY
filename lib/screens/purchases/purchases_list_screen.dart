// lib/screens/purchases/purchases_list_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/auth_service.dart';
import '../../services/purchase_service.dart';
import '../../services/notification_service.dart';
import '../../services/branch_service.dart';
import '../../models/purchase_model.dart';
import '../../models/branch_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import '../subscriptions/subscription_plans_screen.dart';
import 'add_purchase_screen.dart';
import 'purchase_details_screen.dart';
import '../notifications/notifications_screen.dart';

class PurchasesListScreen extends StatefulWidget {
  const PurchasesListScreen({super.key});

  @override
  State<PurchasesListScreen> createState() => _PurchasesListScreenState();
}

class _PurchasesListScreenState extends State<PurchasesListScreen>
    with WidgetsBindingObserver {
  List<PurchaseModel> _purchases = [];
  Map<String, BranchModel> _branchesCache = {};
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';

  final PurchaseService _purchaseService = PurchaseService();
  final BranchService _branchService = BranchService();

  bool _canCreatePurchase = true;
  String? _subscriptionMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadPurchases();
    _checkSubscriptionLimits();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ✅ الاستماع لتغييرات اللغة
  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _checkSubscriptionLimits() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId == null) return;

      final canCreate =
          await _purchaseService.checkCanCreatePurchase(companyId);
      final message =
          await _purchaseService.getSubscriptionErrorMessage(companyId);

      if (mounted) {
        setState(() {
          _canCreatePurchase = canCreate;
          _subscriptionMessage = message;
        });
      }
    } catch (e) {
      debugPrint('Error checking purchase subscription limits: $e');
    }
  }

  void _navigateToSubscriptionPlans() {
    final authService = Provider.of<AuthService>(context, listen: false);
    final companyId = authService.companyId ?? '';
    final userId = authService.currentUser?.id ?? '';
    final screen = SubscriptionPlansScreen(
      companyId: companyId,
      userId: userId,
    );

    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'subscription_plans'.tr(),
          onClosed: _checkSubscriptionLimits);
      return;
    }

    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _checkSubscriptionLimits());
  }

  Future<void> _loadPurchases() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final purchases = await _purchaseService.getPurchases(companyId);

        final Set<String> branchIds = {};
        for (var p in purchases) {
          if (p.branchId != null && p.branchId!.isNotEmpty) {
            branchIds.add(p.branchId!);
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
            _purchases = purchases;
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
    await _loadPurchases();
    await _checkSubscriptionLimits();
  }

  List<PurchaseModel> get _filteredPurchases {
    if (_searchQuery.isEmpty) return _purchases;
    return _purchases
        .where((p) =>
            p.purchaseNumber
                .toLowerCase()
                .contains(_searchQuery.toLowerCase()) ||
            (p.party?.displayName
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()) ??
                false))
        .toList();
  }

  String? _getBranchName(String? branchId) {
    if (branchId == null) return null;
    return _branchesCache[branchId]?.displayName;
  }

  Future<void> _deletePurchase(PurchaseModel p) async {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('purchases.delete')) {
      _showPermissionDeniedMessage();
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
              title: Text('cancel_purchase_invoice'.tr(),
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87)),
              content: Text(
                  '${'confirm_cancel_purchase_invoice'.tr()}: "${p.purchaseNumber}"?',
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
                    child: Text('cancel_purchase_invoice'.tr())),
              ],
            ));
    if (confirm == true) {
      final ok = await _purchaseService.cancelPurchase(p);
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'purchase_invoice_cancel_queued'.tr()}: "${p.purchaseNumber}"'),
            backgroundColor: Colors.green));
        _loadPurchases();
      } else if (mounted) {
        _loadPurchases();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('purchase_invoice_cancel_failed'.tr())),
        );
      }
    }
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('permission_denied_action'.tr()),
        backgroundColor: Colors.red));
  }

  void _navigateToAddPurchase() {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('purchases.create')) {
      _showPermissionDeniedMessage();
      return;
    }

    if (!_canCreatePurchase) {
      _showSubscriptionLimitDialog();
      return;
    }

    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(const AddPurchaseScreen(), 'purchases'.tr(),
          onClosed: () {
        if (!mounted) return;
        _loadPurchases();
        _checkSubscriptionLimits();
      });
      return;
    }
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => const AddPurchaseScreen())).then((_) {
      _loadPurchases();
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
          Text('subscription_expired'.tr(),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        ]),
        content: Text(
          _subscriptionMessage ?? 'subscription_expired_message'.tr(),
          style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black54, height: 1.5),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text('close'.tr())),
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

  void _navigateToDetails(PurchaseModel p) {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('purchases.view')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    final screen = PurchaseDetailsScreen(purchaseId: p.id!);
    if (workspace != null) {
      workspace.openPage(screen, 'purchases'.tr(), onClosed: () {
        if (mounted) _loadPurchases();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  @override
  Widget build(BuildContext context) {
    // ✅ استخدام settingsProvider بدلاً من watch
    final settings = _settings;
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    final stats = _calculateStats();

    // Company administrators remain subject to their assigned role grants.
    // Only the platform owner bypasses checks inside PermissionProvider.
    final canView = permissionProvider.hasPermission('purchases.view');
    final canCreate = permissionProvider.hasPermission('purchases.create');
    final canDelete = permissionProvider.hasPermission('purchases.delete');

    if (!canView) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: WorkspaceNavigationScope.maybeOf(context) == null ? AppBar(
            title: Text('purchases'.tr()),
            centerTitle: false,
            backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0) : null,
        body: Center(
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.lock_outline,
              size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
          const SizedBox(height: 16),
          Text('permission_denied_page'.tr(),
              style:
                  TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          const SizedBox(height: 8),
          Text('permission_denied_message'.tr(),
              style: TextStyle(
                  color: isDark ? Colors.grey[500] : Colors.grey[600])),
        ])),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: WorkspaceNavigationScope.maybeOf(context) == null ? AppBar(
        title: Text('purchases'.tr()),
        centerTitle: false,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        // ✅ عرض العملة في AppBar
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          Consumer<NotificationService>(
              builder: (_, ns, __) => Stack(children: [
                    IconButton(
                        icon: Icon(
                            ns.unreadCount > 0
                                ? Icons.notifications_active
                                : Icons.notifications_outlined,
                            color: Colors.white),
                        onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        const NotificationsScreen()))
                            .then((_) => ns.getUnreadCount())),
                    if (ns.unreadCount > 0)
                      Positioned(
                          right: 6,
                          top: 6,
                          child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                  color: Colors.red, shape: BoxShape.circle),
                              constraints: const BoxConstraints(
                                  minWidth: 18, minHeight: 18),
                              child: Text(
                                  ns.unreadCount > 99
                                      ? '99+'
                                      : ns.unreadCount.toString(),
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold),
                                  textAlign: TextAlign.center))),
                  ])),
          IconButton(
              icon: Icon(Icons.search, color: Theme.of(context).colorScheme.onSurface),
              onPressed: () => _showSearchDialog(isDark),
              tooltip: 'search'.tr()),
          IconButton(
              icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurface),
              onPressed: _refreshData,
              tooltip: 'refresh'.tr()),
        ],
      ) : null,
      body: Column(children: [
        if (WorkspaceNavigationScope.maybeOf(context) != null)
          _workspaceActions(primaryColor, canCreate, isDark),
        Expanded(child: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : _error != null
              ? _buildError(primaryColor)
              : _purchases.isEmpty
                  ? _buildEmpty(canCreate, primaryColor, isDark)
                  : _filteredPurchases.isEmpty
                      ? _buildNoResults(isDark, primaryColor)
                      : RefreshIndicator(
                      onRefresh: _refreshData,
                      color: primaryColor,
                      backgroundColor:
                          isDark ? ThemeHelper.darkCard : Colors.white,
                      child: Column(children: [
                        if (!_canCreatePurchase)
                          _buildSubscriptionWarning(isDark),
                        _buildStats(stats, settings, isDark),
                        Expanded(
                            child: _buildList(
                                settings, canView, canDelete, isDark, primaryColor)),
                      ]))),
      ]),
      floatingActionButton: canCreate &&
              WorkspaceNavigationScope.maybeOf(context) == null
          ? FloatingActionButton(
              onPressed: _navigateToAddPurchase,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              tooltip: _canCreatePurchase
                  ? 'add_purchase'.tr()
                  : 'subscription_expired'.tr(),
              child: Icon(Icons.add,
                  color: Theme.of(context).colorScheme.onSurface))
          : null,
    );
  }

  Widget _workspaceActions(Color color, bool canCreate, bool isDark) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          Expanded(child: Text('purchases'.tr(), style: const TextStyle(fontWeight: FontWeight.w600))),
          IconButton(tooltip: 'search'.tr(), onPressed: () => _showSearchDialog(isDark), icon: const Icon(Icons.search)),
          if (_searchQuery.isNotEmpty)
            IconButton(
              tooltip: 'clear'.tr(),
              onPressed: () => setState(() => _searchQuery = ''),
              icon: const Icon(Icons.filter_alt_off_outlined),
            ),
          IconButton(tooltip: 'refresh'.tr(), onPressed: _refreshData, icon: const Icon(Icons.refresh)),
          if (canCreate && _canCreatePurchase) IconButton(tooltip: 'add_purchase'.tr(), onPressed: _navigateToAddPurchase, icon: Icon(Icons.add, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      );

  Widget _buildSubscriptionWarning(bool isDark) => Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
        ),
        child: Row(children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _subscriptionMessage ?? 'subscription_expired_message'.tr(),
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white70 : Colors.black87),
            ),
          ),
          TextButton(
            onPressed: _navigateToSubscriptionPlans,
            child: Text('upgrade'.tr(),
                style:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  Map<String, double> _calculateStats() => {
        'total': _purchases.fold(0.0, (s, p) => s + p.baseAmount),
        'paid': _purchases.fold(0.0, (s, p) => s + p.basePaidAmount),
        'remaining': _purchases.fold(0.0, (s, p) => s + p.baseRemainingAmount),
      };

  Widget _buildStats(Map<String, double> s, SettingsProvider sp, bool isDark) =>
      Container(
        height: 90,
        margin: const EdgeInsets.all(12),
        child: ListView(scrollDirection: Axis.horizontal, children: [
          _stat('total_invoices'.tr(), '${_purchases.length}', Icons.receipt,
              Colors.blue, isDark),
          const SizedBox(width: 8),
          // ✅ استخدام formatMoney
          _stat('total_purchases'.tr(), sp.formatMoney(s['total']!),
              Icons.shopping_cart, Colors.deepOrange, isDark),
          const SizedBox(width: 8),
          _stat('paid'.tr(), sp.formatMoney(s['paid']!), Icons.check_circle,
              Colors.green, isDark),
          const SizedBox(width: 8),
          _stat('remaining'.tr(), sp.formatMoney(s['remaining']!),
              Icons.pending, Colors.orange, isDark),
        ]),
      );

  Widget _stat(String l, String v, IconData i, Color c, bool isDark) =>
      Container(
        width: 140,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                  blurRadius: 5)
            ]),
        child: Row(children: [
          Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: c.withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(8)),
              child: Icon(i, color: c, size: 18)),
          const SizedBox(width: 8),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                Text(l,
                    style: TextStyle(
                        fontSize: 10,
                        color: isDark ? Colors.grey[400] : Colors.grey)),
                Text(v,
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold, color: c),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ])),
        ]),
      );

  Widget _buildError(Color pc) => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.error_outline, size: 64, color: Colors.red),
        const SizedBox(height: 16),
        Text(_error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 16),
        ElevatedButton(
            onPressed: _loadPurchases,
            style: ElevatedButton.styleFrom(backgroundColor: pc),
            child: Text('retry'.tr())),
      ]));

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
            onPressed: () => setState(() => _searchQuery = ''),
            icon: const Icon(Icons.clear),
            label: Text('clear'.tr()),
          ),
        ]),
      );

  Widget _buildEmpty(bool canCreate, Color pc, bool isDark) => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.shopping_cart,
            size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
        const SizedBox(height: 16),
        Text('no_purchases'.tr(),
            style: TextStyle(
                fontSize: 18, color: isDark ? Colors.white70 : Colors.black54)),
        if (canCreate) ...[
          const SizedBox(height: 16),
          ElevatedButton.icon(
              onPressed: _navigateToAddPurchase,
              icon: const Icon(Icons.add),
              label: Text('add_purchase'.tr()),
              style: ElevatedButton.styleFrom(
                  backgroundColor: pc, foregroundColor: Colors.white))
        ],
      ]));

  Widget _buildList(SettingsProvider s, bool canView, bool canDelete, bool isDark, Color pc) =>
      ResponsivePageContent(
        child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _filteredPurchases.length,
        itemBuilder: (_, i) {
          final p = _filteredPurchases[i];
          final branchName = _getBranchName(p.branchId);

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            elevation: 0,
            color: Theme.of(context).cardColor,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: InkWell(
              onTap: canView ? () => _navigateToDetails(p) : null,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                            color: pc.withValues(alpha: isDark ? 0.3 : 0.1),
                            borderRadius: BorderRadius.circular(12)),
                        child: Icon(Icons.shopping_cart, color: pc, size: 28)),
                    const SizedBox(width: 16),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Row(children: [
                            Expanded(
                                child: Text(p.purchaseNumber,
                                    style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87))),
                            if (!p.isBaseCurrency)
                              Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                      color: Colors.orange.withValues(
                                          alpha: isDark ? 0.3 : 0.1),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: Text(p.currency,
                                      style: const TextStyle(
                                          fontSize: 10,
                                          color: Colors.orange,
                                          fontWeight: FontWeight.bold))),
                          ]),
                          const SizedBox(height: 4),
                          // ✅ استخدام displayName
                          Text(p.party?.displayName ?? 'no_supplier'.tr(),
                              style: TextStyle(
                                  fontSize: 14,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black87)),
                          const SizedBox(height: 4),
                          Row(children: [
                            Icon(Icons.calendar_today,
                                size: 12,
                                color: isDark ? Colors.grey[400] : Colors.grey),
                            const SizedBox(width: 4),
                            // ✅ استخدام التاريخ المنسق
                            Text(_formatDate(p.date),
                                style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey)),
                            if (branchName != null) ...[
                              const SizedBox(width: 12),
                              Icon(Icons.store,
                                  size: 12,
                                  color:
                                      isDark ? Colors.grey[400] : Colors.grey),
                              const SizedBox(width: 4),
                              Text(branchName,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.grey[400]
                                          : Colors.grey)),
                            ],
                          ]),
                        ])),
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(p.formattedTotal,
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      isDark ? Colors.white : Colors.black87)),
                          if (!p.isBaseCurrency)
                            Text(p.formattedBaseAmount,
                                style: TextStyle(
                                    fontSize: 10,
                                    color: isDark
                                        ? Colors.grey[500]
                                        : Colors.grey)),
                          const SizedBox(height: 4),
                          if (p.paidAmount > 0)
                            Text('${'paid_amount'.tr()}: ${p.formattedPaid}',
                                style: const TextStyle(
                                    fontSize: 10, color: Colors.green)),
                          if (p.remainingAmount > 0)
                            Text(
                                '${'remaining_amount'.tr()}: ${p.formattedRemaining}',
                                style: const TextStyle(
                                    fontSize: 10, color: Colors.orange)),
                          const SizedBox(height: 4),
                          Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                  color: p.paymentStatusColor
                                      .withValues(alpha: isDark ? 0.3 : 0.1),
                                  borderRadius: BorderRadius.circular(12)),
                              child: Text(p.paymentStatusName,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: p.paymentStatusColor))),
                          if (canDelete)
                            IconButton(
                                icon: const Icon(Icons.cancel_outlined,
                                    size: 18, color: Colors.red),
                                onPressed: () => _deletePurchase(p),
                                tooltip: 'cancel_purchase_invoice'.tr()),
                        ]),
                  ])),
            ),
          );
        },
        ),
      );
  // ✅ تنسيق التاريخ حسب اللغة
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

  void _showSearchDialog(bool isDark) => showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
            backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
            title: Text('search_purchase'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white : Colors.black87)),
            content: TextField(
                autofocus: true,
                style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                decoration: InputDecoration(
                  hintText: 'search_by_purchase_supplier'.tr(),
                  prefixIcon: Icon(Icons.search,
                      color: isDark ? Colors.grey[400] : null),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                ),
                onChanged: (v) => setState(() => _searchQuery = v)),
            actions: [
              TextButton(
                  onPressed: () {
                    setState(() => _searchQuery = '');
                    Navigator.pop(ctx);
                  },
                  child: Text('clear'.tr())),
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('close'.tr())),
            ],
          ));
}
