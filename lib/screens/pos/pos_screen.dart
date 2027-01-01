// lib/screens/pos/pos_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/pos_service.dart';
import '../../services/product_service.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../services/barcode_service.dart';
import '../../services/product_uom_service.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../models/pos_transaction_item_model.dart';
import '../../models/product_model.dart';
import '../../models/product_uom_model.dart';
import '../../utils/theme_helper.dart';
import 'open_session_screen.dart';
import 'close_session_screen.dart';
import 'pos_receipt_screen.dart'; // ✅ إضافة استيراد شاشة الفاتورة
import '../notifications/notifications_screen.dart';
import '../products/barcode_scanner_screen.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> with WidgetsBindingObserver {
  final _searchController = TextEditingController();
  final _barcodeSearchController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _discountController = TextEditingController(text: '0');
  final _taxController = TextEditingController(text: '5');

  final BarcodeService _barcodeService = BarcodeService();
  final ProductUomService _productUomService = ProductUomService();
  final Map<String, Future<List<ProductUomModel>>> _productUomFutures = {};

  final List<PosTransactionItemModel> _cartItems = [];
  List<ProductModel> _products = [];
  List<ProductModel> _allProducts = [];
  String _paymentMethod = 'cash';
  double _discountPercent = 0;
  double _taxRate = 5;
  bool _isLoading = true;
  bool _isProcessing = false;
  String? _companyId;
  String? _branchId;
  String? _warehouseId;
  String? _userId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    _barcodeSearchController.dispose();
    _quantityController.dispose();
    _discountController.dispose();
    _taxController.dispose();
    super.dispose();
  }

  // ✅ الاستماع لتغييرات اللغة
  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final posService = Provider.of<PosService>(context, listen: false);
      final productService = Provider.of<ProductService>(
        context,
        listen: false,
      );

      _companyId = await authService.getCurrentCompanyId();
      _userId = authService.currentUser?.id;
      if (_companyId == null || _userId == null) return;

      var session = posService.currentSession;
      if (session == null) {
        final result = await posService.getOpenSession(
          cashierId: _userId!,
          companyId: _companyId!,
        );
        if (result.isFailure) {
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const OpenSessionScreen()),
            );
          }
          return;
        }
        session = result.successOrThrow;
      }

      _warehouseId = session.warehouseId;
      _branchId = session.branchId;
      final products = await productService.getProductsInWarehouse(
        companyId: _companyId!,
        warehouseId: _warehouseId!,
      );
      if (mounted) {
        setState(() {
          _allProducts = products;
          _products = List.from(_allProducts);
        });
      }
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
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ✅ دالة البحث بالباركود وإضافة المنتج للسلة فوراً
  Future<void> _searchAndAddByBarcode(String barcode) async {
    if (barcode.isEmpty || _companyId == null) return;

    final cleanBarcode = barcode.trim().replaceAll(RegExp(r'\s+'), '');

    final productModel = await _barcodeService.findByBarcode(
      companyId: _companyId!,
      barcode: cleanBarcode,
    );

    if (!mounted) return;

    if (productModel == null) {
      final unit = await _productUomService.findByBarcode(
        companyId: _companyId!,
        barcode: cleanBarcode,
      );
      if (!mounted) return;
      if (unit != null) {
        ProductModel? fullProduct;
        for (final candidate in _allProducts) {
          if (candidate.id == unit.productId) {
            fullProduct = candidate;
            break;
          }
        }
        if (fullProduct != null) {
          await _addToCart(
            fullProduct,
            selectedUnit: unit,
            selectedQuantityOverride: 1,
          );
          if (!mounted) return;
          _barcodeSearchController.clear();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '✅ ${'product_added'.tr()} ${fullProduct.displayName} — ${unit.name}',
              ),
              backgroundColor: Colors.green,
              duration: const Duration(milliseconds: 1500),
            ),
          );
          return;
        }
      }
    }

    if (productModel != null) {
      final existingProduct = _allProducts.firstWhere(
        (p) => p.id == productModel.productId,
        orElse: () => ProductModel(
          id: productModel.productId,
          code: productModel.productCode,
          name: productModel.productName,
          barcode: productModel.barcode,
          sellingPrice: productModel.sellingPrice ?? 0,
          purchasePrice: 0,
          companyId: _companyId!,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      await _addToCart(existingProduct);
      _barcodeSearchController.clear();
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '✅ ${'product_added'.tr()} ${productModel.productName}',
          ),
          backgroundColor: Colors.green,
          duration: const Duration(milliseconds: 1500),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ ${'barcode_not_found'.tr()} $cleanBarcode'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  // ✅ دالة فتح الكاميرا
  Future<void> _openScanner() async {
    final scannedBarcode = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const BarcodeScannerScreen()),
    );

    if (scannedBarcode != null && scannedBarcode.isNotEmpty) {
      _barcodeSearchController.text = scannedBarcode;
      _searchAndAddByBarcode(scannedBarcode);
    }
  }

  Future<List<ProductUomModel>> _getProductUoms(String productId) {
    final companyId = _companyId;
    if (companyId == null) return Future.value(const []);
    return _productUomFutures.putIfAbsent(
      productId,
      () => _productUomService.getProductUoms(
        companyId: companyId,
        productId: productId,
        activeOnly: true,
      ),
    );
  }

  void _changeCartItemUnit(int index, ProductUomModel unit) {
    if (index < 0 || index >= _cartItems.length || unit.factorToBase <= 0) {
      return;
    }
    final old = _cartItems[index];
    final factor = unit.factorToBase;
    final selectedQuantity = old.quantity / factor;
    final selectedPrice = unit.sellingPrice ?? old.unitPrice * factor;
    final basePrice = selectedPrice / factor;
    setState(() {
      _cartItems[index] = old.copyWith(
        unitPrice: basePrice,
        total: old.quantity * basePrice,
        selectedUnitId: unit.id,
        selectedUnitName: unit.name,
        selectedQuantity: selectedQuantity,
        unitFactorToBase: factor,
      );
    });
  }

  Future<void> _addToCart(
    ProductModel product, {
    ProductUomModel? selectedUnit,
    double? selectedQuantityOverride,
  }) async {
    if (_companyId == null || _warehouseId == null || product.id == null) {
      return;
    }
    final selectedQuantity =
        selectedQuantityOverride ??
        (double.tryParse(_quantityController.text) ?? 1);
    final factor = selectedUnit?.factorToBase ?? 1;
    if (!selectedQuantity.isFinite ||
        selectedQuantity <= 0 ||
        !factor.isFinite ||
        factor <= 0) {
      return;
    }
    final baseQuantity = selectedQuantity * factor;
    final selectedUnitId = selectedUnit?.id;
    final existingIndex = _cartItems.indexWhere(
      (item) =>
          item.productId == product.id &&
          item.selectedUnitId == selectedUnitId &&
          (item.unitFactorToBase ?? 1) == factor,
    );

    double? cost;
    if (existingIndex >= 0) {
      cost = _cartItems[existingIndex].costPerUnit;
    } else {
      final posService = Provider.of<PosService>(context, listen: false);
      cost = await posService.getWarehouseAverageCost(
        companyId: _companyId!,
        productId: product.id!,
        warehouseId: _warehouseId!,
      );
    }
    if (!mounted) return;
    if (cost == null || !cost.isFinite || cost < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذر تحديد متوسط تكلفة موثوق لهذا الصنف في المخزن. راجع حركاته وأرصدته قبل البيع.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final selectedPrice = selectedUnit == null
        ? product.sellingPrice
        : (selectedUnit.sellingPrice ?? product.sellingPrice * factor);
    final basePrice = selectedPrice / factor;
    setState(() {
      if (existingIndex >= 0) {
        final item = _cartItems[existingIndex];
        final q = item.quantity + baseQuantity;
        _cartItems[existingIndex] = item.copyWith(
          quantity: q,
          total: q * item.unitPrice,
          selectedQuantity: q / factor,
        );
      } else {
        _cartItems.add(
          PosTransactionItemModel(
            productId: product.id!,
            productName: product.displayName,
            barcode: selectedUnit?.barcode ?? product.barcode,
            quantity: baseQuantity,
            unitPrice: basePrice,
            costPerUnit: cost!,
            total: baseQuantity * basePrice,
            createdAt: DateTime.now(),
            selectedUnitId: selectedUnit?.id,
            selectedUnitName: selectedUnit?.name,
            selectedQuantity: selectedUnit == null ? null : selectedQuantity,
            unitFactorToBase: selectedUnit == null ? null : factor,
          ),
        );
      }
    });
  }

  void _removeFromCart(int i) => setState(() => _cartItems.removeAt(i));

  void _updateQuantity(int i, double q) {
    if (q <= 0) {
      _removeFromCart(i);
      return;
    }
    setState(() {
      final item = _cartItems[i];
      final factor = item.unitFactorToBase ?? 1;
      _cartItems[i] = item.copyWith(
        quantity: q * factor,
        total: q * factor * item.unitPrice,
        selectedQuantity: q,
      );
    });
  }

  double get _subtotal => _cartItems.fold(0, (s, i) => s + i.subtotal);
  double get _discountAmount => _subtotal * (_discountPercent / 100);
  double get _taxAmount => (_subtotal - _discountAmount) * (_taxRate / 100);
  double get _totalAmount => _subtotal - _discountAmount + _taxAmount;
  int get _itemsCount => _cartItems.fold(
    0,
    (sum, item) => sum + (item.selectedQuantity ?? item.quantity).ceil(),
  );

  // ✅ دالة إتمام البيع مع الانتقال إلى شاشة الفاتورة
  Future<void> _completeSale() async {
    if (_cartItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('cart_empty'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    if (_companyId == null ||
        _branchId == null ||
        _warehouseId == null ||
        _userId == null) {
      return;
    }
    setState(() => _isProcessing = true);
    final posService = Provider.of<PosService>(context, listen: false);
    final session = posService.currentSession;
    if (session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_open_session'.tr()),
          backgroundColor: Colors.red,
        ),
      );
      setState(() => _isProcessing = false);
      return;
    }
    final r = await posService.createTransaction(
      sessionId: session.id!,
      companyId: _companyId!,
      branchId: _branchId!,
      warehouseId: _warehouseId!,
      userId: _userId!,
      items: _cartItems,
      paymentMethod: _paymentMethod,
      discountPercent: _discountPercent,
      taxRate: _taxRate,
    );
    if (mounted) {
      if (r.isSuccess) {
        // ✅ استخراج معرف ورقم المعاملة
        final transactionId = r.successOrThrow['transaction_id'];
        final transactionNumber = r.successOrThrow['transaction_number'];

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('sale_completed'.tr(args: [transactionNumber])),
            backgroundColor: Colors.green,
          ),
        );

        // ✅ الانتقال إلى شاشة الفاتورة مع طباعة تلقائية
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PosReceiptScreen(
              transactionId: transactionId,
              printOnLoad: true,
            ),
          ),
        ).then((_) {
          // ✅ تنظيف السلة بعد العودة من شاشة الفاتورة
          setState(() {
            _cartItems.clear();
            _discountPercent = 0;
            _discountController.text = '0';
            _quantityController.text = '1';
          });
        });

        setState(() => _isProcessing = false);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(r.failureOrThrow.message),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => _isProcessing = false);
      }
    }
  }

  void _closeSession() {
    final permissions = context.read<PermissionProvider>();
    if (!permissions.canClosePOSSession && !permissions.isAdmin) return;
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const CloseSessionScreen()))
        .then((_) => _loadData());
  }

  void _onSearch(String v) {
    setState(() {
      _products = v.isEmpty
          ? List.from(_allProducts)
          : _allProducts
                .where(
                  (p) =>
                      p.name.toLowerCase().contains(v.toLowerCase()) ||
                      p.code.toLowerCase().contains(v.toLowerCase()) ||
                      (p.barcode?.contains(v) ?? false),
                )
                .toList();
    });
  }

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  @override
  Widget build(BuildContext context) {
    // ✅ استخدام settingsProvider بدلاً من watch
    final settings = _settings;
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    final canViewPos =
        permissionProvider.hasPermission('pos.view') ||
        permissionProvider.isAdmin;
    final canCreateSale =
        permissionProvider.hasPermission('pos.create') ||
        permissionProvider.isAdmin;

    if (!canViewPos) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('pos'.tr()),
          backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
        ),
        body: Center(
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
                'permission_denied_pos'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'permission_denied_message'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.grey[500] : Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('pos'.tr()),
          backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
        ),
        body: Center(child: CircularProgressIndicator(color: primaryColor)),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('pos_title'.tr()),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        // ✅ عرض العملة في AppBar
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          Consumer<NotificationService>(
            builder: (_, ns, __) => Stack(
              children: [
                IconButton(
                  icon: Icon(
                    ns.unreadCount > 0
                        ? Icons.notifications_active
                        : Icons.notifications_outlined,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  onPressed: () => Navigator.of(context)
                      .push(
                        MaterialPageRoute(
                          builder: (_) => const NotificationsScreen(),
                        ),
                      )
                      .then((_) => ns.getUnreadCount()),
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
          IconButton(
            icon: Icon(Icons.lock, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _closeSession,
            tooltip: 'close_session'.tr(),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth > 700) {
            return Row(
              children: [
                Expanded(
                  flex: 3,
                  child: _buildProductsPanel(
                    settings,
                    constraints,
                    isDark,
                    primaryColor,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: _buildCartPanel(
                    settings,
                    canCreateSale,
                    isDark,
                    primaryColor,
                  ),
                ),
              ],
            );
          } else {
            return SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(
                    height: constraints.maxHeight * 0.45,
                    child: _buildProductsPanel(
                      settings,
                      constraints,
                      isDark,
                      primaryColor,
                    ),
                  ),
                  _buildCartPanel(
                    settings,
                    canCreateSale,
                    isDark,
                    primaryColor,
                  ),
                ],
              ),
            );
          }
        },
      ),
    );
  }

  Widget _buildProductsPanel(
    SettingsProvider sp,
    BoxConstraints constraints,
    bool isDark,
    Color primaryColor,
  ) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        children: [
          // ✅ حقل البحث المدمج مع الباركود
          Padding(
            padding: const EdgeInsets.all(6),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _searchController,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      hintText: 'search'.tr(),
                      hintStyle: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      prefixIcon: Icon(
                        Icons.search,
                        size: 20,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      filled: true,
                      fillColor: Theme.of(context).colorScheme.surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    onChanged: _onSearch,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _barcodeSearchController,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      hintText: 'scan_barcode'.tr(),
                      hintStyle: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      prefixIcon: const Icon(Icons.qr_code, size: 20),
                      suffixIcon: IconButton(
                        icon: Icon(Icons.camera_alt, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        onPressed: _openScanner,
                        tooltip: 'open_camera'.tr(),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      filled: true,
                      fillColor: Theme.of(context).colorScheme.surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    keyboardType: TextInputType.number,
                    onSubmitted: _searchAndAddByBarcode,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(4),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: constraints.maxWidth > 400 ? 3 : 2,
                crossAxisSpacing: 4,
                mainAxisSpacing: 4,
                childAspectRatio: 0.85,
              ),
              itemCount: _products.length,
              itemBuilder: (_, i) {
                final p = _products[i];
                return Card(
                  color: Theme.of(context).colorScheme.surface,
                  child: InkWell(
                    onTap: () => _addToCart(p),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.inventory_2,
                            size: 24,
                            color: primaryColor.withValues(
                              alpha: isDark ? 0.7 : 0.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            p.displayName,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          // ✅ استخدام formatMoney
                          Text(
                            sp.formatMoney(p.sellingPrice),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCartPanel(
    SettingsProvider sp,
    bool canCreateSale,
    bool isDark,
    Color primaryColor,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.12),
            blurRadius: 10,
            offset: const Offset(-2, 0),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            color: primaryColor,
            child: Row(
              children: [
                const Icon(Icons.shopping_cart, color: Colors.white, size: 20),
                const SizedBox(width: 6),
                Text(
                  'cart'.tr(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                // ✅ عرض عدد العناصر
                Text(
                  '$_itemsCount ${'items'.tr()}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          if (_cartItems.isNotEmpty)
            SizedBox(
              height: 200,
              child: ListView.builder(
                itemCount: _cartItems.length,
                itemBuilder: (_, i) {
                  final item = _cartItems[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.productName,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              FutureBuilder<List<ProductUomModel>>(
                                future: _getProductUoms(item.productId),
                                builder: (context, snapshot) {
                                  final units =
                                      snapshot.data ??
                                      const <ProductUomModel>[];
                                  if (snapshot.connectionState !=
                                          ConnectionState.done ||
                                      units.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  ProductUomModel? baseUnit;
                                  for (final unit in units) {
                                    if (unit.isBase) {
                                      baseUnit = unit;
                                      break;
                                    }
                                  }
                                  final selectedId =
                                      item.selectedUnitId ?? baseUnit?.id;
                                  return DropdownButton<String>(
                                    isExpanded: true,
                                    value: units.any((u) => u.id == selectedId)
                                        ? selectedId
                                        : null,
                                    underline: const SizedBox.shrink(),
                                    items: units
                                        .where((unit) => unit.id != null)
                                        .map(
                                          (unit) => DropdownMenuItem<String>(
                                            value: unit.id!,
                                            child: Text(
                                              unit.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (id) {
                                      for (final unit in units) {
                                        if (unit.id == id) {
                                          _changeCartItemUnit(i, unit);
                                          break;
                                        }
                                      }
                                    },
                                  );
                                },
                              ),
                              // ✅ السعر بوحدة البيع المختارة
                              Text(
                                sp.formatMoney(
                                  item.unitPrice * (item.unitFactorToBase ?? 1),
                                ),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () => _updateQuantity(
                                i,
                                (item.selectedQuantity ?? item.quantity) - 1,
                              ),
                              child: const Icon(
                                Icons.remove_circle_outline,
                                size: 20,
                                color: Colors.red,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Text(
                                (item.selectedQuantity ?? item.quantity)
                                    .toStringAsFixed(2),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => _updateQuantity(
                                i,
                                (item.selectedQuantity ?? item.quantity) + 1,
                              ),
                              child: const Icon(
                                Icons.add_circle_outline,
                                size: 20,
                                color: Colors.green,
                              ),
                            ),
                            GestureDetector(
                              onTap: () => _removeFromCart(i),
                              child: const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: Colors.redAccent,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[900] : Colors.grey.shade50,
              border: Border(
                top: BorderSide(
                  color: isDark ? Colors.grey[700]! : Colors.grey.shade300,
                ),
              ),
            ),
            child: Column(
              children: [
                // ✅ استخدام formatMoney في جميع المبالغ
                _row(
                  'subtotal'.tr(),
                  sp.formatMoney(_subtotal),
                  isDark: isDark,
                ),
                _row(
                  'discount'.tr(),
                  sp.formatMoney(_discountAmount),
                  isRed: true,
                  isDark: isDark,
                ),
                _row('tax'.tr(), sp.formatMoney(_taxAmount), isDark: isDark),
                Divider(color: isDark ? Colors.grey[600] : Colors.grey[300]),
                _row(
                  'total'.tr(),
                  sp.formatMoney(_totalAmount),
                  isBold: true,
                  isDark: isDark,
                ),
                const SizedBox(height: 8),
                // ✅ نسبة الخصم
                Row(
                  children: [
                    Text(
                      '${'discount_percent'.tr()}:',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _discountController,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        decoration: InputDecoration(
                          suffixText: '%',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          filled: true,
                          fillColor: isDark
                              ? const Color(0xFF2C2C2C)
                              : Colors.white,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                        ),
                        keyboardType: TextInputType.number,
                        onChanged: (v) => setState(
                          () => _discountPercent = double.tryParse(v) ?? 0,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // ✅ نسبة الضريبة
                Row(
                  children: [
                    Text(
                      '${'tax_rate'.tr()}:',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _taxController,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        decoration: InputDecoration(
                          suffixText: '%',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          filled: true,
                          fillColor: isDark
                              ? const Color(0xFF2C2C2C)
                              : Colors.white,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                        ),
                        keyboardType: TextInputType.number,
                        onChanged: (v) =>
                            setState(() => _taxRate = double.tryParse(v) ?? 5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // ✅ طرق الدفع
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _payBtn('cash', 'cash'.tr(), Icons.money, isDark),
                    _payBtn(
                      'card',
                      'credit_card'.tr(),
                      Icons.credit_card,
                      isDark,
                    ),
                    _payBtn(
                      'transfer',
                      'bank_transfer'.tr(),
                      Icons.account_balance,
                      isDark,
                    ),
                    _payBtn('wallet', 'wallet'.tr(), Icons.wallet, isDark),
                  ],
                ),
                const SizedBox(height: 8),
                // ✅ زر الدفع
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: ElevatedButton(
                    onPressed: (_isProcessing || _isLoading)
                        ? null
                        : _completeSale,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      disabledBackgroundColor: primaryColor.withValues(
                        alpha: 0.4,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: _isProcessing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            '${'pay'.tr()} ${sp.formatMoney(_totalAmount)}',
                            style: const TextStyle(
                              fontSize: 15,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    String l,
    String v, {
    bool isRed = false,
    bool isBold = false,
    bool isDark = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            l,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          Text(
            v,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: isRed ? Colors.red : (isDark ? Colors.white : null),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _payBtn(String m, String l, IconData i, bool isDark) {
    final s = _paymentMethod == m;
    return GestureDetector(
      onTap: () => setState(() => _paymentMethod = m),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: s
              ? Colors.green.withValues(alpha: isDark ? 0.3 : 0.1)
              : (isDark ? Colors.grey[800] : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: s
                ? Colors.green
                : (isDark ? Colors.grey[600]! : Colors.grey.shade300),
          ),
        ),
        child: Column(
          children: [
            Icon(
              i,
              size: 18,
              color: s
                  ? Colors.green
                  : (isDark ? Colors.grey[400] : Colors.grey),
            ),
            Text(
              l,
              style: TextStyle(
                fontSize: 9,
                color: s
                    ? Colors.green
                    : (isDark ? Colors.grey[400] : Colors.grey),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
