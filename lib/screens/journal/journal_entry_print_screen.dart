// lib/screens/journal/journal_entry_print_screen.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:printing/printing.dart';
import 'package:alqasemysoft/providers/settings_provider.dart';
import 'package:alqasemysoft/services/auth_service.dart';
import 'package:alqasemysoft/models/journal_entry_model.dart';
import 'package:alqasemysoft/services/pdf/journal_pdf_generator.dart';
import 'package:alqasemysoft/services/accounting_service.dart';
import 'package:alqasemysoft/utils/theme_helper.dart';
import 'package:alqasemysoft/widgets/currency_selector.dart';
import 'package:alqasemysoft/widgets/currency_display_badge.dart';

class JournalEntryPrintScreen extends StatefulWidget {
  final String entryId;
  final CompleteJournalEntry? entry;
  final String? userId;
  final String? companyId;
  final String? branchId;

  const JournalEntryPrintScreen({
    super.key,
    this.entryId = '',
    this.entry,
    this.userId,
    this.companyId,
    this.branchId,
  });

  @override
  State<JournalEntryPrintScreen> createState() =>
      _JournalEntryPrintScreenState();
}

class _JournalEntryPrintScreenState extends State<JournalEntryPrintScreen>
    with WidgetsBindingObserver {
  final JournalPdfGenerator _pdfGenerator = JournalPdfGenerator();
  final AccountingService _accountingService = AccountingService();

  bool _isLoading = true;
  String? _error;
  CompleteJournalEntry? _entry;
  Uint8List? _pdfBytes;

  Map<String, dynamic>? _companyData;
  Map<String, dynamic>? _branchData;
  Map<String, dynamic>? _userData;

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
      final settingsProvider =
          Provider.of<SettingsProvider>(context, listen: false);
      final authService = Provider.of<AuthService>(context, listen: false);

      final currentCompanyId = widget.companyId ??
          authService.companyId ??
          await authService.getCurrentCompanyId();
      final currentUserId = widget.userId ?? authService.currentUser?.id;
      final currentBranchId = widget.branchId ?? authService.currentBranchId;

      _pdfGenerator.initContext(
        userId: currentUserId,
        companyId: currentCompanyId,
        branchId: currentBranchId,
      );

      final results = await Future.wait([
        _pdfGenerator.fetchCompanyData(),
        _pdfGenerator.fetchBranchData(),
        _pdfGenerator.fetchUserData(),
      ]);
      _companyData = results[0];
      _branchData = results[1];
      _userData = results[2];

      _entry = widget.entry ??
          (widget.entryId.isNotEmpty
              ? await _accountingService.getCompleteJournalEntry(widget.entryId)
              : null);

      if (_entry == null) {
        setState(() {
          _error = 'entry_not_found'.tr();
          _isLoading = false;
        });
        return;
      }

      _pdfBytes = await _pdfGenerator.generateJournalEntry(
        entry: _entry!,
        settingsProvider: settingsProvider,
      );

      setState(() => _isLoading = false);
    } catch (e) {
      setState(() {
        _error = '${'error'.tr()}: $e';
        _isLoading = false;
      });
    }
  }

  Future<Uint8List> _buildPdf() async {
    if (_pdfBytes != null) return _pdfBytes!;
    if (_entry == null) throw Exception('data_not_available'.tr());
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    _pdfGenerator.initContext(
      userId: widget.userId,
      companyId: widget.companyId,
      branchId: widget.branchId,
    );
    return await _pdfGenerator.generateJournalEntry(
      entry: _entry!,
      settingsProvider: settings,
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final primaryColor = ThemeHelper.primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final displayCurrency = settings.displayCurrencyCode;
    final displaySymbol = settings.currencySymbol;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('print_entry'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          const CurrencySelector(),
          const CurrencyDisplayBadge(),
          if (!_isLoading && _pdfBytes != null) ...[
            IconButton(
              icon: const Icon(Icons.print),
              tooltip: 'print'.tr(),
              onPressed: () async => await Printing.sharePdf(
                bytes: _pdfBytes!,
                filename:
                    'journal_entry_${_entry?.entry.displayNumber ?? 'entry'}.pdf',
              ),
            ),
            IconButton(
              icon: const Icon(Icons.share),
              tooltip: 'share'.tr(),
              onPressed: () async => await Printing.sharePdf(
                bytes: _pdfBytes!,
                filename:
                    'journal_entry_${_entry?.entry.displayNumber ?? 'entry'}.pdf',
              ),
            ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'print_direct') {
                  await Printing.layoutPdf(
                    onLayout: (_) async => _pdfBytes!,
                    name:
                        '${'journal_entry'.tr()}_${_entry?.entry.displayNumber}.pdf',
                  );
                } else if (v == 'save') {
                  await Printing.sharePdf(
                    bytes: _pdfBytes!,
                    filename:
                        'journal_entry_${_entry?.entry.displayNumber}.pdf',
                  );
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'print_direct',
                  child: ListTile(
                    leading: const Icon(Icons.print_outlined),
                    title: Text('direct_print'.tr()),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'save',
                  child: ListTile(
                    leading: const Icon(Icons.save_alt),
                    title: Text('save_pdf'.tr()),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: _buildBody(
          settings, displayCurrency, displaySymbol, primaryColor, isDark),
    );
  }

  Widget _buildBody(SettingsProvider settings, String displayCurrency,
      String displaySymbol, Color primaryColor, bool isDark) {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: primaryColor),
            const SizedBox(height: 16),
            Text('loading_entry_data'.tr(),
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            Text(
              _getLoadingMessage(),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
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
          ],
        ),
      );
    }
    if (_pdfBytes == null) {
      return Center(
        child: Text('no_data_to_display'.tr(),
            style:
                TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
    }

    final displayTotalDebit =
        settings.convertToDisplayCurrency(_entry!.totalDebit);
    final displayTotalCredit =
        settings.convertToDisplayCurrency(_entry!.totalCredit);
    final displayDifference =
        settings.convertToDisplayCurrency(_entry!.difference);

    return Column(
      children: [
        // شريط المعلومات العلوي
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                '${_companyData?['name'] ?? 'company'.tr()} | ${_branchData?['name'] ?? 'main_branch'.tr()}',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${'currency'.tr()}: $displayCurrency',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (_userData != null)
                Text(
                  '${'printed_by'.tr()}: ${_userData!['name'] ?? '---'}',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),

        // ملخص الحسابات
        if (_entry != null)
          Container(
            padding: const EdgeInsets.all(12),
            color: Theme.of(context).colorScheme.surface,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildSummaryItem(
                    'entry_number'.tr(),
                    '#${_entry!.entry.displayNumber}',
                    isDark,
                  ),
                  _buildSummaryItem(
                    'date'.tr(),
                    _entry!.entry.formattedDate,
                    isDark,
                  ),
                  _buildSummaryItem(
                    'lbl_الصندوق_المالي'.tr(),
                    _entry!.entry.cashBoxId != null ? 'cash_box_selected'.tr() : 'defaultTheme'.tr(),
                    isDark,
                  ),
                  _buildSummaryItem(
                    'total_debit'.tr(),
                    settings.formatMoney(displayTotalDebit),
                    isDark,
                    valueColor: Colors.red,
                  ),
                  _buildSummaryItem(
                    'total_credit'.tr(),
                    settings.formatMoney(displayTotalCredit),
                    isDark,
                    valueColor: Colors.green,
                  ),
                  _buildSummaryItem(
                    'difference'.tr(),
                    settings.formatMoney(displayDifference),
                    isDark,
                    valueColor: _entry!.isBalanced ? Colors.green : Colors.red,
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: (_entry!.isBalanced ? Colors.green : Colors.red)
                          .withValues(alpha: isDark ? 0.3 : 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _entry!.isBalanced ? 'balanced'.tr() : 'unbalanced'.tr(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: _entry!.isBalanced
                            ? Colors.green.shade800
                            : Colors.red.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

        // معاينة ملف الـ PDF
        Expanded(
          child: PdfPreview(
            build: (_) => _buildPdf(),
            allowSharing: true,
            allowPrinting: true,
            canChangeOrientation: false,
            canChangePageFormat: false,
            canDebug: false,
            pdfPreviewPageDecoration: BoxDecoration(
              color: isDark ? Colors.grey[900] : Colors.grey.shade300,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryItem(
    String label,
    String value,
    bool isDark, {
    Color? valueColor,
    double? maxWidth,
  }) {
    return Container(
      constraints:
          maxWidth != null ? BoxConstraints(maxWidth: maxWidth) : null,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: valueColor ?? Theme.of(context).colorScheme.onSurface,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  String _getLoadingMessage() {
    if (_companyData == null) return 'loading_company_data'.tr();
    if (_branchData == null) return 'loading_branch_data'.tr();
    if (_userData == null) return 'loading_user_data'.tr();
    if (_entry == null) return 'loading_entry_data'.tr();
    return 'preparing_preview'.tr();
  }
}