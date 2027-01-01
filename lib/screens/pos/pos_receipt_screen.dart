// lib/screens/pos/pos_receipt_screen.dart
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/pos_transaction_service.dart';
import '../../models/pos_transaction_model.dart';
import '../../models/pos_transaction_item_model.dart';
import '../../utils/theme_helper.dart';
import '../../services/pdf/base_pdf_generator.dart';
import 'package:printing/printing.dart';

class PosReceiptScreen extends StatefulWidget {
  final String transactionId;
  final bool printOnLoad;

  const PosReceiptScreen({
    super.key,
    required this.transactionId,
    this.printOnLoad = false,
  });

  @override
  State<PosReceiptScreen> createState() => _PosReceiptScreenState();
}

class _PosReceiptScreenState extends State<PosReceiptScreen>
    with WidgetsBindingObserver {
  final PosTransactionService _service = PosTransactionService();
  PosTransactionModel? _transaction;
  List<PosTransactionItemModel> _items = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ✅ الاستماع لتغييرات اللغة
  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final transaction =
          await _service.getTransactionById(widget.transactionId);
      if (transaction != null) {
        // ✅ جلب تفاصيل العناصر
        final items = await _service.getTransactionItems(widget.transactionId);
        if (mounted) {
          setState(() {
            _transaction = transaction;
            _items = items;
            _isLoading = false;
          });
        }
        if (widget.printOnLoad) _printReceipt();
      } else {
        if (mounted) {
          setState(() {
            _error = 'receipt_not_found'.tr();
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  String get _receiptFileName =>
      'receipt_${_transaction?.transactionNumber ?? 'unknown'}.pdf';

  Future<void> _printReceipt() async {
    try {
      final bytes = await _generatePdf();
      if (!mounted) return;
      await Printing.layoutPdf(
        name: _receiptFileName,
        onLayout: (format) async => bytes,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'print_error'.tr()}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _shareReceipt() async {
    try {
      final bytes = await _generatePdf();
      if (!mounted) return;
      await Printing.sharePdf(bytes: bytes, filename: _receiptFileName);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'share_error'.tr()}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<Uint8List> _generatePdf() async {
    final locale = context.locale;
    final transaction = _transaction;
    if (transaction == null) {
      throw StateError('receipt_not_found'.tr());
    }

    // Fail explicitly if the bundled Arabic font is unavailable; never emit
    // an apparently successful but empty or unreadable receipt.
    final regular = MultilingualFont(
      await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
    );
    final bold = MultilingualFont(
      await rootBundle.load('assets/fonts/Cairo-Bold.ttf'),
    );
    final pdf = pw.Document(
      title: '${'pos_receipt'.tr()} ${transaction.transactionNumber}',
      author: 'ALQASEMYSOFT',
    );
    final currency = transaction.currencySymbol;
    final isRtl = locale.languageCode == 'ar';
    final direction = isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final date = intl.DateFormat('yyyy-MM-dd HH:mm', locale.toString()).format(transaction.createdAt);

    pdf.addPage(
      pw.MultiPage(
        maxPages: BasePdfGenerator.pdfMaxPages,
        pageFormat: const PdfPageFormat(80 * PdfPageFormat.mm, 297 * PdfPageFormat.mm),
        margin: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 12),
        textDirection: direction,
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.only(top: 5),
          child: pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              MlText(
                'generated_by_system'.tr(),
                style: pw.TextStyle(font: regular, fontSize: 6),
                textAlign: pw.TextAlign.center,
                textDirection: direction,
              ),
              MlText(
                'ALQASEMYSOFT | 773902584 | alakelalakel341@gmail.com',
                style: pw.TextStyle(font: regular, fontSize: 5),
                textAlign: pw.TextAlign.center,
                textDirection: pw.TextDirection.ltr,
              ),
              MlText(
                '(C) 2026 ALQASEMYSOFT - جميع الحقوق محفوظة',
                style: pw.TextStyle(font: regular, fontSize: 5),
                textAlign: pw.TextAlign.center,
                textDirection: direction,
              ),
            ],
          ),
        ),
        build: (context) => [
          pw.Center(
            child: MlText(
              'ALQASEMYSOFT',
              style: pw.TextStyle(font: bold, fontSize: 16),
              textDirection: direction,
            ),
          ),
          pw.SizedBox(height: 5),
          pw.Center(
            child: MlText(
              'pos_receipt'.tr(),
              style: pw.TextStyle(font: bold, fontSize: 13),
            ),
          ),
          pw.Divider(),
          _pdfInfoRow('receipt_number'.tr(), transaction.transactionNumber, regular, bold),
          _pdfInfoRow('date'.tr(), date, regular, bold),
          _pdfInfoRow('customer'.tr(), transaction.customerName ?? 'cash_customer'.tr(), regular, bold),
          _pdfInfoRow('cashier'.tr(), transaction.createdBy ?? '---', regular, bold),
          _pdfInfoRow('payment_method'.tr(), transaction.paymentMethodName, regular, bold),
          pw.Divider(),
          pw.Row(
            children: [
              pw.Expanded(flex: 5, child: MlText('product_name'.tr(), style: pw.TextStyle(font: bold, fontSize: 8))),
              pw.Expanded(flex: 2, child: MlText('qty'.tr(), textAlign: pw.TextAlign.center, style: pw.TextStyle(font: bold, fontSize: 8))),
              pw.Expanded(flex: 3, child: MlText('total'.tr(), textAlign: pw.TextAlign.left, style: pw.TextStyle(font: bold, fontSize: 8))),
            ],
          ),
          pw.Divider(),
          ..._items.map((item) => pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(flex: 5, child: MlText(item.productName, style: pw.TextStyle(font: regular, fontSize: 8))),
                    pw.Expanded(flex: 2, child: MlText(item.displayQuantityLabel, textAlign: pw.TextAlign.center, style: pw.TextStyle(font: regular, fontSize: 8))),
                    pw.Expanded(flex: 3, child: MlText('${item.total.toStringAsFixed(2)} $currency', textAlign: pw.TextAlign.left, style: pw.TextStyle(font: regular, fontSize: 8))),
                  ],
                ),
              )),
          pw.Divider(),
          _pdfInfoRow('subtotal'.tr(), '${transaction.subtotal.toStringAsFixed(2)} $currency', regular, bold),
          if (transaction.discountAmount > 0)
            _pdfInfoRow('discount'.tr(), '${transaction.discountAmount.toStringAsFixed(2)} $currency', regular, bold),
          if (transaction.taxAmount > 0)
            _pdfInfoRow('tax'.tr(), '${transaction.taxAmount.toStringAsFixed(2)} $currency', regular, bold),
          pw.SizedBox(height: 5),
          pw.Container(
            padding: const pw.EdgeInsets.all(6),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.black),
            ),
            child: _pdfInfoRow(
              'total'.tr(),
              '${transaction.totalAmount.toStringAsFixed(2)} $currency',
              regular,
              bold,
              emphasize: true,
            ),
          ),
          if ((transaction.notes ?? '').trim().isNotEmpty) ...[
            pw.SizedBox(height: 8),
            MlText('${'notes'.tr()}: ${transaction.notes}', style: pw.TextStyle(font: regular, fontSize: 8)),
          ],
          pw.SizedBox(height: 8),
        ],
      ),
    );
    return pdf.save();
  }

  pw.Widget _pdfInfoRow(
    String label,
    String value,
    pw.Font regular,
    pw.Font bold, {
    bool emphasize = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: MlText(label, style: pw.TextStyle(font: emphasize ? bold : regular, fontSize: emphasize ? 10 : 8)),
          ),
          MlText(value, style: pw.TextStyle(font: bold, fontSize: emphasize ? 10 : 8)),
        ],
      ),
    );
  }

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('pos_receipt'.tr()),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          if (_transaction != null) ...[
            IconButton(
              icon: Icon(Icons.print, color: Theme.of(context).colorScheme.onSurfaceVariant),
              onPressed: _printReceipt,
              tooltip: 'print'.tr(),
            ),
            IconButton(
              icon: Icon(Icons.share, color: Theme.of(context).colorScheme.onSurfaceVariant),
              onPressed: _shareReceipt,
              tooltip: 'share'.tr(),
            ),
          ],
          // ✅ عرض العملة في AppBar
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : _error != null
              ? _buildErrorWidget(isDark)
              : _transaction == null
                  ? _buildNotFoundWidget(isDark)
                  : _buildReceiptContent(settings, isDark, primaryColor),
    );
  }

  Widget _buildErrorWidget(bool isDark) {
    return Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.error_outline, size: 64, color: Colors.red),
        const SizedBox(height: 16),
        Text(_error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _loadData,
          style: ElevatedButton.styleFrom(
              backgroundColor: ThemeHelper.primaryColor),
          child: Text('retry'.tr()),
        ),
      ]),
    );
  }

  Widget _buildNotFoundWidget(bool isDark) {
    return Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.receipt,
            size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
        const SizedBox(height: 16),
        Text('receipt_not_found'.tr(),
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
      ]),
    );
  }

  Widget _buildReceiptContent(
      SettingsProvider settings, bool isDark, Color primaryColor) {
    final t = _transaction!;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ✅ بطاقة العملة الحالية
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.currency_exchange,
                      color: Theme.of(context).colorScheme.onSurfaceVariant, size: 20),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('base_currency'.tr(),
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
                    Text(
                      '${settings.currencyCode} (${settings.currencySymbol})',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // ✅ معلومات الفاتورة
          Card(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Text(
                      'pos_receipt'.tr(),
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _infoRow('receipt_number'.tr(), t.transactionNumber, isDark),
                  _infoRow('date'.tr(), _formatDate(t.createdAt), isDark),
                  _infoRow('cashier'.tr(), t.createdBy ?? '---', isDark),
                  _infoRow('payment_method'.tr(), t.paymentMethodName, isDark),
                  if (t.customerName != null && t.customerName!.isNotEmpty)
                    _infoRow('customer'.tr(), t.customerName!, isDark),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // ✅ المنتجات
          Card(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'products'.tr(),
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87),
                  ),
                  const SizedBox(height: 8),
                  // ✅ رأس الجدول
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey[800] : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text('product_name'.tr(),
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black54)),
                        ),
                        SizedBox(
                          width: 60,
                          child: Text('qty'.tr(),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black54)),
                        ),
                        SizedBox(
                          width: 80,
                          child: Text('price'.tr(),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black54)),
                        ),
                        SizedBox(
                          width: 80,
                          child: Text('total'.tr(),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black54)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_items.isEmpty)
                    Center(
                        child: Text('no_products'.tr(),
                            style: TextStyle(
                                color:
                                    isDark ? Colors.grey[400] : Colors.grey)))
                  else
                    ..._items.map((item) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: Text(
                                  item.productName,
                                  style: TextStyle(
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                      fontSize: 13),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              SizedBox(
                                width: 60,
                                child: Text(
                                  item.displayQuantityLabel,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black54,
                                      fontSize: 13),
                                ),
                              ),
                              SizedBox(
                                width: 80,
                                child: Text(
                                  settings.formatMoney(item.displayUnitPrice),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black54,
                                      fontSize: 13),
                                ),
                              ),
                              SizedBox(
                                width: 80,
                                child: Text(
                                  // ✅ استخدام total من النموذج
                                  settings.formatMoney(item.total),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                      fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        )),
                  Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
                  // ✅ الإجمالي
                  _infoRow('subtotal'.tr(), settings.formatMoney(t.subtotal),
                      isDark),
                  if (t.discountAmount > 0)
                    _infoRow('discount'.tr(),
                        '-${settings.formatMoney(t.discountAmount)}', isDark,
                        color: Colors.red),
                  if (t.taxAmount > 0)
                    _infoRow(
                        'tax'.tr(), settings.formatMoney(t.taxAmount), isDark),
                  Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
                  _infoRow(
                      'total'.tr(), settings.formatMoney(t.totalAmount), isDark,
                      isBold: true, color: Colors.green),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // ✅ زر الطباعة
          ElevatedButton.icon(
            onPressed: _printReceipt,
            icon: const Icon(Icons.print),
            label: Text('print_receipt'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, bool isDark,
      {bool isBold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey.shade600)),
          Text(
            value,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: color ?? (isDark ? Colors.white : Colors.black87),
            ),
          ),
        ],
      ),
    );
  }

  // ✅ تنسيق التاريخ والوقت حسب اللغة
  String _formatDate(DateTime d) {
    final locale = context.locale;
    if (locale.languageCode == 'ar') {
      final months = [
        'tr_local_268db6'.tr(),
        'tr_local_00c75a'.tr(),
        'tr_local_1b4c6e'.tr(),
        'tr_local_be5752'.tr(),
        'tr_local_12b6fc'.tr(),
        'tr_local_168bed'.tr(),
        'tr_local_081d25'.tr(),
        'tr_local_ad5310'.tr(),
        'tr_local_827210'.tr(),
        'tr_local_be1964'.tr(),
        'tr_local_4f4173'.tr(),
        'tr_local_fcbc1f'.tr()
      ];
      return '${d.day} ${months[d.month - 1]} ${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }
}
