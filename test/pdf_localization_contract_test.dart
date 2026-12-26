import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const locales = ['ar', 'en', 'fr', 'es'];
  const pdfGenerators = [
    'balance_sheet_pdf_generator.dart',
    'cash_flow_pdf_generator.dart',
    'employee_statement_pdf_generator.dart',
    'income_statement_pdf_generator.dart',
    'invoice_pdf_generator.dart',
    'journal_pdf_generator.dart',
    'ledger_pdf_generator.dart',
    'party_statement_pdf_generator.dart',
    'payment_pdf_generator.dart',
    'pos_session_pdf_generator.dart',
    'purchase_report_pdf_generator.dart',
    'sales_report_pdf_generator.dart',
    'statement_pdf_generator.dart',
    'trial_balance_pdf_generator.dart',
    'voucher_pdf_generator.dart',
    'warehouse_report_pdf_generator.dart',
  ];

  test('all locale files have identical translation keys and no empty values', () {
    final maps = locales.map((locale) => jsonDecode(
      File('assets/translations/$locale.json').readAsStringSync(),
    ) as Map<String, dynamic>).toList();
    final expectedKeys = maps.first.keys.toSet();
    for (var i = 0; i < maps.length; i++) {
      expect(maps[i].keys.toSet(), expectedKeys, reason: locales[i]);
      expect(maps[i].entries.where((entry) => entry.key != '_________________' && (entry.value is! String || (entry.value as String).trim().isEmpty)), isEmpty, reason: locales[i]);
    }
  });

  test('PDF generators use the active locale text direction', () {
    final base = File('lib/services/pdf/base_pdf_generator.dart').readAsStringSync();
    expect(base, contains('get pdfTextDirection'));
    expect(base, contains('Intl.getCurrentLocale()'));
    expect(base, isNot(contains('textDirection: pw.TextDirection.rtl')));

    for (final name in pdfGenerators) {
      final source = File('lib/services/pdf/$name').readAsStringSync();
      expect(source, isNot(contains('pw.TextDirection.rtl')), reason: name);
      expect(source, contains('pdfTextDirection'), reason: name);
    }
  });

  test('cash flow print reads settings without listening outside build', () {
    final source = File('lib/screens/reports/cash_flow_screen.dart').readAsStringSync();
    expect(source, contains('Provider.of<SettingsProvider>(context, listen: false)'));
    expect(source, contains('final settings = context.watch<SettingsProvider>();'));
    expect(source, isNot(contains('SettingsProvider get _settings => context.settingsProvider')));
  });

  test('barcode printing rejects empty jobs and reports failures to the user', () {
    final service = File('lib/services/barcode_service.dart').readAsStringSync();
    final screen = File('lib/screens/products/barcode_print_screen.dart').readAsStringSync();
    expect(service, contains('if (printableProducts.isEmpty)'));
    expect(service, contains("StateError('barcode_missing_data'.tr())"));
    expect(screen, contains("'print_error'.tr()"));
    expect(screen, contains('if (!context.mounted) return;'));
  });

  test('barcode print preview uses explicit localized labels', () {
    final source = File('lib/screens/products/barcode_print_screen.dart').readAsStringSync();
    expect(source, contains("'barcode_preview_title'.tr()"));
    expect(source, contains("'currency_yer'.tr()"));
    expect(source, isNot(contains('lbl_معاينة_الباركود')));
    expect(source, isNot(contains('lbl_ريال')));
  });

  test('barcode PDFs load Arabic fonts and use locale-aware direction', () {
    final source = File('lib/services/barcode_service.dart').readAsStringSync();
    expect(source, contains('class BarcodeService extends BasePdfGenerator'));
    expect(source, contains('BasePdfGenerator.loadArabicFonts()'));
    expect(source, contains('textDirection: pdfTextDirection'));
    expect(source, contains("'currency_yer'.tr()"));
    expect(source, isNot(contains(' ر.ي')));
  });

  test('warehouse and statement PDF labels are localized', () {
    final warehouse = File('lib/services/pdf/warehouse_report_pdf_generator.dart').readAsStringSync();
    for (final key in ['pdf_date', 'pdf_type', 'pdf_incoming', 'pdf_outgoing', 'pdf_balance', 'pdf_display_currency', 'pdf_product_count', 'pdf_low_stock', 'pdf_out_of_stock', 'pdf_unit', 'pdf_warehouse']) {
      expect(warehouse, contains("'$key'.tr()"), reason: key);
    }
    final party = File('lib/services/pdf/party_statement_pdf_generator.dart').readAsStringSync();
    final pos = File('lib/services/pdf/pos_session_pdf_generator.dart').readAsStringSync();
    final trial = File('lib/services/pdf/trial_balance_pdf_generator.dart').readAsStringSync();
    expect(party, contains("'pdf_transaction_count'.tr("));
    expect(pos, contains("'pdf_cash_balanced'.tr()"));
    expect(trial, contains("'pdf_balanced'.tr()"));
  });

  test('warehouse exporter uses the same shared PDF generator contract', () {
    final source = File('lib/services/pdf/warehouse_report_exporter.dart').readAsStringSync();
    expect(source, contains('Provider.of<SettingsProvider>(context, listen: false)'));
    expect(source, contains('Printing.layoutPdf('));
    expect(source, contains('Printing.sharePdf('));
  });

  test('POS receipt has real PDF generation and separate print/share actions', () {
    final source = File('lib/screens/pos/pos_receipt_screen.dart').readAsStringSync();
    expect(source, contains('final pdf = pw.Document('));
    expect(source, contains('return pdf.save();'));
    expect(source, contains('Printing.layoutPdf('));
    expect(source, contains('Printing.sharePdf('));
    expect(source, isNot(contains('Uint8List(0)')));
  });

  test('POS receipt labels are translated for every supported locale', () async {
    const expected = {
      'ar': {
        'pos_receipt': 'إيصال نقطة البيع',
        'receipt_number': 'رقم الإيصال',
        'cashier': 'أمين الصندوق',
        'product_name': 'اسم المنتج',
        'qty': 'الكمية',
        'generated_by_system': 'تم الإنشاء بواسطة نظام ALQASEMYSOFT',
        'share_error': 'تعذّرت مشاركة الإيصال',
        'tr_local_a293c3': 'ر.ي',
        'lbl_الصندوق_المالي': 'الصندوق المالي',
        'lbl_معاينة_الباركود': 'معاينة الباركود',
        'barcode_no_data_in_system': 'لا توجد بيانات باركود في النظام',
        'currency_yer': 'ر.ي',
        'barcode_preview_title': 'معاينة الباركود',
        'barcode_missing_data': 'لا توجد رموز باركود صالحة للطباعة',
        'pdf_date': 'التاريخ',
        'pdf_type': 'النوع',
        'pdf_incoming': 'وارد',
        'pdf_outgoing': 'صادر',
        'pdf_balance': 'الرصيد',
        'pdf_display_currency': 'العملة المعروضة: :code (:symbol)',
        'pdf_product_count': 'عدد المنتجات',
        'pdf_low_stock': 'منخفضة المخزون',
        'pdf_out_of_stock': 'نفد المخزون',
        'pdf_unit': 'الوحدة',
        'pdf_warehouse': 'المخزن',
        'pdf_transaction_count': 'عدد الحركات: :count',
        'pdf_cash_balanced': 'النقدية متطابقة',
        'pdf_balanced': 'متوازن',
      },
      'en': {
        'pos_receipt': 'Point of Sale Receipt',
        'receipt_number': 'Receipt number',
        'cashier': 'Cashier',
        'product_name': 'Product name',
        'qty': 'Quantity',
        'generated_by_system': 'Generated by ALQASEMYSOFT',
        'share_error': 'Unable to share the receipt',
        'tr_local_a293c3': 'YER',
        'lbl_الصندوق_المالي': 'Cash box',
        'lbl_معاينة_الباركود': 'Barcode preview',
        'barcode_no_data_in_system': 'No barcode data was found in the system',
        'currency_yer': 'YER',
        'barcode_preview_title': 'Vista previa del código de barras',
        'barcode_missing_data': 'No hay códigos de barras válidos para imprimir',
        'barcode_preview_title': 'Aperçu du code-barres',
        'barcode_missing_data': 'Aucun code-barres valide à imprimer',
        'barcode_preview_title': 'Barcode preview',
        'barcode_missing_data': 'There are no valid barcodes to print',
        'pdf_date': 'Date',
        'pdf_type': 'Type',
        'pdf_incoming': 'Incoming',
        'pdf_outgoing': 'Outgoing',
        'pdf_balance': 'Balance',
        'pdf_display_currency': 'Display currency: :code (:symbol)',
        'pdf_product_count': 'Product count',
        'pdf_low_stock': 'Low stock',
        'pdf_out_of_stock': 'Out of stock',
        'pdf_unit': 'Unit',
        'pdf_warehouse': 'Warehouse',
        'pdf_transaction_count': 'Transaction count: :count',
        'pdf_cash_balanced': 'Cash matches',
        'pdf_balanced': 'Balanced',
      },
      'fr': {
        'pos_receipt': 'Reçu du point de vente',
        'receipt_number': 'Numéro du reçu',
        'cashier': 'Caissier',
        'product_name': 'Nom du produit',
        'qty': 'Quantité',
        'generated_by_system': 'Généré par ALQASEMYSOFT',
        'share_error': 'Impossible de partager le reçu',
        'tr_local_a293c3': 'YER',
        'lbl_الصندوق_المالي': 'Caisse',
        'lbl_معاينة_الباركود': 'Aperçu du code-barres',
        'barcode_no_data_in_system': 'Aucune donnée de code-barres n’a été trouvée dans le système',
        'currency_yer': 'YER',
        'pdf_date': 'Date',
        'pdf_type': 'Type',
        'pdf_incoming': 'Entrée',
        'pdf_outgoing': 'Sortie',
        'pdf_balance': 'Solde',
        'pdf_display_currency': 'Devise affichée : :code (:symbol)',
        'pdf_product_count': 'Nombre de produits',
        'pdf_low_stock': 'Stock faible',
        'pdf_out_of_stock': 'Rupture de stock',
        'pdf_unit': 'Unité',
        'pdf_warehouse': 'Entrepôt',
        'pdf_transaction_count': 'Nombre de mouvements : :count',
        'pdf_cash_balanced': 'La caisse est équilibrée',
        'pdf_balanced': 'Équilibré',
      },
      'es': {
        'pos_receipt': 'Recibo del punto de venta',
        'receipt_number': 'Número del recibo',
        'cashier': 'Cajero',
        'product_name': 'Nombre del producto',
        'qty': 'Cantidad',
        'generated_by_system': 'Generado por ALQASEMYSOFT',
        'share_error': 'No se pudo compartir el recibo',
        'tr_local_a293c3': 'YER',
        'lbl_الصندوق_المالي': 'Caja',
        'lbl_معاينة_الباركود': 'Vista previa del código de barras',
        'barcode_no_data_in_system': 'No se encontraron datos de códigos de barras en el sistema',
        'currency_yer': 'YER',
        'pdf_date': 'Fecha',
        'pdf_type': 'Tipo',
        'pdf_incoming': 'Entrada',
        'pdf_outgoing': 'Salida',
        'pdf_balance': 'Saldo',
        'pdf_display_currency': 'Moneda mostrada: :code (:symbol)',
        'pdf_product_count': 'Cantidad de productos',
        'pdf_low_stock': 'Stock bajo',
        'pdf_out_of_stock': 'Agotado',
        'pdf_unit': 'Unidad',
        'pdf_warehouse': 'Almacén',
        'pdf_transaction_count': 'Número de movimientos: :count',
        'pdf_cash_balanced': 'El efectivo cuadra',
        'pdf_balanced': 'Equilibrado',
      },
    };

    for (final locale in locales) {
      final translations = jsonDecode(
        File('assets/translations/$locale.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      for (final entry in expected[locale]!.entries) {
        expect(translations[entry.key], entry.value,
            reason: '$locale:${entry.key}');
      }
    }
  });
}
