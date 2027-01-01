// lib/screens/reports/warehouse_stock_card_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/warehouse_provider.dart';
import '../../providers/product_provider.dart';
import '../../services/auth_service.dart';
import '../../services/warehouse_report_service.dart';
import '../../services/product_service.dart';
import '../../services/warehouse_service.dart';
import '../../services/pdf/warehouse_report_exporter.dart';
import '../../models/product_model.dart';
import '../../models/warehouse_model.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/currency_selector.dart';
import 'package:material_ui/material_ui.dart' as flutter;

class WarehouseStockCardScreen extends StatefulWidget {
  const WarehouseStockCardScreen({super.key});

  @override
  State<WarehouseStockCardScreen> createState() =>
      _WarehouseStockCardScreenState();
}

class _WarehouseStockCardScreenState extends State<WarehouseStockCardScreen>
    with WidgetsBindingObserver {
  final WarehouseReportService _reportService = WarehouseReportService();
  final ProductService _productService = ProductService(); // ✅ إضافة
  final WarehouseService _warehouseService = WarehouseService(); // ✅ إضافة
  List<ProductModel> _products = [];
  List<WarehouseModel> _warehouses = [];
  ProductModel? _selectedProduct;
  WarehouseModel? _selectedWarehouse;
  Map<String, dynamic>? _stockCard;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _isLoading = true;
  bool _isLoadingCard = false;
  bool _isPrinting = false;
  String? _error;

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

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  SettingsProvider get _settings => context.settingsProvider;

  // ✅ دالة محسنة باستخدام الـ Providers
  Future<void> _loadInitialData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final productProvider = Provider.of<ProductProvider>(context, listen: false);
      final warehouseProvider = Provider.of<WarehouseProvider>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;

      if (companyId == null) {
        setState(() {
          _error = 'company_not_selected'.tr();
          _isLoading = false;
        });
        return;
      }

      if (!productProvider.hasProducts) {
        await productProvider.loadProducts(
          companyId: companyId,
          forceRefresh: true,
        );
      }
      _products = productProvider.products;

      if (!warehouseProvider.hasWarehouses) {
        await warehouseProvider.loadWarehouses(
          companyId: companyId,
          forceRefresh: true,
        );
      }
      _warehouses = warehouseProvider.warehouses;

      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      // ✅ Fallback: الطريقة المباشرة في حال فشل Provider
      debugPrint('❌ Provider method failed, trying direct method: $e');
      await _loadInitialDataDirect();
    }
  }

  // ✅ طريقة مباشرة (Fallback)
  Future<void> _loadInitialDataDirect() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId != null) {
        final products = await _productService.getProducts(companyId);
        final warehouses = await _warehouseService.getWarehouses(companyId);

        if (mounted) {
          setState(() {
            _products = products;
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

  // ✅ دالة محسنة لتحميل بطاقة المخزون
  Future<void> _loadStockCard() async {
    if (_selectedProduct == null || _selectedWarehouse == null) return;

    setState(() => _isLoadingCard = true);

    try {
      // ✅ استخدام InventoryReportProvider
      
      // ✅ محاولة الحصول على البيانات من Provider
      final movementData = await _reportService.getWarehouseStockCard(
        productId: _selectedProduct!.id!,
        warehouseId: _selectedWarehouse!.id!,
        startDate: _startDate,
        endDate: _endDate,
        targetCurrency: _settings.displayCurrencyCode,
      );

      if (mounted) {
        setState(() {
          _stockCard = movementData;
          _isLoadingCard = false;
        });
      }
    } catch (e) {
      // ✅ Fallback: محاولة مباشرة
      debugPrint('❌ Provider stock card failed, trying direct: $e');
      try {
        final card = await _reportService.getWarehouseStockCard(
          productId: _selectedProduct!.id!,
          warehouseId: _selectedWarehouse!.id!,
          startDate: _startDate,
          endDate: _endDate,
          targetCurrency: _settings.displayCurrencyCode,
        );
        if (mounted) {
          setState(() {
            _stockCard = card;
            _isLoadingCard = false;
          });
        }
      } catch (e2) {
        if (mounted) {
          setState(() => _isLoadingCard = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${'error'.tr()}: $e2'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  // ✅ دالة التحديث
  Future<void> _refreshData() async {
    await _loadInitialData();
    if (_selectedProduct != null && _selectedWarehouse != null) {
      await _loadStockCard();
    }
  }

  Future<void> _printReport() async {
    if (_stockCard == null) return;
    setState(() => _isPrinting = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;
      await WarehouseReportExporter.exportStockCard(
        context: context,
        stockCard: _stockCard!,
        userId: authService.currentUser?.id,
        companyId: companyId,
        currencyCode: _settings.displayCurrencyCode,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _shareReport() async {
    if (_stockCard == null) return;
    setState(() => _isPrinting = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;
      await WarehouseReportExporter.exportStockCard(
        context: context,
        stockCard: _stockCard!,
        userId: authService.currentUser?.id,
        companyId: companyId,
        currencyCode: _settings.displayCurrencyCode,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  String _getTransactionTypeText(String typeName) {
    switch (typeName) {
      case 'purchase':
        return 'purchase'.tr();
      case 'sale':
        return 'sale'.tr();
      case 'return':
        return 'return'.tr();
      case 'adjustment':
        return 'adjustment'.tr();
      case 'transfer_in':
        return 'transfer_in'.tr();
      case 'transfer_out':
        return 'transfer_out'.tr();
      default:
        return typeName;
    }
  }

  String _formatDate(DateTime? date) {
    if (date == null) return '';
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
      return '${date.day} ${months[date.month - 1]} ${date.year}';
    }
    return DateFormat('yyyy-MM-dd').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final pc = ThemeHelper.primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isArabic = context.locale.languageCode == 'ar';

    // ✅ مراقبة التغييرات في Providers
    final productProvider = context.watch<ProductProvider>();
    final warehouseProvider = context.watch<WarehouseProvider>();

        final textDirection =
        isArabic ? flutter.TextDirection.rtl : flutter.TextDirection.ltr;

    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('stock_card'.tr()),
          centerTitle: true,
          backgroundColor: pc,
          foregroundColor: Colors.white,
          actions: [
            const CurrencySelector(),
            Container(
              margin: const EdgeInsets.only(right: 4),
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
            if (_stockCard != null) ...[
              IconButton(
                icon: _isPrinting
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.share, color: Colors.white),
                onPressed: _isPrinting ? null : _shareReport,
                tooltip: 'share'.tr(),
              ),
              IconButton(
                icon: _isPrinting
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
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
        body: _isLoading ||
                productProvider.isLoadingProducts ||
                warehouseProvider.isLoadingWarehouses
            ? Center(child: CircularProgressIndicator(color: pc))
            : _error != null
                ? _buildErrorWidget(pc, isDark)
                : RefreshIndicator(
                    onRefresh: _refreshData,
                    color: pc,
                    backgroundColor:
                        Theme.of(context).colorScheme.surfaceContainerLow,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildSelectionCard(pc, isDark),
                          const SizedBox(height: 16),
                          _buildStockCardContent(settings, pc, isDark),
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
          Text(_error!, style: const TextStyle(color: Colors.red)),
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

  Widget _buildSelectionCard(Color pc, bool isDark) {
    return Card(
      elevation: 2,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.receipt, color: pc, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'stock_card'.tr(),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _buildProductDropdown(isDark),
            const SizedBox(height: 16),
            _buildWarehouseDropdown(isDark),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed:
                    (_selectedProduct != null && _selectedWarehouse != null)
                        ? _loadStockCard
                        : null,
                icon: const Icon(Icons.search, size: 22),
                label: Text(
                  'show_stock_card'.tr(),
                  style: const TextStyle(fontSize: 16),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      Theme.of(context).colorScheme.outlineVariant,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductDropdown(bool isDark) {
    final isArabic = context.locale.languageCode == 'ar';

    return DropdownButtonFormField<String>(
      initialValue: _selectedProduct?.id,
      decoration: InputDecoration(
        labelText: 'product'.tr(),
        prefixIcon: const Icon(Icons.inventory),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: ThemeHelper.primaryColor, width: 2),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        labelStyle: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      dropdownColor: Theme.of(context).colorScheme.surfaceContainerLow,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface,
      ),
      items: _products
          .map((p) => DropdownMenuItem(
                value: p.id,
                child: Text(
                  '${p.code} - ${p.getDisplayName(isArabic: isArabic)}',
                ),
              ))
          .toList(),
      onChanged: (v) {
        setState(() {
          _selectedProduct = _products.firstWhere((p) => p.id == v);
          _stockCard = null;
        });
      },
    );
  }

  Widget _buildWarehouseDropdown(bool isDark) {
    return DropdownButtonFormField<String>(
      initialValue: _selectedWarehouse?.id,
      decoration: InputDecoration(
        labelText: 'warehouse'.tr(),
        prefixIcon: const Icon(Icons.warehouse),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: ThemeHelper.primaryColor, width: 2),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        labelStyle: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      dropdownColor: Theme.of(context).colorScheme.surfaceContainerLow,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface,
      ),
      items: _warehouses
          .map((w) => DropdownMenuItem(
                value: w.id,
                child: Text(w.name),
              ))
          .toList(),
      onChanged: (v) {
        setState(() {
          _selectedWarehouse = _warehouses.firstWhere((w) => w.id == v);
          _stockCard = null;
        });
      },
    );
  }

  Widget _buildStockCardContent(
      SettingsProvider settings, Color pc, bool isDark) {
    if (_isLoadingCard) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_stockCard != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildStockSummary(settings, pc, isDark),
          const SizedBox(height: 16),
          _buildMovementsTable(settings, isDark),
        ],
      );
    }

    if (!_isLoading &&
        !_isLoadingCard &&
        _selectedProduct != null &&
        _selectedWarehouse != null) {
      return _buildEmptyState(isDark);
    }

    return _buildInitialMessage(isDark);
  }

  Widget _buildInitialMessage(bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          Icon(
            Icons.receipt_long,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            'select_product_warehouse'.tr(),
            style: TextStyle(
              fontSize: 16,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          Icon(
            Icons.inventory_2,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            'no_stock_data'.tr(),
            style: TextStyle(
              fontSize: 16,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStockSummary(SettingsProvider settings, Color pc, bool isDark) {
    final product = _stockCard?['product'] as Map<String, dynamic>?;
    final warehouse = _stockCard?['warehouse'] as Map<String, dynamic>?;
    final summary = _stockCard?['summary'] as Map<String, dynamic>?;
    final isArabic = context.locale.languageCode == 'ar';

    return Card(
      elevation: 2,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [pc, pc.withValues(alpha: 0.7)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.inventory_2,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isArabic && product?['name_ar'] != null
                            ? product!['name_ar'] as String
                            : (product?['name'] ?? ''),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color:
                              Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        '${'warehouse'.tr()}: ${warehouse?['name'] ?? ''}',
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        (product?['current_quantity'] as num?)?.toStringAsFixed(2) ?? '0',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue,
                        ),
                      ),
                      Text(
                        product?['unit'] ?? '',
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.blue.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _summaryTile(
                  'cost_price'.tr(),
                  product?['cost_reliable'] == true
                      ? settings.formatMoney(
                          (product?['purchase_price'] as num).toDouble())
                      : '—',
                  Icons.monetization_on,
                  Colors.orange,
                  isDark,
                ),
                Container(
                  width: 1,
                  height: 40,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                _summaryTile(
                  'selling_price'.tr(),
                  settings.formatMoney(
                    (product?['selling_price'] as num?)?.toDouble() ?? 0,
                  ),
                  Icons.trending_up,
                  Colors.green,
                  isDark,
                ),
                Container(
                  width: 1,
                  height: 40,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                _summaryTile(
                  'profit'.tr(),
                  product?['cost_reliable'] == true
                      ? settings.formatMoney(
                          ((product?['selling_price'] as num?)?.toDouble() ?? 0) -
                              (product?['purchase_price'] as num).toDouble())
                      : '—',
                  Icons.star,
                  Colors.purple,
                  isDark,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(color: Theme.of(context).colorScheme.outlineVariant),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _summaryTile(
                  'total_in'.tr(),
                  (summary?['total_in'] as num?)?.toStringAsFixed(2) ?? '0',
                  Icons.arrow_downward,
                  Colors.green,
                  isDark,
                ),
                _summaryTile(
                  'total_out'.tr(),
                  (summary?['total_out'] as num?)?.toStringAsFixed(2) ?? '0',
                  Icons.arrow_upward,
                  Colors.red,
                  isDark,
                ),
                _summaryTile(
                  'closing_balance'.tr(),
                  (summary?['closing_balance'] as num?)?.toStringAsFixed(2) ?? '0',
                  Icons.balance,
                  Colors.blue,
                  isDark,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryTile(
      String label, String value, IconData icon, Color color, bool isDark) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: isDark ? 0.2 : 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: color,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildMovementsTable(SettingsProvider settings, bool isDark) {
    final movements = _stockCard?['movements'] as List? ?? [];

    final columns = [
      DataColumn(label: Text('date'.tr())),
      DataColumn(label: Text('type'.tr())),
      DataColumn(label: Text('price'.tr()), numeric: true),
      DataColumn(label: Text('in'.tr()), numeric: true),
      DataColumn(label: Text('out'.tr()), numeric: true),
      DataColumn(label: Text('balance'.tr()), numeric: true),
    ];

    return Card(
      elevation: 2,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child:
                      const Icon(Icons.list_alt, color: Colors.blue, size: 20),
                ),
                const SizedBox(width: 12),
                Text(
                  'stock_movements'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    settings.currencySymbol,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (movements.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text(
                  'no_movements'.tr(),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 20,
                headingRowColor: WidgetStateProperty.all(
                  Theme.of(context).colorScheme.surfaceContainerHighest,
                ),
                headingTextStyle: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                dataTextStyle: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                columns: columns,
                rows: movements.map<DataRow>((m) {
                  final isIncoming = (m['qty_in'] as double) > 0;
                  final typeName = m['type_name'] ?? '';
                  final transactionType = _getTransactionTypeText(typeName);
                  final unitCost = (m['unit_cost'] as num?)?.toDouble();
                  final movementCostReliable = m['movement_cost_reliable'] == true;

                  return DataRow(
                    cells: [
                      DataCell(
                        Text(_formatDate(m['date'] as DateTime?)),
                      ),
                      DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isIncoming
                                ? Colors.green.withValues(alpha: isDark ? 0.2 : 0.1)
                                : Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            transactionType,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: isIncoming
                                  ? Colors.green.shade700
                                  : Colors.red.shade700,
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          movementCostReliable && unitCost != null
                              ? settings.formatMoney(unitCost)
                              : '—',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          isIncoming
                              ? (m['qty_in'] as double).toStringAsFixed(2)
                              : '',
                          style: TextStyle(
                            color: Colors.green.shade700,
                            fontWeight: FontWeight.w500,
                          ),
                          textAlign: TextAlign.end,
                        ),
                      ),
                      DataCell(
                        Text(
                          !isIncoming
                              ? (m['qty_out'] as double).toStringAsFixed(2)
                              : '',
                          style: TextStyle(
                            color: Colors.red.shade700,
                            fontWeight: FontWeight.w500,
                          ),
                          textAlign: TextAlign.end,
                        ),
                      ),
                      DataCell(
                        Text(
                          (m['balance'] as double).toStringAsFixed(2),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}
