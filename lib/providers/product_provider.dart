// lib/providers/product_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/product_service.dart';
import '../models/product_model.dart';
import '../models/product_uom_model.dart';
import '../models/product_inventory_model.dart';

class ProductProvider extends ChangeNotifier {
  final ProductService _service = ProductService();

  // ✅ بيانات المنتجات
  List<ProductModel> _products = [];
  List<ProductModel> _filteredProducts = [];
  List<ProductInventoryModel> _branchInventory = [];
  List<ProductInventoryModel> _companyInventory = [];
  List<ProductInventoryModel> _lowStockInventory = [];
  List<ProductInventoryModel> _outOfStockInventory = [];

  // ✅ حالات التحميل
  bool _isLoadingProducts = false;
  bool _isLoadingInventory = false;
  bool _isLoadingLowStock = false;
  bool _isLoadingOutOfStock = false;

  // ✅ الأخطاء
  String? _productsError;
  String? _inventoryError;
  String? _lowStockError;
  String? _outOfStockError;

  // ============================================================
  // Getters - المنتجات
  // ============================================================

  List<ProductModel> get products => _products;
  List<ProductModel> get filteredProducts => _filteredProducts;
  bool get isLoadingProducts => _isLoadingProducts;
  String? get productsError => _productsError;
  bool get hasProducts => _products.isNotEmpty;

  // ============================================================
  // Getters - المخزون
  // ============================================================

  List<ProductInventoryModel> get branchInventory => _branchInventory;
  List<ProductInventoryModel> get companyInventory => _companyInventory;
  List<ProductInventoryModel> get lowStockInventory => _lowStockInventory;
  List<ProductInventoryModel> get outOfStockInventory => _outOfStockInventory;

  bool get isLoadingInventory => _isLoadingInventory;
  bool get isLoadingLowStock => _isLoadingLowStock;
  bool get isLoadingOutOfStock => _isLoadingOutOfStock;

  String? get inventoryError => _inventoryError;
  String? get lowStockError => _lowStockError;
  String? get outOfStockError => _outOfStockError;

  bool get hasBranchInventory => _branchInventory.isNotEmpty;
  bool get hasCompanyInventory => _companyInventory.isNotEmpty;
  bool get hasLowStock => _lowStockInventory.isNotEmpty;
  bool get hasOutOfStock => _outOfStockInventory.isNotEmpty;

  // ============================================================
  // 📋 جلب المنتجات
  // ============================================================

  /// جلب جميع المنتجات
  Future<void> loadProducts({
    required String companyId,
    String? branchId,
    String? warehouseId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasProducts) {
      debugPrint('📦 Using cached products (${_products.length})');
      return;
    }

    _isLoadingProducts = true;
    _productsError = null;

    // Render the last local snapshot before waiting for the network.
    try {
      final localProducts = await _service.getCachedProducts(
        companyId,
        branchId: branchId,
      );
      if (localProducts.isNotEmpty) {
        _products = localProducts;
        _filteredProducts = localProducts;
        notifyListeners();
      }
    } catch (cacheError) {
      debugPrint('⚠️ Could not read local product snapshot: $cacheError');
    }
    notifyListeners();

    try {
      _products = await _service.getProducts(
        companyId,
        branchId: branchId,
        warehouseId: warehouseId,
      );
      _filteredProducts = _products;
      _productsError = null;
      debugPrint('✅ Loaded ${_products.length} products');
    } catch (e) {
      _productsError = e.toString();
      _products = [];
      _filteredProducts = [];
      debugPrint('❌ Error loading products: $e');
    } finally {
      _isLoadingProducts = false;
      notifyListeners();
    }
  }

