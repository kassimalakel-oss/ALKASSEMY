// lib/services/barcode_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:barcode_widget/barcode_widget.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'package:printing/printing.dart';

import '../config/supabase_config.dart';
import '../models/product_barcode_model.dart';
import 'pdf/base_pdf_generator.dart';

import 'package:easy_localization/easy_localization.dart';

class BarcodeService extends BasePdfGenerator {
  final SupabaseClient _supabase = SupabaseConfig.client;

  static String _cleanBarcode(String input) {
    return input.trim().replaceAll(RegExp(r'\s+'), '');
  }

  Future<ProductBarcodeModel?> findByBarcode({
    required String companyId,
    required String barcode,
  }) async {
    try {
      final cleanBarcode = barcode
          .trim()
          .replaceAll(RegExp(r'\s+'), '')
          .replaceAll(RegExp(r'[\n\r]+'), '');

      debugPrint(
          '🔍 [BarcodeService] البحث عن: "$cleanBarcode" للشركة: $companyId');

      final response = await _supabase
          .from('product_barcode_view')
          .select(
            'company_id, product_id, product_name, product_code, barcode, selling_price, quantity',
          )
          .eq('company_id', companyId)
          .eq('barcode', cleanBarcode)
          .maybeSingle();

      if (response != null) {
        debugPrint('✅ [BarcodeService] نجح البحث الدقيق!');
        return ProductBarcodeModel.fromJson(response);
      }

      final fallbackResponse = await _supabase
          .from('product_barcode_view')
          .select(
            'company_id, product_id, product_name, product_code, barcode, selling_price, quantity',
          )
          .eq('company_id', companyId)
          .ilike('barcode', cleanBarcode)
          .maybeSingle();

      if (fallbackResponse != null) {
        debugPrint('✅ [BarcodeService] نجح البحث غير الحساس للأحرف!');
        return ProductBarcodeModel.fromJson(fallbackResponse);
      }

      debugPrint('❌ [BarcodeService] فشل البحث بالباركود.');
      final allBarcodes = await _supabase
          .from('product_barcode_view')
          .select('barcode, product_name')
          .eq('company_id', companyId);

      if (allBarcodes.isEmpty) {
        debugPrint('barcode_no_data_in_system'.tr());
      } else {
        debugPrint('📊 [BarcodeService] الباركودات الموجودة في النظام:');
        for (var item in allBarcodes) {
          debugPrint('   - ${item['product_name']}: "${item['barcode']}"');
        }
      }

      return null;
    } catch (e) {
      debugPrint('❌ [BarcodeService] خطأ غير متوقع: $e');
      return null;
    }
  }

  Future<List<ProductBarcodeModel>> getBarcodes(String companyId) async {
    try {
      final response = await _supabase
          .from('product_barcode_view')
          .select(
            'product_id, product_name, product_code, barcode, selling_price',
          )
          .eq('company_id', companyId)
          .not('barcode', 'is', null)
          .order('product_name');

      return response
          .map((e) => ProductBarcodeModel.fromJson(e))
          .toList(growable: false);
    } catch (e) {
      debugPrint('❌ BarcodeService.getBarcodes: $e');
      return [];
    }
  }

  String generateBarcode(String companyId, String productCode) {
    final timestamp =
        DateTime.now().millisecondsSinceEpoch.toString().substring(7);

    return '2${companyId.substring(0, 4)}${productCode.padLeft(4, '0')}$timestamp'
        .substring(0, 13)
        .padRight(13, '0');
  }

  Future<bool> assignBarcode({
    required String productId,
    required String barcode,
  }) async {
    try {
      final cleanBarcode = _cleanBarcode(barcode);

      await _supabase.from('products').update({
        'barcode': cleanBarcode,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', productId);

      return true;
    } catch (e) {
      debugPrint('❌ BarcodeService.assignBarcode: $e');
      return false;
    }
  }

  Future<void> printBarcodes({
    required List<ProductBarcodeModel> products,
  }) async {
    final printableProducts = products.where((product) =>
        product.barcode != null && product.barcode!.trim().isNotEmpty).toList();
    if (printableProducts.isEmpty) {
      throw StateError('barcode_missing_data'.tr());
    }
    await BasePdfGenerator.loadArabicFonts();
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        textDirection: pdfTextDirection,
        build: (context) {
          final items = <pw.Widget>[];

          for (final product in printableProducts) {
            final barcode = product.barcode;
            final name = product.productName;
            final price = product.sellingPrice == null
                ? ''
                : product.sellingPrice.toString();

            if (barcode == null || barcode.isEmpty) continue;

            items.add(
              pw.Container(
                margin: const pw.EdgeInsets.all(8),
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey400),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Column(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    MlText(
                      name,
                      style: getTextStyle(fontSize: 10, bold: true),
                      textDirection: pdfTextDirection,
                    ),
                    pw.SizedBox(height: 4),
                    pw.BarcodeWidget(
                      barcode: Barcode.code128(),
                      data: barcode,
                      width: 150,
                      height: 50,
                    ),
                    pw.SizedBox(height: 4),
                    MlText(barcode, style: getTextStyle(fontSize: 8), textDirection: pdfTextDirection),
                    if (price.isNotEmpty)
                      MlText('$price ${'currency_yer'.tr()}', style: getTextStyle(fontSize: 9), textDirection: pdfTextDirection),
                  ],
                ),
              ),
            );
          }

          return [pw.Wrap(children: items)];
        },
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => doc.save());
  }

  Future<void> printSingleBarcode({
    required String barcode,
    required String productName,
    String? price,
  }) async {
    if (barcode.trim().isEmpty) {
      throw StateError('barcode_missing_data'.tr());
    }
    await BasePdfGenerator.loadArabicFonts();
    final doc = pw.Document();

    doc.addPage(
      pw.Page(
        pageFormat: const PdfPageFormat(100, 80),
        textDirection: pdfTextDirection,
        margin: const pw.EdgeInsets.all(8),
        build: (context) {
          return pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              MlText(productName, style: getTextStyle(fontSize: 8), textDirection: pdfTextDirection),
              pw.SizedBox(height: 4),
              pw.BarcodeWidget(
                barcode: Barcode.code128(),
                data: barcode,
                width: 80,
                height: 30,
              ),
              pw.SizedBox(height: 2),
              MlText(barcode, style: getTextStyle(fontSize: 6), textDirection: pdfTextDirection),
              if (price != null)
                MlText('$price ${'currency_yer'.tr()}', style: getTextStyle(fontSize: 7), textDirection: pdfTextDirection),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => doc.save());
  }
}
