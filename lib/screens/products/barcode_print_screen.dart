// lib/screens/products/barcode_print_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:barcode_widget/barcode_widget.dart';
import '../../services/barcode_service.dart';
import '../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class BarcodePrintScreen extends StatelessWidget {
  final String barcode;
  final String productName;
  final String? price;

  const BarcodePrintScreen({
    super.key,
    required this.barcode,
    required this.productName,
    this.price,
  });

  @override
  Widget build(BuildContext context) {
    final pc = ThemeHelper.primaryColor;
    final barcodeService = BarcodeService();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text('barcode_preview_title'.tr()),
        backgroundColor: pc,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.print, color: Colors.white),
            onPressed: () async {
              try {
                await barcodeService.printSingleBarcode(
                  barcode: barcode,
                  productName: productName,
                  price: price,
                );
              } catch (error) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${'print_error'.tr()}: $error'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(productName,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.black)),
            const SizedBox(height: 24),
            BarcodeWidget(
              barcode: Barcode.code128(),
              data: barcode,
              width: 300,
              height: 100,
              drawText: true,
            ),
            const SizedBox(height: 16),
            Text(barcode,
                style: TextStyle(fontSize: 14, color: Colors.grey[600])),
            if (price != null) ...[
              const SizedBox(height: 8),
              Text('$price ${'currency_yer'.tr()}',
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Colors.black)),
            ],
          ],
        ),
      ),
    );
  }
}
