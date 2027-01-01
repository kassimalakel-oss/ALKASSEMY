// lib/screens/sales/sales_print_screen.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:printing/printing.dart';
import '../../providers/settings_provider.dart';
import '../../models/sales_invoice_model.dart';
import '../../models/sales_invoice_item_model.dart';
import '../../services/pdf/invoice_pdf_generator.dart';
import '../../services/auth_service.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/currency_selector.dart';
import 'package:alqasemysoft/widgets/currency_display_badge.dart';

class SalesPrintScreen extends StatefulWidget {
  final String invoiceId;
  final String? userId;
  final String? companyId;
  final String? branchId;

  const SalesPrintScreen({
    super.key,
    required this.invoiceId,
    this.userId,
    this.companyId,
    this.branchId,
  });

  @override
  State<SalesPrintScreen> createState() => _SalesPrintScreenState();
}

class _SalesPrintScreenState extends State<SalesPrintScreen>
    with WidgetsBindingObserver {
  final InvoicePdfGenerator _pdfGenerator = InvoicePdfGenerator();

  bool _isLoading = true;
  String? _error;
  SalesInvoiceModel? _invoice;
  List<SalesInvoiceItemModel>? _items;
  Uint8List? _pdfBytes;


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
      final sp = Provider.of<SettingsProvider>(context, listen: false);
      final authService = Provider.of<AuthService>(context, listen: false);

      final companyId =
          widget.companyId ?? await authService.getCurrentCompanyId();
      final branchId = widget.branchId ?? authService.currentBranchId;
      final userId = widget.userId ?? authService.currentUser?.id;

      _pdfGenerator.initContext(
        userId: userId,
        companyId: companyId,
        branchId: branchId,
      );

      // 1️⃣ جلب بيانات الفاتورة أولاً وبشكل منفصل لأنها أساسية للطباعة
      Map<String, dynamic>? invoiceResult;
      try {
        invoiceResult =
            await _pdfGenerator.fetchFullSalesInvoice(widget.invoiceId);
      } catch (e) {
        debugPrint('Error fetching sales invoice data: $e');
        throw Exception('sales_invoice_fetch_error'.tr(args: [e.toString()]));
      }

      if (invoiceResult == null) {
        throw Exception('invoice_not_found'.tr());
      }

      // معالجة كائن الفاتورة
      final invoiceData = invoiceResult['invoice'];
      if (invoiceData is SalesInvoiceModel) {
        _invoice = invoiceData;
      } else if (invoiceData is Map<String, dynamic>) {
        _invoice = SalesInvoiceModel.fromJson(invoiceData);
      } else {
        throw Exception('tr_local_b9b20b'.tr());
      }

      // معالجة الأصناف
      final itemsData = invoiceResult['items'];
      if (itemsData is List) {
        _items = itemsData
            .map((e) => e is SalesInvoiceItemModel
                ? e
                : SalesInvoiceItemModel.fromJson(e as Map<String, dynamic>))
            .toList();
      } else {
        _items = [];
      }

      // 2️⃣ توليد الـ PDF
      _pdfBytes = await _pdfGenerator.generateSalesInvoice(
        invoice: _invoice!,
        items: _items!,
        settingsProvider: sp,
      );

      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      debugPrint('Sales Print Error: $e');
      if (mounted) {
        setState(() {
          _error = '${'error'.tr()}: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<Uint8List> _buildPdf() async {
    if (_pdfBytes != null) return _pdfBytes!;
    if (_invoice == null || _items == null) {
      throw Exception('data_not_available'.tr());
    }
    final sp = Provider.of<SettingsProvider>(context, listen: false);
    return await _pdfGenerator.generateSalesInvoice(
        invoice: _invoice!, items: _items!, settingsProvider: sp);
  }

  String _getPartyDisplayName() {
    final inv = _invoice;
    if (inv == null) return '---';

    if (inv.party != null) {
      final p = inv.party!;
      if (p.displayName.isNotEmpty) return p.displayName;
      if (p.fullName.isNotEmpty) return p.fullName;
      if (p.companyName != null && p.companyName!.isNotEmpty) {
        return p.companyName!;
      }
      if (p.firstName.isNotEmpty) return p.firstName;
    }

    if (inv.paymentMethod == SalesInvoiceModel.methodCash &&
        inv.partyId == null) {
      return 'cash_customer'.tr();
    }

    if (inv.partyId != null && inv.partyId!.isNotEmpty) {
      return '${'party'.tr()}: ${inv.partyId!.substring(0, 8)}...';
    }

    return '---';
  }

  Future<void> _showPrintPreview() async {
    if (_pdfBytes == null) return;
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (context) => _PrintPreviewScreen(
              pdfBytes: _pdfBytes!,
              fileName:
                  '${'sales_invoice'.tr()}_${_invoice?.invoiceNumber ?? 'invoice'}.pdf',
              onPrint: () async => await Printing.layoutPdf(
                  onLayout: (format) async => _pdfBytes!),
              onShare: () async => await Printing.sharePdf(
                  bytes: _pdfBytes!,
                  filename:
                      '${'sales_invoice'.tr()}_${_invoice?.invoiceNumber ?? 'invoice'}.pdf'),
            )));
  }

  Future<void> _printDirectly() async {
    if (_pdfBytes == null) return;
    await Printing.layoutPdf(
        onLayout: (format) async => _pdfBytes!,
        name: '${'sales_invoice'.tr()}_${_invoice?.invoiceNumber}.pdf');
  }

  Future<void> _sharePdf() async {
    if (_pdfBytes == null) return;
    await Printing.sharePdf(
        bytes: _pdfBytes!,
        filename:
            '${'sales_invoice'.tr()}_${_invoice?.invoiceNumber ?? 'invoice'}.pdf');
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final primaryColor = ThemeHelper.primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // ✅ عرض العملة بشكل صحيح
    final displayCurrency = settings.displayCurrencyCode;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('print_sales_invoice'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          const CurrencySelector(),
          const CurrencyDisplayBadge(),
          if (!_isLoading && _pdfBytes != null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              tooltip: 'options'.tr(),
              onSelected: (value) {
                switch (value) {
                  case 'preview':
                    _showPrintPreview();
                    break;
                  case 'direct_print':
                    _printDirectly();
                    break;
                  case 'share':
                    _sharePdf();
                    break;
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                    value: 'preview',
                    child: ListTile(
                        leading: const Icon(Icons.preview),
                        title: Text('print_preview'.tr()),
                        contentPadding: EdgeInsets.zero)),
                PopupMenuItem(
                    value: 'direct_print',
                    child: ListTile(
                        leading: const Icon(Icons.print),
                        title: Text('direct_print'.tr()),
                        contentPadding: EdgeInsets.zero)),
                PopupMenuItem(
                    value: 'share',
                    child: ListTile(
                        leading: const Icon(Icons.share),
                        title: Text('share_pdf'.tr()),
                        contentPadding: EdgeInsets.zero)),
              ],
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : _error != null
              ? Center(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                      Icon(Icons.error_outline, size: 64, color: Theme.of(context).colorScheme.error),
                      const SizedBox(height: 16),
                      Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                          onPressed: _loadData,
                          icon: const Icon(Icons.refresh),
                          label: Text('retry'.tr()))
                    ]))
              : _pdfBytes == null
                  ? Center(child: Text('no_data_to_display'.tr()))
                  : Column(children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _sum('invoice_number'.tr(),
                                    _invoice!.invoiceNumber,
                                    isDark: isDark),
                                const SizedBox(width: 16),
                                _sum('date'.tr(), _formatDate(_invoice!.date),
                                    isDark: isDark),
                                const SizedBox(width: 16),
                                _sum('party'.tr(), _getPartyDisplayName(),
                                    isDark: isDark),
                                const SizedBox(width: 16),
                                // ✅ عرض المبلغ بالعملة المعروضة
                                _sum(
                                    'total'.tr(),
                                    settings.formatMoneyWithDisplayCurrency(
                                        _invoice!.totalAmount),
                                    vc: Theme.of(context).colorScheme.onSurface,
                                    isDark: isDark),
                                const SizedBox(width: 16),
                                // ✅ عرض العملة الحالية
                                _sum('currency'.tr(), displayCurrency,
                                    isDark: isDark),
                                const SizedBox(width: 16),
                                // ✅ عرض سعر الصرف إذا كانت مختلفة
                                if (settings.isDisplayCurrencyDifferent)
                                  _sum('exchange_rate'.tr(),
                                      '1 ${settings.currencyCode} = ${settings.displayExchangeRate.toStringAsFixed(2)} $displayCurrency',
                                      isDark: isDark, fontSize: 10),
                              ]),
                        ),
                      ),
                      Expanded(
                          child: PdfPreview(
                              build: (_) => _buildPdf(),
                              allowSharing: true,
                              allowPrinting: true,
                              canChangeOrientation: false,
                              canChangePageFormat: false,
                              canDebug: false,
                              pdfPreviewPageDecoration: BoxDecoration(
                                  color: isDark
                                      ? Theme.of(context).colorScheme.surfaceContainer
                                      : Theme.of(context).colorScheme.surfaceContainerHighest))),
                    ]),
    );
  }

  Widget _sum(String l, String v,
      {Color? vc, bool isDark = false, double fontSize = 12}) {
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(children: [
          Text(l,
              style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          Text(v,
              style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.bold,
                  color: vc ?? Theme.of(context).colorScheme.onSurface)),
        ]));
  }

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
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }
}

class _PrintPreviewScreen extends StatelessWidget {
  final Uint8List pdfBytes;
  final String fileName;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  const _PrintPreviewScreen({
    required this.pdfBytes,
    required this.fileName,
    required this.onPrint,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('print_preview'.tr()),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: onShare,
            tooltip: 'share'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.print),
            onPressed: onPrint,
            tooltip: 'print'.tr(),
          ),
        ],
      ),
      body: PdfPreview(
        build: (format) async => pdfBytes,
        pdfFileName: fileName,
        canChangeOrientation: true,
        canChangePageFormat: true,
        canDebug: false,
        pdfPreviewPageDecoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
      ),
    );
  }
}
