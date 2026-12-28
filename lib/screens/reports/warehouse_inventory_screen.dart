import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/warehouse_provider.dart';
import '../../providers/inventory_report_provider.dart';
import '../../services/auth_service.dart';
import '../../services/warehouse_report_service.dart';
import '../../services/warehouse_service.dart';
import '../../services/pdf/warehouse_report_exporter.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/currency_selector.dart';

import 'package:material_ui/material_ui.dart' as flutter;

class WarehouseInventoryScreen extends StatefulWidget {
  const WarehouseInventoryScreen({super.key});

  @override
  State<WarehouseInventoryScreen> createState() =>
      _WarehouseInventoryScreenState();
}

class _WarehouseInventoryScreenState extends State<WarehouseInventoryScreen>
    with WidgetsBindingObserver {
  final WarehouseReportService _reportService = WarehouseReportService();
  final WarehouseService _warehouseService = WarehouseService();

  List<Map<String, dynamic>> _warehouseData = [];
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _warehouses = [];
  String? _selectedWarehouseId;
  bool _isLoading = true;
  bool _isPrinting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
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

  // ✅ تطبيق نظام شاشة المبيعات (التخطي الفوري إذا توفرت البيانات)
  Future<void> _loadData({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = context.read<AuthService>();
      final companyId = await authService.getCurrentCompanyId();

      if (!mounted) return;

      if (companyId != null) {
        final displayCurrency =
            context.read<SettingsProvider>().displayCurrencyCode;
        final warehouseProvider = context.read<WarehouseProvider>();
        final inventoryProvider = context.read<InventoryReportProvider>();

        // ✅ 1. تحميل المخازن فقط إذا لم تكن موجودة أو طلبنا التحديث
        if (forceRefresh || !warehouseProvider.hasWarehouses) {
          await warehouseProvider.loadWarehouses(
            companyId: companyId,
            forceRefresh: true,
          );
        }
        if (!mounted) return;

        // Always reload the report when this screen is entered.
        // The provider cache is shared across companies and survives settings
        // transactions; reusing it here can hide newly posted stock balances.
        await inventoryProvider.loadInventoryReport(
          companyId: companyId,
          warehouseId: _selectedWarehouseId,
          targetCurrencyCode: displayCurrency,
          forceRefresh: true,
        );
        if (!mounted) return;

        // ✅ 3. جلب البيانات من الذاكرة ومعالجتها فورا (بدون أي تأخير)
        final warehouses = warehouseProvider.warehouses;
        final reportData = inventoryProvider.inventoryReport;

        setState(() {
          _warehouses = warehouses
              .map((w) => {'id': w.id, 'name': w.name, 'code': w.code})
              .toList();

          if (reportData != null && reportData['items'] != null) {
            _warehouseData =
                List<Map<String, dynamic>>.from(reportData['items']);
            _summary = reportData['summary'] ?? {};
          }
          _isLoading = false; // سينفذ فوراً في نفس اللحظة إذا لم يكن هناك await
        });
      }
    } catch (e) {
      debugPrint('❌ Provider method failed, trying direct method: $e');
      if (mounted) await _loadDataDirectFallback();
    }
  }

  Future<void> _refreshData() async {
    await _loadData(forceRefresh: true);
  }

  Future<void> _loadDataDirectFallback() async {
    try {
      final authService = context.read<AuthService>();
      final companyId = await authService.getCurrentCompanyId();
      if (companyId == null || !mounted) return;

      final displayCurrency =
          context.read<SettingsProvider>().displayCurrencyCode;
      final warehouses = await _warehouseService.getWarehouses(companyId);
      final valuation = await _reportService.getWarehouseStockValuation(
        companyId: companyId,
        warehouseId: _selectedWarehouseId,
        targetCurrency: displayCurrency,
      );

      if (mounted) {
        setState(() {
          _warehouses = warehouses
              .map((w) => {'id': w.id, 'name': w.name, 'code': w.code})
              .toList();
          _warehouseData =
              (valuation['items'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _summary = (valuation['summary'] as Map<String, dynamic>?) ?? {};
          _isLoading = false;
          _error = null;
        });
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

  Future<void> _printReport() async {
    setState(() => _isPrinting = true);
    try {
      final authService = context.read<AuthService>();
      final companyId = await authService.getCurrentCompanyId();

      if (!mounted) return;

      await WarehouseReportExporter.exportInventoryReport(
        context: context,
        warehouseData: _warehouseData,
        summary: _summary,
        warehouseName: _selectedWarehouseId != null
            ? _warehouses
                .firstWhere((w) => w['id'] == _selectedWarehouseId)['name']
            : null,
        userId: authService.currentUser?.id,
        companyId: companyId,
        currencyCode: context.read<SettingsProvider>().displayCurrencyCode,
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

  String _getStockStatusText(String status) {
    switch (status) {
      case 'نفذ':
        return 'out_of_stock'.tr();
      case 'منخفض':
        return 'low_stock'.tr();
      default:
        return 'in_stock'.tr();
    }
  }

  Color _getStockStatusColor(String status) {
    switch (status) {
      case 'نفذ':
        return Colors.red;
      case 'منخفض':
        return Colors.orange;
      default:
        return Colors.green;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final pc = ThemeHelper.primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final inventoryProvider = context.watch<InventoryReportProvider>();
    final warehouseProvider = context.watch<WarehouseProvider>();

    final isArabic = context.locale.languageCode == 'ar';
    final textDirection =
        isArabic ? flutter.TextDirection.rtl : flutter.TextDirection.ltr;

    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('warehouse_inventory_report'.tr()),
          centerTitle: true,
          backgroundColor: pc,
          foregroundColor: Colors.white,
          actions: [
            const CurrencySelector(),
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.displayCurrencyCode} (${settings.currencySymbol})',
                style: const TextStyle(fontSize: 11, color: Colors.white),
              ),
            ),
            if (_warehouseData.isNotEmpty) ...[
              IconButton(
                icon: _isPrinting
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.share, color: Colors.white),
                onPressed: _isPrinting ? null : _printReport,
                tooltip: 'share'.tr(),
              ),
              IconButton(
                icon: _isPrinting
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.print, color: Colors.white),
                onPressed: _isPrinting ? null : _printReport,
                tooltip: 'print'.tr(),
              ),
            ],
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: _refreshData,
              tooltip: 'refresh'.tr(),
            ),
          ],
        ),
        // ✅ استخدام نفس طريقة شاشة المبيعات تماماً في عرض التحميل
        body: _isLoading ||
                inventoryProvider.isLoadingInventory ||
                warehouseProvider.isLoadingWarehouses
            ? Center(child: CircularProgressIndicator(color: pc))
            : _error != null
                ? _buildErrorWidget(pc, isDark)
                : RefreshIndicator(
                    onRefresh: _refreshData,
                    color: pc,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: Column(
                        children: [
                          _buildSummaryCards(settings, pc, isDark),
                          const SizedBox(height: 8),
                          _buildWarehouseFilter(isDark),
                          const SizedBox(height: 8),
                          _warehouseData.isEmpty
                              ? _buildEmptyState(isDark)
                              : _buildInventoryTable(settings, isDark),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }

  Widget _buildErrorWidget(Color pc, bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(_error ?? 'Error', style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _refreshData,
            style: ElevatedButton.styleFrom(backgroundColor: pc),
            child: Text('retry'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCards(SettingsProvider settings, Color pc, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          _summaryCard(
              'products_count'.tr(),
              '${_summary['total_products'] ?? 0}',
              Icons.inventory_2,
              Colors.blue,
              isDark),
          _summaryCard('low_stock'.tr(), '${_summary['low_stock'] ?? 0}',
              Icons.warning_amber, Colors.orange, isDark),
          _summaryCard('out_of_stock'.tr(), '${_summary['out_of_stock'] ?? 0}',
              Icons.error_outline, Colors.red, isDark),
          _summaryCard(
              'total_cost'.tr(),
              settings.formatMoney(
                  (_summary['total_cost'] as num?)?.toDouble() ?? 0),
              Icons.monetization_on,
              Colors.green,
              isDark),
          _summaryCard(
              'unvalued_stock_positions'.tr(),
              '${_summary['unvalued_stock_positions'] ?? 0}',
              Icons.help_outline,
              Colors.deepOrange,
              isDark),
          _summaryCard(
              'expected_profit'.tr(),
              settings.formatMoney(
                  (_summary['total_expected_profit'] as num?)?.toDouble() ?? 0),
              Icons.trending_up,
              Colors.purple,
              isDark),
        ],
      ),
    );
  }

  Widget _summaryCard(
      String title, String value, IconData icon, Color color, bool isDark) {
    return Container(
      width: 155,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.3 : 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(height: 8),
          Text(value,
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold, color: color),
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(title,
              style: TextStyle(
                  fontSize: 10, color: color.withValues(alpha: isDark ? 0.8 : 0.7))),
        ],
      ),
    );
  }

  Widget _buildWarehouseFilter(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        elevation: 1,
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: DropdownButtonFormField<String>(
            initialValue: _selectedWarehouseId,
            decoration: InputDecoration(
              labelText: 'warehouse'.tr(),
              prefixIcon: const Icon(Icons.warehouse),
              border: InputBorder.none,
              labelStyle: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600]),
            ),
            dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            items: [
              DropdownMenuItem(
                  value: null, child: Text('all_warehouses'.tr())),
              ..._warehouses.map((w) => DropdownMenuItem(
                  value: w['id'] as String?, child: Text(w['name'] ?? ''))),
            ],
            onChanged: (v) {
              setState(() => _selectedWarehouseId = v);
              _loadData(forceRefresh: true);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inventory_2,
              size: 64, color: isDark ? Colors.grey[600] : Colors.grey[400]),
          const SizedBox(height: 16),
          Text('no_data_available'.tr(),
              style: TextStyle(
                  fontSize: 16,
                  color: isDark ? Colors.grey[500] : Colors.grey[600])),
        ],
      ),
    );
  }

  Widget _buildInventoryTable(SettingsProvider settings, bool isDark) {
    final columns = [
      DataColumn(label: Text('product'.tr())),
      DataColumn(label: Text('warehouse'.tr())),
      DataColumn(label: Text('quantity'.tr()), numeric: true),
      DataColumn(label: Text('cost_price'.tr()), numeric: true),
      DataColumn(label: Text('value'.tr()), numeric: true),
      DataColumn(label: Text('status'.tr())),
    ];

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      elevation: 2,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 20,
            headingRowColor: WidgetStateProperty.all(
                isDark ? Colors.grey[800] : Colors.grey[50]),
            headingTextStyle: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: isDark ? Colors.white : const Color(0xFF1A237E)),
            dataTextStyle: TextStyle(
                fontSize: 12, color: isDark ? Colors.white70 : Colors.black87),
            columns: columns,
            rows: _warehouseData.map((item) {
              final status = item['stock_status'] ?? '';
              final statusText = _getStockStatusText(status);
              final statusColor = _getStockStatusColor(status);
              final quantity = (item['quantity'] as num?)?.toDouble() ?? 0;
              final quantityFormatted = quantity.toStringAsFixed(2);
              final unit = item['product_unit'] ?? '';
              final quantityDisplay = unit.isNotEmpty
                  ? '$quantityFormatted $unit'
                  : quantityFormatted;

              return DataRow(
                cells: [
                  DataCell(Text(item['product_name'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w500))),
                  DataCell(Text(item['warehouse_name'] ?? '')),
                  DataCell(Text(quantityDisplay, textAlign: TextAlign.end)),
                  DataCell(Text(
                      item['cost_reliable'] == true
                          ? settings.formatMoney(
                              (item['purchase_price'] as num).toDouble())
                          : '—',
                      textAlign: TextAlign.end)),
                  DataCell(Text(
                      item['cost_reliable'] == true
                          ? settings.formatMoney(
                              (item['total_cost'] as num).toDouble())
                          : '—',
                      textAlign: TextAlign.end)),
                  DataCell(
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: isDark ? 0.2 : 0.1),
                          borderRadius: BorderRadius.circular(8)),
                      child: Text(statusText,
                          style: TextStyle(
                              color: statusColor,
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}
