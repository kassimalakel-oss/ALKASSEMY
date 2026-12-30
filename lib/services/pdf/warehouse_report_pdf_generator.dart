// lib/services/pdf/warehouse_report_pdf_generator.dart
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import '../../providers/settings_provider.dart';
import 'base_pdf_generator.dart';

import 'package:easy_localization/easy_localization.dart';
class WarehouseReportPdfGenerator extends BasePdfGenerator {
  // ============================================================
  // 📊 تقرير جرد المخازن (مع دعم العملة)
  // ============================================================
  Future<Uint8List> generateWarehouseInventoryReport({
    required List<Map<String, dynamic>> warehouseData,
    required Map<String, dynamic> summary,
    required SettingsProvider settingsProvider,
    String? warehouseName,
    bool groupProducts = true,
    String? currencyCode,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    final company = getCompanyDataFromSettings(settingsProvider);
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo(); // ✅ جلب الشعار
    final pdf = createPdfDocument();

    // ✅ استخدام العملة المحددة
    final displayCurrency = currencyCode ?? settingsProvider.currencyCode;
    final currencySymbol = settingsProvider.currencySymbol; // ✅ التعديل هنا

    final displayData =
        groupProducts ? _groupInventoryData(warehouseData) : warehouseData;

    pdf.addPage(
      pw.MultiPage(
        maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4.landscape,
        margin: BasePdfGenerator.pdfPageMargin,
        textDirection: pdfTextDirection,
        header: (ctx) => buildHeader(
          title: '_pdf_dynamic_label_0186'.tr(),
          subtitle: warehouseName ?? '_pdf_dynamic_label_0206'.tr(),
          company: company,
          branch: branch,
          logo: logo, // ✅ تمرير الشعار
        ),
        footer: (ctx) => buildFooter(ctx, user: user),
        build: (context) => [
          _buildCurrencyInfo(displayCurrency, currencySymbol),
          pw.SizedBox(height: 12),
          _buildSummaryRow2(summary, currencySymbol),
          pw.SizedBox(height: 16),
          _buildRtlTable(
            headers: [
              '_pdf_dynamic_label_0147'.tr(),
              '_pdf_dynamic_label_0133'.tr(),
              '_pdf_dynamic_label_0121'.tr(),
              '_pdf_dynamic_label_0245'.tr(),
              '_pdf_fragment_0155'.tr(),
              '_pdf_dynamic_label_0293'.tr(),
              '_pdf_dynamic_label_0076'.tr(),
              '_pdf_dynamic_label_0063'.tr()
            ],
            data: displayData
                .map((item) => [
                      _safeString(item['product_name']),
                      _safeString(item['warehouse_name']),
                      '${(item['quantity'] as num?)?.toStringAsFixed(2) ?? '0'} ${_safeString(item['product_unit'])}',
                      formatCurrencyDynamic(
                        (item['purchase_price'] as num?)?.toDouble() ?? 0,
                        currencySymbol,
                      ),
                      formatCurrencyDynamic(
                        (item['total_cost'] as num?)?.toDouble() ?? 0,
                        currencySymbol,
                      ),
                      formatCurrencyDynamic(
                        (item['total_sales_value'] as num?)?.toDouble() ?? 0,
                        currencySymbol,
                      ),
                      formatCurrencyDynamic(
                        (item['expected_profit'] as num?)?.toDouble() ??
                            ((item['total_sales_value'] as num?)?.toDouble() ??
                                    0) -
                                ((item['total_cost'] as num?)?.toDouble() ?? 0),
                        currencySymbol,
                      ),
                      _getStockStatusText(_safeString(item['stock_status'])),
                    ])
                .toList(),
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                buildAmountRow(
                    '_pdf_dynamic_label_0018'.tr(),
                    formatCurrencyDynamic(
                      (summary['total_cost'] as num?)?.toDouble() ?? 0,
                      currencySymbol,
                    )),
                buildAmountRow(
                    '_pdf_fragment_0019'.tr(),
                    formatCurrencyDynamic(
                      (summary['total_sales_value'] as num?)?.toDouble() ?? 0,
                      currencySymbol,
                    ),
                    color: PdfColors.green),
                buildAmountRow(
                    '_pdf_dynamic_label_0077'.tr(),
                    formatCurrencyDynamic(
                      (summary['total_expected_profit'] as num?)?.toDouble() ??
                          0,
                      currencySymbol,
                    ),
                    isTotal: true,
                    color: PdfColors.purple),
              ],
            ),
          ),
          pw.SizedBox(height: 20),
          _buildSignature(),
        ],
      ),
    );

