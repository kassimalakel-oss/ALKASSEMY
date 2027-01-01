// lib/screens/purchases/purchase_print_screen.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:printing/printing.dart';
import '../../providers/settings_provider.dart';
import '../../models/purchase_model.dart';
import '../../models/purchase_item_model.dart';
import '../../services/pdf/invoice_pdf_generator.dart';
import '../../services/auth_service.dart';
import '../../utils/theme_helper.dart';

class PurchasePrintScreen extends StatefulWidget {
  final String purchaseId;
  final String? userId;
  final String? companyId;
  final String? branchId;

  const PurchasePrintScreen({
    super.key,
    required this.purchaseId,
    this.userId,
    this.companyId,
    this.branchId,
  });

  @override
  State<PurchasePrintScreen> createState() => _PurchasePrintScreenState();
}

class _PurchasePrintScreenState extends State<PurchasePrintScreen>
    with WidgetsBindingObserver {
  final InvoicePdfGenerator _pdfGenerator = InvoicePdfGenerator();

  bool _isLoading = true;
  String? _error;
  PurchaseModel? _purchase;
  List<PurchaseItemModel>? _items;
  Uint8List? _pdfBytes;

  Map<String, dynamic>? _companyData;
  Map<String, dynamic>? _branchData;
  Map<String, dynamic>? _userData;
  Map<String, dynamic>? _rawPurchaseData;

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

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  // ✅ تنسيق التاريخ حسب اللغة
  String _formatDate(DateTime d) {
    final locale = context.locale;
    if (locale.languageCode == 'ar') {
      final months = [
        'tr_local_268db6'.tr(), 'tr_local_00c75a'.tr(), 'tr_local_1b4c6e'.tr(), 'tr_local_be5752'.tr(), 'tr_local_12b6fc'.tr(), 'tr_local_168bed'.tr(),
        'tr_local_081d25'.tr(), 'tr_local_ad5310'.tr(), 'tr_local_827210'.tr(), 'tr_local_be1964'.tr(), 'tr_local_4f4173'.tr(), 'tr_local_fcbc1f'.tr()
      ];
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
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

      final results = await Future.wait([
        _pdfGenerator.fetchCompanyData(),
        _pdfGenerator.fetchBranchData(),
        _pdfGenerator.fetchUserData(),
        _pdfGenerator.fetchFullPurchaseInvoice(widget.purchaseId),
      ]);

      _companyData = results[0];
      _branchData = results[1];
      _userData = results[2];
      final purchaseResult = results[3];

      if (purchaseResult == null) {
        if (mounted) {
          setState(() {
            _error = 'purchase_not_found'.tr();
            _isLoading = false;
          });
        }
        return;
      }

      final purchaseData = purchaseResult['purchase'];

      if (purchaseData is PurchaseModel) {
        _purchase = purchaseData;
        _rawPurchaseData = null;
      } else if (purchaseData is Map<String, dynamic>) {
        _rawPurchaseData = purchaseData;
        _purchase = PurchaseModel.fromJson(purchaseData);
      } else {
        throw Exception(
            '${'unexpected_data_type'.tr()}: ${purchaseData.runtimeType}');
      }

      final itemsData = purchaseResult['items'];
      if (itemsData is List) {
        if (itemsData.isNotEmpty && itemsData.first is Map<String, dynamic>) {
          _items = itemsData
              .map((e) => PurchaseItemModel.fromJson(e as Map<String, dynamic>))
              .toList();
        } else if (itemsData.isNotEmpty &&
            itemsData.first is PurchaseItemModel) {
          _items = itemsData.cast<PurchaseItemModel>();
        } else {
          _items = [];
        }
      } else {
        _items = [];
      }

      _pdfBytes = await _pdfGenerator.generatePurchaseInvoice(
        purchase: _purchase!,
        items: _items!,
        settingsProvider: sp,
      );

      if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (e) {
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
    if (_purchase == null || _items == null) {
      throw Exception('data_not_available'.tr());
    }
    final sp = Provider.of<SettingsProvider>(context, listen: false);
    final authService = Provider.of<AuthService>(context, listen: false);

    _pdfGenerator.initContext(
      userId: widget.userId ?? authService.currentUser?.id,
      companyId: widget.companyId ?? await authService.getCurrentCompanyId(),
      branchId: widget.branchId ?? authService.currentBranchId,
    );

    return await _pdfGenerator.generatePurchaseInvoice(
      purchase: _purchase!,
      items: _items!,
      settingsProvider: sp,
    );
  }

  // ============================================================
  // ✅ دالة الحصول على اسم الجهة (المورد)
  // ============================================================
  String _getPartyDisplayName() {
    final pur = _purchase;
    if (pur == null) return '---';

    // 1. من علاقة party
    if (pur.party != null) {
      final party = pur.party!;
      if (party.displayName.isNotEmpty) return party.displayName;
      if (party.fullName.isNotEmpty) return party.fullName;
      if (party.companyName != null && party.companyName!.isNotEmpty) {
        return party.companyName!;
      }
      if (party.firstName.isNotEmpty) return party.firstName;
    }

    // 2. حاول استخراج الاسم من toJson
    try {
      final json = pur.toJson();
      if (json['party_name'] != null &&
          json['party_name'].toString().isNotEmpty) {
        return json['party_name'].toString();
      }
    } catch (_) {}

    // 3. من البيانات الخام
    if (_rawPurchaseData != null) {
      if (_rawPurchaseData!['party_name'] != null &&
          _rawPurchaseData!['party_name'].toString().isNotEmpty) {
        return _rawPurchaseData!['party_name'].toString();
      }
      if (_rawPurchaseData!['party'] != null &&
          _rawPurchaseData!['party'] is Map) {
        final p = _rawPurchaseData!['party'] as Map<String, dynamic>;
        final name = p['full_name'] ??
            p['company_name'] ??
            p['first_name'] ??
            p['name'] ??
            p['display_name'];
        if (name != null && name.toString().isNotEmpty) return name.toString();
      }
    }

    // 4. إذا كان الدفع نقدي
    if (pur.paymentMethod == PurchaseModel.methodCash && pur.partyId == null) {
      return 'cash_supplier'.tr();
    }

    // 5. partyId موجود
    if (pur.partyId != null && pur.partyId!.isNotEmpty) {
      return '${'party'.tr()}: ${pur.partyId!.substring(0, 8)}...';
    }

    return '---';
  }

  // ============================================================
  // 🖨️ دوال الطباعة الموحدة
  // ============================================================
  Future<void> _showPrintPreview() async {
    if (_pdfBytes == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => _PrintPreviewScreen(
          pdfBytes: _pdfBytes!,
          fileName:
              '${'purchase_invoice'.tr()}_${_purchase?.purchaseNumber ?? 'invoice'}.pdf',
          onPrint: () async {
            await Printing.layoutPdf(onLayout: (format) async => _pdfBytes!);
          },
          onShare: () async {
            await Printing.sharePdf(
              bytes: _pdfBytes!,
              filename:
                  '${'purchase_invoice'.tr()}_${_purchase?.purchaseNumber ?? 'invoice'}.pdf',
            );
          },
        ),
      ),
    );
  }

  Future<void> _printDirectly() async {
    if (_pdfBytes == null) return;
    await Printing.layoutPdf(
      onLayout: (format) async => _pdfBytes!,
      name: '${'purchase_invoice'.tr()}_${_purchase?.purchaseNumber}.pdf',
    );
  }

  Future<void> _sharePdf() async {
    if (_pdfBytes == null) return;
    await Printing.sharePdf(
      bytes: _pdfBytes!,
      filename:
          '${'purchase_invoice'.tr()}_${_purchase?.purchaseNumber ?? 'invoice'}.pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final primaryColor = ThemeHelper.primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayCurrency = _purchase?.currency ?? settings.currencyCode;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('print_purchase_invoice'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          // ✅ عرض العملة في AppBar
          if (displayCurrency.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$displayCurrency (${_purchase?.currencySymbol ?? settings.currencySymbol})',
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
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
                        subtitle: Text('preview_before_print'.tr()),
                        contentPadding: EdgeInsets.zero)),
                PopupMenuItem(
                    value: 'direct_print',
                    child: ListTile(
                        leading: const Icon(Icons.print),
                        title: Text('direct_print'.tr()),
                        subtitle: Text('print_directly'.tr()),
                        contentPadding: EdgeInsets.zero)),
                PopupMenuItem(
                    value: 'share',
                    child: ListTile(
                        leading: const Icon(Icons.share),
                        title: Text('share_pdf'.tr()),
                        subtitle: Text('share_as_pdf'.tr()),
                        contentPadding: EdgeInsets.zero)),
              ],
            ),
        ],
      ),
      body: _buildBody(settings, primaryColor, isDark),
    );
  }

  Widget _buildBody(SettingsProvider sp, Color primaryColor, bool isDark) {
    if (_isLoading) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          CircularProgressIndicator(color: primaryColor),
          const SizedBox(height: 16),
          Text('loading_invoice_data'.tr(),
              style:
                  TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          const SizedBox(height: 8),
          Text(_getLoadingMessage(),
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.error_outline, size: 64, color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 16),
          Text(_error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh),
            label: Text('retry'.tr()),
            style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary, foregroundColor: Theme.of(context).colorScheme.onPrimary),
          ),
        ]),
      );
    }

    if (_pdfBytes == null) {
      return Center(
          child: Text('no_data_to_display'.tr(),
              style:
                  TextStyle(color: Theme.of(context).colorScheme.onSurface)));
    }

    return Column(children: [
      // شريط معلومات
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 4,
          children: [
            // اسم الشركة والفرع
            Expanded(
                child: Text(
                    '${_companyData?['name'] ?? 'company'.tr()} | ${_branchData?['name'] ?? 'main_branch'.tr()}',
                    style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : Colors.black87),
                    overflow: TextOverflow.ellipsis)),
            // العملة
            if (_purchase != null)
              Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8)),
                  child: Text(
                      '${'currency'.tr()}: ${_purchase!.currency}${!_purchase!.isBaseCurrency ? ' (1 = ${_purchase!.exchangeRate.toStringAsFixed(2)} ${sp.currencyCode})' : ''}',
                      style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white70 : Colors.black87))),
            // المستخدم
            if (_userData != null)
              Text(
                  '${'printed_by'.tr()}: ${_userData!['full_name'] ?? _userData!['name'] ?? '---'}',
                  style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white70 : Colors.black87)),
          ],
        ),
      ),
      // ملخص الفاتورة
      if (_purchase != null)
        Container(
          padding: const EdgeInsets.all(12),
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _sum('invoice_number'.tr(), _purchase!.purchaseNumber,
                      isDark: isDark),
                  const SizedBox(width: 12),
                  // ✅ استخدام _formatDate
                  _sum('date'.tr(), _formatDate(_purchase!.date), isDark: isDark),
                  const SizedBox(width: 12),
                  _sum('supplier'.tr(), _getPartyDisplayName(), isDark: isDark),
                  const SizedBox(width: 12),
                  _sum('total'.tr(), _purchase!.formattedTotal,
                      vc: Theme.of(context).colorScheme.onSurface, isDark: isDark),
                  const SizedBox(width: 12),
                  _sum('paid_amount'.tr(), _purchase!.formattedPaid,
                      vc: Theme.of(context).colorScheme.onSurface, isDark: isDark),
                  const SizedBox(width: 12),
                  _sum('remaining_amount'.tr(), _purchase!.formattedRemaining,
                      vc: _purchase!.remainingAmount > 0
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.onSurface,
                      isDark: isDark),
                  const SizedBox(width: 12),
                  if (_purchase!.hasBonus)
                    Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.tertiaryContainer,
                            borderRadius: BorderRadius.circular(20)),
                        child: Text(
                            '${'bonus'.tr()}: ${_purchase!.formattedBonus}',
                            style: const TextStyle(
                                fontSize: 12,
                                color: Theme.of(context).colorScheme.onTertiaryContainer,
                                fontWeight: FontWeight.bold))),
                  const SizedBox(width: 12),
                  Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                          color: _purchase!.paymentStatusColor
                              .withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20)),
                      child: Text(_purchase!.paymentStatusName,
                          style: TextStyle(
                              fontSize: 12,
                              color: _purchase!.paymentStatusColor,
                              fontWeight: FontWeight.bold))),
                ]),
          ),
        ),
      // معاينة PDF
      Expanded(
        child: PdfPreview(
          build: (_) => _buildPdf(),
          allowSharing: true,
          allowPrinting: true,
          canChangeOrientation: false,
          canChangePageFormat: false,
          canDebug: false,
          pdfPreviewPageDecoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest),
        ),
      ),
    ]);
  }

  Widget _sum(String l, String v, {Color? vc, bool isDark = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l,
            style: TextStyle(
                fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 2),
        Text(v,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: vc ?? Theme.of(context).colorScheme.onSurface),
            overflow: TextOverflow.ellipsis),
      ]),
    );
  }

  String _getLoadingMessage() {
    if (_companyData == null) return 'loading_company_data'.tr();
    if (_branchData == null) return 'loading_branch_data'.tr();
    if (_userData == null) return 'loading_user_data'.tr();
    if (_purchase == null) return 'loading_invoice_data'.tr();
    return 'preparing_preview'.tr();
  }
}

// ✅ شاشة معاينة الطباعة الموحدة
class _PrintPreviewScreen extends StatelessWidget {
  final Uint8List pdfBytes;
  final String fileName;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  const _PrintPreviewScreen(
      {required this.pdfBytes,
      required this.fileName,
      required this.onPrint,
      required this.onShare});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    return Scaffold(
      appBar: AppBar(
          title: Text('print_preview'.tr()),
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          actions: [
            IconButton(
                icon: const Icon(Icons.share),
                onPressed: onShare,
                tooltip: 'share_pdf'.tr()),
            IconButton(
                icon: const Icon(Icons.print),
                onPressed: onPrint,
                tooltip: 'print'.tr()),
          ]),
      body: PdfPreview(
          build: (format) => pdfBytes,
          pdfFileName: fileName,
          canChangeOrientation: true,
          canChangePageFormat: true,
          canDebug: false,
          scrollViewDecoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest)),
    );
  }
}