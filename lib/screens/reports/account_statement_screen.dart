// lib/screens/reports/account_statement_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter/widgets.dart' as fw;
import 'package:provider/provider.dart';
import 'package:printing/printing.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:pdf/pdf.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/accounting_service.dart';
import '../../services/reports_service.dart'; // ✅ إضافة ReportsService
import '../../services/pdf/statement_pdf_generator.dart';
import '../../models/account_model.dart';
import '../../models/journal_detail_model.dart';
import '../../models/ledger_entry.dart'; // ✅ إضافة LedgerEntry
import '../../utils/theme_helper.dart';
import 'dart:typed_data';

class AccountStatementScreen extends StatefulWidget {
  const AccountStatementScreen({super.key});

  @override
  State<AccountStatementScreen> createState() => _AccountStatementScreenState();
}

class _AccountStatementScreenState extends State<AccountStatementScreen>
    with WidgetsBindingObserver {
  List<AccountModel> _accounts = [];
  AccountModel? _selectedAccount;
  DateTime? _startDate;
  DateTime? _endDate;
  List<LedgerEntry> _entries = []; // ✅ تغيير النوع إلى LedgerEntry
  double _openingBalance = 0;
  double _closingBalance = 0;
  double _totalDebit = 0;
  double _totalCredit = 0;
  bool _isLoading = true;
  bool _isLoadingStatement = false;
  bool _isPrinting = false;
  String? _error;
  String? _companyId;
  late final AccountingService _accountingService;
  late final ReportsService _reportsService; // ✅ إضافة ReportsService
  final StatementPdfGenerator _pdfGenerator = StatementPdfGenerator();
  Uint8List? _pdfBytes;

  // ✅ العملة المستهدفة للعرض
  String? _displayCurrencyCode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _accountingService = AccountingService();
    _reportsService = ReportsService();
    _loadAccounts();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reportsService.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  SettingsProvider get _settings => context.settingsProvider;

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

  String _formatMoney(double amount) {
    return NumberFormat('#,##0.00', 'en').format(amount);
  }

  // ✅ عرض المبلغ مع رمز العملة ودعم العملات
  Widget _buildMoneyWidget(double amount, String symbol,
      {double fontSize = 14, Color? color, String? currencyCode}) {
    final displayCurrency = currencyCode ?? _displayCurrencyCode ?? 'YER';
    return fw.Directionality(
      textDirection: fw.TextDirection.ltr,
      child: Text(
        '${_formatMoney(amount)} $displayCurrency',
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
    );
  }

  // ✅ جلب العملة المعروضة
  String get _displayCurrency {
    return _displayCurrencyCode ?? _settings.currencyCode;
  }

  Future<void> _loadAccounts() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();

      if (_companyId != null) {
        final accounts = await _accountingService.getAccounts(_companyId!);
        accounts.sort((a, b) => a.code.compareTo(b.code));

        if (mounted) {
          setState(() {
            _accounts = accounts;
            _isLoading = false;
          });
        }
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

  // ✅ دالة محسّنة باستخدام ReportsService
  Future<void> _loadStatement() async {
    if (_selectedAccount == null) return;

    if (!mounted) return;

    setState(() {
      _isLoadingStatement = true;
      _error = null;
    });

    try {
      // ✅ استخدام ReportsService بدلاً من AccountingService مباشرة
      final entries = await _reportsService.getAccountLedger(
        accountId: _selectedAccount!.id!,
        startDate: _startDate,
        endDate: _endDate,
      );

      // ✅ حساب الإحصائيات من النتائج
      double td = 0.0, tc = 0.0;
      for (final entry in entries.where((entry) => !entry.isOpening)) {
        td += entry.debit;
        tc += entry.credit;
      }

      final openingRows = entries.where((entry) => entry.isOpening);
      final ob = openingRows.isNotEmpty ? openingRows.first.balance : 0.0;
      final cb = entries.isNotEmpty ? entries.last.balance : ob;

      if (mounted) {
        setState(() {
          _entries = entries;
          _openingBalance = ob;
          _totalDebit = td;
          _totalCredit = tc;
          _closingBalance = cb;
          _isLoadingStatement = false;
          _pdfBytes = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '${'error'.tr()}: $e';
          _entries = [];
          _isLoadingStatement = false;
        });
      }
    }
  }

  // ✅ إضافة دالة لتبديل العملة المعروضة
  void _toggleCurrency() {
    setState(() {
      if (_displayCurrencyCode == null) {
        _displayCurrencyCode = 'USD';
      } else if (_displayCurrencyCode == 'USD') {
        _displayCurrencyCode = 'SAR';
      } else if (_displayCurrencyCode == 'SAR') {
        _displayCurrencyCode = null;
      } else {
        _displayCurrencyCode = null;
      }
    });
  }

  // ✅ تحويل LedgerEntry إلى JournalDetailModel للطباعة
  List<JournalDetailModel> _convertToJournalDetails() {
    return _entries.map((entry) {
      return JournalDetailModel(
        entryId: entry.entryId ?? '',
        accountId: _selectedAccount!.id!,
        debit: entry.debit,
        credit: entry.credit,
        description: entry.description,
        createdAt: entry.date,
        partyId: entry.partyId,
        party: entry.party,
      );
    }).toList();
  }

  Future<Uint8List> _generatePdf() async {
    final sp = _settings;
    final authService = Provider.of<AuthService>(context, listen: false);

    _pdfGenerator.initContext(
      userId: authService.currentUser?.id,
      companyId: _companyId,
      branchId: authService.currentBranchId,
    );

    // ✅ تحويل البيانات إلى النوع المطلوب للطباعة
    final details = _convertToJournalDetails();

    return await _pdfGenerator.generateStatement(
      type: StatementType.account,
      account: _selectedAccount,
      entries: details,
      openingBalance: _openingBalance,
      closingBalance: _closingBalance,
      totalDebit: _totalDebit,
      totalCredit: _totalCredit,
      startDate: _startDate,
      endDate: _endDate,
      settingsProvider: sp,
    );
  }

  Future<void> _showPrintPreview() async {
    if (_selectedAccount == null || _entries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_data_to_print'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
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
                '${'account_statement'.tr()}_${_selectedAccount!.code}_${_formatFileName(DateTime.now())}.pdf',
            onPrint: () async {
              final freshPdf = await _generatePdf();
              await Printing.layoutPdf(
                onLayout: (PdfPageFormat format) async => freshPdf,
              );
            },
            onShare: () async {
              final freshPdf = await _generatePdf();
              await Printing.sharePdf(
                bytes: freshPdf,
                filename:
                    '${'account_statement'.tr()}_${_selectedAccount!.code}_${_formatFileName(DateTime.now())}.pdf',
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
    if (_selectedAccount == null || _entries.isEmpty) return;

    if (!mounted) return;

    setState(() => _isPrinting = true);

    try {
      final pdfBytes = await _generatePdf();

      if (!mounted) return;

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdfBytes,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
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
    if (_selectedAccount == null || _entries.isEmpty) return;

    if (!mounted) return;

    setState(() => _isPrinting = true);

    try {
      final pdfBytes = await _generatePdf();

      if (!mounted) return;

      await Printing.sharePdf(
        bytes: pdfBytes,
        filename:
            '${'account_statement'.tr()}_${_selectedAccount!.code}_${_formatFileName(DateTime.now())}.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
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

  String _getAppBarTitle() {
    if (_selectedAccount != null) {
      return '${'account_statement'.tr()}: ${_selectedAccount!.getDisplayName(context)}';
    }
    return 'account_statement'.tr();
  }

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: DateTimeRange(
        start: _startDate ?? DateTime.now().subtract(const Duration(days: 30)),
        end: _endDate ?? DateTime.now(),
      ),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      locale: context.locale,
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.fromSeed(
              seedColor: ThemeHelper.primaryColor,
              brightness: isDark ? Brightness.dark : Brightness.light,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
      _loadStatement();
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
        title: Text(_getAppBarTitle()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          // ✅ زر تبديل العملة
          IconButton(
            icon: const Icon(Icons.currency_exchange, color: Colors.white),
            onPressed: _toggleCurrency,
            tooltip: 'change_currency'.tr(),
          ),
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _displayCurrency,
                style: const TextStyle(fontSize: 11, color: Colors.white),
              ),
            ),
          if (_selectedAccount != null && _entries.isNotEmpty)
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
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadAccounts,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null && _accounts.isEmpty
              ? _buildErrorWidget(pc)
              : LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 600) {
                      return _buildMobileLayout(settings, isDark, pc);
                    }
                    return _buildDesktopLayout(settings, isDark, pc);
                  },
                ),
    );
  }

  Widget _buildDesktopLayout(SettingsProvider settings, bool isDark, Color pc) {
    return Row(
      children: [
        Container(
          width: 300,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border(
              right: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          child: _buildAccountsList(settings, isDark, pc),
        ),
        Expanded(
          child: _selectedAccount == null
              ? _buildSelectAccountPrompt(isDark)
              : _buildStatementView(settings, isDark),
        ),
      ],
    );
  }

  Widget _buildMobileLayout(SettingsProvider settings, bool isDark, Color pc) {
    if (_selectedAccount == null) {
      return _buildAccountsList(settings, isDark, pc);
    }
    return _buildStatementView(settings, isDark);
  }

  Widget _buildAccountsList(SettingsProvider settings, bool isDark, Color pc) {
    return Column(
      children: [
        // ✅ بطاقة العملة مع إمكانية التبديل
        InkWell(
          onTap: _toggleCurrency,
          child: Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [
                        pc.withValues(alpha: 0.8),
                        ThemeHelper.secondaryColor.withValues(alpha: 0.8)
                      ]
                    : [pc, ThemeHelper.secondaryColor],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.currency_exchange,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _displayCurrency,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Icon(
                  Icons.swap_horiz,
                  color: Colors.white70,
                  size: 16,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              OutlinedButton.icon(
                onPressed: _selectDateRange,
                icon: const Icon(Icons.calendar_month, size: 18),
                label: Text(
                  _startDate == null && _endDate == null
                      ? 'select_period'.tr()
                      : '${_formatDate(_startDate)} - ${_formatDate(_endDate)}',
                  style: const TextStyle(fontSize: 12),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  minimumSize: const Size(double.infinity, 40),
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: _loadStatement,
                icon: const Icon(Icons.search, size: 18),
                label: Text('show'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  minimumSize: const Size(double.infinity, 40),
                ),
              ),
            ],
          ),
        ),
        Divider(color: Theme.of(context).colorScheme.outlineVariant),
        Expanded(
          child: _accounts.isEmpty
              ? Center(
                  child: Text(
                    'no_accounts'.tr(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: _accounts.length,
                  itemBuilder: (_, i) {
                    final account = _accounts[i];
                    final isSelected = _selectedAccount?.id == account.id;

                    return ListTile(
                      selected: isSelected,
                      selectedTileColor:
                          pc.withValues(alpha: isDark ? 0.2 : 0.1),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: account.typeColor.withValues(
                            alpha: isDark ? 0.3 : 0.1,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          account.typeIcon,
                          color: account.typeColor,
                          size: 18,
                        ),
                      ),
                      title: Text(
                        account.getDisplayName(context),
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        account.code,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: _buildMoneyWidget(
                        account.balance,
                        _displayCurrency,
                        fontSize: 12,
                      ),
                      onTap: () {
                        setState(() => _selectedAccount = account);
                        _loadStatement();
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSelectAccountPrompt(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt_long,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'select_account_prompt'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'select_account_description'.tr(),
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatementView(SettingsProvider settings, bool isDark) {
    if (_isLoadingStatement) {
      return Center(
        child: CircularProgressIndicator(color: ThemeHelper.primaryColor),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                size: 48,
                color: Colors.red,
              ),
              const SizedBox(height: 16),
              Text(
                _error!,
                style: const TextStyle(color: Colors.red),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _loadStatement,
                icon: const Icon(Icons.refresh),
                label: Text('retry'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeHelper.primaryColor,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        _buildStatementHeader(settings, isDark),
        Expanded(
          child: _entries.isEmpty
              ? _buildEmptyStatement(isDark)
              : _buildStatementTable(settings, isDark),
        ),
      ],
    );
  }

  Widget _buildStatementHeader(SettingsProvider settings, bool isDark) {
    final pc = ThemeHelper.primaryColor;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: pc.withValues(alpha: isDark ? 0.15 : 0.05),
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _selectedAccount!.typeColor.withValues(
                alpha: isDark ? 0.3 : 0.1,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              _selectedAccount!.typeIcon,
              color: _selectedAccount!.typeColor,
              size: 28,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _selectedAccount!.getDisplayName(context),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                Text(
                  '${_selectedAccount!.code} - ${_selectedAccount!.name}',
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          _buildMoneyWidget(
            _closingBalance,
            _displayCurrency,
            fontSize: 18,
            color: _closingBalance >= 0 ? Colors.green : Colors.red,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyStatement(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt_long,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'no_transactions'.tr(),
              style: TextStyle(
                fontSize: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                setState(() {
                  _startDate = null;
                  _endDate = null;
                });
                _loadStatement();
              },
              icon: const Icon(Icons.calendar_today),
              label: Text('show_all_periods'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemeHelper.primaryColor,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatementTable(SettingsProvider settings, bool isDark) {
    final pc = ThemeHelper.primaryColor;

    return SingleChildScrollView(
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 24,
              headingRowColor: WidgetStateProperty.all(
                isDark ? Colors.grey[800]! : Colors.grey.shade50,
              ),
              headingTextStyle: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              dataTextStyle: TextStyle(
                color: isDark ? Colors.white70 : Colors.black87,
              ),
              columns: [
                DataColumn(label: Text('date'.tr())),
                DataColumn(label: Text('description'.tr())),
                DataColumn(
                  label: Text('debit'.tr()),
                  numeric: true,
                ),
                DataColumn(
                  label: Text('credit'.tr()),
                  numeric: true,
                ),
                DataColumn(
                  label: Text('balance'.tr()),
                  numeric: true,
                ),
              ],
              rows: _buildDataRows(settings, isDark),
            ),
          ),
          Divider(color: Theme.of(context).colorScheme.outlineVariant),
          _buildSummaryCards(settings, isDark, pc),
        ],
      ),
    );
  }

  List<DataRow> _buildDataRows(SettingsProvider settings, bool isDark) {
    final rows = <DataRow>[];

    // ✅ عرض الرصيد الافتتاحي
    rows.add(
      DataRow(
        color: WidgetStateProperty.all(
          Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
        cells: [
          const DataCell(Text('—')),
          DataCell(
            Text(
              'opening_balance'.tr(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.grey[300] : Colors.grey.shade700,
              ),
            ),
          ),
          const DataCell(Text('—')),
          const DataCell(Text('—')),
          DataCell(
            _buildMoneyWidget(
              _openingBalance,
              _displayCurrency,
            ),
          ),
        ],
      ),
    );

    // ✅ عرض الحركات (تخطي isOpening إذا كان موجوداً)
    for (var entry in _entries) {
      // ✅ تخطي سطر الرصيد الافتتاحي إذا كان موجوداً (تم عرضه أعلاه)
      if (entry.isOpening) continue;

      String desc = entry.description;
      if (desc.length > 40) {
        desc = '${desc.substring(0, 37)}...';
      }

      rows.add(
        DataRow(
          cells: [
            DataCell(Text(_formatDate(entry.date))),
            DataCell(
              Tooltip(
                message: entry.description,
                child: Text(
                  desc,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            DataCell(
              entry.debit > 0
                  ? _buildMoneyWidget(
                      entry.debit,
                      _displayCurrency,
                      color: Colors.green,
                    )
                  : const Text('—'),
            ),
            DataCell(
              entry.credit > 0
                  ? _buildMoneyWidget(
                      entry.credit,
                      _displayCurrency,
                      color: Colors.red,
                    )
                  : const Text('—'),
            ),
            DataCell(
              _buildMoneyWidget(
                entry.balance,
                _displayCurrency,
              ),
            ),
          ],
        ),
      );
    }

    return rows;
  }

  Widget _buildSummaryCards(SettingsProvider settings, bool isDark, Color pc) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Wrap(
        spacing: 16,
        runSpacing: 16,
        alignment: WrapAlignment.end,
        children: [
          _buildSummaryCard(
            label: 'opening_balance'.tr(),
            value: _openingBalance,
            settings: settings,
            isDark: isDark,
          ),
          _buildSummaryCard(
            label: 'total_debit'.tr(),
            value: _totalDebit,
            settings: settings,
            isDark: isDark,
            color: Colors.green,
          ),
          _buildSummaryCard(
            label: 'total_credit'.tr(),
            value: _totalCredit,
            settings: settings,
            isDark: isDark,
            color: Colors.red,
          ),
          _buildSummaryCard(
            label: 'closing_balance'.tr(),
            value: _closingBalance,
            settings: settings,
            isDark: isDark,
            isBold: true,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard({
    required String label,
    required double value,
    required SettingsProvider settings,
    required bool isDark,
    Color? color,
    bool isBold = false,
  }) {
    final cardColor = color ?? (value >= 0 ? Colors.green : Colors.red);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: cardColor.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: cardColor.withValues(alpha: isDark ? 0.4 : 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          _buildMoneyWidget(
            value,
            _displayCurrency,
            fontSize: isBold ? 20 : 16,
          ),
        ],
      ),
    );
  }

  Widget _buildErrorWidget(Color pc) {

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              _error!,
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadAccounts,
              icon: const Icon(Icons.refresh),
              label: Text('retry'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: pc,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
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
