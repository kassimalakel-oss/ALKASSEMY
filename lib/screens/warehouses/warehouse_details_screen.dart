// lib/screens/warehouses/warehouse_details_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../models/warehouse_model.dart';
import '../../models/product_inventory_model.dart';
import '../../services/warehouse_service.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'edit_warehouse_screen.dart';

class WarehouseDetailsScreen extends StatefulWidget {
  final WarehouseModel warehouse;
  const WarehouseDetailsScreen({super.key, required this.warehouse});

  @override
  State<WarehouseDetailsScreen> createState() => _WarehouseDetailsScreenState();
}

class _WarehouseDetailsScreenState extends State<WarehouseDetailsScreen> {
  final WarehouseService _warehouseService = WarehouseService();

  List<ProductInventoryModel> _inventory = [];
  Map<String, dynamic>? _stockSummary;
  bool _isLoadingStock = true;
  String? _stockError;

  WarehouseModel get warehouse => widget.warehouse;

  @override
  void initState() {
    super.initState();
    if (warehouse.id != null) {
      _loadStockData();
    }
  }

  Future<void> _loadStockData() async {
    setState(() {
      _isLoadingStock = true;
      _stockError = null;
    });

    try {
      final results = await Future.wait([
        _warehouseService.getWarehouseStock(warehouse.id!),
        _warehouseService.getWarehouseStockSummary(warehouse.id!),
      ]);

      if (mounted) {
        setState(() {
          _inventory = results[0] as List<ProductInventoryModel>;
          _stockSummary = results[1] as Map<String, dynamic>?;
          _isLoadingStock = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _stockError = e.toString();
          _isLoadingStock = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurfaceVariant),
          tooltip: 'back'.tr(),
          onPressed: () {
            final workspace = WorkspaceNavigationScope.maybeOf(context);
            if (workspace != null) {
              workspace.closeCurrentPage();
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: Text('${'warehouse_details'.tr()}: ${warehouse.name}'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _loadStockData,
            tooltip: 'refresh'.tr(),
          ),
          IconButton(
            icon: Icon(Icons.edit, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: () => _navigateToEdit(context),
            tooltip: 'edit_warehouse'.tr(),
          ),
        ],
      ),
      body: ResponsivePageContent(child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // بطاقة معلومات المخزن
            _buildInfoCard(context, isDark, pc),
            const SizedBox(height: 16),

            // ✅ بطاقة ملخص المخزون
            if (_stockSummary != null) ...[
              _buildStockSummaryCard(isDark, pc),
              const SizedBox(height: 16),
            ],

            // ✅ جدول المخزون
            _buildStockCard(context, isDark, pc),
            const SizedBox(height: 16),

            // بطاقة معلومات إضافية
            _buildStatusCard(context, isDark),
          ],
        ),
      )),
    );
  }