  /// جلب المنتجات للفرع الحالي
  Future<void> loadProductsForCurrentBranch({bool forceRefresh = false}) async {
    if (!forceRefresh && hasProducts) {
      debugPrint('📦 Using cached products (${_products.length})');
      return;
    }

    _isLoadingProducts = true;
    _productsError = null;

    // Show the last branch-scoped local snapshot immediately.
    try {
      final localProducts =
          await _service.getCachedProductsForCurrentBranch();
      if (localProducts.isNotEmpty) {
        _products = localProducts;
        _filteredProducts = localProducts;
        notifyListeners();
      }
    } catch (cacheError) {
      debugPrint('⚠️ Could not read local branch products: $cacheError');
    }
    notifyListeners();

    try {
      _products = await _service.getProductsForCurrentBranch();
      _filteredProducts = _products;
      _productsError = null;
      debugPrint('✅ Loaded ${_products.length} products for current branch');
    } catch (e) {
      _productsError = e.toString();
      _products = [];
      _filteredProducts = [];
      debugPrint('❌ Error loading products for current branch: $e');
    } finally {
      _isLoadingProducts = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب المخزون
  // ============================================================

  /// جلب مخزون فرع معين
  Future<void> loadBranchInventory({
    required String branchId,
    String? warehouseId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasBranchInventory) {
      debugPrint('📦 Using cached branch inventory (${_branchInventory.length})');
      return;
    }

    _isLoadingInventory = true;
    _inventoryError = null;
    notifyListeners();

    try {
      _branchInventory = await _service.getBranchInventory(
        branchId: branchId,
        warehouseId: warehouseId,
      );
      _inventoryError = null;
      debugPrint('✅ Loaded ${_branchInventory.length} branch inventory items');
    } catch (e) {
      _inventoryError = e.toString();
      _branchInventory = [];
      debugPrint('❌ Error loading branch inventory: $e');
    } finally {
      _isLoadingInventory = false;
      notifyListeners();
    }
  }

  /// جلب مخزون الشركة (جميع الفروع)
  Future<void> loadCompanyInventory({
    required String companyId,
    String? branchId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasCompanyInventory) {
      debugPrint('📦 Using cached company inventory (${_companyInventory.length})');
      return;
    }

    _isLoadingInventory = true;
    _inventoryError = null;
    notifyListeners();

    try {
      _companyInventory = await _service.getCompanyInventory(
        companyId: companyId,
        branchId: branchId,
      );
      _inventoryError = null;
      debugPrint('✅ Loaded ${_companyInventory.length} company inventory items');
    } catch (e) {
      _inventoryError = e.toString();
      _companyInventory = [];
      debugPrint('❌ Error loading company inventory: $e');
    } finally {
      _isLoadingInventory = false;
      notifyListeners();
    }
  }

  /// جلب المنتجات منخفضة المخزون
  Future<void> loadLowStockInventory({
    required String branchId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasLowStock) {
      debugPrint('📦 Using cached low stock (${_lowStockInventory.length})');
      return;
    }

    _isLoadingLowStock = true;
    _lowStockError = null;
    notifyListeners();

    try {
      _lowStockInventory = await _service.getLowStockInventory(
        branchId: branchId,
      );
      _lowStockError = null;
      debugPrint('✅ Loaded ${_lowStockInventory.length} low stock items');
    } catch (e) {
      _lowStockError = e.toString();
      _lowStockInventory = [];
      debugPrint('❌ Error loading low stock inventory: $e');
    } finally {
      _isLoadingLowStock = false;
      notifyListeners();
    }
  }

  /// جلب المنتجات النافدة (Out of Stock)
  Future<void> loadOutOfStockInventory({
    required String branchId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasOutOfStock) {
      debugPrint('📦 Using cached out of stock (${_outOfStockInventory.length})');
      return;
    }

    _isLoadingOutOfStock = true;
    _outOfStockError = null;
    notifyListeners();

    try {
      _outOfStockInventory = await _service.getOutOfStockInventory(
        branchId: branchId,
      );
      _outOfStockError = null;
      debugPrint('✅ Loaded ${_outOfStockInventory.length} out of stock items');
    } catch (e) {
      _outOfStockError = e.toString();
      _outOfStockInventory = [];
      debugPrint('❌ Error loading out of stock inventory: $e');
    } finally {
      _isLoadingOutOfStock = false;
      notifyListeners();
    }
  }

  // ============================================================
  // Product catalogue units of measure
  // ============================================================

  Future<List<ProductUomModel>> loadProductUnits(
    String productId, {
    required String companyId,
    bool activeOnly = true,
  }) {
    return _service.getProductUnits(
      productId,
      companyId: companyId,
      activeOnly: activeOnly,
    );
  }

  Future<ProductUomModel> saveProductUnit(ProductUomModel unit) {
    return _service.saveProductUnit(unit);
  }

  Future<ProductUomModel> deactivateProductUnit({
    required String companyId,
    required String unitId,
  }) {
    return _service.deactivateProductUnit(
      companyId: companyId,
      unitId: unitId,
    );
  }

  Future<ProductUomModel?> findProductUnitByBarcode({
    required String companyId,
    required String barcode,
  }) {
    return _service.findProductUnitByBarcode(
      companyId: companyId,
      barcode: barcode,
    );
  }

  // ============================================================
  // 🔍 البحث والفلترة
  // ============================================================

  /// البحث في المنتجات (من الذاكرة المؤقتة)
  List<ProductModel> searchProducts(String query) {
    if (query.isEmpty) return _products;
    final q = query.toLowerCase();
    return _products.where((p) =>
      p.name.toLowerCase().contains(q) ||
      p.code.toLowerCase().contains(q) ||
      (p.nameAr?.toLowerCase().contains(q) ?? false) ||
      (p.barcode?.toLowerCase().contains(q) ?? false)
    ).toList();
  }

  /// فلترة المنتجات حسب الفئة
  List<ProductModel> filterProductsByCategory(String? category) {
    if (category == null || category.isEmpty) return _products;
    return _products.where((p) => p.category == category).toList();
  }

  /// فلترة المنتجات حسب حالة المخزون (منتجات منخفضة المخزون)
  List<ProductModel> getLowStockProducts() {
    return _products.where((p) => p.isLowStock).toList();
  }

  /// فلترة المنتجات حسب حالة المخزون (منتجات نافدة)
  List<ProductModel> getOutOfStockProducts() {
    return _products.where((p) => p.isOutOfStock).toList();
  }

  // ============================================================
  // 📋 جلب منتج محدد (من الذاكرة المؤقتة)
  // ============================================================

  ProductModel? getProductById(String id) {
    try {
      return _products.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  ProductModel? getProductByCode(String code) {
    try {
      return _products.firstWhere((p) => p.code == code);
    } catch (_) {
      return null;
    }
  }

  ProductModel? getProductByBarcode(String barcode) {
    try {
      return _products.firstWhere((p) => p.barcode == barcode);
    } catch (_) {
      return null;
    }
  }

  /// الحصول على مخزون منتج في فرع معين
  Future<double> getProductStockInBranch({
    required String productId,
    required String branchId,
  }) async {
    return await _service.getProductStockInBranch(
      productId: productId,
      branchId: branchId,
    );
  }

  // ============================================================
  // 🏷️ الحصول على فئات المنتجات (من الذاكرة المؤقتة)
  // ============================================================

  List<String> getCategories() {
    final categories = <String>{};
    for (var p in _products) {
      if (p.category != null && p.category!.isNotEmpty) {
        categories.add(p.category!);
      }
    }
    return categories.toList()..sort();
  }

  // ============================================================
  // 📊 إحصائيات سريعة (من الذاكرة المؤقتة)
  // ============================================================

  Map<String, dynamic> getQuickStats() {
    int total = _products.length;
    int lowStock = _products.where((p) => p.isLowStock).length;
    int outOfStock = _products.where((p) => p.isOutOfStock).length;
    int inStock = total - lowStock - outOfStock;

    return {
      'total': total,
      'lowStock': lowStock,
      'outOfStock': outOfStock,
      'inStock': inStock,
    };
  }

  /// إحصائيات المخزون من branch_inventory
  Map<String, dynamic> getInventoryStats() {
    int total = _branchInventory.length;
    int lowStock = _branchInventory.where((item) => item.isLowStock).length;
    int outOfStock = _branchInventory.where((item) => item.isOutOfStock).length;
    int inStock = total - lowStock - outOfStock;

    double totalCost = 0;
    double totalSalesValue = 0;

    for (var item in _branchInventory) {
      totalCost += item.costValue;
      totalSalesValue += item.salesValue;
    }

    return {
      'total': total,
      'lowStock': lowStock,
      'outOfStock': outOfStock,
      'inStock': inStock,
      'totalCost': totalCost,
      'totalSalesValue': totalSalesValue,
      'expectedProfit': totalSalesValue - totalCost,
    };
  }

  // ============================================================
  // 🧹 تنظيف البيانات المؤقتة
  // ============================================================

  void clearCache() {
    _products = [];
    _filteredProducts = [];
    _branchInventory = [];
    _companyInventory = [];
    _lowStockInventory = [];
    _outOfStockInventory = [];
    _productsError = null;
    _inventoryError = null;
    _lowStockError = null;
    _outOfStockError = null;
    notifyListeners();
  }

  // ============================================================
  // 🔄 تحديث جميع البيانات
  // ============================================================

  Future<void> refreshAll({
    required String companyId,
    String? branchId,
    String? warehouseId,
  }) async {
    await Future.wait([
      loadProducts(
        companyId: companyId,
        branchId: branchId,
        warehouseId: warehouseId,
        forceRefresh: true,
      ),
      if (branchId != null) ...[
        loadBranchInventory(
          branchId: branchId,
          warehouseId: warehouseId,
          forceRefresh: true,
        ),
        loadLowStockInventory(
          branchId: branchId,
          forceRefresh: true,
        ),
        loadOutOfStockInventory(
          branchId: branchId,
          forceRefresh: true,
        ),
      ],
      loadCompanyInventory(
        companyId: companyId,
        branchId: branchId,
        forceRefresh: true,
      ),
    ]);
  }

  // ============================================================
  // ✅ التحقق من وجود بيانات
  // ============================================================

  bool hasDataForCompany(String companyId) {
    return _products.isNotEmpty && _products.first.companyId == companyId;
  }

  bool hasDataForBranch(String branchId) {
    return _branchInventory.isNotEmpty &&
        _branchInventory.first.branchId == branchId;
  }
}