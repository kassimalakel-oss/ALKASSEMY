// lib/screens/products/barcode_search_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../services/barcode_service.dart';
import '../../services/auth_service.dart';
import '../../utils/theme_helper.dart';
import '../../models/product_barcode_model.dart';
import 'package:easy_localization/easy_localization.dart';
import 'barcode_scanner_screen.dart'; // ✅ استيراد شاشة الكاميرا

class BarcodeSearchScreen extends StatefulWidget {
  const BarcodeSearchScreen({super.key});

  @override
  State<BarcodeSearchScreen> createState() => _BarcodeSearchScreenState();
}

class _BarcodeSearchScreenState extends State<BarcodeSearchScreen> {
  final _searchController = TextEditingController();
  final BarcodeService _barcodeService = BarcodeService();

  ProductBarcodeModel? _result;
  bool _isSearching = false;
  String? _error;

  // ✅ دالة البحث (كما هي)
  Future<void> _search(String barcode) async {
    if (barcode.isEmpty) return;

    setState(() {
      _isSearching = true;
      _error = null;
      _result = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId == null) {
        setState(() => _error = 'company_not_found');
        return;
      }

      final product = await _barcodeService.findByBarcode(
        companyId: companyId,
        barcode: barcode,
      );

      if (mounted) {
        setState(() {
          _result = product;
          _isSearching = false;
          if (product == null) _error = 'no_product_found';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isSearching = false;
        });
      }
    }
  }

  // ✅ دالة فتح الكاميرا
  Future<void> _openScanner() async {
    // استخدام Navigator.pushNamedAndRemoveUntil ليس ضرورياً، نستخدم push للحصول على نتيجة
    final scannedBarcode = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const BarcodeScannerScreen()),
    );

    // إذا رجع المستخدم برقم باركود
    if (scannedBarcode != null && scannedBarcode.isNotEmpty) {
      _searchController.text = scannedBarcode; // وضع الرقم في الحقل
      _search(scannedBarcode); // البحث فوراً
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('barcode_search'.tr()),
        backgroundColor: pc,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // ✅ تعديل حقل البحث: إضافة زر الكاميرا
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontSize: 18),
                    decoration: InputDecoration(
                      labelText: 'lbl_أدخل_رقم_الباركود_أو_امسحه'.tr(),
                      prefixIcon: const Icon(Icons.qr_code),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      filled: true,
                      fillColor:
                          isDark ? const Color(0xFF2C2C2C) : Colors.white,
                    ),
                    onSubmitted: (value) => _search(value.trim()),
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 12),
                // ✅ زر الكاميرا الجديد
                Container(
                  height: 56,
                  width: 56,
                  decoration: BoxDecoration(
                    color: pc,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.camera_alt, color: Colors.white),
                    iconSize: 30,
                    onPressed: _openScanner,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            // ✅ باقي الملف كما هو (عرض النتائج والأخطاء)
            if (_isSearching)
              const CircularProgressIndicator()
            else if (_result != null)
              _buildResultCard(isDark)
            else if (_error != null)
              _buildErrorCard(),
          ],
        ),
      ),
    );
  }

  // ✅ دالة عرض النتيجة (تستخدم الـ Model بشكل آمن)
  Widget _buildResultCard(bool isDark) {
    final product = _result!;
    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green, size: 24),
                const SizedBox(width: 8),
                Text('lbl_تم_العثور_على_المنتج'.tr(),
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.green)),
              ],
            ),
            const SizedBox(height: 12),
            _buildInfoRow('_pdf_fragment_0032'.tr(), product.productName),
            _buildInfoRow('tr_local_8272b4'.tr(), product.productCode),
            _buildInfoRow('barcode'.tr(), product.barcode ?? ''),
            if (product.sellingPrice != null)
              _buildInfoRow('_pdf_dynamic_label_0090'.tr(), '${product.sellingPrice}'),
            if (product.quantity != null)
              _buildInfoRow('stockNotifications'.tr(), '${product.quantity}'),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
          Text(value,
              style:
                  const TextStyle(fontWeight: FontWeight.w500, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildErrorCard() {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            Text(_error ?? '', style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
    );
  }
}