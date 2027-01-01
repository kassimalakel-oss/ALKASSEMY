// lib/screens/payments/print_payment_screen.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:printing/printing.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/payment_service.dart';
import '../../services/pdf/payment_pdf_generator.dart';
import '../../models/payment_model.dart';
import '../../utils/theme_helper.dart';

class PrintPaymentScreen extends StatefulWidget {
  final String paymentId;
  const PrintPaymentScreen({super.key, required this.paymentId});

  @override
  State<PrintPaymentScreen> createState() => _PrintPaymentScreenState();
}

class _PrintPaymentScreenState extends State<PrintPaymentScreen> {
  final PaymentService _paymentService = PaymentService();
  final PaymentPdfGenerator _pdfGenerator = PaymentPdfGenerator();

  PaymentModel? _payment;
  bool _isLoading = true;
  String? _error;
  Uint8List? _pdfBytes;
  Map<String, dynamic>? _companyData;
  Map<String, dynamic>? _branchData;
  Map<String, dynamic>? _userData;

  @override
  void initState() {
    super.initState();
    _loadData();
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

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final sp = Provider.of<SettingsProvider>(context, listen: false);
      final authService = Provider.of<AuthService>(context, listen: false);

      _pdfGenerator.initContext(
        userId: authService.currentUser?.id,
        companyId: await authService.getCurrentCompanyId(),
        branchId: authService.currentBranchId,
      );

      final results = await Future.wait([
        _pdfGenerator.fetchCompanyData(),
        _pdfGenerator.fetchBranchData(),
        _pdfGenerator.fetchUserData(),
      ]);

      _companyData = results[0];
      _branchData = results[1];
      _userData = results[2];

      _payment = await _paymentService.getPaymentById(widget.paymentId);

      if (_payment == null) {
        if (mounted) {
          setState(() {
            _error = 'payment_not_found'.tr();
            _isLoading = false;
          });
        }
        return;
      }

      _pdfBytes = await _pdfGenerator.generatePaymentVoucher(
          payment: _payment!, settingsProvider: sp);
      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '${'error_occurred'.tr()}: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _printDirectly() async {
    if (_pdfBytes == null) {
      _showSnackBar('tr_local_ab247d'.tr(), Colors.amber);
      return;
    }
    await Printing.layoutPdf(
      onLayout: (format) async => _pdfBytes!,
      name: '${_payment?.paymentTypeName}_${_payment?.paymentNumber}.pdf',
    );
  }

