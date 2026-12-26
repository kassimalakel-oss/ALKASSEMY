// lib/screens/products/barcode_management_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/barcode_service.dart';
import '../../services/auth_service.dart';
import '../../utils/theme_helper.dart';
import '../../models/product_barcode_model.dart'; // ✅ استيراد الموديل

class BarcodeManagementScreen extends StatefulWidget {
  const BarcodeManagementScreen({super.key});

  @override
  State<BarcodeManagementScreen> createState() =>
      _BarcodeManagementScreenState();
}

class _BarcodeManagementScreenState extends State<BarcodeManagementScreen> {
  final BarcodeService _barcodeService = BarcodeService();

  // ✅ تصحيح النوع هنا
  List<ProductBarcodeModel> _barcodes = [];
  bool _isLoading = true;
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _loadBarcodes();
  }

  Future<void> _loadBarcodes() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final barcodes = await _barcodeService.getBarcodes(companyId);
        if (mounted) {
          setState(() {
            _barcodes = barcodes;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _printSelected() async {
    // ✅ استخدام productId للمقارنة
    final selected =
        _barcodes.where((b) => _selectedIds.contains(b.productId)).toList();

    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('lbl_اختر_منتجات_للطباعة'.tr()),
            backgroundColor: Colors.orange),
      );
      return;
    }
    await _barcodeService.printBarcodes(products: selected);
  }

  // ✅ تحديث دالة الطباعة الفردية لتقبل ProductBarcodeModel
  Future<void> _printSingle(ProductBarcodeModel product) async {
    final barcode = product.barcode;
    if (barcode == null) return;

    await _barcodeService.printSingleBarcode(
      barcode: barcode,
      productName: product.productName,
      price: product.sellingPrice?.toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('barcode_management'.tr()),
        backgroundColor: pc,
        foregroundColor: Colors.white,
        actions: [
          if (_selectedIds.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.print, color: Colors.white),
              onPressed: _printSelected,
              tooltip: 'print_selected'.tr(),
            ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadBarcodes,
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _barcodes.isEmpty
              ? Center(child: Text('no_barcodes'.tr()))
              : ListView.builder(
                  padding: const EdgeInsets.all(8),
                  itemCount: _barcodes.length,
                  itemBuilder: (context, index) {
                    final product = _barcodes[index];
                    // ✅ استخدام productId للمقارنة
                    final isSelected = _selectedIds.contains(product.productId);

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      color: isSelected
                          ? pc.withValues(alpha: 0.1)
                          : (isDark ? ThemeHelper.darkCard : Colors.white),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: isSelected
                            ? BorderSide(color: pc, width: 2)
                            : BorderSide.none,
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: pc.withValues(alpha: 0.1),
                          child: const Icon(Icons.qr_code, color: Colors.blue),
                        ),
                        // ✅ استخدام productName
                        title: Text(product.productName,
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87)),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ✅ استخدام barcode و productCode
                            Text('${'lbl_الباركود'.tr()}: ${product.barcode ?? ''}'),
                            Text('${'lbl_الرمز'.tr()}: ${product.productCode}'),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.print, color: Colors.blue),
                              onPressed: () => _printSingle(product),
                              tooltip: 'print'.tr(),
                            ),
                            Checkbox(
                              value: isSelected,
                              onChanged: (v) {
                                setState(() {
                                  if (v == true) {
                                    _selectedIds.add(product.productId);
                                  } else {
                                    _selectedIds.remove(product.productId);
                                  }
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
