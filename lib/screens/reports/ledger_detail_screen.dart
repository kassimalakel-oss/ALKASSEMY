// lib/screens/reports/ledger_detail_screen.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:printing/printing.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/reports_service.dart'; // ✅ إضافة استيراد ReportsService
import '../../services/pdf/ledger_pdf_generator.dart';
import '../../models/account_model.dart';
import '../../models/ledger_entry.dart';
import '../../models/party_model.dart';
import '../../utils/theme_helper.dart';

class LedgerDetailScreen extends StatefulWidget {
  final AccountModel account;
  final List<LedgerEntry> entries;
  final double openingBalance;
  final double closingBalance;
  final DateTime? startDate;
  final DateTime? endDate;
  final PartyModel? party;

  const LedgerDetailScreen({
    super.key,
    required this.account,
    required this.entries,
    required this.openingBalance,
    required this.closingBalance,
    this.startDate,
    this.endDate,
    this.party,
  });

  @override
  State<LedgerDetailScreen> createState() => _LedgerDetailScreenState();
}

class _LedgerDetailScreenState extends State<LedgerDetailScreen>
    with WidgetsBindingObserver {
  bool _isPrinting = false;
  Uint8List? _pdfBytes;
  final LedgerPdfGenerator _pdfGenerator = LedgerPdfGenerator();
  late final ReportsService _reportsService; // ✅ إضافة ReportsService

  // ✅ متغيرات لتخزين البيانات المحسّنة
  List<LedgerEntry> _entries = [];
  double _openingBalance = 0;
  double _closingBalance = 0;
  double _totalDebit = 0;
  double _totalCredit = 0;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reportsService = ReportsService(); // ✅ تهيئة ReportsService
    _initializeData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reportsService.dispose(); // ✅ التخلص من الموارد
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  // ✅ تهيئة البيانات من widget
  void _initializeData() {
    _entries = widget.entries;
    _openingBalance = widget.openingBalance;
    _closingBalance = widget.closingBalance;
    _totalDebit = _entries.fold(0.0, (sum, e) => sum + e.debit);
    _totalCredit = _entries.fold(0.0, (sum, e) => sum + e.credit);
  }

  // ✅ دالة محسّنة لإعادة تحميل البيانات باستخدام ReportsService
  Future<void> _refreshData() async {
    if (!mounted) return;

    setState(() => _isLoading = true);

    try {
      // ✅ استخدام ReportsService للحصول على البيانات محدثة
      final entries = await _reportsService.getAccountLedger(
        accountId: widget.account.id!,
        startDate: widget.startDate,
        endDate: widget.endDate,
      );

      // ✅ فلترة حسب الجهة إذا كانت محددة
      List<LedgerEntry> filteredEntries = entries;
      if (widget.party != null) {
        filteredEntries =
            entries.where((e) => e.partyId == widget.party!.id).toList();
      }

      // ✅ حساب الإحصائيات
      double td = 0.0, tc = 0.0;
      for (final entry in filteredEntries) {
        td += entry.debit;
        tc += entry.credit;
      }

      final ob =
          filteredEntries.isNotEmpty ? filteredEntries.first.balance : 0.0;
      final cb = filteredEntries.isNotEmpty ? filteredEntries.last.balance : ob;

      if (mounted) {
        setState(() {
          _entries = filteredEntries;
          _openingBalance = ob;
          _closingBalance = cb;
          _totalDebit = td;
          _totalCredit = tc;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  // ✅ تنسيق التاريخ حسب اللغة
  String _formatDate(DateTime? date) {
    if (date == null) return '';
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
      return '${date.day} ${months[date.month - 1]} ${date.year}';
    }
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String _formatFileName(DateTime date) {
    return '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
  }

  Future<Uint8List> _generatePdf() async {
    final settingsProvider = _settings;
    final authService = Provider.of<AuthService>(context, listen: false);
    final companyId = await authService.getCurrentCompanyId();

    _pdfGenerator.initContext(
      userId: authService.currentUser?.id,
      companyId: companyId,
      branchId: authService.currentBranchId,
    );

    return await _pdfGenerator.generateLedger(
      account: widget.account,
      entries: _entries,
      openingBalance: _openingBalance,
      closingBalance: _closingBalance,
      totalDebit: _totalDebit,
      totalCredit: _totalCredit,
      startDate: widget.startDate,
      endDate: widget.endDate,
      settingsProvider: settingsProvider,
      party: widget.party,
    );
  }

  Future<void> _showPrintPreview() async {
    if (_entries.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('no_data_to_print'.tr()),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    setState(() => _isPrinting = true);

    try {
      _pdfBytes ??= await _generatePdf();

      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => _PrintPreviewScreen(
            pdfBytes: _pdfBytes!,
            fileName:
                '${'ledger'.tr()}_${widget.account.code}_${_formatFileName(DateTime.now())}.pdf',
            onPrint: () async {
              final freshPdf = await _generatePdf();
              await Printing.layoutPdf(
                onLayout: (format) async => freshPdf,
              );
            },
            onShare: () async {
              final freshPdf = await _generatePdf();
              await Printing.sharePdf(
                bytes: freshPdf,
                filename:
                    '${'ledger'.tr()}_${widget.account.code}_${_formatFileName(DateTime.now())}.pdf',
              );
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'print_error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
      }
    }
  }

  Future<void> _printDirectly() async {
    if (_entries.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('no_data_to_print'.tr())),
        );
      }
      return;
    }

    setState(() => _isPrinting = true);

    try {
      final pdfBytes = await _generatePdf();

      if (!mounted) return;

      await Printing.layoutPdf(
        onLayout: (format) async => pdfBytes,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'print_error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
      }
    }
  }

  Future<void> _sharePdf() async {
    if (_entries.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('no_data_to_print'.tr())),
        );
      }
      return;
    }

    setState(() => _isPrinting = true);

    try {
      final pdfBytes = await _generatePdf();

      if (!mounted) return;

      await Printing.sharePdf(
        bytes: pdfBytes,
        filename:
            '${'ledger'.tr()}_${widget.account.code}_${_formatFileName(DateTime.now())}.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'print_error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
            '${'ledger_detail'.tr()} - ${widget.account.getDisplayName(context)}'),
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          // ✅ عرض العملة في AppBar
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: const TextStyle(fontSize: 12, color: Colors.white),
              ),
            ),
          // ✅ عرض الجهة في AppBar إذا كانت محددة
          if (widget.party != null)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.purple.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.people, size: 14, color: Colors.white),
                  const SizedBox(width: 4),
                  Text(
                    widget.party!.displayName,
                    style: const TextStyle(fontSize: 11, color: Colors.white),
                  ),
                ],
              ),
            ),
          // ✅ زر تحديث البيانات
          IconButton(
            icon: _isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.refresh, color: Colors.white),
            onPressed: _isLoading ? null : _refreshData,
            tooltip: 'refresh'.tr(),
          ),
          if (_entries.isNotEmpty)
            PopupMenuButton<String>(
              icon: _isPrinting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.print, color: Colors.white),
              tooltip: 'print'.tr(),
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
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'direct_print',
                  child: ListTile(
                    leading: const Icon(Icons.print),
                    title: Text('direct_print'.tr()),
                    subtitle: Text('print_directly'.tr()),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'share',
                  child: ListTile(
                    leading: const Icon(Icons.share),
                    title: Text('share_pdf'.tr()),
                    subtitle: Text('share_as_pdf'.tr()),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildAccountInfoCard(settings, isDark, pc),
                  const SizedBox(height: 16),
                  _buildTableHeader(isDark, pc),
                  Expanded(
                    child: _buildEntriesTable(settings, isDark),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildAccountInfoCard(
    SettingsProvider settings,
    bool isDark,
    Color pc,
  ) {
    return Card(
      elevation: isDark ? 3 : 2,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: widget.account.typeColor
                        .withValues(alpha: isDark ? 0.3 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    widget.account.typeIcon,
                    color: widget.account.typeColor,
                    size: 32,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.account.getDisplayName(context),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${widget.account.code} - ${widget.account.name}',
                        style: TextStyle(
                          fontSize: 14,
                          color:
                              isDark ? Colors.grey[400] : Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: widget.account.typeColor
                              .withValues(alpha: isDark ? 0.3 : 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${widget.account.typeNameAr} | ${widget.account.natureName}',
                          style: TextStyle(
                            fontSize: 12,
                            color: widget.account.typeColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (widget.party != null)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.purple.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${'party'.tr()}: ${widget.party!.displayName}',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.purple.shade700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey[800] : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'period'.tr(),
                        style: TextStyle(
                          fontSize: 10,
                          color: isDark ? Colors.grey[400] : Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_formatDate(widget.startDate)} - ${_formatDate(widget.endDate)}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Divider(
                height: 24,
                color: isDark ? Colors.grey[700] : Colors.grey[300]),
            Row(
              children: [
                _buildBalanceCard(
                  label: 'opening_balance'.tr(),
                  value: _openingBalance,
                  settings: settings,
                  isDark: isDark,
                  icon: Icons.start,
                ),
                const SizedBox(width: 8),
                _buildBalanceCard(
                  label: 'total_debit'.tr(),
                  value: _totalDebit,
                  settings: settings,
                  isDark: isDark,
                  icon: Icons.trending_up,
                  color: Colors.green,
                ),
                const SizedBox(width: 8),
                _buildBalanceCard(
                  label: 'total_credit'.tr(),
                  value: _totalCredit,
                  settings: settings,
                  isDark: isDark,
                  icon: Icons.trending_down,
                  color: Colors.red,
                ),
                const SizedBox(width: 8),
                _buildBalanceCard(
                  label: 'closing_balance'.tr(),
                  value: _closingBalance,
                  settings: settings,
                  isDark: isDark,
                  icon: Icons.flag,
                  isBold: true,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[800] : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.receipt_long,
                    size: 18,
                    color: isDark ? Colors.grey[400] : Colors.grey.shade700,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'entries_count'.tr(args: [_entries.length.toString()]),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.grey[300] : Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceCard({
    required String label,
    required double value,
    required SettingsProvider settings,
    required bool isDark,
    IconData? icon,
    Color? color,
    bool isBold = false,
  }) {
    final cardColor = color ?? (value >= 0 ? Colors.green : Colors.red);

    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: cardColor.withValues(alpha: isDark ? 0.15 : 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: cardColor.withValues(alpha: isDark ? 0.3 : 0.2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) Icon(icon, size: 14, color: cardColor),
                if (icon != null) const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      color: isDark ? Colors.grey[400] : Colors.grey.shade600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              settings.formatMoney(value),
              style: TextStyle(
                fontSize: isBold ? 16 : 14,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
                color: cardColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTableHeader(bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: pc.withValues(alpha: isDark ? 0.15 : 0.05),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(12),
          topRight: Radius.circular(12),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.table_chart,
            size: 18,
            color: isDark ? Colors.white70 : pc,
          ),
          const SizedBox(width: 8),
          Text(
            'entries_details'.tr(),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : pc,
            ),
          ),
          const Spacer(),
          Text(
            'entries_count'.tr(args: [_entries.length.toString()]),
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEntriesTable(
    SettingsProvider settings,
    bool isDark,
  ) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: isDark ? Colors.grey[700]! : Colors.grey.shade300,
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(12),
          bottomRight: Radius.circular(12),
        ),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(12),
          bottomRight: Radius.circular(12),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SingleChildScrollView(
            child: DataTable(
              columnSpacing: 24,
              headingRowColor: WidgetStateProperty.all(
                isDark ? Colors.grey[800]! : Colors.grey.shade100,
              ),
              headingTextStyle: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
                fontSize: 13,
              ),
              dataTextStyle: TextStyle(
                color: isDark ? Colors.white70 : Colors.black87,
                fontSize: 13,
              ),
              columns: [
                DataColumn(label: Text('date'.tr())),
                DataColumn(label: Text('reference'.tr())),
                DataColumn(label: Text('description'.tr())),
                DataColumn(label: Text('debit'.tr()), numeric: true),
                DataColumn(label: Text('credit'.tr()), numeric: true),
                DataColumn(label: Text('balance'.tr()), numeric: true),
              ],
              rows: _buildDataRows(settings, isDark),
            ),
          ),
        ),
      ),
    );
  }

  List<DataRow> _buildDataRows(
    SettingsProvider settings,
    bool isDark,
  ) {
    final rows = <DataRow>[];

    // ✅ عرض الرصيد الافتتاحي
    rows.add(
      DataRow(
        color: WidgetStateProperty.all(
          isDark ? Colors.grey[800] : Colors.grey.shade50,
        ),
        cells: [
          const DataCell(Text('—')),
          const DataCell(Text('—')),
          DataCell(
            Row(
              children: [
                Icon(
                  Icons.start,
                  size: 16,
                  color: isDark ? Colors.grey[400] : Colors.grey.shade600,
                ),
                const SizedBox(width: 8),
                Text(
                  'opening_balance'.tr(),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.grey[300] : Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
          const DataCell(Text('—')),
          const DataCell(Text('—')),
          DataCell(
            Text(
              settings.formatMoney(_openingBalance),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: _openingBalance >= 0 ? Colors.green : Colors.red,
              ),
            ),
          ),
        ],
      ),
    );

    // ✅ عرض الحركات (تخطي isOpening إذا كان موجوداً)
    for (var entry in _entries) {
      // ✅ تخطي سطر الرصيد الافتتاحي إذا كان موجوداً (تم عرضه أعلاه)
      if (entry.isOpening) continue;

      rows.add(
        DataRow(
          cells: [
            DataCell(Text(_formatDate(entry.date))),
            DataCell(
              Text(
                entry.reference ?? '—',
                style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey.shade700,
                ),
              ),
            ),
            DataCell(
              SizedBox(
                width: 200,
                child: Text(
                  entry.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            DataCell(
              Text(
                entry.debit > 0 ? settings.formatMoney(entry.debit) : '—',
                style: TextStyle(color: Colors.green.shade700),
              ),
            ),
            DataCell(
              Text(
                entry.credit > 0 ? settings.formatMoney(entry.credit) : '—',
                style: TextStyle(color: Colors.red.shade700),
              ),
            ),
            DataCell(
              Text(
                settings.formatMoney(entry.balance),
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: entry.balance >= 0 ? Colors.green : Colors.red,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // ✅ عرض سطر إجمالي إذا كان هناك حركات
    if (_entries.isNotEmpty) {
      rows.add(
        DataRow(
          color: WidgetStateProperty.all(
            isDark ? Colors.grey[800] : Colors.grey.shade50,
          ),
          cells: [
            const DataCell(Text('—')),
            const DataCell(Text('—')),
            DataCell(
              Text(
                'total'.tr(),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.grey[300] : Colors.grey.shade700,
                ),
              ),
            ),
            DataCell(
              Text(
                _totalDebit > 0 ? settings.formatMoney(_totalDebit) : '—',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.green.shade700,
                ),
              ),
            ),
            DataCell(
              Text(
                _totalCredit > 0 ? settings.formatMoney(_totalCredit) : '—',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.red.shade700,
                ),
              ),
            ),
            DataCell(
              Text(
                settings.formatMoney(_closingBalance),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: _closingBalance >= 0 ? Colors.green : Colors.red,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return rows;
  }
}

// شاشة معاينة الطباعة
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
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('print_preview'.tr()),
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.share, color: Colors.white),
            onPressed: onShare,
            tooltip: 'share_pdf'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.print, color: Colors.white),
            onPressed: onPrint,
            tooltip: 'print'.tr(),
          ),
        ],
      ),
      body: PdfPreview(
        build: (format) => pdfBytes,
        pdfFileName: fileName,
        canChangeOrientation: true,
        canChangePageFormat: true,
        canDebug: false,
        pdfPreviewPageDecoration: BoxDecoration(
          color: isDark ? Colors.grey[900] : Colors.grey[300],
        ),
      ),
    );
  }
}
