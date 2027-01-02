// lib/screens/products/add_product_screen.dart
// ============================================================
// 🔧 نسخة مُصحَّحة — الرصيد الافتتاحي عبر محرك الحركات الموحد:
//    كان setWarehouseStock يكتب في جدول warehouse_inventory
//    المنفصل (نظام مخزون رابع!) — رصيد غير مرئي لمعظم النظام.
//    الآن: كل كمية افتتاحية = حركة initial_balance واحدة لكل
//    مخزن → التريغر يصون products + item_warehouse_stock +
//    branch_inventory. تواريخ الإنتاج/الانتهاء → الدفعة (batch).
// ============================================================
import 'dart:async';
import '../../widgets/common/responsive_page_content.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/product_service.dart';
import '../../services/product_category_service.dart';
import '../../services/global_product_service.dart';
import '../../services/barcode_service.dart';
import '../../services/branch_service.dart';
import '../../services/warehouse_service.dart';
import '../../models/branch_model.dart';
import '../../models/warehouse_model.dart';
import '../../models/product_model.dart';
import '../../widgets/products/product_uom_management_card.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import '../warehouses/add_warehouse_screen.dart';
import 'smart_product_search_screen.dart';
import 'barcode_scanner_screen.dart';

class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _nameController = TextEditingController();
  final _nameArController = TextEditingController();
  final _unitController = TextEditingController();
  final _categoryController = TextEditingController();
  final _brandController = TextEditingController();
  final _purchasePriceController = TextEditingController();
  final _sellingPriceController = TextEditingController();
  // 🧹 (محذوف) _quantityController — كمية الصنف من الحركات فقط
  final _minQuantityController = TextEditingController();
  final _maxQuantityController = TextEditingController();

  final _productionDateController = TextEditingController();
  final _expiryDateController = TextEditingController();

  String? _companyId;
  String? _selectedBranchId;
  String? _selectedCategoryId;
  List<Map<String, dynamic>> _productCategories = [];
  List<BranchModel> _branches = [];
  List<WarehouseModel> _warehouses = [];

  final Set<String> _selectedWarehouseIds = {};
  final Map<String, TextEditingController> _warehouseQuantities = {};
  final bool _addToAllWarehouses = true;

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  final FocusNode _barcodeFocusNode = FocusNode();
  DateTime _lastBarcodeCharTime = DateTime.now();

  final ProductService _productService = ProductService();
  // 🆕 محرك الحركات الموحد — المسار الوحيد للرصيد الافتتاحي
  final GlobalProductService _globalService = GlobalProductService();
  final BarcodeService _barcodeService = BarcodeService();

  @override
  void initState() {
    super.initState();
    _loadCompanyId();
    _loadBranches();
  }


  Future<void> _loadProductCategories() async {
    final companyId = _companyId;
    if (companyId == null) return;
    try {
      final rows = await ProductCategoryService().getCategories(companyId);
      if (!mounted) return;
      setState(() => _productCategories = rows);
    } catch (e) { debugPrint('Error loading product categories: $e'); }
  }

  Future<void> _createProductCategory() async {
    if (_companyId == null) return;
    final name = TextEditingController();
    String? parentId;
    final created = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('إضافة مجموعة أصناف'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: true,
              decoration: const InputDecoration(labelText: 'اسم المجموعة')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: parentId,
              decoration: const InputDecoration(labelText: 'المجموعة الرئيسية (اختياري)'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('مجموعة رئيسية')),
                ..._productCategories.map((row) => DropdownMenuItem<String?>(
                  value: row['id']?.toString(), child: Text(row['name']?.toString() ?? ''))),
              ],
              onChanged: (value) => setDialogState(() => parentId = value),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text('cancel'.tr())),
            FilledButton(onPressed: () async {
              if (name.text.trim().isEmpty) return;
              try {
                final row = await ProductCategoryService().createCategory(
                  companyId: _companyId!, name: name.text.trim(), parentId: parentId);
                if (dialogContext.mounted) Navigator.pop(dialogContext, row);
              } catch (e) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(content: Text(e.toString())),
                  );
                }
              }
            }, child: Text('save'.tr())),
          ],
        ),
      ),
    );
    name.dispose();
    if (created != null && mounted) {
      await _loadProductCategories();
      setState(() {
        _selectedCategoryId = created['id']?.toString();
        _categoryController.text = created['name']?.toString() ?? '';
      });
    }
  }

  String _formatDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _selectDate(TextEditingController controller) async {
    final initialDate = DateTime.tryParse(controller.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      locale: context.locale,
    );
    if (picked != null) {
      setState(() => controller.text = _formatDate(picked));
    }
  }

  Future<void> _loadCompanyId() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();
      if (_companyId != null) {
        _codeController.text =
            await _productService.generateProductCode(_companyId!);
        await _loadProductCategories();
      }
    } catch (e) {
      debugPrint('Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadBranches() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final branchService = BranchService();
      final companyId = await authService.getCurrentCompanyId();

      if (companyId != null) {
        _branches = await branchService.getActiveBranches(companyId);
        if (_branches.length == 1) {
          _selectedBranchId = _branches.first.id;
          await _loadWarehouses(_selectedBranchId!);
        }
        if (mounted) setState(() {});
      }
    } catch (e) {
      debugPrint('Error loading branches: $e');
    }
  }

  // ============================================================
  // ✅ تحميل المخازن مع تشخيص كامل
  // ============================================================
  Future<void> _loadWarehouses(String branchId) async {
    try {
      final warehouseService = WarehouseService();
      if (_companyId != null) {
        _warehouses = await warehouseService.getWarehousesByBranch(
          companyId: _companyId!,
          branchId: branchId,
        );

        debugPrint('========== تشخيص المخازن ==========');
        debugPrint('companyId: $_companyId');
        debugPrint('branchId: $branchId');
        debugPrint('عدد المخازن: ${_warehouses.length}');
        for (var w in _warehouses) {
          debugPrint(
              '  - ${w.name} (id: ${w.id}) | branchId: ${w.branchId} | isActive: ${w.isActive}');
        }

        if (_warehouses.isEmpty) {
          debugPrint(
              'tr_local_10e678'.tr());
          final allWarehouses =
              await warehouseService.getWarehouses(_companyId!);
          debugPrint('إجمالي المخازن في الشركة: ${allWarehouses.length}');
          for (var w in allWarehouses) {
            debugPrint(
                '  - ${w.name} | branchId: ${w.branchId} | isActive: ${w.isActive}');
          }
        }
        debugPrint('======================================');

        _initWarehouseQuantities();

        if (mounted) setState(() {});
      }
    } catch (e) {
      debugPrint('❌ Error loading warehouses: $e');
      _warehouses = [];
      if (mounted) setState(() {});
    }
  }

  void _initWarehouseQuantities() {
    for (var controller in _warehouseQuantities.values) {
      controller.dispose();
    }
    _warehouseQuantities.clear();

    if (_addToAllWarehouses) {
      _selectedWarehouseIds.clear();
      for (var warehouse in _warehouses) {
        _selectedWarehouseIds.add(warehouse.id!);
        _warehouseQuantities[warehouse.id!] = TextEditingController(text: '0');
      }
    }
  }

  // ============================================================
  // 📷 الباركود
  // ============================================================
  Future<void> _openBarcodeScanner() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (result != null && result.isNotEmpty && mounted) {
      _barcodeController.text = result;
      _searchByBarcode(result);
    }
  }

  void _generateBarcode() {
    if (_companyId == null) return;
    final code = _codeController.text.trim();
    final barcode = _barcodeService.generateBarcode(_companyId!, code);
    setState(() => _barcodeController.text = barcode);
  }

  Future<void> _openSmartSearch() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SmartProductSearchScreen()),
    );
    if (result != null && mounted) _fillProductDataFromMap(result);
  }

  Future<void> _searchByBarcode(String barcode) async {
    if (barcode.isEmpty || _companyId == null) return;
    final baseCurrencyCode =
        Provider.of<SettingsProvider>(context, listen: false).currencyCode;
    final now = DateTime.now();
    var product =
        await _productService.getProductByBarcode(_companyId!, barcode);
    if (product == null) {
      final gp = await _globalService.searchByBarcode(barcode);
      if (gp != null) {
        product = ProductModel(
          code: 'GLOBAL',
          name: gp['name'] ?? '',
          nameAr: gp['name_ar'],
          barcode: gp['barcode'],
          sellingPrice: (gp['avg_selling_price'] ?? 0).toDouble(),
          purchasePrice: (gp['avg_purchase_price'] ?? 0).toDouble(),
          purchasePriceCurrencyCode: baseCurrencyCode,
          unit: gp['unit'] ?? 'piece',
          category: gp['category'],
          brand: gp['brand'],
          companyId: _companyId!,
          createdAt: now,
          updatedAt: now,
        );
      }
    }
    if (product != null && mounted) {
      _fillProductData(product);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'found_product'.tr()}: ${product.name}'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  void _onBarcodeFieldChanged(String value) {
    final now = DateTime.now();
    final diff = now.difference(_lastBarcodeCharTime).inMilliseconds;
    _lastBarcodeCharTime = now;
    if (value.contains('\n') || value.contains('\r')) {
      final clean = value.replaceAll(RegExp(r'[\n\r]'), '').trim();
      if (clean.length >= 8) {
        _barcodeController.text = clean;
        _searchByBarcode(clean);
      }
    } else if (diff < 50 && value.length >= 8) {
      _searchByBarcode(value.trim());
    }
  }

  void _fillProductData(ProductModel p) {
    _barcodeController.text = p.barcode ?? '';
    _nameController.text = p.name;
    _nameArController.text = p.nameAr ?? '';
    _unitController.text = p.unit;
    _categoryController.text = p.category ?? '';
    _brandController.text = p.brand ?? '';
    _purchasePriceController.text = p.purchasePrice.toString();
    _sellingPriceController.text = p.sellingPrice.toString();
  }

  void _fillProductDataFromMap(Map<String, dynamic> d) {
    _barcodeController.text = d['barcode'] ?? '';
    _nameController.text = d['name'] ?? '';
    _nameArController.text = d['name_ar'] ?? '';
    _unitController.text = d['unit'] ?? 'piece'.tr();
    _categoryController.text = d['category'] ?? '';
    _brandController.text = d['brand'] ?? '';
  }

  // ============================================================
  // ✅ حفظ المنتج (المسار الموحد)
  // 🔧 الإصلاح الجوهري: بدل setWarehouseStock (الذي كان يكتب
  //    في جدول warehouse_inventory المنفصل — نظام رابع خارج
  //    عن المحرك)، كل كمية افتتاحية = حركة initial_balance
  //    لكل مخزن → التريغر يصون كل جداول الرصيد، وتواريخ
  //    الدفعة تُخزن في product_batches.
  // ============================================================
  Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) return;
    if (_companyId == null) {
      setState(() => _error = 'company_required'.tr());
      return;
    }
    if (_selectedBranchId == null) {
      setState(() => _error = 'please_select_branch'.tr());
      return;
    }
    if (_selectedWarehouseIds.isEmpty) {
      setState(() => _error = 'please_select_warehouse'.tr());
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final now = DateTime.now();
      // 🆕 التواريخ تذهب للدفعة — لم تعد على مستوى الصنف
      DateTime? productionDate =
          DateTime.tryParse(_productionDateController.text);
      DateTime? expiryDate = DateTime.tryParse(_expiryDateController.text);
      final purchasePrice =
          double.tryParse(_purchasePriceController.text.trim()) ?? 0;
      final hasDates = productionDate != null || expiryDate != null;

      // 🆕 userId من جلسة Supabase (لأثر التدقيق في الحركات)
      final userId = Supabase.instance.client.auth.currentUser?.id ?? '';
      final baseCurrencyCode =
          Provider.of<SettingsProvider>(context, listen: false).currencyCode;

      // 1) تعريف الصنف (بكمية 0 — محمي داخل createProduct أيضاً)
      final p = ProductModel(
        code: _codeController.text.trim(),
        barcode: _barcodeController.text.trim().isNotEmpty
            ? _barcodeController.text.trim()
            : null,
        name: _nameController.text.trim(),
        nameAr: _nameArController.text.trim().isNotEmpty
            ? _nameArController.text.trim()
            : null,
        unit: _unitController.text.trim().isNotEmpty
            ? _unitController.text.trim()
            : 'piece',
        category: _categoryController.text.trim().isNotEmpty
            ? _categoryController.text.trim()
            : null,
        categoryId: _selectedCategoryId,
        brand: _brandController.text.trim().isNotEmpty
            ? _brandController.text.trim()
            : null,
        purchasePrice: purchasePrice,
        purchasePriceCurrencyCode: baseCurrencyCode,
        sellingPrice:
            double.tryParse(_sellingPriceController.text.trim()) ?? 0,
        quantity: 0, // ✅ الرصيد من الحركات فقط — ليس تعريفاً
        minQuantity: double.tryParse(_minQuantityController.text.trim()) ?? 0,
        maxQuantity: double.tryParse(_maxQuantityController.text.trim()) ?? 0,
        companyId: _companyId!,
        branchId: _selectedBranchId,
        createdAt: now,
        updatedAt: now,
        // 🔧 (محذوف) productionDate/expiryDate — انتقلت للدفعة
      );

      final openings = <Map<String, dynamic>>[];
      for (final warehouseId in _selectedWarehouseIds) {
        final qty = double.tryParse(
              _warehouseQuantities[warehouseId]?.text.trim() ?? '0',
            ) ??
            0;
        if (qty > 0) {
          openings.add({
            'warehouse_id': warehouseId,
            'quantity': qty,
            'unit_cost': purchasePrice,
          });
        }
      }

      // إنشاء الصنف والدفعة وحركات جميع المخازن في معاملة PostgreSQL واحدة.
      final created = await _productService.createProductWithOpeningStocks(
        product: p,
        openings: openings,
        batchNo: hasDates ? 'B-${_codeController.text.trim()}' : null,
        productionDate: productionDate,
        expiryDate: expiryDate,
        userId: userId,
      );

      if (created != null && mounted) {
        // 3) المنتج العالمي (قاعدة الباركود المشتركة)
        if (!created.isOfflinePendingSync &&
            p.barcode != null && p.barcode!.isNotEmpty) {
          _globalService.addProduct(
            name: p.name,
            nameAr: p.nameAr,
            barcode: p.barcode,
            unit: p.unit,
            avgPurchasePrice: p.purchasePrice,
            avgSellingPrice: p.sellingPrice,
          );
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                created.isOfflinePendingSync
                    ? 'product_sync_create_pending'.tr()
                    : '${'product_created'.tr()} (${_selectedWarehouseIds.length} ${'warehouses'.tr()})',
              ),
              backgroundColor:
                  created.isOfflinePendingSync ? Colors.blueGrey : Colors.green,
            ),
          );

          // A server-backed UOM upsert cannot run until the product itself
          // exists on the server. Keep the offline product in the Outbox first.
          if (!created.isOfflinePendingSync) {
          // New products receive their base unit atomically in the database.
          // Offer the packaging editor immediately so users can define cartons,
          // boxes and other retail units without having to find the product again.
          final manageUnits = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text('product_created'.tr()),
              content: Text('uom_management_title'.tr()),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text('cancel'.tr()),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text('uom_add_title'.tr()),
                ),
              ],
            ),
          );

          if (!mounted) return;
          if (manageUnits == true && created.id != null) {
            await showDialog<void>(
              context: context,
              builder: (dialogContext) => Dialog(
                child: SizedBox(
                  width: 620,
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ProductUomManagementCard(
                            companyId: created.companyId,
                            productId: created.id!,
                            baseUnitName: created.unit,
                          ),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton(
                              onPressed: () => Navigator.pop(dialogContext),
                              child: Text('confirm'.tr()),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
            if (!mounted) return;
          }
          }

          final workspace = WorkspaceNavigationScope.maybeOf(context);
          if (workspace != null) {
            workspace.closeCurrentPage();
          } else {
            Navigator.pop(context, true);
          }
        }
      } else if (mounted) {
        setState(() => _error = 'product_exists'.tr());
      }
    } catch (e) {
      debugPrint('❌ Error saving product: $e');
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ============================================================
  // 🏗️ واجهة المستخدم
  // ============================================================

  Widget _buildBranchField(bool isDark, Color primaryColor) {
    if (_branches.isEmpty) {
      return _buildTextField(
        controller: TextEditingController(text: 'no_branches_available'.tr()),
        label: 'branch'.tr(),
        icon: Icons.store,
        readOnly: true,
        isDark: isDark,
        primaryColor: primaryColor,
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: _selectedBranchId,
      decoration: InputDecoration(
        labelText: 'branch'.tr(),
        prefixIcon: Icon(Icons.store, color: isDark ? Colors.grey[400] : null),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      items: _branches
          .map((b) =>
              DropdownMenuItem<String>(value: b.id, child: Text(b.displayName)))
          .toList(),
      onChanged: (value) async {
        setState(() {
          _selectedBranchId = value;
          _selectedWarehouseIds.clear();
          _warehouseQuantities.clear();
        });
        if (value != null) await _loadWarehouses(value);
      },
      validator: (v) => v == null ? 'required'.tr() : null,
    );
  }

  // ✅ حقل المخازن المتعددة
  Widget _buildWarehousesSection(bool isDark, Color primaryColor) {
    if (_selectedBranchId == null) {
      return _buildTextField(
        controller: TextEditingController(text: 'select_branch_first'.tr()),
        label: 'warehouse'.tr(),
        icon: Icons.warehouse,
        readOnly: true,
        isDark: isDark,
        primaryColor: primaryColor,
      );
    }

    // ✅ عندما لا توجد مخازن - عرض رسالة مع زر إنشاء مخزن
    if (_warehouses.isEmpty) {
      return Card(
        elevation: 0,
        color: isDark ? const Color(0xFF2C2C2C) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.orange.withValues(alpha: 0.5)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const Icon(Icons.warehouse_outlined, size: 48, color: Colors.orange),
              const SizedBox(height: 12),
              Text(
                'no_warehouses_for_branch'.tr(),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'need_warehouse_to_add_product'.tr(),
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AddWarehouseScreen(),
                    ),
                  );
                  if (result == true && _selectedBranchId != null) {
                    await _loadWarehouses(_selectedBranchId!);
                  }
                },
                icon: const Icon(Icons.add, size: 18),
                label: Text('create_warehouse'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // ✅ قائمة المخازن مع كميات
    return Card(
      elevation: 0,
      color: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warehouse,
                    color: isDark ? Colors.grey[400] : null, size: 20),
                const SizedBox(width: 8),
                Text(
                  '${'warehouses'.tr()} (${_selectedWarehouseIds.length}/${_warehouses.length})',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      if (_selectedWarehouseIds.length == _warehouses.length) {
                        _selectedWarehouseIds.clear();
                      } else {
                        _selectedWarehouseIds.clear();
                        for (var w in _warehouses) {
                          _selectedWarehouseIds.add(w.id!);
                          if (!_warehouseQuantities.containsKey(w.id!)) {
                            _warehouseQuantities[w.id!] =
                                TextEditingController(text: '0');
                          }
                        }
                      }
                    });
                  },
                  icon: Icon(
                    _selectedWarehouseIds.length == _warehouses.length
                        ? Icons.deselect
                        : Icons.select_all,
                    size: 16,
                  ),
                  label: Text(
                    _selectedWarehouseIds.length == _warehouses.length
                        ? 'deselect_all'.tr()
                        : 'select_all'.tr(),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'opening_stock_quantity_hint'.tr(),
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[400] : Colors.grey[700],
              ),
            ),
            const SizedBox(height: 10),
            ..._warehouses.map((warehouse) {
              final isSelected = _selectedWarehouseIds.contains(warehouse.id);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? primaryColor.withValues(alpha: isDark ? 0.15 : 0.05)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: isSelected
                      ? Border.all(color: primaryColor.withValues(alpha: 0.3))
                      : null,
                ),
                child: Row(
                  children: [
                    Checkbox(
                      value: isSelected,
                      activeColor: primaryColor,
                      onChanged: (value) {
                        setState(() {
                          if (value == true) {
                            _selectedWarehouseIds.add(warehouse.id!);
                            if (!_warehouseQuantities
                                .containsKey(warehouse.id!)) {
                              _warehouseQuantities[warehouse.id!] =
                                  TextEditingController(text: '0');
                            }
                          } else {
                            _selectedWarehouseIds.remove(warehouse.id!);
                          }
                        });
                      },
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(warehouse.name,
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color:
                                      isDark ? Colors.white : Colors.black87)),
                          if (warehouse.isDefault)
                            Container(
                              margin: const EdgeInsets.only(top: 2),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                  color: Colors.green.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(4)),
                              child: Text('defaultTheme'.tr(),
                                  style: const TextStyle(
                                      fontSize: 9, color: Colors.green)),
                            ),
                        ],
                      ),
                    ),
                    if (isSelected)
                      SizedBox(
                        width: 132,
                        child: TextFormField(
                          controller: _warehouseQuantities[warehouse.id],
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 13,
                              color: isDark ? Colors.white : Colors.black87),
                          decoration: InputDecoration(
                            labelText: 'opening_stock_quantity'.tr(),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 10),
                            hintText: '0',
                            hintStyle: TextStyle(
                                color: Colors.grey[500], fontSize: 12),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8)),
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF1C1C1C)
                                : Colors.grey.shade50,
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    required IconData icon,
    String? suffixText,
    Widget? suffixIcon,
    TextInputType? keyboardType,
    bool readOnly = false,
    VoidCallback? onTap,
    String? Function(String?)? validator,
    void Function(String)? onChanged,
    FocusNode? focusNode,
    required bool isDark,
    required Color primaryColor,
  }) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      readOnly: readOnly,
      keyboardType: keyboardType,
      onTap: onTap,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: isDark ? Colors.grey[400] : null),
        hintText: hint,
        hintStyle: TextStyle(color: isDark ? Colors.grey[600] : Colors.grey),
        prefixIcon: Icon(icon, color: isDark ? Colors.grey[400] : null),
        suffixText: suffixText,
        suffixIcon: suffixIcon,
        suffixStyle:
            TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primaryColor, width: 2),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      validator: validator,
      onChanged: onChanged,
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    _barcodeController.dispose();
    _nameController.dispose();
    _nameArController.dispose();
    _unitController.dispose();
    _categoryController.dispose();
    _brandController.dispose();
    _purchasePriceController.dispose();
    _sellingPriceController.dispose();
    _minQuantityController.dispose();
    _maxQuantityController.dispose();
    _productionDateController.dispose();
    _expiryDateController.dispose();
    _barcodeFocusNode.dispose();
    for (var controller in _warehouseQuantities.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('add_product'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
      ),
      body: Stack(
        children: [
          ResponsivePageContent(child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ElevatedButton.icon(
                    onPressed: _openSmartSearch,
                    icon: const Icon(Icons.search, size: 22),
                    label: Text('smart_search'.tr()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      elevation: isDark ? 2 : 4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? [
                                primaryColor.withValues(alpha: 0.9),
                                secondaryColor.withValues(alpha: 0.9)
                              ]
                            : [
                                primaryColor.withValues(alpha: 0.8),
                                secondaryColor.withValues(alpha: 0.8)
                              ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8)),
                        child: const Icon(Icons.currency_exchange,
                            color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('base_currency'.tr(),
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 12)),
                            Text(
                                '${settings.currencyCode} (${settings.currencySymbol})',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold)),
                          ]),
                    ]),
                  ),
                  _buildTextField(
                      controller: _codeController,
                      label: 'product_code'.tr(),
                      hint: 'auto_generated'.tr(),
                      icon: Icons.numbers,
                      readOnly: true,
                      isDark: isDark,
                      primaryColor: primaryColor),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                        child: _buildTextField(
                            controller: _productionDateController,
                            label: 'production_date'.tr(),
                            icon: Icons.calendar_today,
                            readOnly: true,
                            onTap: () => _selectDate(_productionDateController),
                            isDark: isDark,
                            primaryColor: primaryColor)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: _buildTextField(
                            controller: _expiryDateController,
                            label: 'expiry_date'.tr(),
                            icon: Icons.event,
                            readOnly: true,
                            onTap: () => _selectDate(_expiryDateController),
                            isDark: isDark,
                            primaryColor: primaryColor)),
                  ]),
                  const SizedBox(height: 16),
                  _buildTextField(
                      controller: _barcodeController,
                      focusNode: _barcodeFocusNode,
                      label: 'barcode'.tr(),
                      hint: 'scan_or_enter_barcode'.tr(),
                      icon: Icons.qr_code,
                      suffixIcon:
                          Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                            icon: Icon(Icons.qr_code_scanner,
                                color: Colors.teal.shade700),
                            onPressed: _openBarcodeScanner,
                            tooltip: 'scan_barcode'.tr()),
                        IconButton(
                            icon: Icon(Icons.auto_awesome,
                                color: Colors.deepPurple.shade400),
                            onPressed: _generateBarcode,
                            tooltip: 'generate_barcode'.tr()),
                      ]),
                      onChanged: _onBarcodeFieldChanged,
                      isDark: isDark,
                      primaryColor: primaryColor),
                  const SizedBox(height: 16),
                  _buildTextField(
                      controller: _nameController,
                      label: 'product_name_en'.tr(),
                      icon: Icons.inventory,
                      validator: (v) => v == null || v.isEmpty
                          ? 'product_name_required'.tr()
                          : null,
                      isDark: isDark,
                      primaryColor: primaryColor),
                  const SizedBox(height: 16),
                  _buildTextField(
                      controller: _nameArController,
                      label: 'product_name_ar'.tr(),
                      icon: Icons.inventory,
                      isDark: isDark,
                      primaryColor: primaryColor),
                  const SizedBox(height: 16),
                  _buildTextField(
                      controller: _unitController,
                      label: 'unit'.tr(),
                      hint: 'unit_hint'.tr(),
                      icon: Icons.scale,
                      isDark: isDark,
                      primaryColor: primaryColor),
                  const SizedBox(height: 16),
                  _buildBranchField(isDark, primaryColor),
                  const SizedBox(height: 16),
                  _buildWarehousesSection(isDark, primaryColor),
                  const SizedBox(height: 16),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    SizedBox(
                      width: 220,
                      child: DropdownButtonFormField<String>(
                        initialValue: _selectedCategoryId,
                        decoration: InputDecoration(
                          labelText: 'دليل الأصناف',
                          prefixIcon: const Icon(Icons.category),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        items: _productCategories.map((row) => DropdownMenuItem<String>(
                          value: row['id'].toString(), child: Text(row['name']?.toString() ?? ''))).toList(),
                        onChanged: (value) {
                          Map<String, dynamic>? selected;
                          for (final row in _productCategories) {
                            if (row['id']?.toString() == value) { selected = row; break; }
                          }
                          setState(() {
                            _selectedCategoryId = value;
                            _categoryController.text = selected?['name']?.toString() ?? '';
                          });
                        },
                      ),
                    ),
                    IconButton(
                      tooltip: 'إضافة مجموعة جديدة',
                      onPressed: _isSaving ? null : _createProductCategory,
                      icon: const Icon(Icons.create_new_folder_outlined),
                    ),
                    SizedBox(
                        width: 150,
                        child: _buildTextField(
                            controller: _brandController,
                            label: 'brand'.tr(),
                            hint: 'brand_hint'.tr(),
                            icon: Icons.branding_watermark,
                            isDark: isDark,
                            primaryColor: primaryColor)),
                  ]),
                  const SizedBox(height: 16),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    SizedBox(
                        width: 150,
                        child: _buildTextField(
                            controller: _purchasePriceController,
                            label: 'purchase_price'.tr(),
                            icon: Icons.shopping_cart,
                            suffixText: settings.currencySymbol,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            isDark: isDark,
                            primaryColor: primaryColor)),
                    SizedBox(
                        width: 150,
                        child: _buildTextField(
                            controller: _sellingPriceController,
                            label: 'selling_price'.tr(),
                            icon: Icons.sell,
                            suffixText: settings.currencySymbol,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            isDark: isDark,
                            primaryColor: primaryColor)),
                  ]),
                  const SizedBox(height: 16),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    SizedBox(
                        width: 150,
                        child: _buildTextField(
                            controller: _minQuantityController,
                            label: 'min_quantity'.tr(),
                            icon: Icons.warning_amber_rounded,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            isDark: isDark,
                            primaryColor: primaryColor)),
                    SizedBox(
                        width: 150,
                        child: _buildTextField(
                            controller: _maxQuantityController,
                            label: 'max_quantity'.tr(),
                            icon: Icons.storage,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            isDark: isDark,
                            primaryColor: primaryColor)),
                  ]),
                  const SizedBox(height: 24),
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(_error!,
                            style: const TextStyle(color: Colors.red),
                            textAlign: TextAlign.center)),
                  ElevatedButton(
                    onPressed: _isSaving ? null : _saveProduct,
                    style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                            primaryColor.withValues(alpha: 0.6),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        elevation: isDark ? 2 : 4),
                    child: _isSaving
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : Text('save'.tr(),
                            style: const TextStyle(
                                fontSize: 18, color: Colors.white)),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          )),
          if (_isLoading)
            Container(
                color: Colors.black.withValues(alpha: 0.3),
                child: Center(
                    child: CircularProgressIndicator(color: primaryColor))),
        ],
      ),
    );
  }
}