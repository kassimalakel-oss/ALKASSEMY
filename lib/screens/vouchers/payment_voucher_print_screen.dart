// lib/screens/vouchers/payment_voucher_print_screen.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:printing/printing.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../models/payment_voucher_model.dart';
import '../../services/pdf/voucher_pdf_generator.dart';
import '../../utils/theme_helper.dart';

class PaymentVoucherPrintScreen extends StatefulWidget {
  final String voucherId;
  final String? userId;
  final String? companyId;
  final String? branchId;

  const PaymentVoucherPrintScreen({
    super.key,
    required this.voucherId,
    this.userId,
    this.companyId,
    this.branchId,
  });

  @override
  State<PaymentVoucherPrintScreen> createState() =>
      _PaymentVoucherPrintScreenState();
}

class _PaymentVoucherPrintScreenState extends State<PaymentVoucherPrintScreen>
    with WidgetsBindingObserver {
  final VoucherPdfGenerator _pdfGenerator = VoucherPdfGenerator();

  bool _isLoading = true;
  String? _error;
  PaymentVoucherModel? _voucher;
  Uint8List? _pdfBytes;

  Map<String, dynamic>? _companyData;
  Map<String, dynamic>? _branchData;
  Map<String, dynamic>? _userData;

  // 🎨 الهوية البصرية لسند الصرف (برتقالي أحمر)
  static const Color _themeColor = Color(0xFFD84315);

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

  // ============================================================
  // تحميل البيانات
  // ============================================================
  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final sp = Provider.of<SettingsProvider>(context, listen: false);
      final authService = Provider.of<AuthService>(context, listen: false);

      final resolvedCompanyId = widget.companyId ??
          await authService.getCurrentCompanyId() ??
          authService.companyId;
      final resolvedBranchId = widget.branchId ?? authService.currentBranchId;
      final resolvedUserId = widget.userId ?? authService.currentUser?.id;

      _pdfGenerator.initContext(
        userId: resolvedUserId,
        companyId: resolvedCompanyId,
        branchId: resolvedBranchId,
      );

      final results = await Future.wait([
        _pdfGenerator.fetchCompanyData(),
        _pdfGenerator.fetchBranchData(),
        _pdfGenerator.fetchUserData(),
      ]);

      _companyData = results[0];
      _branchData = results[1];
      _userData = results[2];

      // ✅ محاولة جلب السند مع حماية كاملة من الأخطاء
      try {
        _voucher = await _pdfGenerator.fetchPaymentVoucher(widget.voucherId);
      } catch (e) {
        debugPrint('⚠️ فشل الجلب المباشر للسند: $e');
      }

      // 🛡️ Fallback: نموذج افتراضي آمن
      if (_voucher == null) {
        debugPrint(
            '⚠️ لم يتم العثور على السند ${widget.voucherId}، نموذج افتراضي.');
        _voucher = PaymentVoucherModel(
          id: widget.voucherId,
          voucherNumber: widget.voucherId.length > 8
              ? widget.voucherId.substring(0, 8).toUpperCase()
              : 'VOUCHER',
          date: DateTime.now(),
          branchId: resolvedBranchId ?? '',
          partyId: '',
          amount: 0.0,
          paymentMethod: 'cash',
          status: 'posted',
          companyId: resolvedCompanyId ?? '',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
      }

      _pdfBytes = await _pdfGenerator.generatePaymentVoucher(
        voucher: _voucher!,
        settingsProvider: sp,
      );

      if (mounted) setState(() => _isLoading = false);
    } catch (e, stackTrace) {
      debugPrint('❌ خطأ فادح في تحميل السند: $e\n$stackTrace');
      if (mounted) {
        setState(() {
          _error = '${'error_occurred'.tr()}: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<Uint8List> _buildPdf() async {
    if (_pdfBytes != null) return _pdfBytes!;
    if (_voucher == null) {
      throw Exception('data_not_available'.tr());
    }
    final sp = Provider.of<SettingsProvider>(context, listen: false);
    final authService = Provider.of<AuthService>(context, listen: false);

    _pdfGenerator.initContext(
      userId: widget.userId ?? authService.currentUser?.id,
      companyId: widget.companyId ?? await authService.getCurrentCompanyId(),
      branchId: widget.branchId ?? authService.currentBranchId,
    );

    return await _pdfGenerator.generatePaymentVoucher(
      voucher: _voucher!,
      settingsProvider: sp,
    );
  }

  // ============================================================
  // 🖨️ فتح شاشة معاينة الطباعة الموحدة (نفس نمط فاتورة الشراء)
  // ============================================================
  Future<void> _showPrintPreview() async {
    if (_pdfBytes == null) {
      _showSnackBar('tr_local_798e03'.tr(), Colors.amber);
      return;
    }

    final fileName =
        'payment_voucher_${_voucher?.voucherNumber ?? 'voucher'}.pdf';

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => _PrintPreviewScreen(
          pdfBytes: _pdfBytes!,
          fileName: fileName,
          onPrint: () async {
            await Printing.layoutPdf(
              onLayout: (format) async => _pdfBytes!,
              name: fileName,
            );
          },
          onShare: () async {
            await Printing.sharePdf(
              bytes: _pdfBytes!,
              filename: fileName,
            );
          },
        ),
      ),
    );
  }

  Future<void> _printDirectly() async {
    if (_pdfBytes == null) {
      _showSnackBar('tr_local_798e03'.tr(), Colors.amber);
      return;
    }
    await Printing.layoutPdf(
      onLayout: (format) async => _pdfBytes!,
      name: 'payment_voucher_${_voucher?.voucherNumber ?? 'doc'}.pdf',
    );
  }

  Future<void> _sharePdf() async {
    if (_pdfBytes == null) {
      _showSnackBar('tr_local_798e03'.tr(), Colors.amber);
      return;
    }
    await Printing.sharePdf(
      bytes: _pdfBytes!,
      filename: 'payment_voucher_${_voucher?.voucherNumber ?? 'voucher'}.pdf',
    );
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ============================================================
  // Build
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayCurrency = _voucher?.currency ?? settings.currencyCode;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          _voucher != null
              ? '${'tr_local_34c435'.tr()} #${_voucher!.voucherNumber}'
              : 'print_payment_voucher'.tr(),
        ),
        centerTitle: true,
        backgroundColor: _themeColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          // ✅ عرض العملة في AppBar
          if (displayCurrency.isNotEmpty)
            Center(
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  displayCurrency,
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                ),
              ),
            ),
          if (!_isLoading && _pdfBytes != null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: Colors.white),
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
      body: _buildBody(settings, _themeColor, isDark),
    );
  }

  Widget _buildBody(SettingsProvider sp, Color primaryColor, bool isDark) {
    if (_isLoading) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          CircularProgressIndicator(color: primaryColor),
          const SizedBox(height: 16),
          Text('loading_voucher_data'.tr(),
              style:
                  TextStyle(color: isDark ? Colors.white70 : Colors.black87)),
          const SizedBox(height: 8),
          Text(_getLoadingMessage(),
              style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.grey[500] : Colors.grey[600])),
        ]),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.error_outline, size: 64, color: Colors.red.shade300),
          const SizedBox(height: 16),
          Text(_error!,
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh),
            label: Text('retry'.tr()),
            style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor, foregroundColor: Colors.white),
          ),
        ]),
      );
    }

    if (_pdfBytes == null) {
      return Center(
          child: Text('no_data_to_display'.tr(),
              style:
                  TextStyle(color: isDark ? Colors.white70 : Colors.black87)));
    }

    return Column(children: [
      // ============================================================
      // شريط معلومات (شركة | فرع | عملة | مستخدم)
      // ============================================================
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: isDark ? ThemeHelper.darkCard : Colors.grey.shade100,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
                '${_companyData?['name'] ?? 'company'.tr()} | ${_branchData?['name'] ?? 'main_branch'.tr()}',
                style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white70 : Colors.black87)),
            if (_voucher != null)
              Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8)),
                  child: Text(
                      '${'currency'.tr()}: ${_voucher!.currency}',
                      style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white70 : Colors.black87))),
            if (_userData != null)
              Text(
                  '${'printed_by'.tr()}: ${_userData!['full_name'] ?? _userData!['name'] ?? '---'}',
                  style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white70 : Colors.black87)),
          ],
        ),
      ),
      // ============================================================
      // ملخص السند
      // ============================================================
      if (_voucher != null)
        Container(
          padding: const EdgeInsets.all(12),
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _sum('voucher_number'.tr(), _voucher!.voucherNumber,
                      isDark: isDark),
                  const SizedBox(width: 12),
                  _sum('date'.tr(), _formatDate(_voucher!.date),
                      isDark: isDark),
                  const SizedBox(width: 12),
                  if (_voucher!.partyName != null)
                    _sum('beneficiary'.tr(), _voucher!.partyName!,
                        isDark: isDark),
                  const SizedBox(width: 12),
                  _sum('amount'.tr(), sp.formatMoney(_voucher!.amount),
                      vc: Colors.green, isDark: isDark),
                  const SizedBox(width: 12),
                  _sum(
                      'payment_method'.tr(),
                      _voucher!.paymentMethod == 'cash'
                          ? 'cash'.tr()
                          : 'bank'.tr(),
                      isDark: isDark),
                  const SizedBox(width: 12),
                  // شارة الحالة
                  Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                          color: (_voucher!.status == 'posted'
                                  ? Colors.green
                                  : Colors.orange)
                              .withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20)),
                      child: Text(
                          _voucher!.status == 'posted'
                              ? 'posted'.tr()
                              : 'pending'.tr(),
                          style: TextStyle(
                              fontSize: 12,
                              color: _voucher!.status == 'posted'
                                  ? Colors.green
                                  : Colors.orange,
                              fontWeight: FontWeight.bold))),
                ]),
          ),
        ),
      // ============================================================
      // معاينة PDF المدمجة
      // ============================================================
      Expanded(
        child: PdfPreview(
          build: (_) => _buildPdf(),
          allowSharing: true,
          allowPrinting: true,
          canChangeOrientation: false,
          canChangePageFormat: false,
          canDebug: false,
          pdfPreviewPageDecoration: BoxDecoration(
              color: isDark ? Colors.grey[900] : Colors.grey[200]),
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
                fontSize: 10, color: isDark ? Colors.grey[400] : Colors.grey)),
        const SizedBox(height: 2),
        Text(v,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: vc ?? (isDark ? Colors.white : Colors.black87)),
            overflow: TextOverflow.ellipsis),
      ]),
    );
  }

  String _getLoadingMessage() {
    if (_companyData == null) return 'loading_company_data'.tr();
    if (_branchData == null) return 'loading_branch_data'.tr();
    if (_userData == null) return 'loading_user_data'.tr();
    if (_voucher == null) return 'loading_voucher_data'.tr();
    return 'preparing_preview'.tr();
  }
}

// ============================================================
// ✅ شاشة معاينة الطباعة الموحدة (نفس نمط فاتورة الشراء)
// ============================================================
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
      appBar: AppBar(
          title: Text('print_preview'.tr()),
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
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
              color: isDark ? Colors.grey[900] : Colors.grey[300])),
    );
  }
}
