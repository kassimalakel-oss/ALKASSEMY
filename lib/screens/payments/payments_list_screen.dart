// lib/screens/payments/payments_list_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../services/payment_service.dart';
import '../../services/branch_service.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../models/payment_model.dart';
import '../../models/branch_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'add_payment_screen.dart';
import 'payment_details_screen.dart';
import '../notifications/notifications_screen.dart';

class PaymentsListScreen extends StatefulWidget {
  const PaymentsListScreen({super.key});

  @override
  State<PaymentsListScreen> createState() => _PaymentsListScreenState();
}

class _PaymentsListScreenState extends State<PaymentsListScreen> {
  List<PaymentModel> _payments = [];
  List<BranchModel> _branches = [];
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  String _selectedType = 'all';
  String? _selectedBranchId;
  String? _currentBranchName;

  final PaymentService _paymentService = PaymentService();
  final BranchService _branchService = BranchService();

  // ✅ إحصائيات
  double _totalReceiptsDisplay = 0;
  double _totalPaymentsDisplay = 0;
  int _receiptsCount = 0;
  int _paymentsCount = 0;

  @override
  void initState() {
    super.initState();    _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      _currentBranchName = authService.currentBranchName;

      if (companyId != null) {
        _branches = await _branchService.getActiveBranches(companyId);

        var payments = await _paymentService.getPayments(companyId);

        final isAdmin = await _isUserAdmin();
        if (!isAdmin && authService.currentBranchId != null) {
          payments = payments
              .where((p) => p.branchId == authService.currentBranchId)
              .toList();
        }

        if (mounted) {
          setState(() {
            _payments = payments;
            _calculateStats(payments);
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // ✅ حساب الإحصائيات
  void _calculateStats(List<PaymentModel> payments) {
    final settings = context.read<SettingsProvider>();
    double receipts = 0;
    double paymentsAmount = 0;
    int receiptsCount = 0;
    int paymentsCount = 0;

    for (var p in payments) {
      if (p.isReceipt) {
        receipts += p.amount;
        receiptsCount++;
      } else {
        paymentsAmount += p.amount;
        paymentsCount++;
      }
    }
    _receiptsCount = receiptsCount;
    _paymentsCount = paymentsCount;
    _totalReceiptsDisplay = settings.convertToDisplayCurrency(receipts);
    _totalPaymentsDisplay = settings.convertToDisplayCurrency(paymentsAmount);
  }

  Future<bool> _isUserAdmin() async {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    return permissionProvider.isAdmin ||
        permissionProvider.hasPermission('payments.view_all');
  }

  Future<void> _refreshData() async {
    await _loadData();
  }

  List<PaymentModel> get _filteredPayments {
    var filtered = _payments;

    if (_selectedType != 'all') {
      filtered = filtered.where((p) => p.paymentType == _selectedType).toList();
    }

    if (_selectedBranchId != null && _selectedBranchId!.isNotEmpty) {
      filtered =
          filtered.where((p) => p.branchId == _selectedBranchId).toList();
    }

    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where((p) =>
              p.paymentNumber
                  .toLowerCase()
                  .contains(_searchQuery.toLowerCase()) ||
              (p.party?.displayName
                      .toLowerCase()
                      .contains(_searchQuery.toLowerCase()) ??
                  false))
          .toList();
    }
    return filtered;
  }

  void _navigateToAddPayment() {
    final permissionProvider = Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('payments.create')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(const AddPaymentScreen(), 'payments'.tr(), onClosed: () { if (mounted) _loadData(); });
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddPaymentScreen())).then((_) => _loadData());
  }

  void _navigateToDetails(PaymentModel p) {
    final permissionProvider = Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('payments.view')) {
      _showPermissionDeniedMessage();
      return;
    }
    final screen = PaymentDetailsScreen(paymentId: p.id!);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'payments'.tr(), onClosed: () { if (mounted) _loadData(); });
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('permission_denied_action'.tr()),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ✅ شريط الإحصائيات
  Widget _buildStatsBar(bool isDark, SettingsProvider settings) {

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2C2C2C) : Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          // ✅ إجمالي القبض
          _buildStatItem(
            'total_receipts'.tr(),
            settings.formatMoney(_totalReceiptsDisplay),
            '$_receiptsCount',
            Theme.of(context).colorScheme.onSurfaceVariant,
            isDark,
          ),
          Container(
            width: 1,
            height: 30,
            color: isDark ? Colors.grey[700] : Colors.grey[300],
          ),
          // ✅ إجمالي الصرف
          _buildStatItem(
            'total_payments'.tr(),
            settings.formatMoney(_totalPaymentsDisplay),
            '$_paymentsCount',
            Theme.of(context).colorScheme.onSurfaceVariant,
            isDark,
          ),
          Container(
            width: 1,
            height: 30,
            color: isDark ? Colors.grey[700] : Colors.grey[300],
          ),
          // ✅ صافي
          _buildStatItem(
            'net'.tr(),
            settings.formatMoney(_totalReceiptsDisplay - _totalPaymentsDisplay),
            '${_receiptsCount + _paymentsCount}',
            Theme.of(context).colorScheme.onSurfaceVariant,
            isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(
      String label, String amount, String count, Color color, bool isDark) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: isDark ? Colors.grey[400] : Colors.grey[600],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          amount,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          count,
          style: TextStyle(
            fontSize: 10,
            color: isDark ? Colors.grey[500] : Colors.grey[400],
          ),
        ),
      ],
    );
  }

  Widget _buildBranchInfo(bool isDark) {
    if (_currentBranchName == null || _currentBranchName!.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[800] : Colors.grey[100],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.store,
              size: 16, color: isDark ? Colors.grey[400] : Colors.grey[600]),
          const SizedBox(width: 8),
          Text(
            'current_branch'.tr(),
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(width: 4),
          Text(
            _currentBranchName!,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  void _showBranchFilterDialog(bool isDark) {
    if (_branches.isEmpty) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          'filter_by_branch'.tr(),
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: RadioGroup<String?>(
            groupValue: _selectedBranchId,
            onChanged: (value) {
              setState(() => _selectedBranchId = value);
              Navigator.pop(ctx);
            },
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioListTile<String?>(
                title: Text(
                  'all_branches'.tr(),
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                value: null,
                activeColor: ThemeHelper.primaryColor,
              ),
              ..._branches.map((branch) => RadioListTile<String?>(
                    title: Text(
                      branch.displayName,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    value: branch.id,
                    activeColor: ThemeHelper.primaryColor,
                  )),
            ],
          ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    final canViewPayments = permissionProvider.hasPermission('payments.view') ||
        permissionProvider.isAdmin;
    final canCreatePayment =
        permissionProvider.hasPermission('payments.create') ||
            permissionProvider.isAdmin;

    if (!canViewPayments) {
      return _buildPermissionDenied(isDark, pc);
    }

    final inWorkspace = WorkspaceNavigationScope.maybeOf(context) != null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: inWorkspace ? null : _buildAppBar(pc, isDark),
      body: ResponsivePageContent(
        child: Column(
          children: [
            if (inWorkspace)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 4),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Text(
                      'payments'.tr(),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    Wrap(
                      spacing: 4,
                      children: [
                        if (_branches.length > 1)
                          IconButton(
                            onPressed: () => _showBranchFilterDialog(isDark),
                            tooltip: 'filter_by_branch'.tr(),
                            icon: const Icon(Icons.store_outlined),
                          ),
                        IconButton(
                          onPressed: () => _showFilterDialog(isDark),
                          tooltip: 'filter_payments'.tr(),
                          icon: const Icon(Icons.filter_list),
                        ),
                        IconButton(
                          onPressed: () => _showSearchDialog(isDark),
                          tooltip: 'search_payment'.tr(),
                          icon: const Icon(Icons.search),
                        ),
                        IconButton(
                          onPressed: _refreshData,
                          tooltip: 'refresh'.tr(),
                          icon: const Icon(Icons.refresh),
                        ),
                        if (canCreatePayment)
                          FilledButton.icon(
                            onPressed: _navigateToAddPayment,
                            icon: const Icon(Icons.add, size: 18),
                            label: Text('add_payment'.tr()),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _isLoading
                  ? Center(child: CircularProgressIndicator(color: pc))
                  : _error != null
                      ? _buildErrorWidget(pc)
                      : _payments.isEmpty
                          ? _buildEmptyWidget(canCreatePayment, pc, isDark)
                          : RefreshIndicator(
                              onRefresh: _refreshData,
                              color: pc,
                              backgroundColor: Theme.of(context).colorScheme.surface,
                              child: Column(
                                children: [
                                  _buildBranchInfo(isDark),
                                  _buildStatsBar(isDark, settings),
                                  Expanded(
                                    child: _buildPaymentsList(
                                      settings,
                                      canViewPayments,
                                      isDark,
                                      pc,
                                    ),
                                  ),
                                ],
                              ),
                            ),
            ),
          ],
        ),
      ),
      floatingActionButton: inWorkspace || !canCreatePayment
          ? null
          : FloatingActionButton(
              onPressed: _navigateToAddPayment,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              tooltip: 'add_payment'.tr(),
              child: const Icon(Icons.add),
            ),
    );
  }

  // ============================================================
  // دوال بناء الواجهة
  // ============================================================
  AppBar _buildAppBar(Color pc, bool isDark) {
    return AppBar(
      title: Text('payments'.tr()),
      centerTitle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      elevation: 0,
      actions: [
        // ✅ زر إشعارات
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
                onPressed: () {
                  final workspace = WorkspaceNavigationScope.maybeOf(context);
                  if (workspace != null) {
                    workspace.openPage(const NotificationsScreen(), 'notifications'.tr(),
                        onClosed: () => ns.getUnreadCount());
                    return;
                  }
                  Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const NotificationsScreen()))
                      .then((_) => ns.getUnreadCount());
                },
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
        // ✅ فلتر الفرع
        if (_branches.length > 1)
          IconButton(
            icon: Icon(Icons.store, color: Theme.of(context).colorScheme.onSurface),
            onPressed: () => _showBranchFilterDialog(isDark),
            tooltip: 'filter_by_branch'.tr(),
          ),
        // ✅ فلتر النوع
        IconButton(
          icon: Icon(Icons.filter_list, color: Theme.of(context).colorScheme.onSurface),
          onPressed: () => _showFilterDialog(isDark),
          tooltip: 'filter_payments'.tr(),
        ),
        // ✅ بحث
        IconButton(
          icon: Icon(Icons.search, color: Theme.of(context).colorScheme.onSurface),
          onPressed: () => _showSearchDialog(isDark),
          tooltip: 'search_payment'.tr(),
        ),
        // ✅ تحديث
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
      appBar: AppBar(
        title: Text('payments'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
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
                  fontSize: 18,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'permission_denied_message'.tr(),
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.grey[500] : Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorWidget(Color pc) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                _error!,
                style: const TextStyle(color: Colors.red),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadData,
                style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  foregroundColor: Colors.white,
                ),
                child: Text('retry'.tr()),
              ),
            ],
          ),
        ),
      );

  Widget _buildEmptyWidget(
    bool canCreatePayment,
    Color pc,
    bool isDark,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.payment,
              size: 64,
              color: isDark ? Colors.grey[400] : Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              'no_payments'.tr(),
              style: TextStyle(
                fontSize: 18,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            if (canCreatePayment) ...[
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _navigateToAddPayment,
                icon: const Icon(Icons.add),
                label: Text('add_payment'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentsList(
    SettingsProvider settings,
    bool canViewPayments,
    bool isDark,
    Color pc,
  ) {
    final filtered = _filteredPayments;
    final displayCurrency = settings.displayCurrencyCode;

    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.filter_list_off,
              size: 64,
              color: isDark ? Colors.grey[600] : Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              'no_payments_match_filters'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _clearPaymentFilters,
              icon: const Icon(Icons.clear),
              label: Text('clear'.tr()),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: filtered.length,
      itemBuilder: (_, i) {
        final p = filtered[i];
        final displayAmount = settings.convertToDisplayCurrency(p.amount);

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: InkWell(
            onTap: canViewPayments ? () => _navigateToDetails(p) : null,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // ✅ أيقونة نوع الدفع
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      p.isReceipt ? Icons.arrow_downward : Icons.arrow_upward,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  // ✅ معلومات الدفع
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.paymentNumber,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          p.paymentTypeName,
                          style: TextStyle(
                            fontSize: 14,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          p.party?.displayName ?? 'unspecified'.tr(),
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.grey[400] : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // ✅ المبلغ وطريقة الدفع
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${settings.formatMoney(displayAmount)} $displayCurrency',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              p.paymentMethodIcon,
                              size: 12,
                              color: isDark ? Colors.grey[400] : Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              p.paymentMethodName,
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.grey[400] : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // دوال البحث والفلترة
  // ============================================================
  void _clearPaymentFilters() {
    setState(() {
      _searchQuery = '';
      _selectedType = 'all';
      _selectedBranchId = null;
    });
  }

  void _showSearchDialog(bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          'search_payment'.tr(),
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: TextField(
          autofocus: true,
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
          decoration: InputDecoration(
            hintText: 'search_by_number_or_name'.tr(),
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

  void _showFilterDialog(bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          'filter_payments'.tr(),
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: DropdownButtonFormField<String>(
          initialValue: _selectedType,
          decoration: InputDecoration(
            labelText: 'payment_type'.tr(),
            labelStyle: TextStyle(color: isDark ? Colors.grey[400] : null),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            filled: true,
            fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
          ),
          dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
          items: [
            DropdownMenuItem(
              value: 'all',
              child: Text('all_payments'.tr()),
            ),
            DropdownMenuItem(
              value: PaymentModel.typeReceipt,
              child: Text('receipt_voucher'.tr()),
            ),
            DropdownMenuItem(
              value: PaymentModel.typePayment,
              child: Text('payment_voucher'.tr()),
            ),
          ],
          onChanged: (v) {
            setState(() => _selectedType = v ?? 'all');
            Navigator.pop(ctx);
          },
        ),
      ),
    );
  }
}
