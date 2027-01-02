// lib/screens/products/products_list_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/auth_service.dart';
import '../../services/product_service.dart';
import '../../services/notification_service.dart';
import '../../models/product_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'add_product_screen.dart';
import 'edit_product_screen.dart';
import 'product_details_screen.dart';
import '../notifications/notifications_screen.dart';

class ProductsListScreen extends StatefulWidget {
  const ProductsListScreen({super.key});

  @override
  State<ProductsListScreen> createState() => _ProductsListScreenState();
}

class _ProductsListScreenState extends State<ProductsListScreen> {
  List<ProductModel> _products = [];
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  int _pendingSyncCount = 0;
  int _pendingDeleteSyncCount = 0;
  int _syncConflictCount = 0;

  final ProductService _productService = ProductService();
  late NotificationService _notificationService;
  bool _notificationsSent = false;

  @override
  void initState() {
    super.initState();
    _notificationService =
        Provider.of<NotificationService>(context, listen: false);
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final branchId = authService.currentBranchId;
        final products = await _productService.getProducts(
          companyId, branchId: branchId);
        final syncSummary = await _productService.getProductSyncSummary(
          companyId,
          branchId: branchId,
        );
        if (mounted) {
          setState(() {
            _products = products;
            _pendingSyncCount = syncSummary['pending'] ?? 0;
            _pendingDeleteSyncCount = syncSummary['pending_deletes'] ?? 0;
            _syncConflictCount = syncSummary['conflicts'] ?? 0;
          });
        }
        _checkStockAndNotify(companyId);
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

  Future<void> _checkStockAndNotify(String companyId) async {
    if (_notificationsSent) return;
    try {
      final outOfStock = _products.where((p) => p.quantity <= 0).toList();
      final lowStock = _products
          .where((p) => p.quantity > 0 && p.quantity <= (p.minQuantity))
          .toList();

      // ✅ إشعار للمنتجات النافدة - إشعار واحد مجمع
      if (outOfStock.isNotEmpty) {
        final names = outOfStock.take(3).map((p) => p.displayName).join('، ');
        final extra = outOfStock.length > 3
            ? ' ${'and_more_products'.tr(args: [
                    (outOfStock.length - 3).toString()
                  ])}'
            : '';
        await _notificationService.notifyAllCompanyUsers(
          companyId: companyId,
          type: 'low_stock',
          title: '⚠️ ${'out_of_stock_alert'.tr()}',
          message: '${'out_of_stock_message'.tr(args: [
                outOfStock.length.toString()
              ])}: $names$extra',
          data: {'type': 'out_of_stock', 'count': outOfStock.length.toString()},
        );
      }

      // ✅ إشعار فردي لكل منتج منخفض المخزون (يظهر اسم المنتج)
      for (final p in lowStock.take(5)) {
        await _notificationService.notifyLowStock(
          companyId: companyId,
          productName: p.displayName, // ✅ اسم المنتج الفردي
          quantity: p.quantity,
          productId: p.id,
        );
      }

      // ✅ إشعار مجمع للمنتجات الإضافية
      if (lowStock.length > 5) {
        await _notificationService.notifyAllCompanyUsers(
          companyId: companyId,
          type: 'low_stock',
          title: '⚠️ ${'low_stock_alert'.tr()}',
          message: 'additional_low_stock'.tr(args: [
                (lowStock.length - 5).toString()
              ]),
        );
      }

      _notificationsSent = true;
    } catch (e) {
      debugPrint('❌ _checkStockAndNotify: $e');
    }
  }

  Future<void> _refreshData() async {
    setState(() {
      _notificationsSent = false;
    });
    await _loadProducts();
    if (mounted) {
      final out = _products.where((p) => p.quantity <= 0).length;
      final low = _products
          .where((p) => p.quantity > 0 && p.quantity <= (p.minQuantity))
          .length;
      if (out > 0 || low > 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${out > 0 ? 'out_of_stock_count'.tr(args: [
                    out.toString()
                  ]) : ''}${out > 0 && low > 0 ? ' | ' : ''}${low > 0 ? 'low_stock_count'.tr(args: [low.toString()]) : ''}'),
            backgroundColor: out > 0 ? Colors.red.shade700 : Colors.orange.shade700));
      }
    }
  }

  Future<void> _deleteProduct(ProductModel product) async {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('products.delete')) {
      _showPermissionDeniedMessage();
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
              title: Text('delete_product'.tr(),
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87)),
              content: Text(
                  '${'confirm_delete'.tr()} "${product.displayName}"?',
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
                    child: Text('delete'.tr())),
              ],
            ));
    if (confirm == true) {
      final success = await _productService.deleteProduct(product.id!);
      if (success && mounted) {
        final syncState =
            await _productService.getProductSyncState(
              product.id!,
              companyId: product.companyId);
        if (!mounted) return;
        final message = syncState['conflict'] == true
            ? 'product_sync_conflict'.tr()
            : syncState['pending'] == true
                ? 'product_sync_delete_pending'.tr()
                : '${'product_deleted'.tr()}: "${product.displayName}"';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(message),
            backgroundColor: syncState['conflict'] == true
                ? Colors.orange.shade800
                : syncState['pending'] == true
                    ? Colors.blueGrey
                    : Colors.green));
        await _loadProducts();
      }
    }
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('permission_denied_action'.tr()),
        backgroundColor: Colors.red));
  }

  List<ProductModel> get _filteredProducts {
    if (_searchQuery.isEmpty) return _products;
    return _products
        .where((p) =>
            p.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            p.code.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            (p.barcode?.toLowerCase().contains(_searchQuery.toLowerCase()) ??
                false))
        .toList();
  }

  void _navigateToAddProduct() {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('products.create')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(const AddProductScreen(), 'products'.tr(), onClosed: () {
        if (!mounted) return;
        _notificationsSent = false;
        _loadProducts();
      });
      return;
    }
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => const AddProductScreen())).then((_) {
      _notificationsSent = false;
      _loadProducts();
    });
  }

  void _navigateToEditProduct(ProductModel p) {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('products.update')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    final screen = EditProductScreen(product: p);
    if (workspace != null) {
      workspace.openPage(screen, 'products'.tr(), onClosed: () {
        if (!mounted) return;
        _notificationsSent = false;
        _loadProducts();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen)).then((_) {
      _notificationsSent = false;
      _loadProducts();
    });
  }

  void _navigateToProductDetails(ProductModel p) {
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    final screen = ProductDetailsScreen(product: p);
    if (workspace != null) {
      workspace.openPage(screen, 'products'.tr(), onClosed: () {
        if (mounted) _loadProducts();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Map<String, dynamic> _calculateStatistics() {
    return {
      'totalProducts': _products.length,
      'lowStock': _products
          .where((p) => p.quantity > 0 && p.quantity <= (p.minQuantity))
          .length,
      'outOfStock': _products.where((p) => p.quantity <= 0).length,
      'totalValue':
          _products.fold(0.0, (s, p) => s + p.quantity * p.sellingPrice),
    };
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    final stats = _calculateStatistics();

    final canView = permissionProvider.hasPermission('products.view');
    final canCreate = permissionProvider.hasPermission('products.create');
    final canEdit = permissionProvider.hasPermission('products.update');
    final canDelete = permissionProvider.hasPermission('products.delete');

    if (!canView) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: WorkspaceNavigationScope.maybeOf(context) == null ? AppBar(
            title: Text('products'.tr()),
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

    final inWorkspace = WorkspaceNavigationScope.maybeOf(context) != null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: !inWorkspace ? AppBar(
        title: Text('products'.tr()),
        centerTitle: false,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          Consumer<NotificationService>(
              builder: (_, ns, __) => Stack(children: [
                    IconButton(
                        icon: Icon(
                            ns.unreadCount > 0
                                ? Icons.notifications_active
                                : Icons.notifications_outlined,
                            color: Theme.of(context).colorScheme.onSurface),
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
          if (canCreate)
            IconButton(
                icon: Icon(Icons.add, color: Theme.of(context).colorScheme.onSurface),
                onPressed: _navigateToAddProduct,
                tooltip: 'add_product'.tr()),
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
      body: Column(
        children: [
          if (inWorkspace)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'products'.tr(),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => _showSearchDialog(isDark),
                    tooltip: 'search'.tr(),
                    icon: const Icon(Icons.search),
                  ),
                  IconButton(
                    onPressed: _refreshData,
                    tooltip: 'refresh'.tr(),
                    icon: const Icon(Icons.refresh),
                  ),
                  if (canCreate)
                    FilledButton.icon(
                      onPressed: _navigateToAddProduct,
                      icon: const Icon(Icons.add, size: 18),
                      label: Text('add_product'.tr()),
                    ),
                ],
              ),
            ),
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: primaryColor))
                : _error != null
                    ? _buildErrorWidget(primaryColor)
                    : _products.isEmpty
                        ? Column(
                            children: [
                              _buildOfflineSyncSummary(),
                              Expanded(
                                child: _buildEmptyWidget(
                                    canCreate, primaryColor, isDark),
                              ),
                            ],
                          )
                        : RefreshIndicator(
                            onRefresh: _refreshData,
                            color: primaryColor,
                            backgroundColor:
                                isDark ? ThemeHelper.darkCard : Colors.white,
                            child: Column(children: [
                              _buildStatsCards(stats, settings, isDark),
                              _buildOfflineSyncSummary(),
                              Expanded(
                                child: _buildProductsList(
                                  settings, canEdit, canDelete, isDark, primaryColor,
                                ),
                              ),
                            ]),
                          ),
          ),
        ],
      ),
      floatingActionButton: inWorkspace || !canCreate
          ? null
          : FloatingActionButton(
              onPressed: _navigateToAddProduct,
              backgroundColor: primaryColor,
              tooltip: 'add_product'.tr(),
              child: const Icon(Icons.add, color: Colors.white),
            ),
    );
  }

  Widget _buildStatsCards(
      Map<String, dynamic> stats, SettingsProvider s, bool isDark) {
    return Container(
        height: 90,
        margin: const EdgeInsets.all(12),
        child: ListView(scrollDirection: Axis.horizontal, children: [
          _statCard('total_products'.tr(), stats['totalProducts'].toString(),
              Icons.inventory_2_outlined, ThemeHelper.secondaryColor,
              isDark: isDark),
          const SizedBox(width: 8),
          _statCard(
              'inventory_value'.tr(),
              s.formatMoney(stats['totalValue'] ?? 0),
              Icons.payments_outlined,
              ThemeHelper.secondaryColor,
              isMoney: true,
              isDark: isDark),
          const SizedBox(width: 8),
          _statCard('low_stock'.tr(), stats['lowStock'].toString(),
              Icons.warning_amber_outlined, ThemeHelper.secondaryColor,
              onTap: stats['lowStock'] > 0
                  ? () => setState(() => _searchQuery = 'low_stock_filter')
                  : null,
              isDark: isDark),
          const SizedBox(width: 8),
          _statCard('out_of_stock'.tr(), stats['outOfStock'].toString(),
              Icons.error_outline, ThemeHelper.secondaryColor,
              onTap: stats['outOfStock'] > 0
                  ? () => setState(() => _searchQuery = 'out_of_stock_filter')
                  : null,
              isDark: isDark),
        ]));
  }

  Widget _statCard(String label, String value, IconData icon, Color color,
      {bool isMoney = false, VoidCallback? onTap, bool isDark = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 140,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                  blurRadius: 5,
                  offset: const Offset(0, 2))
            ]),
        child: Row(children: [
          Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, color: color, size: 18)),
          const SizedBox(width: 8),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 10,
                        color: isDark ? Colors.grey[400] : Colors.grey),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(value,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: ThemeHelper.secondaryColor),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ])),
        ]),
      ),
    );
  }

  Widget _buildErrorWidget(Color primaryColor) => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.error_outline, size: 64, color: Colors.red),
        const SizedBox(height: 16),
        Text(_error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 16),
        ElevatedButton(
            onPressed: _loadProducts,
            style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
            child: Text('retry'.tr())),
      ]));

  Widget _buildEmptyWidget(bool canCreate, Color primaryColor, bool isDark) =>
      Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.inventory,
            size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
        const SizedBox(height: 16),
        Text('no_products'.tr(),
            style: TextStyle(
                fontSize: 18, color: isDark ? Colors.white70 : Colors.black54)),
        const SizedBox(height: 16),
        if (canCreate)
          ElevatedButton.icon(
              onPressed: _navigateToAddProduct,
              icon: const Icon(Icons.add),
              label: Text('add_product'.tr()),
              style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white)),
      ]));

  Widget _buildProductsList(SettingsProvider s, bool canEdit, bool canDelete,
      bool isDark, Color primaryColor) {
    final filtered = _searchQuery == 'low_stock_filter'
        ? _products
            .where((p) => p.quantity > 0 && p.quantity <= (p.minQuantity))
            .toList()
        : _searchQuery == 'out_of_stock_filter'
            ? _products.where((p) => p.quantity <= 0).toList()
            : _filteredProducts;
    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'no_products_match'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => setState(() => _searchQuery = ''),
              icon: const Icon(Icons.clear),
              label: Text('clear'.tr()),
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
        final p = filtered[i];
        final isLow = p.quantity > 0 && p.quantity <= (p.minQuantity);
        final isOut = p.quantity <= 0;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: isDark ? 2 : 2,
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
          child: InkWell(
            onTap: () => _navigateToProductDetails(p),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12)),
                      child: Center(
                          child: Text(
                              p.name.isNotEmpty ? p.name[0].toUpperCase() : 'P',
                              style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant)))),
                  const SizedBox(width: 16),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(p.displayName,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.onSurface)),
                        const SizedBox(height: 4),
                        Text('${'code'.tr()}: ${p.code}',
                            style: TextStyle(
                                fontSize: 12,
                                color:
                                    isDark ? Colors.grey[400] : Colors.grey)),
                        const SizedBox(height: 4),
                        Text(
                            '${'selling_price'.tr()}: ${s.formatMoney(p.sellingPrice)}',
                            style: TextStyle(
                                fontSize: 12,
                                color:
                                    isDark ? Colors.grey[400] : Colors.grey)),
                        const SizedBox(height: 2),
                        Row(children: [
                          Text('${'quantity'.tr()}: ${p.quantity}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
                          if (isLow || isOut) const SizedBox(width: 8),
                          if (isLow || isOut)
                            Icon(isOut ? Icons.error : Icons.warning_amber,
                                size: 16,
                                color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ]),
                        if (p.hasOfflineSyncConflict || p.isOfflinePendingSync) ...[
                          const SizedBox(height: 6),
                          _buildProductSyncBadge(p),
                        ],
                      ])),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12)),
                        child: Text(p.stockStatus,
                            style: TextStyle(
                                fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant))),
                    const SizedBox(height: 8),
                    if (canEdit || canDelete)
                      PopupMenuButton<String>(
                        onSelected: (action) {
                          if (action == 'edit') {
                            _navigateToEditProduct(p);
                          } else if (action == 'delete') {
                            _deleteProduct(p);
                          }
                        },
                        itemBuilder: (context) => [
                          if (canEdit)
                            PopupMenuItem(value: 'edit', child: Text('edit'.tr())),
                          if (canDelete)
                            PopupMenuItem(value: 'delete', child: Text('delete'.tr())),
                        ],
                      ),
                  ]),
                ])),
          ),
        );
      },
      ),
    );
  }

  Widget _buildOfflineSyncSummary() {
    if (_pendingSyncCount == 0 &&
        _pendingDeleteSyncCount == 0 &&
        _syncConflictCount == 0) {
      return const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _syncConflictCount > 0
            ? Colors.orange.withValues(alpha: 0.10)
            : Colors.blueGrey.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _syncConflictCount > 0
              ? Colors.orange.withValues(alpha: 0.35)
              : Colors.blueGrey.withValues(alpha: 0.25),
        ),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 6,
        children: [
          if (_pendingSyncCount > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_upload_outlined,
                    size: 16, color: Colors.blueGrey),
                const SizedBox(width: 5),
                Text('${'product_sync_pending'.tr()} ($_pendingSyncCount)'),
              ],
            ),
          if (_pendingDeleteSyncCount > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.delete_outline,
                    size: 16, color: Colors.blueGrey),
                const SizedBox(width: 5),
                Text(
                  '${'product_sync_deletes_pending'.tr()} ($_pendingDeleteSyncCount)',
                ),
              ],
            ),
          if (_syncConflictCount > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.sync_problem,
                    size: 16, color: Colors.orange.shade800),
                const SizedBox(width: 5),
                Text(
                  '${'product_sync_conflict'.tr()} ($_syncConflictCount)',
                  style: TextStyle(
                    color: Colors.orange.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildProductSyncBadge(ProductModel product) {
    final conflict = product.hasOfflineSyncConflict;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: conflict
            ? Colors.orange.withValues(alpha: 0.12)
            : Colors.blueGrey.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: conflict
              ? Colors.orange.withValues(alpha: 0.45)
              : Colors.blueGrey.withValues(alpha: 0.30),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            conflict ? Icons.sync_problem : Icons.cloud_upload_outlined,
            size: 14,
            color: conflict ? Colors.orange.shade800 : Colors.blueGrey,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              conflict
                  ? 'product_sync_conflict'.tr()
                  : 'product_sync_pending'.tr(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: conflict ? Colors.orange.shade900 : Colors.blueGrey,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showSearchDialog(bool isDark) {
    showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
              backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
              title: Text('search_product'.tr(),
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87)),
              content: TextField(
                  autofocus: true,
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87),
                  decoration: InputDecoration(
                    hintText: 'search_by_name_code'.tr(),
                    hintStyle: TextStyle(
                        color: isDark ? Colors.grey[500] : Colors.grey),
                    prefixIcon: Icon(Icons.search,
                        color: isDark ? Colors.grey[400] : null),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color: isDark
                                ? Colors.grey[700]!
                                : Colors.grey[300]!)),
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
                    child: Text('clear'.tr(),
                        style:
                            TextStyle(color: isDark ? Colors.white70 : null))),
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text('close'.tr(),
                        style:
                            TextStyle(color: isDark ? Colors.white70 : null))),
              ],
            ));
  }
}
