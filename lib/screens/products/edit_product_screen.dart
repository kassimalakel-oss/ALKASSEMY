// lib/screens/products/edit_product_screen.dart
// ============================================================
// 🔧 نسخة مُصحَّحة:
// 1. quantity: للعرض فقط (readOnly) — الرصيد يُدار من حركات
//    المخزون (شراء/بيع/تسوية)، وليس بتحرير رقم في هذه الشاشة.
//    درع updateProduct يرفض quantity أصلاً — الآن الواجهة صادقة
//    مع المستخدم بدل أن تُظهر حقلاً يُتجاهل بصمت.
// 2. code: مقفل بعد الإنشاء — الكود مفتاح مرتبط بكل الحركات
//    (معيار ERP) ومحمي بفهرس فريد (company_id, code).
// ============================================================
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/product_service.dart';
import '../../models/product_model.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/products/product_uom_management_card.dart';
import '../dashboard/workspace_navigation_scope.dart';

class EditProductScreen extends StatefulWidget {
  final ProductModel product;
  const EditProductScreen({super.key, required this.product});

  @override
  State<EditProductScreen> createState() => _EditProductScreenState();
}

class _EditProductScreenState extends State<EditProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _nameController = TextEditingController();
  final _nameArController = TextEditingController();
  final _unitController = TextEditingController();
  final _purchasePriceController = TextEditingController();
  final _sellingPriceController = TextEditingController();
  // 🔧 quantity يبقى كـ controller (للعرض) — لكن readOnly بالواجهة
  final _quantityController = TextEditingController();
  final _minQuantityController = TextEditingController();
  final _maxQuantityController = TextEditingController();

  bool _isSaving = false;
  String? _error;

  final ProductService _productService = ProductService();

  @override
  void initState() {
    super.initState();
    _initializeControllers();
  }

  void _initializeControllers() {
    _codeController.text = widget.product.code;
    _barcodeController.text = widget.product.barcode ?? '';
    _nameController.text = widget.product.name;
    _nameArController.text = widget.product.nameAr ?? '';
    _unitController.text = widget.product.unit;
    _purchasePriceController.text = widget.product.purchasePrice.toString();
    _sellingPriceController.text = widget.product.sellingPrice.toString();
    _quantityController.text = widget.product.quantity.toString();
    _minQuantityController.text = widget.product.minQuantity.toString();
    _maxQuantityController.text = widget.product.maxQuantity.toString();
  }

  Future<void> _updateProduct() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final data = {
        // 🔧 (محذوف) 'code' — مقفل بعد الإنشاء (مفتاح الحركات)
        'barcode':
            _barcodeController.text.isNotEmpty ? _barcodeController.text : null,
        'name': _nameController.text,
        'name_ar':
            _nameArController.text.isNotEmpty ? _nameArController.text : null,
        'unit':
            _unitController.text.isNotEmpty ? _unitController.text : 'piece',
        'purchase_price': double.tryParse(_purchasePriceController.text) ?? 0,
        if (widget.product.purchasePriceCurrencyCode != null)
          'purchase_price_currency_code': widget.product.purchasePriceCurrencyCode,
        'selling_price': double.tryParse(_sellingPriceController.text) ?? 0,
        // 🔧 (محذوف) 'quantity' — الرصيد من الحركات فقط.
        //    (درع updateProduct كان سيرفضه بصمت — الآن غير مرسل أصلاً)
        'min_quantity': double.tryParse(_minQuantityController.text) ?? 0,
        'max_quantity': double.tryParse(_maxQuantityController.text) ?? 0,
      };

      final updated =
          await _productService.updateProduct(widget.product.id!, data);

      if (updated != null && mounted) {
        final message = updated.hasOfflineSyncConflict
            ? 'product_sync_conflict'.tr()
            : updated.isOfflinePendingSync
                ? 'product_sync_update_pending'.tr()
                : 'product_updated'.tr();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(message),
            backgroundColor: updated.hasOfflineSyncConflict
                ? Colors.orange.shade800
                : updated.isOfflinePendingSync
                    ? Colors.blueGrey
                    : Colors.green));
        final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteProduct() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('delete_product'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Text(
            '${'confirm_delete_product'.tr()}: ${widget.product.name}?',
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('cancel'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54))),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('delete'.tr(),
                  style: const TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm == true) {
      final success = await _productService.deleteProduct(widget.product.id!);
      if (success && mounted) {
        final syncState =
            await _productService.getProductSyncState(
              widget.product.id!,
              companyId: widget.product.companyId,
              branchId: widget.product.branchId ?? '');
        if (!mounted) return;
        final message = syncState['conflict'] == true
            ? 'product_sync_conflict'.tr()
            : syncState['pending'] == true
                ? 'product_sync_delete_pending'.tr()
                : 'product_deleted'.tr();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(message),
            backgroundColor: syncState['conflict'] == true
                ? Colors.orange.shade800
                : syncState['pending'] == true
                    ? Colors.blueGrey
                    : Colors.green));
        final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
      }
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _barcodeController.dispose();
    _nameController.dispose();
    _nameArController.dispose();
    _unitController.dispose();
    _purchasePriceController.dispose();
    _sellingPriceController.dispose();
    _quantityController.dispose();
    _minQuantityController.dispose();
    _maxQuantityController.dispose();
    super.dispose();
  }

  Widget _buildTextField(
      {required TextEditingController controller,
      required String label,
      required IconData icon,
      String? suffixText,
      String? hint,
      TextInputType? keyboardType,
      bool readOnly = false,
      String? Function(String?)? validator,
      required bool isDark,
      required Color primaryColor}) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      readOnly: readOnly,
      style: TextStyle(
          color: readOnly
              ? (isDark ? Colors.grey[500] : Colors.grey[600]) // حقل مقفل
              : (isDark ? Colors.white : Colors.black87)),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: isDark ? Colors.grey[400] : null),
        hintText: hint,
        hintStyle: TextStyle(color: isDark ? Colors.grey[600] : Colors.grey),
        prefixIcon: Icon(icon, color: isDark ? Colors.grey[400] : null),
        suffixText: suffixText,
        suffixStyle:
            TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
                color: isDark ? Colors.grey[700]! : Colors.grey[300]!)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: primaryColor, width: 2)),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      validator: readOnly ? null : validator, // المقفل لا يحتاج تحققاً
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('${'edit_product'.tr()}: ${widget.product.name}'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: _deleteProduct,
              tooltip: 'delete_product'.tr()),
        ],
      ),
      body: ResponsivePageContent(child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
            key: _formKey,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.product.hasOfflineSyncConflict ||
                      widget.product.isOfflinePendingSync)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: widget.product.hasOfflineSyncConflict
                            ? Colors.orange.withValues(alpha: 0.12)
                            : Colors.blueGrey.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: widget.product.hasOfflineSyncConflict
                              ? Colors.orange.withValues(alpha: 0.45)
                              : Colors.blueGrey.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            widget.product.hasOfflineSyncConflict
                                ? Icons.sync_problem
                                : Icons.cloud_upload_outlined,
                            color: widget.product.hasOfflineSyncConflict
                                ? Colors.orange.shade800
                                : Colors.blueGrey,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.product.hasOfflineSyncConflict
                                  ? 'product_sync_conflict'.tr()
                                  : 'product_sync_pending'.tr(),
                              style: TextStyle(
                                color: widget.product.hasOfflineSyncConflict
                                    ? Colors.orange.shade900
                                    : Theme.of(context).colorScheme.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  // 🆕 لافتة إرشادية: الرصيد من الحركات
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: Colors.blue.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline,
                            color: Colors.blue.shade700, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'current_stock_managed_by_movements'.tr(),
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.blue.shade100
                                  : Colors.blue.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 🔧 الكود: مقفل بعد الإنشاء (مفتاح الحركات)
                  _buildTextField(
                      controller: _codeController,
                      label: 'product_code'.tr(),
                      hint: 'code_locked_after_creation'.tr(),
                      icon: Icons.numbers,
                      readOnly: true,
                      isDark: isDark,
                      primaryColor: primaryColor),
                  const SizedBox(height: 16),
                  _buildTextField(
                      controller: _barcodeController,
                      label: 'barcode'.tr(),
                      icon: Icons.qr_code,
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
                      icon: Icons.scale,
                      isDark: isDark,
                      primaryColor: primaryColor),
                  const SizedBox(height: 8),
                  ProductUomManagementCard(
                    companyId: widget.product.companyId,
                    productId: widget.product.id!,
                    baseUnitName: widget.product.unit,
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                        child: _buildTextField(
                            controller: _purchasePriceController,
                            label: 'purchase_price'.tr(),
                            icon: Icons.shopping_cart,
                            keyboardType: TextInputType.number,
                            isDark: isDark,
                            primaryColor: primaryColor)),
                    const SizedBox(width: 16),
                    Expanded(
                        child: _buildTextField(
                            controller: _sellingPriceController,
                            label: 'selling_price'.tr(),
                            icon: Icons.sell,
                            keyboardType: TextInputType.number,
                            isDark: isDark,
                            primaryColor: primaryColor)),
                  ]),
                  const SizedBox(height: 16),
                  Row(children: [
                    // 🔧 الرصيد الحالي: عرض فقط (readOnly)
                    //    يُدار من: فاتورة شراء / مرتجع / تسوية جرد
                    Expanded(
                        child: _buildTextField(
                            controller: _quantityController,
                            label: 'current_quantity'.tr(),
                            icon: Icons.production_quantity_limits,
                            keyboardType: TextInputType.number,
                            readOnly: true,
                            isDark: isDark,
                            primaryColor: primaryColor)),
                    const SizedBox(width: 16),
                    Expanded(
                        child: _buildTextField(
                            controller: _minQuantityController,
                            label: 'min_quantity'.tr(),
                            icon: Icons.warning,
                            keyboardType: TextInputType.number,
                            isDark: isDark,
                            primaryColor: primaryColor)),
                    const SizedBox(width: 16),
                    Expanded(
                        child: _buildTextField(
                            controller: _maxQuantityController,
                            label: 'max_quantity'.tr(),
                            icon: Icons.storage,
                            keyboardType: TextInputType.number,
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
                    onPressed: _isSaving ? null : _updateProduct,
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
                        : Text('save_changes'.tr(),
                            style: const TextStyle(
                                fontSize: 18, color: Colors.white)),
                  ),
                  const SizedBox(height: 16),
                ])),
      )),
    );
  }
}