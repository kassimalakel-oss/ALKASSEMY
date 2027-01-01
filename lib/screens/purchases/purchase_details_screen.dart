// lib/screens/purchases/purchase_details_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/currency_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/purchase_service.dart';
import '../../services/branch_service.dart';
import '../../models/purchase_model.dart';
import '../../models/purchase_item_model.dart';
import '../../models/branch_model.dart';
import '../../utils/theme_helper.dart';
import '../../screens/purchases/purchase_print_screen.dart';
import '../../screens/purchases/edit_purchase_screen.dart';
import '../dashboard/workspace_navigation_scope.dart';

class PurchaseDetailsScreen extends StatefulWidget {
  final String purchaseId;
  final String? userId;
  final String? companyId;
  final String? branchId;

  const PurchaseDetailsScreen({
    super.key,
    required this.purchaseId,
    this.userId,
    this.companyId,
    this.branchId,
  });

  @override
  State<PurchaseDetailsScreen> createState() => _PurchaseDetailsScreenState();
}

class _PurchaseDetailsScreenState extends State<PurchaseDetailsScreen>
    with WidgetsBindingObserver {
  PurchaseModel? _purchase;
  List<PurchaseItemModel> _items = [];
  BranchModel? _branch;
  bool _isLoading = true;
  String? _error;

  // 🆕 العملة المعروضة
  String? _baseCurrencyCode = 'YER';
  String? _baseCurrencySymbol = '﷼';

  final PurchaseService _purchaseService = PurchaseService();
  final BranchService _branchService = BranchService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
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

  SettingsProvider get _settings => context.settingsProvider;

  // 🆕 الحصول على العملة الأساسية
  String get _displayCurrencyCode {
    if (_purchase != null && _purchase!.currency.isNotEmpty) {
      return _purchase!.currency;
    }
    return _baseCurrencyCode ?? 'YER';
  }

  String get _displayCurrencySymbol {
    if (_purchase != null && _purchase!.currencySymbol.isNotEmpty) {
      return _purchase!.currencySymbol;
    }
    return _baseCurrencySymbol ?? '﷼';
  }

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

  // ✅ جديد: هل المنتج منتهي الصلاحية؟
  bool _isExpired(DateTime? expiry) {
    if (expiry == null) return false;
    return expiry.isBefore(DateTime.now());
  }

  // ✅ جديد: هل المنتج قريب من الانتهاء (أقل من 30 يوم)؟
  bool _isExpiringSoon(DateTime? expiry) {
    if (expiry == null) return false;
    final days = expiry.difference(DateTime.now()).inDays;
    return days >= 0 && days < 30;
  }

  // ✅ جديد: عدد الأيام المتبقية
  int _daysRemaining(DateTime? expiry) {
    if (expiry == null) return 0;
    return expiry.difference(DateTime.now()).inDays;
  }

  // ✅ جديد: لون حالة الصلاحية
  Color _getExpiryColor(DateTime? expiry) {
    if (expiry == null) return Colors.grey;
    if (_isExpired(expiry)) return Colors.red;
    if (_isExpiringSoon(expiry)) return Colors.orange;
    return Colors.green;
  }

  // ✅ جديد: نص حالة الصلاحية
  String _getExpiryStatusText(DateTime? expiry) {
    if (expiry == null) return 'no_expiry'.tr();
    if (_isExpired(expiry)) {
      final days = _daysRemaining(expiry).abs();
      return '${'expired'.tr()} ($days ${'days_ago'.tr()})';
    }
    if (_isExpiringSoon(expiry)) {
      final days = _daysRemaining(expiry);
      return '$days ${'days_remaining'.tr()}';
    }
    return 'valid'.tr();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      // 🆕 جلب العملة الأساسية
      final currencyProvider =
          Provider.of<CurrencyProvider>(context, listen: false);
      final companyId = widget.companyId;
      if (companyId != null) {
        await currencyProvider.initialize(companyId: companyId);
        final baseCurrency = currencyProvider.baseCurrency;
        if (baseCurrency != null) {
          _baseCurrencyCode = baseCurrency.code;
          _baseCurrencySymbol = baseCurrency.symbol ?? baseCurrency.code;
        }
      }

      final purchase =
          await _purchaseService.getPurchaseWithDetails(widget.purchaseId);
      final items = await _purchaseService.getPurchaseItems(widget.purchaseId);

      BranchModel? branch;
      if (purchase != null && purchase.branchId != null) {
        try {
          branch = await _branchService.getBranch(purchase.branchId!);
        } catch (e) {
          debugPrint('Error loading branch: $e');
        }
      }

      if (mounted) {
        setState(() {
          _purchase = purchase;
          _items = items;
          _branch = branch;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateToEditScreen() {
    final pp = Provider.of<PermissionProvider>(context, listen: false);
    if (!pp.hasPermission('purchases.update')) {
      _showPermissionDeniedMessage();
      return;
    }
    if (_purchase == null) return;
    final screen = EditPurchaseScreen(purchase: _purchase!);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'purchases'.tr(), onClosed: () {
        if (mounted) _loadData();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadData());
  }

  void _navigateToPrintScreen() {
    final pp = Provider.of<PermissionProvider>(context, listen: false);
    if (!pp.hasPermission('purchases.view')) {
      _showPermissionDeniedMessage();
      return;
    }
    if (_purchase == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PurchasePrintScreen(
          purchaseId: _purchase!.id!,
          userId: widget.userId,
          companyId: widget.companyId,
          branchId: widget.branchId,
        ),
      ),
    );
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('permission_denied_action'.tr()),
        backgroundColor: Colors.red,
      ),
    );
  }

  // ✅ جديد: هل هناك مشاكل في الصلاحية؟
  bool _hasExpiryIssues() {
    return _items
        .any((i) => _isExpired(i.expiryDate) || _isExpiringSoon(i.expiryDate));
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;

    // 🆕 استخدام CurrencyProvider
    final currencyProvider = context.watch<CurrencyProvider>();
    final baseCurrency = currencyProvider.baseCurrency;
    final baseCurrencyCode = baseCurrency?.code ?? _baseCurrencyCode ?? 'YER';
    final baseCurrencySymbol =
        baseCurrency?.symbol ?? _baseCurrencySymbol ?? '﷼';

    final canView = permissionProvider.hasPermission('purchases.view');
    final canEdit = permissionProvider.hasPermission('purchases.update');

    if (!canView && !_isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(_purchase?.purchaseNumber ?? 'invoice_details'.tr()),
          centerTitle: false,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
        ),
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
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'back'.tr(),
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            final workspace = WorkspaceNavigationScope.maybeOf(context);
            if (workspace != null) {
              workspace.closeCurrentPage();
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: Text(_purchase?.purchaseNumber ?? 'invoice_details'.tr()),
        centerTitle: false,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          // 🆕 عرض العملة المحسّن
          Container(
            margin: const EdgeInsets.only(right: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _displayCurrencySymbol,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  _displayCurrencyCode,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
          if (!_isLoading && _purchase != null && canEdit)
            IconButton(
              icon: const Icon(Icons.edit, color: Colors.white),
              tooltip: 'edit'.tr(),
              onPressed: _navigateToEditScreen,
            ),
          if (!_isLoading && _purchase != null && canView)
            IconButton(
              icon: const Icon(Icons.print, color: Colors.white),
              tooltip: 'print'.tr(),
              onPressed: _navigateToPrintScreen,
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : _error != null
              ? _buildError(primaryColor)
              : _purchase == null
                  ? _buildNotFound(isDark)
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildCurrencyHeader(
                              settings,
                              baseCurrencyCode,
                              baseCurrencySymbol,
                              isDark,
                              primaryColor,
                              secondaryColor),
                          const SizedBox(height: 16),
                          // ✅ جديد: تنبيه المنتجات المنتهية/القريبة من الانتهاء
                          if (_hasExpiryIssues()) ...[
                            _buildExpiryAlert(isDark),
                            const SizedBox(height: 16),
                          ],
                          _buildInfoCard(settings, isDark, primaryColor),
                          const SizedBox(height: 16),
                          _buildItemsCard(settings, isDark),
                          const SizedBox(height: 16),
                          _buildSummaryCard(settings, isDark, baseCurrencyCode,
                              baseCurrencySymbol),
                          const SizedBox(height: 16),
                          if (canEdit || canView)
                            Row(
                              children: [
                                if (canEdit)
                                  Expanded(
                                    child:
                                        _buildEditButton(primaryColor, isDark),
                                  ),
                                if (canEdit && canView)
                                  const SizedBox(width: 12),
                                if (canView)
                                  Expanded(
                                    child:
                                        _buildPrintButton(primaryColor, isDark),
                                  ),
                              ],
                            ),
                          const SizedBox(height: 16),
                          if (_purchase!.notes != null &&
                              _purchase!.notes!.isNotEmpty)
                            _buildNotesCard(isDark),
                        ],
                      ),
                    ),
    );
  }

  // ✅ جديد: تنبيه أعلى الصفحة
  Widget _buildExpiryAlert(bool isDark) {
    final expiredCount = _items.where((i) => _isExpired(i.expiryDate)).length;
    final expiringSoonCount =
        _items.where((i) => _isExpiringSoon(i.expiryDate)).length;

    final hasExpired = expiredCount > 0;
    final alertColor = hasExpired ? Colors.red : Colors.orange;
    final icon = hasExpired ? Icons.error : Icons.warning_amber;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: alertColor.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: alertColor.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: alertColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasExpired ? 'expired_products'.tr() : 'expiring_soon'.tr(),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: alertColor,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hasExpired && expiringSoonCount > 0
                      ? '$expiredCount ${'expired'.tr()} + $expiringSoonCount ${'expiring_soon'.tr()}'
                      : (hasExpired
                          ? '$expiredCount ${'expired'.tr()}'
                          : '$expiringSoonCount ${'expiring_soon'.tr()}'),
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.grey[400] : Colors.grey[700],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 🆕 تحديث دالة الـ Header
  Widget _buildCurrencyHeader(
      SettingsProvider settings,
      String baseCurrencyCode,
      String baseCurrencySymbol,
      bool isDark,
      Color pc,
      Color sc) {
    if (_purchase == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [pc.withValues(alpha: 0.9), sc.withValues(alpha: 0.9)]
              : [pc.withValues(alpha: 0.8), sc.withValues(alpha: 0.8)],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.currency_exchange,
                color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 🆕 عرض العملة المعروضة
                Row(
                  children: [
                    Text(
                      'display_currency'.tr(),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$_displayCurrencyCode ($_displayCurrencySymbol)',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _purchase!.isBaseCurrency
                      ? 'base_currency'.tr()
                      : 'invoice_currency'.tr(),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                Text('${_purchase!.currency} (${_purchase!.currencySymbol})',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
                if (!_purchase!.isBaseCurrency)
                  Text(
                    '${'exchange_rate'.tr()}: 1 ${_purchase!.currency} = ${_purchase!.exchangeRate.toStringAsFixed(2)} $baseCurrencyCode',
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                // 🆕 عرض سعر الصرف للعملة المعروضة
                if (_purchase!.currency != baseCurrencyCode)
                  Text(
                    '1 ${_purchase!.currency} = ${(1 / _purchase!.exchangeRate).toStringAsFixed(4)} $_displayCurrencyCode',
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 10,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditButton(Color pc, bool isDark) => ElevatedButton.icon(
      onPressed: _navigateToEditScreen,
      icon: const Icon(Icons.edit),
      label: Text('edit_invoice'.tr()),
      style: ElevatedButton.styleFrom(
          backgroundColor: pc,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0));

  Widget _buildPrintButton(Color pc, bool isDark) => ElevatedButton.icon(
      onPressed: _navigateToPrintScreen,
      icon: const Icon(Icons.print),
      label: Text('print_invoice'.tr()),
      style: ElevatedButton.styleFrom(
          backgroundColor: pc,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0));

  Widget _buildError(Color pc) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 16),
            ElevatedButton(
                onPressed: _loadData,
                style: ElevatedButton.styleFrom(backgroundColor: pc),
                child: Text('retry'.tr()))
          ],
        ),
      );

  Widget _buildNotFound(bool isDark) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.shopping_cart,
                size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
            const SizedBox(height: 16),
            Text('invoice_not_found'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54))
          ],
        ),
      );

  Widget _buildInfoCard(SettingsProvider settings, bool isDark, Color pc) =>
      Card(
          elevation: 0,
          color: Theme.of(context).cardColor,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                              color: pc.withValues(alpha: isDark ? 0.3 : 0.1),
                              borderRadius: BorderRadius.circular(12)),
                          child:
                              Icon(Icons.shopping_cart, color: pc, size: 28)),
                      const SizedBox(width: 16),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(_purchase!.purchaseNumber,
                                style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87)),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                        color: _purchase!.statusColor
                                            .withValues(
                                                alpha: isDark ? 0.3 : 0.1),
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    child: Text(_purchase!.statusName,
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: _purchase!.statusColor))),
                                const SizedBox(width: 8),
                                Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                        color: _purchase!.paymentStatusColor
                                            .withValues(
                                                alpha: isDark ? 0.3 : 0.1),
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    child: Text(_purchase!.paymentStatusName,
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: _purchase!
                                                .paymentStatusColor))),
                              ],
                            )
                          ]))
                    ],
                  ),
                  Divider(
                      height: 32,
                      color: isDark ? Colors.grey[700] : Colors.grey[300]),
                  _row('date'.tr(), _formatDate(_purchase!.date), isDark),
                  _row(
                      'supplier'.tr(),
                      _purchase!.party?.displayName ?? 'unspecified'.tr(),
                      isDark),
                  _row('warehouse'.tr(),
                      _purchase!.warehouse?.name ?? 'unspecified'.tr(), isDark),
                  _row('branch'.tr(),
                      _branch?.displayName ?? 'unspecified'.tr(), isDark),
                  _row('payment_method'.tr(), _purchase!.paymentMethodName,
                      isDark),
                  if (_purchase!.dueDate != null)
                    _row('due_date'.tr(), _formatDate(_purchase!.dueDate!),
                        isDark),
                  if (_purchase!.hasBonus)
                    _row('bonus'.tr(),
                        settings.formatMoney(_purchase!.bonusAmount), isDark),
                ],
              )));

  // ✅ محدّث: بطاقة المنتجات مع الإحصائيات
  Widget _buildItemsCard(SettingsProvider settings, bool isDark) {
    // ✅ إحصائيات الصلاحية
    final expiredCount = _items.where((i) => _isExpired(i.expiryDate)).length;
    final expiringSoonCount =
        _items.where((i) => _isExpiringSoon(i.expiryDate)).length;

    return Card(
      elevation: 0,
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('products'.tr(),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87)),
                const Spacer(),
                // ✅ إحصائيات الصلاحية
                if (expiredCount > 0)
                  Container(
                    margin: const EdgeInsets.only(right: 4),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.warning_amber,
                            color: Colors.red, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          '$expiredCount ${'expired'.tr()}',
                          style: const TextStyle(
                              fontSize: 10,
                              color: Colors.red,
                              fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                if (expiringSoonCount > 0)
                  Container(
                    margin: const EdgeInsets.only(right: 4),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.schedule,
                            color: Colors.orange, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          '$expiringSoonCount ${'expiring_soon'.tr()}',
                          style: const TextStyle(
                              fontSize: 10,
                              color: Colors.orange,
                              fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                // عملة العرض
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _displayCurrencyCode,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _items.length,
              itemBuilder: (_, i) {
                final item = _items[i];
                return _buildItemRow(item, settings, isDark, i);
              },
            ),
          ],
        ),
      ),
    );
  }

  // ✅ جديد: صف منتج كامل مع تاريخ الانتهاء
  Widget _buildItemRow(
    PurchaseItemModel item,
    SettingsProvider settings,
    bool isDark,
    int index,
  ) {
    final expiry = item.expiryDate;
    final hasExpiry = expiry != null;
    final expired = _isExpired(expiry);
    final expiringSoon = _isExpiringSoon(expiry);
    final expiryColor = _getExpiryColor(expiry);

    // ✅ لون خلفية الصف حسب حالة الصلاحية
    Color? rowBgColor;
    if (expired) {
      rowBgColor = Colors.red.withValues(alpha: isDark ? 0.15 : 0.05);
    } else if (expiringSoon) {
      rowBgColor = Colors.orange.withValues(alpha: isDark ? 0.15 : 0.05);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: rowBgColor,
        borderRadius: BorderRadius.circular(10),
        border: hasExpiry
            ? Border.all(
                color: expiryColor.withValues(alpha: 0.3),
                width: 1,
              )
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // الصف الرئيسي: اسم المنتج + السعر
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // رقم المنتج
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Center(
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.product?.displayName ??
                          item.productName ??
                          'no_product'.tr(),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${'quantity'.tr()}: ${item.displayQuantityLabel} × ${settings.formatMoney(item.displayUnitPrice)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                settings.formatMoney(item.total),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          // ✅ صف تاريخ الانتهاء
          if (hasExpiry) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: expiryColor.withValues(alpha: isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    expired
                        ? Icons.error
                        : (expiringSoon
                            ? Icons.warning_amber
                            : Icons.event_available),
                    size: 14,
                    color: expiryColor,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${'expiry_date'.tr()}: ',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  Text(
                    _formatDate(expiry),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: expiryColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: expiryColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _getExpiryStatusText(expiry),
                      style: const TextStyle(
                        fontSize: 9,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // 🆕 تحديث دالة الملخص
  Widget _buildSummaryCard(SettingsProvider settings, bool isDark,
          String baseCode, String baseSymbol) =>
      Card(
          elevation: 0,
          color: Theme.of(context).cardColor,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('invoice_summary'.tr(),
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.grey.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _displayCurrencyCode,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _sumRow('subtotal'.tr(), _purchase!.subtotal, settings,
                      isDark: isDark),
                  _sumRow('discount'.tr(), -_purchase!.discountAmount, settings,
                      isNeg: true, isDark: isDark),
                  if (_purchase!.hasBonus)
                    _sumRow('bonus'.tr(), -_purchase!.bonusAmount, settings,
                        isNeg: true, isDark: isDark),
                  _sumRow(
                      'after_discount'.tr(), _purchase!.afterDiscount, settings,
                      isDark: isDark),
                  if (_purchase!.hasBonus)
                    _sumRow('after_bonus'.tr(), _purchase!.afterBonus, settings,
                        isDark: isDark),
                  _sumRow('tax'.tr(), _purchase!.taxAmount, settings,
                      isDark: isDark),
                  Divider(color: isDark ? Colors.grey[600] : Colors.grey[300]),
                  _sumRow('total'.tr(), _purchase!.totalAmount, settings,
                      isBold: true, isDark: isDark),
                  // 🆕 عرض المبلغ بالعملة الأساسية
                  if (_purchase!.currency != baseCode)
                    _sumRow('base_amount'.tr(), _purchase!.baseAmount, settings,
                        isDark: isDark, fs: 12, c: Colors.grey),
                  Divider(color: isDark ? Colors.grey[600] : Colors.grey[300]),
                  _sumRow('paid_amount'.tr(), _purchase!.paidAmount, settings,
                      isBold: true, isDark: isDark),
                  _sumRow('remaining_amount'.tr(), _purchase!.remainingAmount,
                      settings,
                      isBold: true,
                      isNeg: _purchase!.remainingAmount > 0,
                      isDark: isDark),
                  if (_purchase!.currency != baseCode &&
                      _purchase!.remainingAmount > 0)
                    _sumRow('base_remaining'.tr(),
                        _purchase!.baseRemainingAmount, settings,
                        isDark: isDark,
                        fs: 11,
                        c: Colors.red.withValues(alpha: 0.7)),
                ],
              )));

  Widget _buildNotesCard(bool isDark) => Card(
      elevation: 0,
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('notes'.tr(),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87)),
              const SizedBox(height: 8),
              Text(_purchase!.notes!,
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black87))
            ],
          )));

  Widget _row(String l, String v, bool isDark) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 100,
              child: Text(l,
                  style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey))),
          const SizedBox(width: 8),
          Expanded(
              child: Text(v,
                  style: TextStyle(
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white : Colors.black87)))
        ],
      ));

  Widget _sumRow(String l, double a, SettingsProvider settings,
      {bool isNeg = false,
      bool isBold = false,
      double fs = 14,
      Color? c,
      bool isDark = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(l,
              style: TextStyle(
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  fontSize: fs,
                  color: c ?? (isDark ? Colors.white70 : Colors.black87))),
          Text(
              isNeg
                  ? '-${settings.formatMoney(a.abs())}'
                  : settings.formatMoney(a),
              style: TextStyle(
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  fontSize: fs,
                  color: c ??
                      (isNeg ? Colors.red : (isDark ? Colors.white : null))))
        ],
      ),
    );
  }
}