  Future<void> _sharePdf() async {
    if (_pdfBytes == null) {
      _showSnackBar('tr_local_ab247d'.tr(), Colors.amber);
      return;
    }
    await Printing.sharePdf(
      bytes: _pdfBytes!,
      filename:
          '${_payment?.paymentTypeName}_${_payment?.paymentNumber ?? 'payment'}.pdf',
    );
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(message),
          backgroundColor: color,
          duration: const Duration(seconds: 3)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = context.watch<SettingsProvider>();
    final themeColor = _payment?.isReceipt == true
        ? const Color(0xFF2E7D32)
        : const Color(0xFFD84315);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: _buildAppBar(themeColor),
      body: _isLoading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: themeColor),
                  const SizedBox(height: 16),
                  Text('preparing_preview'.tr(),
                      style: TextStyle(
                          color: isDark ? Colors.grey[400] : Colors.grey[600])),
                ],
              ),
            )
          : _error != null
              ? _buildErrorView(themeColor)
              : Column(
                  children: [
                    _buildTopBanner(isDark, themeColor),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1400),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              if (constraints.maxWidth > 850) {
                                return _buildWideScreenLayout(
                                    isDark, themeColor, settings);
                              } else {
                                return _buildMobileScreenLayout(
                                    isDark, themeColor, settings);
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
      bottomNavigationBar: (_isLoading || _error != null)
          ? null
          : _buildBottomActions(isDark, themeColor),
    );
  }

  AppBar _buildAppBar(Color themeColor) {
    final title =
        _payment?.isReceipt == true ? 'receipt_voucher_print_title'.tr() : 'tr_local_34c435'.tr();
    return AppBar(
      title: Text(
        _payment != null
            ? '$title #${_payment!.paymentNumber}'
            : 'tr_local_cffb84'.tr(),
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
      ),
      centerTitle: false,
      backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      elevation: 0,
      iconTheme: IconThemeData(color: Theme.of(context).colorScheme.onSurface),
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'tr_local_7f4d9e'.tr(),
          onPressed: _loadData,
        ),
        if (!_isLoading && _pdfBytes != null) ...[
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'tr_local_54aa69'.tr(),
            onPressed: _sharePdf,
          ),
          IconButton(
            icon: const Icon(Icons.print),
            tooltip: 'print_receipt'.tr(),
            onPressed: _printDirectly,
          ),
        ],
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildTopBanner(bool isDark, Color themeColor) {
    final isReceipt = _payment?.isReceipt ?? true;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
            bottom: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
                width: 1)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: themeColor.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(Icons.picture_as_pdf, color: themeColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isReceipt
                      ? 'tr_local_797c5e'.tr()
                      : 'tr_local_07733f'.tr(),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.bold),
                ),
                Text(
                  'tr_local_76951d'.tr(),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView(Color themeColor) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(_error!,
              style: const TextStyle(color: Colors.red, fontSize: 16)),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh),
            label: Text('retry'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: themeColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // تخطيط الشاشات الكبيرة (Tablet / Desktop)
  // ============================================================
  Widget _buildWideScreenLayout(
      bool isDark, Color themeColor, SettingsProvider settings) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 4,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildSummaryCard(isDark, themeColor, settings),
              const SizedBox(height: 16),
              _buildQuickActionsCard(isDark, themeColor),
            ],
          ),
        ),
        VerticalDivider(
            width: 1, color: Theme.of(context).colorScheme.outlineVariant),
        Expanded(
          flex: 8,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _buildPdfPreviewCard(isDark, themeColor),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // تخطيط الشاشات الصغيرة (Mobile)
  // ============================================================
  Widget _buildMobileScreenLayout(
      bool isDark, Color themeColor, SettingsProvider settings) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildSummaryCard(isDark, themeColor, settings),
        const SizedBox(height: 16),
        SizedBox(
          height: 600,
          child: _buildPdfPreviewCard(isDark, themeColor),
        ),
        const SizedBox(height: 80),
      ],
    );
  }

  Widget _buildBottomActions(bool isDark, Color themeColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
            top: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, -3))
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.print, size: 20),
                label: Text('tr_local_9e2c76'.tr(),
                    style:
                        const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: themeColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _printDirectly,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 1,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.share, size: 18),
                label: Text('share_pdf'.tr()),
                style: OutlinedButton.styleFrom(
                  foregroundColor: themeColor,
                  side: BorderSide(color: themeColor, width: 1.2),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _sharePdf,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
      bool isDark, Color themeColor, SettingsProvider settings) {
    if (_payment == null) return const SizedBox.shrink();

    return _buildSectionCard(
      isDark: isDark,
      title: 'tr_local_e6bd1b'.tr(),
      icon: Icons.receipt_long,
      themeColor: themeColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'tr_local_e5e332'.tr(),
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    settings.formatMoneyWithDisplayCurrency(_payment!.amount),
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: themeColor),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: themeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  _payment!.paymentTypeName,
                  style: TextStyle(
                      color: themeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 12),
          _buildInfoItem(
              isDark, '_pdf_dynamic_label_0237'.tr(), _payment!.paymentNumber, Icons.tag),
          const SizedBox(height: 12),
          _buildInfoItem(isDark, 'voucherDate'.tr(),
              _formatDate(_payment!.paymentDate), Icons.calendar_today),
          const SizedBox(height: 12),
          _buildInfoItem(isDark, 'tr_local_33e459'.tr(), _payment!.displayPartyName,
              Icons.business),
          const SizedBox(height: 12),
          _buildInfoItem(isDark, '_pdf_dynamic_label_0266'.tr(), _payment!.paymentMethodName,
              _payment!.paymentMethodIcon),
          if (_companyData != null || _branchData != null) ...[
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 12),
            _buildInfoItem(
              isDark,
              'tr_local_db4f4b'.tr(),
              '${_companyData?['name'] ?? '-'} | ${_branchData?['name'] ?? '-'}',
              Icons.business_center,
            ),
            if (_userData != null) ...[
              const SizedBox(height: 12),
              _buildInfoItem(
                isDark,
                'tr_local_5f25b6'.tr(),
                _userData?['full_name'] ?? _userData?['username'] ?? '-',
                Icons.person,
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildQuickActionsCard(bool isDark, Color themeColor) {
    return _buildSectionCard(
      isDark: isDark,
      title: 'tr_local_b44702'.tr(),
      icon: Icons.tune,
      themeColor: themeColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ElevatedButton.icon(
            icon: const Icon(Icons.print, size: 18),
            label: Text('print_receipt'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: themeColor,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: _printDirectly,
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.share, size: 18),
            label: Text('tr_local_150bfe'.tr()),
            style: OutlinedButton.styleFrom(
              foregroundColor: themeColor,
              side: BorderSide(color: themeColor, width: 1.2),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: _sharePdf,
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.refresh, size: 18),
            label: Text('tr_local_007420'.tr()),
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
              side: BorderSide(color: Theme.of(context).colorScheme.outline, width: 1.2),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: _loadData,
          ),
        ],
      ),
    );
  }

  Widget _buildPdfPreviewCard(bool isDark, Color themeColor) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.01),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              border: Border(
                  bottom: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant)),
            ),
            child: Row(
              children: [
                Icon(Icons.preview, color: themeColor, size: 20),
                const SizedBox(width: 8),
                Text('tr_local_da5371'.tr(),
                    style:
                        const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.picture_as_pdf, size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      SizedBox(width: 4),
                      Text('PDF Preview',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Theme(
              data: ThemeData.light(),
              child: PdfPreview(
                build: (format) async => _pdfBytes!,
                useActions: false,
                canChangeOrientation: false,
                canChangePageFormat: false,
                canDebug: false,
                pdfPreviewPageDecoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0D0D0D) : Colors.grey[300],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem(
      bool isDark, String label, String value, IconData icon) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11)),
              const SizedBox(height: 3),
              Text(
                value,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectionCard({
    required bool isDark,
    required String title,
    required IconData icon,
    required Color themeColor,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.01),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: themeColor, size: 20),
              const SizedBox(width: 8),
              Text(title,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}
