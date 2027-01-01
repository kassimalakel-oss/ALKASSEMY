// lib/screens/warehouses/warehouse_inventory_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/warehouse_service.dart';
import '../../services/pdf/warehouse_report_pdf_generator.dart';
import '../../models/product_inventory_model.dart';
import '../../models/warehouse_model.dart';
import '../../providers/settings_provider.dart';
import 'dart:typed_data';
import 'package:printing/printing.dart';
import '../../utils/theme_helper.dart';

class WarehouseInventoryScreen extends StatefulWidget {
  final String? initialWarehouseId;
  final String? initialBranchId;

  const WarehouseInventoryScreen({
    super.key,
    this.initialWarehouseId,
    this.initialBranchId,
  });

  @override
  State<WarehouseInventoryScreen> createState() =>
      _WarehouseInventoryScreenState();
}

class _WarehouseInventoryScreenState extends State<WarehouseInventoryScreen>
    with WidgetsBindingObserver {
  final WarehouseService _warehouseService = WarehouseService();
  final WarehouseReportPdfGenerator _pdfGenerator =
      WarehouseReportPdfGenerator();

  List<WarehouseModel> _warehouses = [];
  String? _selectedWarehouseId;
  String? _selectedBranchId;
  String? _companyId;

  List<ProductInventoryModel> _inventory = [];
  Map<String, dynamic>? _stockSummary;

  bool _isLoading = true;
  bool _isLoadingStock = false;
  bool _isPrinting = false;
  String? _error;

  // ✅ فلترة
  String _searchQuery = '';
  String _stockFilter = 'all'; // all, low, out
  String _sortBy = 'name'; // name, quantity, value

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadInitialData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();

      if (_companyId != null) {
        // تحميل المخازن
        if (widget.initialBranchId != null) {
          _selectedBranchId = widget.initialBranchId;
          _warehouses = await _warehouseService.getWarehousesByBranch(
            companyId: _companyId!,
            branchId: _selectedBranchId!,
          );
        } else {
          _warehouses = await _warehouseService.getWarehouses(_companyId!);
        }

        // تحديد المخزن الأولي
        if (widget.initialWarehouseId != null &&
            _warehouses.any((w) => w.id == widget.initialWarehouseId)) {
          _selectedWarehouseId = widget.initialWarehouseId;
        } else if (_warehouses.isNotEmpty) {
          _selectedWarehouseId = _warehouses.first.id;
        }

        if (_selectedWarehouseId != null) {
          await _loadStock();
        }
      }

      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadStock() async {
    if (_selectedWarehouseId == null) return;

    setState(() {
      _isLoadingStock = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        _warehouseService.getWarehouseStock(_selectedWarehouseId!),
        _warehouseService.getWarehouseStockSummary(_selectedWarehouseId!),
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
          _error = e.toString();
          _isLoadingStock = false;
        });
      }
    }
  }

  // ============================================================
  // 📊 فلترة وترتيب
  // ============================================================
  List<ProductInventoryModel> get _filteredInventory {
    var items = _inventory;

    // فلترة البحث
    if (_searchQuery.isNotEmpty) {
      items = items.where((item) {
        final name = item.displayName.toLowerCase();
        final code = (item.productCode ?? '').toLowerCase();
        final barcode = (item.productBarcode ?? '').toLowerCase();
        final query = _searchQuery.toLowerCase();
        return name.contains(query) ||
            code.contains(query) ||
            barcode.contains(query);
      }).toList();
    }

    // فلترة الحالة
    switch (_stockFilter) {
      case 'low':
        items = items.where((item) => item.isLowStock).toList();
        break;
      case 'out':
        items = items.where((item) => item.isOutOfStock).toList();
        break;
    }

    // ترتيب
    switch (_sortBy) {
      case 'name':
        items.sort((a, b) => a.displayName.compareTo(b.displayName));
        break;
      case 'quantity':
        items.sort((a, b) => b.quantity.compareTo(a.quantity));
        break;
      case 'value':
        items.sort((a, b) => b.costValue.compareTo(a.costValue));
        break;
    }

    return items;
  }

  // ============================================================
  // 🖨️ طباعة
  // ============================================================
  Future<void> _printInventory() async {
    if (_inventory.isEmpty || _selectedWarehouseId == null) return;

    setState(() => _isPrinting = true);

    try {
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      final authService = Provider.of<AuthService>(context, listen: false);

      _pdfGenerator.initContext(
        userId: authService.currentUser?.id,
        companyId: _companyId,
        branchId: authService.currentBranchId,
      );

      final selectedWarehouse = _warehouses.firstWhere(
        (w) => w.id == _selectedWarehouseId,
        orElse: () => _warehouses.first,
      );

      final warehouseData = _filteredInventory
          .map((item) => {
                'product_name': item.displayName,
                'product_code': item.productCode,
                'product_unit': item.productUnit,
                'warehouse_name': selectedWarehouse.name,
                'quantity': item.quantity,
                'purchase_price': item.productPurchasePrice,
                'total_cost': item.costValue,
                'total_sales_value': item.salesValue,
                'expected_profit': item.expectedProfit,
                'stock_status': item.stockStatus,
              })
          .toList();

      final summary = {
        'total_products': _filteredInventory.length,
        'low_stock': _filteredInventory.where((i) => i.isLowStock).length,
        'out_of_stock': _filteredInventory.where((i) => i.isOutOfStock).length,
        'total_cost':
            _filteredInventory.fold(0.0, (sum, i) => sum + i.costValue),
        'total_sales_value':
            _filteredInventory.fold(0.0, (sum, i) => sum + i.salesValue),
        'total_expected_profit':
            _filteredInventory.fold(0.0, (sum, i) => sum + i.expectedProfit),
      };

      final pdfBytes = await _pdfGenerator.generateWarehouseInventoryReport(
        warehouseData: warehouseData,
        summary: summary,
        settingsProvider: settings,
        warehouseName: selectedWarehouse.name,
        groupProducts: false, // لا تجمع لأننا في مخزن واحد
      );

      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => _PrintPreviewScreen(
            pdfBytes: pdfBytes,
            fileName:
                '${'inventory_report'.tr()}_${selectedWarehouse.name}.pdf',
            onPrint: () async {
              await Printing.layoutPdf(
                onLayout: (format) async => pdfBytes,
              );
            },
            onShare: () async {
              await Printing.sharePdf(
                bytes: pdfBytes,
                filename:
                    '${'inventory_report'.tr()}_${selectedWarehouse.name}.pdf',
              );
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('${'error'.tr()}: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('warehouse_inventory'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          if (_inventory.isNotEmpty)
            PopupMenuButton<String>(
              icon: _isPrinting
                  ? SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    )
                  : Icon(Icons.print, color: Theme.of(context).colorScheme.onSurfaceVariant),
              tooltip: 'print'.tr(),
              onSelected: (value) {
                if (value == 'print') _printInventory();
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'print',
                  child: ListTile(
                    leading: const Icon(Icons.print),
                    title: Text('print_inventory'.tr()),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _loadStock,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null && _warehouses.isEmpty
              ? _buildErrorWidget(pc)
              : Column(
                  children: [
                    // ✅ محدد المخزن
                    _buildWarehouseSelector(isDark, pc),
                    // ✅ شريط الفلترة
                    _buildFilterBar(isDark, pc),
                    // ✅ بطاقة الملخص
                    if (_stockSummary != null)
                      _buildSummaryBar(isDark, settings),
                    // ✅ قائمة المخزون
                    Expanded(
                      child: _isLoadingStock
                          ? Center(child: CircularProgressIndicator(color: pc))
                          : _filteredInventory.isEmpty
                              ? _buildEmptyWidget(isDark)
                              : _buildInventoryList(isDark, settings),
                    ),
                  ],
                ),
    );
  }

  Widget _buildWarehouseSelector(bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.all(12),
      color: Theme.of(context).colorScheme.surface,
      child: Row(
        children: [
          Icon(Icons.warehouse, color: pc, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _selectedWarehouseId,
              decoration: InputDecoration(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                filled: true,
                fillColor:
                    isDark ? const Color(0xFF2C2C2C) : Colors.grey.shade50,
                isDense: true,
              ),
              style: TextStyle(
                  fontSize: 13, color: isDark ? Colors.white : Colors.black87),
              dropdownColor: Theme.of(context).colorScheme.surface,
              items: _warehouses
                  .map((w) => DropdownMenuItem(
                        value: w.id,
                        child: Text(
                          '${w.name}${w.isDefault ? ' (${'default_label'.tr()})' : ''}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ))
                  .toList(),
              onChanged: (value) {
                setState(() => _selectedWarehouseId = value);
                _loadStock();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Column(
        children: [
          // بحث
          TextField(
            style: TextStyle(
                fontSize: 13, color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              hintText: 'search_products'.tr(),
              hintStyle: TextStyle(fontSize: 12, color: Colors.grey[500]),
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 16),
                      onPressed: () => setState(() => _searchQuery = ''),
                    )
                  : null,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              isDense: true,
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
          const SizedBox(height: 8),
          // أزرار الفلترة
          Row(
            children: [
              _buildFilterChip('all'.tr(), 'all', isDark),
              const SizedBox(width: 6),
              _buildFilterChip('low_stock'.tr(), 'low', isDark),
              const SizedBox(width: 6),
              _buildFilterChip('out_of_stock'.tr(), 'out', isDark),
              const Spacer(),
              // ترتيب
              PopupMenuButton<String>(
                onSelected: (v) => setState(() => _sortBy = v),
                icon: Icon(Icons.sort,
                    size: 18,
                    color: isDark ? Colors.grey[400] : Colors.grey[700]),
                tooltip: 'sort_by'.tr(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                      value: 'name',
                      child: Text('sort_by_name'.tr(),
                          style: const TextStyle(fontSize: 12))),
                  PopupMenuItem(
                      value: 'quantity',
                      child: Text('sort_by_quantity'.tr(),
                          style: const TextStyle(fontSize: 12))),
                  PopupMenuItem(
                      value: 'value',
                      child: Text('sort_by_value'.tr(),
                          style: const TextStyle(fontSize: 12))),
                ],
              ),
              Text(
                '${_filteredInventory.length} ${'products'.tr()}',
                style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.grey[400] : Colors.grey[600]),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value, bool isDark) {
    final isSelected = _stockFilter == value;
    return GestureDetector(
      onTap: () => setState(() => _stockFilter = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? ThemeHelper.primaryColor.withValues(alpha: isDark ? 0.3 : 0.15)
              : (isDark ? Colors.grey[800] : Colors.grey.shade200),
          borderRadius: BorderRadius.circular(16),
          border: isSelected
              ? Border.all(color: ThemeHelper.primaryColor, width: 1)
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected
                ? ThemeHelper.primaryColor
                : (isDark ? Colors.grey[400] : Colors.grey[700]),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryBar(bool isDark, SettingsProvider settings) {
    final summary = _stockSummary!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildMiniStat(
              'total'.tr(), '${summary['total_products'] ?? 0}', isDark),
          _buildMiniStat(
              'cost'.tr(), settings.formatMoney(summary['total_cost']), isDark),
          _buildMiniStat('value'.tr(),
              settings.formatMoney(summary['total_sales_value']), isDark),
          _buildMiniStat('profit'.tr(),
              settings.formatMoney(summary['expected_profit']), isDark),
        ],
      ),
    );
  }

  Widget _buildMiniStat(String label, String value, bool isDark) {
    return Column(
      children: [
        Text(value,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87)),
        Text(label,
            style: TextStyle(
                fontSize: 9,
                color: isDark ? Colors.grey[400] : Colors.grey[600])),
      ],
    );
  }

  Widget _buildInventoryList(bool isDark, SettingsProvider settings) {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _filteredInventory.length,
      itemBuilder: (context, index) {
        final item = _filteredInventory[index];
        return _buildInventoryCard(item, isDark, settings);
      },
    );
  }

  Widget _buildInventoryCard(
      ProductInventoryModel item, bool isDark, SettingsProvider settings) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: isDark ? 2 : 1,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        leading: Container(
          width: 4,
          height: 40,
          decoration: BoxDecoration(
            color: item.stockStatusColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        title: Text(
          item.displayName,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        subtitle: Text(
          '${item.productCode ?? '---'} | ${item.productUnit ?? ''}',
          style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.grey[400] : Colors.grey[600]),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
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
                Text(
                  item.stockStatus,
                  style: TextStyle(fontSize: 9, color: item.stockStatusColor),
                ),
              ],
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more,
                size: 18, color: isDark ? Colors.grey[400] : Colors.grey[600]),
          ],
        ),
        children: [
          Divider(color: Theme.of(context).colorScheme.outlineVariant),
          _buildDetailRow(
              'purchase_price'.tr(), item.formattedPurchasePrice, isDark),
          _buildDetailRow(
              'selling_price'.tr(), item.formattedSellingPrice, isDark),
          _buildDetailRow('cost_value'.tr(), item.formattedCostValue, isDark),
          _buildDetailRow('sales_value'.tr(), item.formattedSalesValue, isDark),
          _buildDetailRow(
              'expected_profit'.tr(), item.formattedExpectedProfit, isDark,
              valueColor: item.expectedProfit >= 0 ? Colors.green : Colors.red),
          if (item.productBarcode != null)
            _buildDetailRow('barcode'.tr(), item.productBarcode!, isDark),
          _buildDetailRow(
              'last_updated'.tr(), item.formattedLastUpdated, isDark),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, bool isDark,
      {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey[400] : Colors.grey[600])),
          Text(value,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color:
                      valueColor ?? (isDark ? Colors.white : Colors.black87))),
        ],
      ),
    );
  }

  Widget _buildEmptyWidget(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_outlined,
                size: 64, color: isDark ? Colors.grey[600] : Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              _searchQuery.isNotEmpty || _stockFilter != 'all'
                  ? 'no_results_found'.tr()
                  : 'no_stock_data'.tr(),
              style: TextStyle(
                  fontSize: 16,
                  color: isDark ? Colors.white70 : Colors.black54),
            ),
          ],
        ),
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
              onPressed: _loadInitialData,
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
}

// ✅ شاشة معاينة الطباعة
class _PrintPreviewScreen extends StatelessWidget {
  final Uint8List pdfBytes;
  final String fileName;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  const _PrintPreviewScreen({
    required this.pdfBytes,
    required this.fileName,
    required this.onPrint,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      appBar: AppBar(
        title: Text('print_preview'.tr()),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        actions: [
          IconButton(
              icon: const Icon(Icons.share),
              onPressed: onShare,
              tooltip: 'share_pdf'.tr()),
          IconButton(
              icon: const Icon(Icons.print),
              onPressed: onPrint,
              tooltip: 'print'.tr()),
        ],
      ),
      body: PdfPreview(
        build: (format) => pdfBytes,
        pdfFileName: fileName,
        canChangeOrientation: true,
        canChangePageFormat: true,
        canDebug: false,
        scrollViewDecoration:
            BoxDecoration(color: isDark ? Colors.grey[900] : Colors.grey[300]),
      ),
    );
  }
}
