// lib/screens/products/product_details_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../models/product_model.dart';
import '../../models/product_inventory_model.dart';
import '../../services/product_service.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'edit_product_screen.dart';

class ProductDetailsScreen extends StatefulWidget {
  final ProductModel product;
  const ProductDetailsScreen({super.key, required this.product});

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  final ProductService _productService = ProductService();

  List<ProductInventoryModel> _productStock = [];
  bool _isLoadingStock = true;
  String? _stockError;

  ProductModel get product => widget.product;

  @override
  void initState() {
    super.initState();
    if (product.id != null) {
      _loadProductStock();
    }
  }

  Future<void> _loadProductStock() async {
    setState(() {
      _isLoadingStock = true;
      _stockError = null;
    });

    try {
      final stock = await _productService.getProductInventories(product.id!);

      if (mounted) {
        setState(() {
          _productStock = stock;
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
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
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
        title: Text('${'product_details'.tr()}: ${product.name}'),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadProductStock,
            tooltip: 'refresh'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.edit, color: Colors.white),
            onPressed: () => _navigateToEdit(context),
            tooltip: 'edit'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.print, color: Colors.white),
            onPressed: () => _printProduct(context),
            tooltip: 'print'.tr(),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // بطاقة المعلومات الأساسية
            _buildInfoCard(isDark, primaryColor),
            const SizedBox(height: 16),

            // ✅ بطاقة المخزون في كل المخازن
            _buildMultiWarehouseStockCard(isDark, primaryColor),
            const SizedBox(height: 16),

            // بطاقة المخزون الأساسية
            _buildStockCard(isDark, primaryColor),
            const SizedBox(height: 16),

            // بطاقة المعلومات المالية
            _buildFinancialCard(settings, isDark, primaryColor),
            const SizedBox(height: 16),

            // بطاقة معلومات إضافية
            _buildAdditionalInfoCard(isDark, primaryColor),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ✅ بطاقة المخزون في كل المخازن
  // ============================================================
  Widget _buildMultiWarehouseStockCard(bool isDark, Color primaryColor) {
    return Card(
      elevation: isDark ? 2 : 4,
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
                    color: Colors.blue.withValues(alpha: isDark ? 0.3 : 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child:
                      const Icon(Icons.warehouse, color: Colors.blue, size: 20),
                ),
                const SizedBox(width: 12),
                Text(
                  '${'stock_in_warehouses'.tr()} (${_productStock.length})',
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
            else if (_productStock.isEmpty && !_isLoadingStock)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 40,
                        color: isDark ? Colors.grey[600] : Colors.grey[400],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'no_stock_in_warehouses'.tr(),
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
                itemCount: _productStock.length,
                itemBuilder: (context, index) {
                  final stock = _productStock[index];
                  return _buildStockItem(stock, isDark);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStockItem(ProductInventoryModel stock, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: stock.stockStatusColor.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // اسم المخزن والفرع
          Row(
            children: [
              Icon(
                Icons.warehouse,
                size: 16,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  stock.warehouseName ?? '---',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              if (stock.branchName != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    stock.branchName!,
                    style: const TextStyle(fontSize: 9, color: Colors.blue),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          // الكمية والحالة
          Row(
            children: [
              // الكمية
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'quantity'.tr(),
                      style: TextStyle(
                        fontSize: 10,
                        color: isDark ? Colors.grey[500] : Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      stock.formattedQuantity,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: stock.stockStatusColor,
                      ),
                    ),
                  ],
                ),
              ),
              // حالة المخزون
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: stock.stockStatusColor
                      .withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  stock.stockStatus,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: stock.stockStatusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // قيمة المخزون
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${'cost_value'.tr()}: ${stock.formattedCostValue}',
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
              Text(
                '${'last_updated'.tr()}: ${stock.formattedLastUpdated}',
                style: TextStyle(
                  fontSize: 10,
                  color: isDark ? Colors.grey[500] : Colors.grey[500],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // بطاقة المعلومات الأساسية
  // ============================================================
  Widget _buildInfoCard(bool isDark, Color primaryColor) {
    return Card(
      elevation: isDark ? 2 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    product.name.isNotEmpty
                        ? product.name[0].toUpperCase()
                        : 'P',
                    style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: primaryColor),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.displayName,
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${'code'.tr()}: ${product.code}',
                      style: TextStyle(
                          fontSize: 14,
                          color: isDark ? Colors.grey[400] : Colors.grey),
                    ),
                    if (product.barcode != null && product.barcode!.isNotEmpty)
                      Text(
                        '${'barcode'.tr()}: ${product.barcode}',
                        style: TextStyle(
                            fontSize: 14,
                            color: isDark ? Colors.grey[400] : Colors.grey),
                      ),
                  ],
                ),
              ),
            ]),
            Divider(
                height: 32,
                color: isDark ? Colors.grey[700] : Colors.grey[300]),
            _row('unit'.tr(), product.unit, isDark: isDark),
            if (product.category != null && product.category!.isNotEmpty)
              _row('category'.tr(), product.category!, isDark: isDark),
            if (product.brand != null && product.brand!.isNotEmpty)
              _row('brand'.tr(), product.brand!, isDark: isDark),
            _row(
              'status'.tr(),
              product.isActive ? 'active'.tr() : 'inactive'.tr(),
              vc: product.isActive ? Colors.green : Colors.red,
              isDark: isDark,
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // بطاقة المخزون الأساسية
  // ============================================================
  Widget _buildStockCard(bool isDark, Color primaryColor) {
    final sp = product.maxQuantity > 0
        ? (product.quantity / product.maxQuantity * 100)
        : 0.0;
    return Card(
      elevation: isDark ? 2 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.inventory, color: primaryColor),
              const SizedBox(width: 8),
              Text(
                'inventory'.tr(),
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: product.stockStatusColor
                      .withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  product.stockStatus,
                  style: TextStyle(
                      color: product.stockStatusColor,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            if (product.maxQuantity > 0) ...[
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('stock_percentage'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.grey[400] : Colors.grey)),
                      Text('${sp.toStringAsFixed(2)}%',
                          style: TextStyle(
                              fontWeight: FontWeight.w500,
                              color: product.stockStatusColor)),
                    ]),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: sp / 100,
                    minHeight: 8,
                    backgroundColor:
                        isDark ? Colors.grey[700] : Colors.grey.shade200,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(product.stockStatusColor),
                  ),
                ),
                const SizedBox(height: 16),
              ]),
            ],
            Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('current_quantity'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.grey[400] : Colors.grey,
                              fontSize: 12)),
                      const SizedBox(height: 4),
                      Text('${product.quantity} ${product.unit}',
                          style: TextStyle(
                              fontWeight: FontWeight.w500,
                              color: product.stockStatusColor)),
                    ]),
              ),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('min_quantity'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.grey[400] : Colors.grey,
                              fontSize: 12)),
                      const SizedBox(height: 4),
                      Text('${product.minQuantity} ${product.unit}',
                          style: TextStyle(
                              fontWeight: FontWeight.w500,
                              color: isDark ? Colors.white70 : Colors.black87)),
                    ]),
              ),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('max_quantity'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.grey[400] : Colors.grey,
                              fontSize: 12)),
                      const SizedBox(height: 4),
                      Text('${product.maxQuantity} ${product.unit}',
                          style: TextStyle(
                              fontWeight: FontWeight.w500,
                              color: isDark ? Colors.white70 : Colors.black87)),
                    ]),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // بطاقة المعلومات المالية
  // ============================================================
  Widget _buildFinancialCard(
      SettingsProvider s, bool isDark, Color primaryColor) {
    return Card(
      elevation: isDark ? 2 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.attach_money, color: primaryColor),
              const SizedBox(width: 8),
              Text('financial_info'.tr(),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: isDark ? 0.3 : 0.1),
                    borderRadius: BorderRadius.circular(8)),
                child: Text(s.currencySymbol,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: primaryColor)),
              ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('purchase_price'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.grey[400] : Colors.grey,
                              fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(s.formatMoney(product.purchasePrice),
                          style: TextStyle(
                              fontWeight: FontWeight.w500,
                              color: isDark ? Colors.white70 : Colors.black87)),
                    ]),
              ),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('selling_price'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.grey[400] : Colors.grey,
                              fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(s.formatMoney(product.sellingPrice),
                          style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              color: Colors.green)),
                    ]),
              ),
            ]),
            Divider(
                height: 32,
                color: isDark ? Colors.grey[700] : Colors.grey[300]),
            Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('profit_per_unit'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.grey[400] : Colors.grey,
                              fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(s.formatMoney(product.profitPerUnit),
                          style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              color: Colors.green)),
                    ]),
              ),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('profit_margin'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.grey[400] : Colors.grey,
                              fontSize: 12)),
                      const SizedBox(height: 4),
                      Text('${product.profitMargin.toStringAsFixed(2)}%',
                          style: const TextStyle(
                              fontWeight: FontWeight.w500, color: Colors.blue)),
                    ]),
              ),
            ]),
            Divider(
                height: 32,
                color: isDark ? Colors.grey[700] : Colors.grey[300]),
            Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('inventory_value'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.grey[400] : Colors.grey,
                              fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(s.formatMoney(product.inventoryValue),
                          style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              color: Colors.purple)),
                    ]),
              ),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('purchase_value'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.grey[400] : Colors.grey,
                              fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(
                          s.formatMoney(
                              product.quantity * product.purchasePrice),
                          style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              color: Colors.orange)),
                    ]),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // بطاقة معلومات إضافية
  // ============================================================
  Widget _buildAdditionalInfoCard(bool isDark, Color primaryColor) {
    return Card(
      elevation: isDark ? 2 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.info_outline, color: primaryColor),
              const SizedBox(width: 8),
              Text('additional_info'.tr(),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87)),
            ]),
            const SizedBox(height: 16),
            _row('id'.tr(), product.id ?? '—', isDark: isDark),
            _row('company_id'.tr(), product.companyId, isDark: isDark),
            if (product.productionDate != null)
              _row('production_date'.tr(), _dt(product.productionDate!),
                  isDark: isDark),
            if (product.expiryDate != null)
              _row('expiry_date'.tr(), _dt(product.expiryDate!),
                  isDark: isDark),
            _row('created_at'.tr(), _dt(product.createdAt), isDark: isDark),
            _row('updated_at'.tr(), _dt(product.updatedAt), isDark: isDark),
          ],
        ),
      ),
    );
  }

  Widget _row(String l, String v, {Color? vc, bool isDark = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 130,
              child: Text(l,
                  style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey,
                      fontSize: 14))),
          const SizedBox(width: 8),
          Expanded(
              child: Text(v,
                  style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                      color: vc ?? (isDark ? Colors.white : Colors.black87)))),
        ]),
      );

  String _dt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  void _printProduct(BuildContext ctx) =>
      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
          content: Text('printing'.tr()),
          duration: const Duration(seconds: 1)));

  void _navigateToEdit(BuildContext ctx) {
    final workspace = WorkspaceNavigationScope.maybeOf(ctx);
    final screen = EditProductScreen(product: product);
    if (workspace != null) {
      workspace.openPage(screen, 'products'.tr(), onClosed: () {
        if (mounted) _loadProductStock();
      });
      return;
    }
    Navigator.push(ctx, MaterialPageRoute(builder: (_) => screen)).then((_) {
      if (!mounted || !ctx.mounted) return;
      _loadProductStock();
      Navigator.pop(ctx, true);
    });
  }
}