  // ============================================================
  // ✅ بطاقة ملخص المخزون
  // ============================================================
  Widget _buildStockSummaryCard(bool isDark, Color pc) {
    final summary = _stockSummary!;

    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.inventory_2,
                      color: Theme.of(context).colorScheme.onSurfaceVariant, size: 20),
                ),
                const SizedBox(width: 12),
                Text(
                  'stock_summary'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _buildStatItem('total_products'.tr(),
                    '${summary['total_products'] ?? 0}', Colors.blue, isDark),
                _buildStatItem('low_stock'.tr(), '${summary['low_stock'] ?? 0}',
                    Colors.orange, isDark),
                _buildStatItem('out_of_stock'.tr(),
                    '${summary['out_of_stock'] ?? 0}', Colors.red, isDark),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildStatItem('total_cost'.tr(),
                    _formatMoney(summary['total_cost']), Colors.grey, isDark),
                _buildStatItem(
                    'sales_value'.tr(),
                    _formatMoney(summary['total_sales_value']),
                    Colors.green,
                    isDark),
                _buildStatItem(
                    'expected_profit'.tr(),
                    _formatMoney(summary['expected_profit']),
                    Colors.purple,
                    isDark),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, String value, Color color, bool isDark) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ بطاقة المخزون
  // ============================================================
  Widget _buildStockCard(BuildContext context, bool isDark, Color pc) {
    return Card(
      elevation: isDark ? 3 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: pc.withValues(alpha: isDark ? 0.3 : 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.list_alt, color: pc, size: 20),
                ),
                const SizedBox(width: 12),
                Text(
                  '${'warehouse_stock'.tr()} (${_inventory.length})',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const Spacer(),
                if (_isLoadingStock)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_stockError != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: Text(
                    _stockError!,
                    style: const TextStyle(color: Colors.red),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else if (_inventory.isEmpty && !_isLoadingStock)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.inventory_2_outlined,
                          size: 48,
                          color: isDark ? Colors.grey[600] : Colors.grey[400]),
                      const SizedBox(height: 8),
                      Text(
                        'no_stock_data'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _inventory.length,
                itemBuilder: (context, index) {
                  final item = _inventory[index];
                  return _buildStockItem(item, isDark);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStockItem(ProductInventoryModel item, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: item.stockStatusColor.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          // أيقونة الحالة
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color:
                  item.stockStatusColor.withValues(alpha: isDark ? 0.3 : 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              item.stockStatusIcon,
              color: item.stockStatusColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          // معلومات المنتج
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.displayName,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${'code'.tr()}: ${item.productCode ?? '---'}',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
          // الكمية والقيم
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                item.formattedQuantity,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: item.stockStatusColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.formattedCostValue,
                style: TextStyle(
                  fontSize: 10,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // بطاقة معلومات المخزن (الأصلية)
  // ============================================================
  Widget _buildInfoCard(BuildContext context, bool isDark, Color pc) {
    return Card(
      elevation: isDark ? 3 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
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
                          fontSize: 28, fontWeight: FontWeight.bold, color: pc),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        warehouse.name,
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${'code'.tr()}: ${warehouse.code}',
                        style: TextStyle(
                            fontSize: 14,
                            color: isDark ? Colors.grey[400] : Colors.grey),
                      ),
                      if (warehouse.isDefault)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.green
                                  .withValues(alpha: isDark ? 0.3 : 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: Colors.green.withValues(alpha: 0.5)),
                            ),
                            child: Text(
                              'default_label'.tr(),
                              style: const TextStyle(
                                  color: Colors.green,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            Divider(
                height: 32,
                color: isDark ? Colors.grey[700] : Colors.grey[300]),
            _buildInfoRow(
                'address'.tr(), warehouse.fullAddress, Icons.location_on,
                isDark: isDark),
            _buildInfoRow('manager_name'.tr(), warehouse.manager, Icons.person,
                isDark: isDark),
            _buildInfoRow('phone'.tr(), warehouse.phone ?? 'not_specified'.tr(),
                Icons.phone,
                isDark: isDark),
            Divider(
                height: 24,
                color: isDark ? Colors.grey[700] : Colors.grey[300]),
            _buildInfoRow(
              'status'.tr(),
              warehouse.isActive ? 'active'.tr() : 'inactive'.tr(),
              warehouse.isActive ? Icons.check_circle : Icons.cancel,
              valueColor: warehouse.isActive ? Colors.green : Colors.red,
              isDark: isDark,
            ),
            _buildInfoRow('created_at'.tr(), _formatDate(warehouse.createdAt),
                Icons.calendar_today,
                isDark: isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(BuildContext context, bool isDark) {
    return Card(
      elevation: isDark ? 3 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'additional_information'.tr(),
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : ThemeHelper.primaryColor),
            ),
            const SizedBox(height: 16),
            _buildInfoRow('company'.tr(),
                warehouse.companyId, Icons.business,
                isDark: isDark),
            _buildInfoRow('warehouse_code'.tr(), warehouse.code, Icons.numbers,
                isDark: isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, IconData icon,
      {Color? valueColor, bool isDark = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon,
              size: 18, color: isDark ? Colors.grey[500] : Colors.grey[600]),
          const SizedBox(width: 10),
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[700],
                  fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 14,
                color: valueColor ?? (isDark ? Colors.white : Colors.black87),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String _formatMoney(dynamic amount) {
    if (amount == null) return '0.00';
    final value = (amount is num)
        ? amount.toDouble()
        : double.tryParse(amount.toString()) ?? 0;
    return value.toStringAsFixed(2);
  }

  void _navigateToEdit(BuildContext context) {
    final screen = EditWarehouseScreen(warehouse: warehouse);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'warehouses'.tr(), onClosed: () {
        if (mounted) _loadStockData();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) {
      if (!mounted || !context.mounted) return;
      _loadStockData();
      Navigator.pop(context, true);
    });
  }
}
