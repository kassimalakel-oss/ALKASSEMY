// lib/screens/warehouses/warehouses_list_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../services/warehouse_service.dart';
import '../../models/warehouse_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'add_warehouse_screen.dart';
import 'edit_warehouse_screen.dart';
import 'warehouse_details_screen.dart';
import '../notifications/notifications_screen.dart';

class WarehousesListScreen extends StatefulWidget {
  const WarehousesListScreen({super.key});

  @override
  State<WarehousesListScreen> createState() => _WarehousesListScreenState();
}

class _WarehousesListScreenState extends State<WarehousesListScreen>
    with WidgetsBindingObserver {
  List<WarehouseModel> _warehouses = [];
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';

  final WarehouseService _warehouseService = WarehouseService();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);    _loadWarehouses();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) setState(() {});
  }

  // دوال مساعدة للترجمة
  String _getStatusText(bool isActive) {
    return isActive ? 'active'.tr() : 'inactive'.tr();
  }

  Future<void> _loadWarehouses() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final warehouses = await _warehouseService.getWarehouses(companyId);
        if (mounted) {
          setState(() {
            _warehouses = warehouses;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _refreshData() async {
    await _loadWarehouses();
  }

  List<WarehouseModel> get _filteredWarehouses {
    if (_searchQuery.isEmpty) return _warehouses;
    return _warehouses.where((warehouse) {
      return warehouse.name
              .toLowerCase()
              .contains(_searchQuery.toLowerCase()) ||
          warehouse.code.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();
  }

  void _navigateToAddWarehouse() {
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(const AddWarehouseScreen(), 'warehouses'.tr(), onClosed: () {
        if (mounted) _loadWarehouses();
      });
      return;
    }
    Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AddWarehouseScreen()))
        .then((_) => _loadWarehouses());
  }

  void _navigateToEditWarehouse(WarehouseModel warehouse) {
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    final screen = EditWarehouseScreen(warehouse: warehouse);
    if (workspace != null) {
      workspace.openPage(screen, 'warehouses'.tr(), onClosed: () {
        if (mounted) _loadWarehouses();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadWarehouses());
  }

  void _navigateToWarehouseDetails(WarehouseModel warehouse) {
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    final screen = WarehouseDetailsScreen(warehouse: warehouse);
    if (workspace != null) {
      workspace.openPage(screen, 'warehouses'.tr(), onClosed: () {
        if (mounted) _loadWarehouses();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    final inWorkspace = WorkspaceNavigationScope.maybeOf(context) != null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: !inWorkspace ? AppBar(
        title: Text('warehouses'.tr()),
        centerTitle: false,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          Consumer<NotificationService>(
            builder: (context, notificationService, _) {
              return Stack(
                children: [
                  IconButton(
                    icon: Icon(
                      notificationService.unreadCount > 0
                          ? Icons.notifications_active
                          : Icons.notifications_outlined,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const NotificationsScreen()))
                          .then((_) => notificationService.getUnreadCount());
                    },
                    tooltip: notificationService.unreadCount > 0
                        ? '${'you_have'.tr()} ${notificationService.unreadCount} ${'notifications'.tr()}'
                        : 'notifications'.tr(),
                  ),
                  if (notificationService.unreadCount > 0)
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
                          notificationService.unreadCount > 99
                              ? '99+'
                              : notificationService.unreadCount.toString(),
                          style: const TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontSize: 10,
                              fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          IconButton(
              icon: const Icon(Icons.add, color: Colors.white),
              onPressed: _navigateToAddWarehouse,
              tooltip: 'add_warehouse'.tr()),
          IconButton(
              icon: const Icon(Icons.search, color: Colors.white),
              onPressed: () => _showSearchDialog(isDark, pc),
              tooltip: 'search'.tr()),
          IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: _refreshData,
              tooltip: 'refresh'.tr()),
        ],
      ) : null,
      body: ResponsivePageContent(
        child: Column(
          children: [
            if (inWorkspace)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'warehouses'.tr(),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => _showSearchDialog(isDark, pc),
                      tooltip: 'search'.tr(),
                      icon: const Icon(Icons.search),
                    ),
                    IconButton(
                      onPressed: _refreshData,
                      tooltip: 'refresh'.tr(),
                      icon: const Icon(Icons.refresh),
                    ),
                    FilledButton.icon(
                      onPressed: _navigateToAddWarehouse,
                      icon: const Icon(Icons.add, size: 18),
                      label: Text('add_warehouse'.tr()),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _isLoading
                  ? Center(child: CircularProgressIndicator(color: pc))
                  : _error != null
                      ? _buildErrorWidget(pc)
                      : _warehouses.isEmpty
                          ? _buildEmptyWidget(pc, isDark)
                          : _filteredWarehouses.isEmpty
                              ? _buildNoResultsWidget(isDark)
                              : RefreshIndicator(
                              onRefresh: _refreshData,
                              color: pc,
                              backgroundColor:
                                  isDark ? ThemeHelper.darkCard : Colors.white,
                              child: _buildWarehousesList(isDark, pc),
                            ),
            ),
          ],
        ),
      ),
      floatingActionButton: inWorkspace
          ? null
          : FloatingActionButton(
              onPressed: _navigateToAddWarehouse,
              backgroundColor: pc,
              tooltip: 'add_warehouse'.tr(),
              child: const Icon(Icons.add, color: Colors.white),
            ),
    );
  }

  Widget _buildErrorWidget(Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(_error!,
                style: const TextStyle(color: Colors.red),
                textAlign: TextAlign.center),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadWarehouses,
              icon: const Icon(Icons.refresh),
              label: Text('retry'.tr()),
              style: ElevatedButton.styleFrom(
                  backgroundColor: pc, foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyWidget(Color pc, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.warehouse,
                size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
            const SizedBox(height: 16),
            Text('no_warehouses'.tr(),
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white70 : Colors.black54)),
            const SizedBox(height: 8),
            Text('add_warehouse_hint'.tr(),
                style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.grey[500] : Colors.grey[600])),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _navigateToAddWarehouse,
              icon: const Icon(Icons.add),
              label: Text('add_warehouse'.tr()),
              style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoResultsWidget(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'no_results_found'.tr(),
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

  Widget _buildWarehousesList(bool isDark, Color pc) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      itemCount: _filteredWarehouses.length,
      itemBuilder: (context, index) {
        final warehouse = _filteredWarehouses[index];
        final isActive = warehouse.isActive;
        final isDefault = warehouse.isDefault;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: isDark ? 2 : 2,
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: InkWell(
            onTap: () => _navigateToWarehouseDetails(warehouse),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: pc.withValues(alpha: isDark ? 0.3 : 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        warehouse.name.isNotEmpty
                            ? warehouse.name[0].toUpperCase()
                            : 'W',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: pc),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                warehouse.name,
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color:
                                        isDark ? Colors.white : Colors.black87),
                              ),
                            ),
                            if (isDefault) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.green
                                      .withValues(alpha: isDark ? 0.3 : 0.1),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text('default_label'.tr(),
                                    style: const TextStyle(
                                        fontSize: 10, color: Colors.green)),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('${'code'.tr()}: ${warehouse.code}',
                            style: TextStyle(
                                fontSize: 12,
                                color:
                                    isDark ? Colors.grey[400] : Colors.grey)),
                        if (warehouse.managerName != null &&
                            warehouse.managerName!.isNotEmpty)
                          Text('${'manager'.tr()}: ${warehouse.managerName}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color:
                                      isDark ? Colors.grey[400] : Colors.grey)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: (isActive ? Colors.green : Colors.red)
                              .withValues(alpha: isDark ? 0.3 : 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _getStatusText(isActive),
                          style: TextStyle(
                              fontSize: 12,
                              color: isActive ? Colors.green : Colors.red),
                        ),
                      ),
                      const SizedBox(height: 8),
                      IconButton(
                        icon: const Icon(Icons.edit,
                            size: 20, color: Colors.blue),
                        onPressed: () => _navigateToEditWarehouse(warehouse),
                        tooltip: 'edit'.tr(),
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

  void _showSearchDialog(bool isDark, Color pc) {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
          title: Row(
            children: [
              Icon(Icons.search, color: pc),
              const SizedBox(width: 8),
              Text('search_warehouse'.tr(),
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87)),
            ],
          ),
          content: TextField(
            autofocus: true,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              hintText: 'search_by_name_code'.tr(),
              hintStyle:
                  TextStyle(color: isDark ? Colors.grey[500] : Colors.grey),
              prefixIcon: Icon(Icons.search,
                  color: isDark ? Colors.grey[400] : Colors.grey[600]),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                      color: isDark ? Colors.grey[700]! : Colors.grey[300]!)),
              filled: true,
              fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
            ),
            onChanged: (value) {
              setState(() => _searchQuery = value);
              setDialogState(() {});
            },
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                setState(() => _searchQuery = '');
                Navigator.pop(context);
              },
              icon: const Icon(Icons.clear, size: 18),
              label: Text('clear'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54)),
            ),
            TextButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close, size: 18),
              label: Text('close'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54)),
            ),
          ],
        ),
      ),
    );
  }
}
