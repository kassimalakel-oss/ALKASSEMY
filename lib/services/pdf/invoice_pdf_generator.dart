// lib/services/pdf/invoice_pdf_generator.dart
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'base_pdf_generator.dart';
import '../../models/purchase_model.dart';
import '../../models/purchase_item_model.dart';
import '../../models/sales_invoice_model.dart';
import '../../models/sales_invoice_item_model.dart';
import '../../models/product_uom_model.dart';
import '../../models/party_model.dart';
import '../../services/supabase_service.dart';
import '../../config/supabase_config.dart';
import '../../providers/settings_provider.dart';

import 'package:easy_localization/easy_localization.dart';
class InvoicePdfGenerator extends BasePdfGenerator {
  SupabaseService? _supabaseService;

  String _formatDateValue(DateTime value) {
    final year = value.year.toString().padLeft(4, '0');
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  // ============================================================
  // 🆕 جلب بيانات جهة من جدول parties
  // ============================================================
  Future<Map<String, dynamic>?> fetchPartyData(String partyId) async {
    try {
      final data =
          await (_supabaseService ??= SupabaseService()).getById(table: 'parties', id: partyId);
      return data;
    } catch (e) {
      debugPrint('❌ fetchPartyData: $e');
      return null;
    }
  }

  // ============================================================
  // ✅ فاتورة شراء
  // ============================================================
  Future<Uint8List> generatePurchaseInvoice({
    required PurchaseModel purchase,
    required List<PurchaseItemModel> items,
    SettingsProvider? settingsProvider,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    final pdf = pw.Document();
    final company = settingsProvider != null && settingsProvider.hasSettings
        ? getCompanyDataFromSettings(settingsProvider)
        : await fetchCompanyData();
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo(); // ✅ الشعار الديناميكي
    final currencySymbol = settingsProvider?.currencySymbol ?? '_pdf_fragment_0130'.tr();
    final currencyCode = settingsProvider?.currencyCode ?? 'YER';
    final userName = user?['full_name'] as String?;

    final currencyDisplay = '$currencySymbol ($currencyCode)';

    PartyModel? supplierParty = purchase.party;
    if (supplierParty == null &&
        purchase.partyId != null &&
        purchase.partyId!.isNotEmpty) {
      final partyData = await fetchPartyData(purchase.partyId!);
      if (partyData != null) {
        supplierParty = PartyModel.fromJson(partyData);
      }
    }

    pdf.addPage(pw.MultiPage(
      maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
      margin: BasePdfGenerator.pdfPageMargin,
      textDirection: pdfTextDirection,
      header: (ctx) => buildHeader(
        title: '_pdf_fragment_0152'.tr(),
        subtitle: '#${purchase.purchaseNumber}',
        company: company,
        branch: branch,
        logo: logo, // ✅ جديد
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (ctx) => [
        
        pw.SizedBox(height: 10),
        _buildCurrencyBar(currencyDisplay),
        pw.SizedBox(height: 8),
        if (_hasExpiryIssuesPurchase(items)) ...[
          _buildExpiryAlertPurchase(items),
          pw.SizedBox(height: 8),
        ],
        _buildSupplierInfo(purchase, supplierParty),
        pw.SizedBox(height: 8),
        _buildItemsTable(items, currencySymbol),
        pw.SizedBox(height: 8),
        _buildTotals(purchase, currencySymbol),
        if ((purchase.bankName?.trim().isNotEmpty ?? false) ||
            (purchase.checkNumber?.trim().isNotEmpty ?? false)) ...[
          pw.SizedBox(height: 8),
          _buildPaymentDetails(purchase),
        ],
        pw.SizedBox(height: 2),
        _buildNotesAndSignature(purchase.notes, userName),
      ],
    ));

    return pdf.save();
  }

  // ============================================================
  // ✅ فاتورة بيع
  // ============================================================
  Future<Uint8List> generateSalesInvoice({
    required SalesInvoiceModel invoice,
    required List<SalesInvoiceItemModel> items,
    SettingsProvider? settingsProvider,
  }) async {
    await BasePdfGenerator.loadArabicFonts();

    final pdf = pw.Document();
    final company = settingsProvider != null && settingsProvider.hasSettings
        ? getCompanyDataFromSettings(settingsProvider)
        : await fetchCompanyData();
    final branch = await fetchBranchData();
    final user = await fetchUserData();
    final logo = await loadCompanyLogo(); // ✅ الشعار الديناميكي
    final currencySymbol = settingsProvider?.currencySymbol ?? '_pdf_fragment_0130'.tr();
    final currencyCode = settingsProvider?.currencyCode ?? 'YER';
    final userName = user?['full_name'] as String?;

    final currencyDisplay = '$currencySymbol ($currencyCode)';

    PartyModel? customerParty = invoice.party;
    if (customerParty == null &&
        invoice.partyId != null &&
        invoice.partyId!.isNotEmpty) {
      final partyData = await fetchPartyData(invoice.partyId!);
      if (partyData != null) {
        customerParty = PartyModel.fromJson(partyData);
      }
    }

    pdf.addPage(pw.MultiPage(
      maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: PdfPageFormat.a4,
      margin: BasePdfGenerator.pdfPageMargin,
      textDirection: pdfTextDirection,
      header: (ctx) => buildHeader(
        title: '_pdf_dynamic_label_0282'.tr(),
        subtitle: '#${invoice.invoiceNumber}',
        company: company,
        branch: branch,
        logo: logo, // ✅ جديد
      ),
      footer: (ctx) => buildFooter(ctx, user: user),
      build: (ctx) => [
        
        pw.SizedBox(height: 10),
        _buildCurrencyBar(currencyDisplay),
        pw.SizedBox(height: 8),
        if (_hasExpiryIssuesSales(items)) ...[
          _buildExpiryAlertSales(items),
          pw.SizedBox(height: 8),
        ],
        _buildCustomerInfo(invoice, customerParty),
        pw.SizedBox(height: 8),
        _buildSalesItemsTable(items, currencySymbol),
        pw.SizedBox(height: 8),
        _buildSalesTotals(invoice, currencySymbol),
        if ((invoice.bankName?.trim().isNotEmpty ?? false) ||
            (invoice.checkNumber?.trim().isNotEmpty ?? false)) ...[
          pw.SizedBox(height: 8),
          _buildSalesPaymentDetails(invoice),
        ],
        pw.SizedBox(height: 2),
        _buildNotesAndSignature(invoice.notes, userName),
      ],
    ));

    return pdf.save();
  }

  // ============================================================
  // ✅ شريط العملة (لم يُغيَّر)
  // ============================================================
  pw.Widget _buildCurrencyBar(String currencyDisplay) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: pw.BoxDecoration(
        color: PdfColors.blue50,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: PdfColors.blue200),
      ),
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          MlText(
            '•',
            style: getTextStyle(fontSize: 12, bold: true, color: PdfColors.blue900),
            textDirection: pdfTextDirection,
            textAlign: pdfTextAlign,
          ),
          pw.SizedBox(width: 6),
          MlText(
            'العملة: $currencyDisplay',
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
  // ✅ دوال مساعدة لتاريخ الانتهاء (لم تُغيَّر)
  // ============================================================
  bool _isExpired(DateTime? expiry) {
    if (expiry == null) return false;
    return expiry.isBefore(DateTime.now());
  }

  bool _isExpiringSoon(DateTime? expiry) {
    if (expiry == null) return false;
    final days = expiry.difference(DateTime.now()).inDays;
    return days >= 0 && days < 30;
  }

  int _daysRemaining(DateTime? expiry) {
    if (expiry == null) return 0;
    return expiry.difference(DateTime.now()).inDays;
  }

  PdfColor _getExpiryRowColor(DateTime? expiry, bool isEven) {
    if (expiry == null) {
      return isEven ? PdfColors.white : PdfColors.grey50;
    }
    if (_isExpired(expiry)) {
      return PdfColors.red50;
    }
    if (_isExpiringSoon(expiry)) {
      return PdfColors.orange50;
    }
    return isEven ? PdfColors.white : PdfColors.grey50;
  }

  PdfColor _getExpiryTextColor(DateTime? expiry) {
    if (expiry == null) return PdfColors.grey600;
    if (_isExpired(expiry)) return PdfColors.red800;
    if (_isExpiringSoon(expiry)) return PdfColors.orange800;
    return PdfColors.green800;
  }

  String _formatExpiryDate(DateTime? expiry) {
    if (expiry == null) return '—';
    return '${expiry.year}-${expiry.month.toString().padLeft(2, '0')}-${expiry.day.toString().padLeft(2, '0')}';
  }

  bool _hasExpiryIssuesPurchase(List<PurchaseItemModel> items) {
    return items.any((i) =>
        i.expiryDate != null &&
        (_isExpired(i.expiryDate) || _isExpiringSoon(i.expiryDate)));
  }

  bool _hasExpiryIssuesSales(List<SalesInvoiceItemModel> items) {
    return items.any((i) =>
        i.expiryDate != null &&
        (_isExpired(i.expiryDate) || _isExpiringSoon(i.expiryDate)));
  }

  // ============================================================
  // ✅ تنبيه المنتجات المنتهية (لم يُغيَّر)
  // ============================================================
  pw.Widget _buildExpiryAlertPurchase(List<PurchaseItemModel> items) {
    final expired = items.where((i) => _isExpired(i.expiryDate)).length;
    final soon = items.where((i) => _isExpiringSoon(i.expiryDate)).length;

    final hasExpired = expired > 0;
    final color = hasExpired ? PdfColors.red : PdfColors.orange;

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: pw.BoxDecoration(
        color: hasExpired ? PdfColors.red50 : PdfColors.orange50,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: color, width: 1),
      ),
      child: pw.Row(
        children: [
          MlText(
              hasExpired ? '!' : '•',
              style: getTextStyle(fontSize: 14, bold: true, color: color),
              textDirection: pdfTextDirection,
              textAlign: pdfTextAlign,
            ),
          pw.SizedBox(width: 8),
          pw.Expanded(
            child: MlText(
              hasExpired
                  ? 'تحذير: يوجد $expired منتج منتهي الصلاحية${soon > 0 ? ' و $soon منتج قريب من الانتهاء' : ''}'
                  : 'تنبيه: يوجد $soon منتج قريب من الانتهاء',
              style: getTextStyle(
                  fontSize: 10,
                  bold: true,
                  color: hasExpired ? PdfColors.red900 : PdfColors.orange900),
              textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildExpiryAlertSales(List<SalesInvoiceItemModel> items) {
    final expired = items.where((i) => _isExpired(i.expiryDate)).length;
    final soon = items.where((i) => _isExpiringSoon(i.expiryDate)).length;

    final hasExpired = expired > 0;
    final color = hasExpired ? PdfColors.red : PdfColors.orange;

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: pw.BoxDecoration(
        color: hasExpired ? PdfColors.red50 : PdfColors.orange50,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: color, width: 1),
      ),
      child: pw.Row(
        children: [
          MlText(
              hasExpired ? '!' : '•',
              style: getTextStyle(fontSize: 14, bold: true, color: color),
              textDirection: pdfTextDirection,
              textAlign: pdfTextAlign,
            ),
          pw.SizedBox(width: 8),
          pw.Expanded(
            child: MlText(
              hasExpired
                  ? 'تحذير: يوجد $expired منتج منتهي الصلاحية${soon > 0 ? ' و $soon منتج قريب من الانتهاء' : ''}'
                  : 'تنبيه: يوجد $soon منتج قريب من الانتهاء',
              style: getTextStyle(
                  fontSize: 10,
                  bold: true,
                  color: hasExpired ? PdfColors.red900 : PdfColors.orange900),
              textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ جلب البيانات من Supabase (لم يُغيَّر)
  // ============================================================
  Future<Map<String, dynamic>?> fetchFullPurchaseInvoice(String id) async {
    try {
      final purchaseData = await (_supabaseService ??= SupabaseService()).getById(
          table: SupabaseConfig.tablePurchases, id: id);
      if (purchaseData == null) return null;
      final itemsData = await (_supabaseService ??= SupabaseService()).query(
          table: SupabaseConfig.tablePurchaseItems,
          filterColumn: 'purchase_id',
          filterValue: id);
      return {
        'purchase': PurchaseModel.fromJson(purchaseData),
        'items': itemsData.map((e) => PurchaseItemModel.fromJson(e)).toList()
      };
    } catch (e) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> fetchFullSalesInvoice(String id) async {
    try {
      final invoiceData = await (_supabaseService ??= SupabaseService()).getById(
          table: SupabaseConfig.tableSalesInvoices, id: id);
      if (invoiceData == null) return null;
      final itemsData = await (_supabaseService ??= SupabaseService()).query(
          table: SupabaseConfig.tableSalesInvoiceItems,
          filterColumn: 'invoice_id',
          filterValue: id);
      return {
        'invoice': SalesInvoiceModel.fromJson(invoiceData),
        'items':
            itemsData.map((e) => SalesInvoiceItemModel.fromJson(e)).toList()
      };
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // ✅ معلومات المورد/العميل (لم تُغيَّر)
  // ============================================================
  pw.Widget _buildSupplierInfo(PurchaseModel p, PartyModel? party) {
    final supplierName = party?.displayName ?? p.party?.displayName ?? '---';
    final supplierPhone = party?.phone ?? p.party?.phone ?? '---';
    final supplierTaxNumber = party?.taxNumber ?? p.party?.taxNumber ?? '---';
    final warehouseName = p.warehouse?.name ?? '---';

    return buildDoubleInfoCard(
      rightTitle: '_pdf_fragment_0182'.tr(),
      rightData: {
        'name': supplierName,
        'tax_number': supplierTaxNumber,
        'phone': supplierPhone
      },
      leftTitle: '_pdf_fragment_0179'.tr(),
      leftData: {
        'رقم الفاتورة': p.purchaseNumber,
        'تاريخ الفاتورة': _formatDateValue(p.date),
        'تاريخ الاستحقاق': p.dueDate != null ? _formatDateValue(p.dueDate!) : '---',
        'المخزن': warehouseName,
        'طريقة الدفع': getPaymentMethodName(p.paymentMethod),
        'الحالة': getStatusName(p.status),
      },
    );
  }

  pw.Widget _buildCustomerInfo(SalesInvoiceModel i, PartyModel? party) {
    final customerName = party?.displayName ?? i.party?.displayName ?? '---';
    final customerPhone = party?.phone ?? i.party?.phone ?? '---';
    final customerTaxNumber = party?.taxNumber ?? i.party?.taxNumber ?? '---';
    final warehouseName = i.warehouse?.name ?? '---';

    return buildDoubleInfoCard(
      rightTitle: '_pdf_fragment_0178'.tr(),
      rightData: {
        'name': customerName,
        'tax_number': customerTaxNumber,
        'phone': customerPhone
      },
      leftTitle: '_pdf_fragment_0179'.tr(),
      leftData: {
        'رقم الفاتورة': i.invoiceNumber,
        'تاريخ الفاتورة': _formatDateValue(i.date),
        'تاريخ الاستحقاق': i.dueDate != null ? _formatDateValue(i.dueDate!) : '---',
        'المخزن': warehouseName,
        'طريقة الدفع': getPaymentMethodName(i.paymentMethod),
        'الحالة': getStatusName(i.status),
      },
    );
  }

  String _formatInvoiceLineQuantity({
    required String displayQuantity,
    required double baseQuantity,
    String? selectedUnitName,
    String? baseUnitName,
  }) {
    if (selectedUnitName == null ||
        baseUnitName == null ||
        baseUnitName.trim().isEmpty ||
        selectedUnitName == baseUnitName) {
      return displayQuantity;
    }
    return '$displayQuantity\n(${formatProductUomQuantity(baseQuantity)} $baseUnitName)';
  }

  // ============================================================
  // ✅ جدول الأصناف (شراء + بيع) — لم يُغيَّر
  // ============================================================
  pw.Widget _buildItemsTable(List<PurchaseItemModel> items, String currency) {
    final hasAnyExpiry = items.any((i) => i.expiryDate != null);

    final headers = hasAnyExpiry
        ? [
            '#',
            '_pdf_fragment_0061'.tr(),
            '_pdf_fragment_0050'.tr(),
            '_pdf_dynamic_label_0121'.tr(),
            '_pdf_dynamic_label_0090'.tr(),
            '_pdf_dynamic_label_0161'.tr(),
            '_pdf_dynamic_label_0050'.tr()
          ]
        : ['#', 'الكود', 'الصنف', 'الكمية', 'سعر الوحدة', 'الإجمالي'];

    final List<pw.TableRow> rows = [];

    rows.add(
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: PdfColors.blue900),
        children: headers
            .map((h) => pw.Container(
                  padding:
                      const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: MlText(h,
                      style: getTextStyle(
                          fontSize: 9, bold: true, color: PdfColors.white),
                      textAlign: h == 'الصنف'
                          ? pw.TextAlign.right
                          : pw.TextAlign.center,
                      textDirection: pdfTextDirection),
                ))
            .toList(),
      ),
    );

    for (var i = 0; i < items.length; i++) {
      final e = items[i];
      final expiry = e.expiryDate;
      final rowColor = _getExpiryRowColor(expiry, i.isEven);

      final cells = <pw.Widget>[
        _cell('${i + 1}'),
        _cell(e.product?.code ?? '---'),
        _flex(e.productName ?? e.product?.name ?? '---'),
        _cell(_formatInvoiceLineQuantity(
          displayQuantity: e.displayQuantityLabel,
          baseQuantity: e.quantity,
          selectedUnitName: e.selectedUnitName,
          baseUnitName: e.product?.unit,
        )),
        _num(formatCurrencyDynamic(e.displayUnitPrice, currency)),
      ];

      if (hasAnyExpiry) {
        cells.add(_expiryCell(expiry));
      }

      cells.add(_num(formatCurrencyDynamic(e.total, currency)));

      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(color: rowColor),
          children: cells,
        ),
      );
    }

    final columnWidths = hasAnyExpiry
        ? <int, pw.TableColumnWidth>{
            0: const pw.FixedColumnWidth(26),
            1: const pw.FixedColumnWidth(55),
            2: const pw.FlexColumnWidth(3),
            3: const pw.FixedColumnWidth(75),
            4: const pw.FixedColumnWidth(70),
            5: const pw.FixedColumnWidth(75),
            6: const pw.FixedColumnWidth(75),
          }
        : <int, pw.TableColumnWidth>{
            0: const pw.FixedColumnWidth(30),
            1: const pw.FixedColumnWidth(65),
            2: const pw.FlexColumnWidth(3),
            3: const pw.FixedColumnWidth(75),
            4: const pw.FixedColumnWidth(80),
            5: const pw.FixedColumnWidth(80),
          };

    return pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText('_pdf_fragment_0026'.tr(),
              style: getTextStyle(fontSize: 12, bold: true),
              textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 8),
          pw.Directionality(
            textDirection: pdfTextDirection,
            child: buildDirectionalTable(
              border: pw.TableBorder.all(color: PdfColors.grey400),
              columnWidths: columnWidths,
              children: rows,
            ),
          ),
        ]);
  }

  pw.Widget _buildSalesItemsTable(
      List<SalesInvoiceItemModel> items, String currency) {
    final hasAnyExpiry = items.any((i) => i.expiryDate != null);

    final headers = hasAnyExpiry
        ? [
            '#',
            '_pdf_fragment_0061'.tr(),
            '_pdf_fragment_0050'.tr(),
            '_pdf_dynamic_label_0121'.tr(),
            '_pdf_dynamic_label_0090'.tr(),
            '_pdf_dynamic_label_0161'.tr(),
            '_pdf_dynamic_label_0050'.tr()
          ]
        : ['#', 'الكود', 'الصنف', 'الكمية', 'سعر الوحدة', 'الإجمالي'];

    final List<pw.TableRow> rows = [];

    rows.add(
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: PdfColors.blue900),
        children: headers
            .map((h) => pw.Container(
                  padding:
                      const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: MlText(h,
                      style: getTextStyle(
                          fontSize: 9, bold: true, color: PdfColors.white),
                      textAlign: h == 'الصنف'
                          ? pw.TextAlign.right
                          : pw.TextAlign.center,
                      textDirection: pdfTextDirection),
                ))
            .toList(),
      ),
    );

    for (var i = 0; i < items.length; i++) {
      final e = items[i];
      final expiry = e.expiryDate;
      final rowColor = _getExpiryRowColor(expiry, i.isEven);

      final cells = <pw.Widget>[
        _cell('${i + 1}'),
        _cell(e.product?.code ?? '---'),
        _flex(e.productName ?? e.product?.name ?? '---'),
        _cell(_formatInvoiceLineQuantity(
          displayQuantity: e.displayQuantityLabel,
          baseQuantity: e.quantity,
          selectedUnitName: e.selectedUnitName,
          baseUnitName: e.product?.unit,
        )),
        _num(formatCurrencyDynamic(e.displayUnitPrice, currency)),
      ];

      if (hasAnyExpiry) {
        cells.add(_expiryCell(expiry));
      }

      cells.add(_num(formatCurrencyDynamic(e.total, currency)));

      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(color: rowColor),
          children: cells,
        ),
      );
    }

    final columnWidths = hasAnyExpiry
        ? <int, pw.TableColumnWidth>{
            0: const pw.FixedColumnWidth(26),
            1: const pw.FixedColumnWidth(55),
            2: const pw.FlexColumnWidth(3),
            3: const pw.FixedColumnWidth(45),
            4: const pw.FixedColumnWidth(70),
            5: const pw.FixedColumnWidth(75),
            6: const pw.FixedColumnWidth(75),
          }
        : <int, pw.TableColumnWidth>{
            0: const pw.FixedColumnWidth(30),
            1: const pw.FixedColumnWidth(65),
            2: const pw.FlexColumnWidth(3),
            3: const pw.FixedColumnWidth(55),
            4: const pw.FixedColumnWidth(80),
            5: const pw.FixedColumnWidth(80),
          };

    return pw.Column(
        crossAxisAlignment: pdfCrossAxisAlignment,
        children: [
          MlText('_pdf_fragment_0026'.tr(),
              style: getTextStyle(fontSize: 12, bold: true),
              textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
          pw.SizedBox(height: 8),
          pw.Directionality(
            textDirection: pdfTextDirection,
            child: buildDirectionalTable(
              border: pw.TableBorder.all(color: PdfColors.grey400),
              columnWidths: columnWidths,
              children: rows,
            ),
          ),
        ]);
  }

  // ============================================================
  // ✅ ملخص المبالغ (لم يُغيَّر)
  // ============================================================
  pw.Widget _buildTotals(PurchaseModel p, String currency) {
    return pw.Container(
      alignment: pdfAlignmentCenterStart,
      child: pw.SizedBox(
        width: 280,
        child: pw
            .Column(crossAxisAlignment: pdfCrossAxisAlignment, children: [
          buildAmountRow('_pdf_fragment_0031'.tr(),
              formatCurrencyDynamic(p.subtotal, currency)),
          if (p.discountAmount > 0) ...[
            pw.SizedBox(height: 5),
            buildAmountRow(
                '_pdf_fragment_0040'.tr(), formatCurrencyDynamic(p.discountAmount, currency),
                color: PdfColors.red),
          ],
          if (p.taxAmount > 0) ...[
            pw.SizedBox(height: 5),
            buildAmountRow('الضريبة (${p.taxRate.toStringAsFixed(0)}%):',
                formatCurrencyDynamic(p.taxAmount, currency)),
          ],
          pw.SizedBox(height: 5),
          pw.Divider(color: PdfColors.grey400),
          pw.SizedBox(height: 5),
          buildAmountRow('_pdf_fragment_0030'.tr(),
              formatCurrencyDynamic(p.totalAmount, currency),
              isTotal: true, color: PdfColors.blue900),
          if (p.paidAmount > 0) ...[
            pw.SizedBox(height: 5),
            buildAmountRow(
                '_pdf_fragment_0067'.tr(), formatCurrencyDynamic(p.paidAmount, currency),
                color: PdfColors.green),
          ],
          pw.SizedBox(height: 5),
          buildAmountRow(
              '_pdf_fragment_0065'.tr(), formatCurrencyDynamic(p.remainingAmount, currency),
              isTotal: true,
              color: p.remainingAmount > 0 ? PdfColors.red : PdfColors.green),
        ]),
      ),
    );
  }

  pw.Widget _buildSalesTotals(SalesInvoiceModel i, String currency) {
    return pw.Container(
      alignment: pdfAlignmentCenterStart,
      child: pw.SizedBox(
        width: 280,
        child: pw
            .Column(crossAxisAlignment: pdfCrossAxisAlignment, children: [
          buildAmountRow('_pdf_fragment_0031'.tr(),
              formatCurrencyDynamic(i.subtotal, currency)),
          if (i.discountAmount > 0) ...[
            pw.SizedBox(height: 5),
            buildAmountRow(
                '_pdf_fragment_0040'.tr(), formatCurrencyDynamic(i.discountAmount, currency),
                color: PdfColors.red),
          ],
          if (i.taxAmount > 0) ...[
            pw.SizedBox(height: 5),
            buildAmountRow('الضريبة (${i.taxRate.toStringAsFixed(0)}%):',
                formatCurrencyDynamic(i.taxAmount, currency)),
          ],
          pw.SizedBox(height: 5),
          pw.Divider(color: PdfColors.grey400),
          pw.SizedBox(height: 5),
          buildAmountRow('_pdf_fragment_0030'.tr(),
              formatCurrencyDynamic(i.totalAmount, currency),
              isTotal: true, color: PdfColors.blue900),
          if (i.paidAmount > 0) ...[
            pw.SizedBox(height: 5),
            buildAmountRow(
                '_pdf_fragment_0067'.tr(), formatCurrencyDynamic(i.paidAmount, currency),
                color: PdfColors.green),
          ],
          pw.SizedBox(height: 5),
          buildAmountRow(
              '_pdf_fragment_0065'.tr(), formatCurrencyDynamic(i.remainingAmount, currency),
              isTotal: true,
              color: i.remainingAmount > 0 ? PdfColors.red : PdfColors.green),
        ]),
      ),
    );
  }

  // ============================================================
  // ✅ تفاصيل الدفع (لم يُغيَّر)
  // ============================================================
  pw.Widget _buildPaymentDetails(PurchaseModel p) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300),
          borderRadius: pw.BorderRadius.circular(5)),
      child:
          pw.Column(crossAxisAlignment: pdfCrossAxisAlignment, children: [
        MlText('_pdf_fragment_0088'.tr(),
            style: getTextStyle(fontSize: 12, bold: true),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
        pw.SizedBox(height: 10),
        pw.Row(crossAxisAlignment: pdfCrossAxisAlignment, children: [
          pw.Expanded(
            child: pw.Column(
                crossAxisAlignment: pdfCrossAxisAlignment,
                children: [
                  buildInfoRow(
                      '_pdf_dynamic_label_0266'.tr(), getPaymentMethodName(p.paymentMethod)),
                  if (p.bankName != null && p.bankName!.isNotEmpty)
                    buildInfoRow('_pdf_dynamic_label_0058'.tr(), p.bankName!),
                  if (p.checkNumber != null && p.checkNumber!.isNotEmpty)
                    buildInfoRow('_pdf_dynamic_label_0238'.tr(), p.checkNumber!),
                ]),
          ),
          pw.Expanded(
            child: pw.Column(
                crossAxisAlignment: pdfCrossAxisAlignment,
                children: [
                  buildInfoRow('_pdf_dynamic_label_0208'.tr(), getStatusName(p.paymentStatus)),
                ]),
          ),
        ]),
      ]),
    );
  }

  pw.Widget _buildSalesPaymentDetails(SalesInvoiceModel i) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300),
          borderRadius: pw.BorderRadius.circular(5)),
      child:
          pw.Column(crossAxisAlignment: pdfCrossAxisAlignment, children: [
        MlText('_pdf_fragment_0088'.tr(),
            style: getTextStyle(fontSize: 12, bold: true),
            textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
        pw.SizedBox(height: 10),
        pw.Row(crossAxisAlignment: pdfCrossAxisAlignment, children: [
          pw.Expanded(
            child: pw.Column(
                crossAxisAlignment: pdfCrossAxisAlignment,
                children: [
                  buildInfoRow(
                      '_pdf_dynamic_label_0266'.tr(), getPaymentMethodName(i.paymentMethod)),
                  if (i.bankName != null && i.bankName!.isNotEmpty)
                    buildInfoRow('_pdf_dynamic_label_0058'.tr(), i.bankName!),
                  if (i.checkNumber != null && i.checkNumber!.isNotEmpty)
                    buildInfoRow('_pdf_dynamic_label_0238'.tr(), i.checkNumber!),
                ]),
          ),
          pw.Expanded(
            child: pw.Column(
                crossAxisAlignment: pdfCrossAxisAlignment,
                children: [
                  buildInfoRow('_pdf_dynamic_label_0208'.tr(), getStatusName(i.paymentStatus)),
                ]),
          ),
        ]),
      ]),
    );
  }

  // ============================================================
  // ✅ ملاحظات وتوقيع (لم يُغيَّر)
  // ============================================================
  pw.Widget _buildNotesAndSignature(String? notes, String? userName) {
    return pw.Column(children: [
      if (notes != null && notes.isNotEmpty)
        pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(5)),
          child: pw.Column(
              crossAxisAlignment: pdfCrossAxisAlignment,
              children: [
                MlText('_pdf_dynamic_label_0344'.tr(),
                    style: getTextStyle(fontSize: 12, bold: true),
                    textDirection: pdfTextDirection,
        textAlign: pdfTextAlign,
      ),
                pw.SizedBox(height: 5),
                MlText(notes,
                    style: getTextStyle(fontSize: 10, lineSpacing: 1.4),
                    textDirection: pdfTextDirection,
                    softWrap: true,
                    maxLines: 20,
                    overflow: pw.TextOverflow.visible,
        textAlign: pdfTextAlign,
      ),
              ]),
        ),
      pw.SizedBox(height: 2),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        buildSignatureItem('_pdf_fragment_0073'.tr(), null),
        buildSignatureItem('_pdf_fragment_0071'.tr(), userName),
      ]),
    ]);
  }

  // ============================================================
  // ✅ دوال مساعدة للجدول (لم تُغيَّر)
  // ============================================================
  pw.Widget _cell(String t) => pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: MlText(t,
          style: getTextStyle(fontSize: 8),
          textAlign: pw.TextAlign.center,
          textDirection: pdfTextDirection,
          softWrap: true,
          maxLines: 4,
          overflow: pw.TextOverflow.visible));

  pw.Widget _flex(String t) => pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      constraints: const pw.BoxConstraints(minHeight: 18),
      child: MlText(t,
          style: getTextStyle(fontSize: 8, lineSpacing: 1.4),
          textAlign: pw.TextAlign.right,
          textDirection: pdfTextDirection,
          softWrap: true,
          maxLines: 10,
          overflow: pw.TextOverflow.visible));

  pw.Widget _num(String t) => pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: MlText(t,
          style: getNumberStyle(fontSize: 8),
          textAlign: pw.TextAlign.center,
          textDirection: pw.TextDirection.ltr,
          softWrap: true));

  pw.Widget _expiryCell(DateTime? expiry) {
    final textColor = _getExpiryTextColor(expiry);
    final text = _formatExpiryDate(expiry);
    final isExpired = _isExpired(expiry);
    final isSoon = _isExpiringSoon(expiry);

    String? statusText;
    if (isExpired) {
      final days = _daysRemaining(expiry).abs();
      statusText = 'منتهي ($days يوم)';
    } else if (isSoon) {
      final days = _daysRemaining(expiry);
      statusText = 'متبقي $days يوم';
    }

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          MlText(
            text,
            style: getNumberStyle(
              fontSize: 7,
              color: textColor,
              bold: true,
            ),
            textAlign: pw.TextAlign.center,
            textDirection: pw.TextDirection.ltr,
          ),
          if (statusText != null) ...[
            pw.SizedBox(height: 2),
            MlText(
              statusText,
              style: getTextStyle(
                fontSize: 6,
                color: textColor,
              ),
              textAlign: pw.TextAlign.center,
              textDirection: pdfTextDirection,
            ),
          ],
        ],
      ),
    );
  }
}