    return pdf.save();
  }

  // ============================================================
  // 📊 بطاقة مخزون (مع دعم العملة)
  // ============================================================
  Future<Uint8List> generateWarehouseStockCard({
    required Map<String, dynamic> stockCard,
    required SettingsProvider settingsProvider,
    String? currencyCode,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    final company = getCompanyDataFromSettings(settingsProvider);
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo(); // ✅ جلب الشعار
    final pdf = createPdfDocument();
    final product = stockCard['product'] as Map<String, dynamic>?;
    final warehouse = stockCard['warehouse'] as Map<String, dynamic>?;
    final movements =
        (stockCard['movements'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final summary = stockCard['summary'] as Map<String, dynamic>?;

    // ✅ استخدام العملة المحددة
    final displayCurrency = currencyCode ?? settingsProvider.currencyCode;
    final currencySymbol = settingsProvider.currencySymbol; // ✅ التعديل هنا

    pdf.addPage(
      pw.MultiPage(
        maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4.landscape,
        margin: BasePdfGenerator.pdfPageMargin,
        textDirection: pdfTextDirection,
        header: (ctx) => buildHeader(
          title: '_pdf_dynamic_label_0157'.tr(),
          subtitle:
              '${_safeString(product?['name'])} - ${_safeString(warehouse?['name'])}',
          company: company,
          branch: branch,
          logo: logo, // ✅ تمرير الشعار
        ),
        footer: (ctx) => buildFooter(ctx, user: user),
        build: (context) => [
          _buildCurrencyInfo(displayCurrency, currencySymbol),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Row(
              crossAxisAlignment: pdfCrossAxisAlignment,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pdfCrossAxisAlignment,
                    children: [
                      buildInfoRow('_pdf_dynamic_label_0147'.tr(),
                          '${_safeString(product?['code'])} - ${_safeString(product?['name'])}'),
                      buildInfoRow('pdf_unit'.tr(), _safeString(product?['unit'])),
                      buildInfoRow(
                          '_pdf_dynamic_label_0245'.tr(),
                          formatCurrencyDynamic(
                            (product?['purchase_price'] as num?)?.toDouble() ??
                                0,
                            currencySymbol,
                          )),
                    ],
                  ),
                ),
                pw.SizedBox(width: 20),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pdfCrossAxisAlignment,
                    children: [
                      buildInfoRow('pdf_warehouse'.tr(), _safeString(warehouse?['name'])),
                      buildInfoRow('_pdf_dynamic_label_0122'.tr(),
                          (product?['current_quantity'] as num?)?.toStringAsFixed(2) ?? '0'),
                      buildInfoRow(
                          '_pdf_dynamic_label_0244'.tr(),
                          formatCurrencyDynamic(
                            (product?['selling_price'] as num?)?.toDouble() ??
                                0,
                            currencySymbol,
                          )),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  _buildSummaryItem(
                      '_pdf_dynamic_label_0232'.tr(),
                      (summary?['opening_balance'] as num?)?.toStringAsFixed(2) ?? '0',
                      PdfColors.blue900),
                  _buildSummaryItem(
                      '_pdf_fragment_0021'.tr(),
                      (summary?['total_in'] as num?)?.toStringAsFixed(2) ?? '0',
                      PdfColors.green),
                  _buildSummaryItem(
                      '_pdf_fragment_0018'.tr(),
                      (summary?['total_out'] as num?)?.toStringAsFixed(2) ?? '0',
                      PdfColors.red),
                  _buildSummaryItem(
                      '_pdf_fragment_0131'.tr(),
                      (summary?['closing_balance'] as num?)?.toStringAsFixed(2) ?? '0',
                      PdfColors.blue900),
                ]),
          ),
          pw.SizedBox(height: 16),
          _buildRtlTable(
            headers: ['pdf_date'.tr(), 'pdf_type'.tr(), 'pdf_incoming'.tr(), 'pdf_outgoing'.tr(), 'pdf_balance'.tr()],
            data: movements
                .map((m) => [
                      _formatDate(m['date'] as DateTime?),
                      _getTransactionTypeText(_safeString(m['type_name'])),
                      (m['qty_in'] as double) > 0
                          ? (m['qty_in'] as double).toStringAsFixed(2)
                          : '-',
                      (m['qty_out'] as double) > 0
                          ? (m['qty_out'] as double).toStringAsFixed(2)
                          : '-',
                      (m['balance'] as double).toStringAsFixed(2),
                    ])
                .toList(),
          ),
          pw.SizedBox(height: 20),
          _buildSignature(),
        ],
      ),
    );

    return pdf.save();
  }

  // ============================================================
  // 📊 تقرير تقييم المخازن (مع دعم العملة)
  // ============================================================
  Future<Uint8List> generateWarehouseValuationReport({
    required Map<String, dynamic> valuation,
    required SettingsProvider settingsProvider,
    String? warehouseName,
    bool groupProducts = true,
    String? currencyCode,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    final company = getCompanyDataFromSettings(settingsProvider);
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo(); // ✅ جلب الشعار
    final pdf = createPdfDocument();
    final summary = valuation['summary'] as Map<String, dynamic>? ?? {};
    final items =
        (valuation['items'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    // ✅ استخدام العملة المحددة
    final displayCurrency = currencyCode ?? settingsProvider.currencyCode;
    final currencySymbol = settingsProvider.currencySymbol; // ✅ التعديل هنا

    final displayItems = groupProducts ? _groupInventoryData(items) : items;

    pdf.addPage(
      pw.MultiPage(
        maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4.landscape,
        margin: BasePdfGenerator.pdfPageMargin,
        textDirection: pdfTextDirection,
        header: (ctx) => buildHeader(
          title: '_pdf_fragment_0091'.tr(),
          subtitle: warehouseName ?? '_pdf_dynamic_label_0206'.tr(),
          company: company,
          branch: branch,
          logo: logo, // ✅ تمرير الشعار
        ),
        footer: (ctx) => buildFooter(ctx, user: user),
        build: (context) => [
          _buildCurrencyInfo(displayCurrency, currencySymbol),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  _buildSummaryItem(
                      '_pdf_dynamic_label_0018'.tr(),
                      formatCurrencyDynamic(
                          (summary['total_cost'] as num?)?.toDouble() ?? 0,
                          currencySymbol),
                      PdfColors.orange),
                  _buildSummaryItem(
                      '_pdf_dynamic_label_0293'.tr(),
                      formatCurrencyDynamic(
                          (summary['total_sales_value'] as num?)?.toDouble() ??
                              0,
                          currencySymbol),
                      PdfColors.blue900),
                  _buildSummaryItem(
                      '_pdf_dynamic_label_0077'.tr(),
                      formatCurrencyDynamic(
                          (summary['total_expected_profit'] as num?)
                                  ?.toDouble() ??
                              0,
                          currencySymbol),
                      PdfColors.green),
                  _buildSummaryItem(
                      '_pdf_dynamic_label_0373'.tr(),
                      '${(summary['profit_margin'] as num?)?.toStringAsFixed(1) ?? '0'}%',
                      PdfColors.purple),
                ]),
          ),
          pw.SizedBox(height: 16),
          _buildRtlTable(
            headers: [
              '_pdf_dynamic_label_0147'.tr(),
              '_pdf_dynamic_label_0133'.tr(),
              '_pdf_dynamic_label_0121'.tr(),
              '_pdf_dynamic_label_0061'.tr(),
              '_pdf_dynamic_label_0293'.tr(),
              '_pdf_dynamic_label_0076'.tr()
            ],
            data: displayItems
                .map((item) => [
                      _safeString(item['product_name']),
                      _safeString(item['warehouse_name']),
                      '${(item['quantity'] as num?)?.toStringAsFixed(2) ?? '0'} ${_safeString(item['product_unit'])}',
                      formatCurrencyDynamic(
                          (item['total_cost'] as num?)?.toDouble() ?? 0,
                          currencySymbol),
                      formatCurrencyDynamic(
                          (item['total_sales_value'] as num?)?.toDouble() ?? 0,
                          currencySymbol),
                      formatCurrencyDynamic(
                          (item['expected_profit'] as num?)?.toDouble() ?? 0,
                          currencySymbol),
                    ])
                .toList(),
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  buildAmountRow(
                      '_pdf_dynamic_label_0018'.tr(),
                      formatCurrencyDynamic(
                          (summary['total_cost'] as num?)?.toDouble() ?? 0,
                          currencySymbol),
                      color: PdfColors.orange),
                  buildAmountRow(
                      '_pdf_fragment_0019'.tr(),
                      formatCurrencyDynamic(
                          (summary['total_sales_value'] as num?)?.toDouble() ??
                              0,
                          currencySymbol),
                      color: PdfColors.blue900),
                  buildAmountRow(
                      '_pdf_dynamic_label_0077'.tr(),
                      formatCurrencyDynamic(
                          (summary['total_expected_profit'] as num?)
                                  ?.toDouble() ??
                              0,
                          currencySymbol),
                      isTotal: true,
                      color: PdfColors.green),
                  pw.SizedBox(height: 4),
                  buildAmountRow('_pdf_dynamic_label_0373'.tr(),
                      '${(summary['profit_margin'] as num?)?.toStringAsFixed(1) ?? '0'}%',
                      isTotal: true, color: PdfColors.purple),
                ]),
          ),
          pw.SizedBox(height: 20),
          _buildSignature(),
        ],
      ),
    );

    return pdf.save();
  }

  // ============================================================
  // ✅ عرض معلومات العملة في التقرير
  // ============================================================
  pw.Widget _buildCurrencyInfo(String currencyCode, String currencySymbol) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: pw.BoxDecoration(
        color: PdfColors.blue50,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: PdfColors.blue200),
      ),
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          MlText('💱', style: const pw.TextStyle(fontSize: 12),
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(width: 8),
          MlText(
            'pdf_display_currency'.tr().tr(namedArgs: {'code': currencyCode, 'symbol': currencySymbol}),
            style: getTextStyle(
                fontSize: 10, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ تجميع المنتجات
  // ============================================================
  List<Map<String, dynamic>> _groupInventoryData(
      List<Map<String, dynamic>> rawData) {
    if (rawData.isEmpty) return rawData;

    final Map<String, Map<String, dynamic>> grouped = {};

    for (var item in rawData) {
      final productKey =
          '${_safeString(item['product_name'])}_${_safeString(item['product_unit'])}';

      if (grouped.containsKey(productKey)) {
        final existing = grouped[productKey]!;

        existing['quantity'] =
            ((existing['quantity'] as num?)?.toDouble() ?? 0) +
                ((item['quantity'] as num?)?.toDouble() ?? 0);

        existing['total_cost'] =
            ((existing['total_cost'] as num?)?.toDouble() ?? 0) +
                ((item['total_cost'] as num?)?.toDouble() ?? 0);
        existing['total_sales_value'] =
            ((existing['total_sales_value'] as num?)?.toDouble() ?? 0) +
                ((item['total_sales_value'] as num?)?.toDouble() ?? 0);
        existing['expected_profit'] =
            ((existing['expected_profit'] as num?)?.toDouble() ?? 0) +
                ((item['expected_profit'] as num?)?.toDouble() ?? 0);

        final existingWarehouses = _safeString(existing['warehouse_name']);
        final newWarehouse = _safeString(item['warehouse_name']);
        if (newWarehouse.isNotEmpty &&
            !existingWarehouses.contains(newWarehouse)) {
          existing['warehouse_name'] = existingWarehouses.isNotEmpty
              ? '$existingWarehouses، $newWarehouse'
              : newWarehouse;
        }

        final currentStatus = _safeString(existing['stock_status']);
        final newStatus = _safeString(item['stock_status']);
        if (newStatus == 'نفذ' ||
            (currentStatus != 'نفذ' && newStatus == 'منخفض')) {
          existing['stock_status'] = newStatus;
        }
      } else {
        grouped[productKey] = Map<String, dynamic>.from(item);
      }
    }

    return grouped.values.toList();
  }

  // ============================================================
  // ✅ دالة مساعدة لإنشاء جدول RTL محسن
  // ============================================================
  pw.Widget _buildRtlTable({
    required List<String> headers,
    required List<List<String>> data,
  }) {
    if (data.isEmpty) {
      return pw.Container(
        padding: BasePdfGenerator.pdfPageMargin,
        child: MlText('_pdf_dynamic_label_0303'.tr(),
            style: getTextStyle(fontSize: 12, color: PdfColors.grey600),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
      );
    }

    final List<pw.TableRow> rows = [];

    rows.add(
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: PdfColors.blue900),
        children: headers
            .map((header) => pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 6, vertical: 10),
                  child: MlText(
                    header,
                    style: getTextStyle(
                        fontSize: 9, bold: true, color: PdfColors.white),
                    textAlign: pw.TextAlign.center,
                    textDirection: pdfTextDirection,
                  ),
                ))
            .toList(),
      ),
    );

    for (var i = 0; i < data.length; i++) {
      final row = data[i];
      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: i.isEven ? PdfColors.white : PdfColors.grey50,
          ),
          children: row
              .map((cell) => pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 6, vertical: 8),
                    child: MlText(
                      cell,
                      style: getTextStyle(fontSize: 8),
                      textAlign: pw.TextAlign.center,
                      textDirection: pdfTextDirection,
                    ),
                  ))
              .toList(),
        ),
      );
    }

    return pw.Directionality(
      textDirection: pdfTextDirection,
      child: buildDirectionalTable(
        border: pw.TableBorder.all(color: PdfColors.grey300),
        columnWidths: { for (var item in List.generate(headers.length, (i) => i)) item : const pw.FlexColumnWidth() },
        children: rows,
      ),
    );
  }

  // ============================================================
  // 🛠️ دوال مساعدة
  // ============================================================

  pw.Widget _buildSummaryRow2(
      Map<String, dynamic> summary, String currencySymbol) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
        children: [
          _buildSummaryItem('pdf_product_count'.tr(), '${summary['total_products'] ?? 0}',
              PdfColors.blue900),
          _buildSummaryItem('pdf_low_stock'.tr(), '${summary['low_stock'] ?? 0}',
              PdfColors.orange),
          _buildSummaryItem(
              'pdf_out_of_stock'.tr(), '${summary['out_of_stock'] ?? 0}', PdfColors.red),
          _buildSummaryItem(
              '_pdf_dynamic_label_0018'.tr(),
              formatCurrencyDynamic(
                (summary['total_cost'] as num?)?.toDouble() ?? 0,
                currencySymbol,
              ),
              PdfColors.green),
          _buildSummaryItem(
              '_pdf_dynamic_label_0077'.tr(),
              formatCurrencyDynamic(
                (summary['total_expected_profit'] as num?)?.toDouble() ?? 0,
                currencySymbol,
              ),
              PdfColors.purple),
        ],
      ),
    );
  }

  String _formatDate(DateTime? date) {
    if (date == null) return '';
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String _getStockStatusText(String status) {
    switch (status) {
      case 'نفذ':
        return '_pdf_fragment_0198'.tr();
      case 'منخفض':
        return '_pdf_fragment_0193'.tr();
      default:
        return '_pdf_dynamic_label_0313'.tr();
    }
  }

  String _getTransactionTypeText(String typeName) {
    switch (typeName) {
      case 'purchase':
        return '_pdf_dynamic_label_0253'.tr();
      case 'sale':
        return '_pdf_dynamic_label_0158'.tr();
      case 'return':
        return '_pdf_dynamic_label_0321'.tr();
      case 'adjustment':
        return '_pdf_dynamic_label_0176'.tr();
      case 'transfer_in':
        return '_pdf_dynamic_label_0174'.tr();
      case 'transfer_out':
        return '_pdf_dynamic_label_0173'.tr();
      default:
        return typeName;
    }
  }

  pw.Widget _buildSummaryItem(String label, String value, PdfColor color) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        MlText(label,
            style: getTextStyle(fontSize: 8, color: PdfColors.grey600),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
        pw.SizedBox(height: 2),
        MlText(value,
            style: getTextStyle(fontSize: 11, bold: true, color: color),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
      ],
    );
  }

  String _safeString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  pw.Widget _buildSignature() {
    return pw.Column(
      children: [
        pw.SizedBox(height: 20),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            buildSignatureItem('_pdf_fragment_0010'.tr(), null),
            buildSignatureItem('_pdf_fragment_0070'.tr(), null),
          ],
        ),
        pw.SizedBox(height: 10),
        MlText(
          '_pdf_fragment_0100'.tr(),
          style: getTextStyle(fontSize: 9, color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection,
          softWrap: true,
        ),
      ],
    );
  }
}
