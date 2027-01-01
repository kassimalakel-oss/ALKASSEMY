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
import 'package:material_ui/material_ui.dart' as flutter;

class WarehouseValuationScreen extends StatefulWidget {
  const WarehouseValuationScreen({super.key});

  @override
  State<WarehouseValuationScreen> createState() =>
      _WarehouseValuationScreenState();
}

class _WarehouseValuationScreenState extends State<WarehouseValuationScreen>
    with WidgetsBindingObserver {
  final WarehouseReportService _reportService = WarehouseReportService();
  final WarehouseService _warehouseService = WarehouseService();

  Map<String, dynamic>? _valuation;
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

  // ✅ تطبيق نظام شاشة المبيعات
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

        // ✅ تخطي التحميل إذا كانت المخازن موجودة
        if (forceRefresh || !warehouseProvider.hasWarehouses) {
          await warehouseProvider.loadWarehouses(
            companyId: companyId,
            forceRefresh: true,
          );
        }
        if (!mounted) return;

        // ✅ تخطي التحميل إذا كان التقرير موجوداً في الذاكرة
        if (forceRefresh || inventoryProvider.valuationReport == null) {
          await inventoryProvider.loadValuationReport(
            companyId: companyId,
            warehouseId: _selectedWarehouseId,
            targetCurrencyCode: displayCurrency,
            forceRefresh: true,
          );
        }
        if (!mounted) return;

        // ✅ القراءة الفورية المباشرة
        final warehouses = warehouseProvider.warehouses;
        final valuationData = inventoryProvider.valuationReport;

        setState(() {
          _warehouses = warehouses
              .map((w) => {'id': w.id, 'name': w.name, 'code': w.code})
              .toList();

          if (valuationData != null) {
            _valuation = {
              'summary': valuationData['valuation'] ?? {},
              'items': valuationData['items'] ?? [],
            };
          }
          _isLoading = false; // تحديث الواجهة فوراً
        });
      }
    } catch (e) {
      debugPrint('❌ Provider method failed, trying direct: $e');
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
          _valuation = valuation;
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
    if (_valuation == null) return;
    setState(() => _isPrinting = true);

    try {
      final authService = context.read<AuthService>();
      final companyId = await authService.getCurrentCompanyId();

      if (!mounted) return;

      await WarehouseReportExporter.exportValuationReport(
        context: context,
        valuation: _valuation!,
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

  String _formatProfit(double profit) {
    if (profit >= 0) {
      return '+${profit.toStringAsFixed(2)}';
    }
    return profit.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final pc = ThemeHelper.primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final warehouseProvider = context.watch<WarehouseProvider>();
    final inventoryProvider = context.watch<InventoryReportProvider>();

    final isArabic = context.locale.languageCode == 'ar';
    final textDirection =
        isArabic ? flutter.TextDirection.rtl : flutter.TextDirection.ltr;

    final summary = _valuation?['summary'] as Map<String, dynamic>? ?? {};
    final items =
        (_valuation?['items'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('warehouse_valuation'.tr()),
          centerTitle: true,
          backgroundColor: pc,
          foregroundColor: Colors.white,
          actions: [
            if (settings.currencyCode.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(right: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${settings.currencyCode} (${settings.currencySymbol})',
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
            if (_valuation != null) ...[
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
        // ✅ استخدام نفس طريقة شاشة المبيعات
        body: _isLoading ||
                inventoryProvider.isLoadingValuation ||
                warehouseProvider.isLoadingWarehouses
            ? Center(child: CircularProgressIndicator(color: pc))
            : _error != null || inventoryProvider.valuationError != null
                ? _buildErrorWidget(pc, isDark)
                : RefreshIndicator(
                    onRefresh: _refreshData,
                    color: pc,
                    backgroundColor:
                        Theme.of(context).colorScheme.surfaceContainerLow,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: Column(
                        children: [
                          _buildWarehouseFilter(isDark),
                          _buildSummaryCards(settings, summary, isDark),
                          const SizedBox(height: 16),
                          items.isEmpty
                              ? _buildEmptyState(isDark)
                              : _buildValuationTable(settings, items, isDark),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }

  Widget _buildErrorWidget(Color pc, bool isDark) {
    final errorMsg =
        _error ?? context.read<InventoryReportProvider>().valuationError;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(errorMsg ?? 'unknown_error'.tr(),
              style: const TextStyle(color: Colors.red)),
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

  Widget _buildWarehouseFilter(bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Card(
        elevation: 1,
        color: Theme.of(context).colorScheme.surfaceContainerLow,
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
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            dropdownColor: Theme.of(context).colorScheme.surfaceContainerLow,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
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

  Widget _buildSummaryCards(
      SettingsProvider settings, Map<String, dynamic> summary, bool isDark) {
    final totalCost = (summary['total_cost'] as num?)?.toDouble() ?? 0;
    final totalSalesValue =
        (summary['total_sales_value'] as num?)?.toDouble() ?? 0;
    final totalExpectedProfit =
        (summary['total_expected_profit'] as num?)?.toDouble() ?? 0;
    final profitMargin = (summary['profit_margin'] as num?)?.toDouble() ?? 0;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                  child: _buildBigCard(
                      'total_cost'.tr(),
                      settings.formatMoney(totalCost),
                      Icons.monetization_on,
                      Colors.orange,
                      isDark)),
              const SizedBox(width: 8),
              Expanded(
                  child: _buildBigCard(
                      'sales_value'.tr(),
                      settings.formatMoney(totalSalesValue),
                      Icons.trending_up,
                      Colors.blue,
                      isDark)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                  child: _buildBigCard(
                      'expected_profit'.tr(),
                      settings.formatMoney(totalExpectedProfit),
                      Icons.star,
                      Colors.green,
                      isDark)),
              const SizedBox(width: 8),
              Expanded(
                  child: _buildBigCard(
                      'profit_margin'.tr(),
                      '${profitMargin.toStringAsFixed(1)}%',
                      Icons.pie_chart,
                      Colors.purple,
                      isDark)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: _buildBigCard(
                  'unvalued_stock_positions'.tr(),
                  '${summary['unvalued_stock_positions'] ?? 0}',
                  Icons.help_outline,
                  Colors.deepOrange,
                  isDark,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(child: SizedBox()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBigCard(
      String title, String value, IconData icon, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.3 : 0.2)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: color.withValues(alpha: isDark ? 0.2 : 0.1),
                shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(height: 12),
          Text(value,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 4),
          Text(title,
              style: TextStyle(
                  fontSize: 11, color: color.withValues(alpha: isDark ? 0.8 : 0.7)),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.assessment,
              size: 64, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(height: 16),
          Text('no_data_available'.tr(),
              style: TextStyle(
                  fontSize: 16,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _buildValuationTable(SettingsProvider settings,
      List<Map<String, dynamic>> items, bool isDark) {
    final columns = [
      DataColumn(label: Text('product'.tr())),
      DataColumn(label: Text('warehouse'.tr())),
      DataColumn(label: Text('quantity'.tr()), numeric: true),
      DataColumn(label: Text('cost'.tr()), numeric: true),
      DataColumn(label: Text('sales'.tr()), numeric: true),
      DataColumn(label: Text('profit'.tr()), numeric: true),
    ];

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      elevation: 2,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 18,
            headingRowColor: WidgetStateProperty.all(
                Theme.of(context).colorScheme.surfaceContainerHighest),
            headingTextStyle: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurface),
            dataTextStyle: TextStyle(
                fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
            columns: columns,
            rows: items.map((item) {
              final costReliable = item['cost_reliable'] == true;
              final profit = (item['expected_profit'] as num?)?.toDouble();
              final totalCost = (item['total_cost'] as num?)?.toDouble();
              final totalSales =
                  (item['total_sales_value'] as num?)?.toDouble() ?? 0;
              final isProfitPositive = (profit ?? 0) >= 0;
              final quantity = (item['quantity'] as num?)?.toDouble() ?? 0;
              final unit = item['product_unit'] ?? '';
              final quantityDisplay = unit.isNotEmpty
                  ? '${quantity.toStringAsFixed(2)} $unit'
                  : quantity.toStringAsFixed(2);

              return DataRow(
                cells: [
                  DataCell(Text(item['product_name'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w500))),
                  DataCell(Text(item['warehouse_name'] ?? '')),
                  DataCell(Text(quantityDisplay, textAlign: TextAlign.end)),
                  DataCell(Text(
                      costReliable && totalCost != null
                          ? settings.formatMoney(totalCost)
                          : '—',
                      textAlign: TextAlign.end)),
                  DataCell(Text(settings.formatMoney(totalSales),
                      textAlign: TextAlign.end)),
                  DataCell(
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isProfitPositive
                            ? Colors.green.withValues(alpha: isDark ? 0.2 : 0.1)
                            : Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        costReliable && profit != null
                            ? _formatProfit(profit)
                            : '—',
                        style: TextStyle(
                            color: !costReliable
                            ? Theme.of(context).colorScheme.onSurfaceVariant
                            : (isProfitPositive
                                ? Colors.green.shade700
                                : Colors.red.shade700),
                            fontWeight: FontWeight.bold,
                            fontSize: 12),
                        textAlign: TextAlign.end,
                      ),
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
