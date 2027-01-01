// lib/screens/reports/general_ledger_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/accounting_service.dart';
import '../../services/party_service.dart';
import '../../services/reports_service.dart'; // ✅ إضافة استيراد ReportsService
import '../../services/pdf/statement_pdf_generator.dart';
import '../../models/account_model.dart';
import '../../models/ledger_entry.dart';
import '../../models/journal_detail_model.dart';
import '../../models/party_model.dart';
import '../../utils/theme_helper.dart';

class GeneralLedgerScreen extends StatefulWidget {
  const GeneralLedgerScreen({super.key});

  @override
  State<GeneralLedgerScreen> createState() => _GeneralLedgerScreenState();
}

class _GeneralLedgerScreenState extends State<GeneralLedgerScreen>
    with WidgetsBindingObserver {
  List<AccountModel> _accounts = [];
  List<LedgerEntry> _ledgerEntries = [];
  AccountModel? _selectedAccount;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _isLoading = true;
  bool _isLoadingEntries = false;
  bool _isExporting = false;
  String? _companyId;
  String _searchQuery = '';
  double _totalDebit = 0;
  double _totalCredit = 0;
  double _openingBalance = 0;
  double _closingBalance = 0;

  PartyModel? _selectedParty;
  List<PartyModel> _parties = [];

  late final AccountingService _accountingService;
  late final ReportsService _reportsService; // ✅ إضافة ReportsService
  final PartyService _partyService = PartyService();
  final StatementPdfGenerator _pdfGenerator = StatementPdfGenerator();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _accountingService = AccountingService();
    _reportsService = ReportsService(); // ✅ تهيئة ReportsService
    _loadData();
    _loadParties();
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

  Future<void> _loadParties() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final parties = await _partyService.getPartiesForSales(companyId);
        if (mounted) {
          setState(() {
            _parties = parties;
          });
        }
      }
    } catch (e) {
      debugPrint('❌ خطأ في جلب الجهات: $e');
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;

    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();

      if (_companyId != null) {
        final accounts = await _accountingService.getAccountTree(_companyId!);
        if (mounted) {
          setState(() {
            _accounts = accounts;
            _isLoading = false;
          });
        }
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

  // ✅ دالة محسّنة باستخدام ReportsService
  Future<void> _loadLedgerEntries() async {
    if (_selectedAccount == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('select_account_first'.tr())),
        );
      }
      return;
    }

    if (!mounted) return;

    setState(() => _isLoadingEntries = true);

    try {
      // ✅ استخدام ReportsService بدلاً من AccountingService
      // هذا يحسن الأداء بشكل كبير لأن الرصيد التراكمي يُحسب في قاعدة البيانات
      final entries = await _reportsService.getAccountLedger(
        accountId: _selectedAccount!.id!,
        startDate: _startDate,
        endDate: _endDate,
        partyId: _selectedParty?.id,
        // branchId و costCenterId يمكن إضافتهما لاحقاً
      );

      // Party filtering and its opening balance are both calculated in SQL.
      final filteredEntries = entries;

      // ✅ حساب الإحصائيات من النتائج
      double td = 0.0, tc = 0.0;
      for (final entry in filteredEntries.where((entry) => !entry.isOpening)) {
        td += entry.debit;
        tc += entry.credit;
      }

      // Opening balance is not part of the period debit/credit totals.
      final openingRows = filteredEntries.where((entry) => entry.isOpening);
      final ob = openingRows.isNotEmpty ? openingRows.first.balance : 0.0;

      // ✅ استخراج الرصيد الختامي من آخر سطر
      final cb = filteredEntries.isNotEmpty ? filteredEntries.last.balance : ob;

      if (mounted) {
        setState(() {
          _ledgerEntries = filteredEntries;
          _openingBalance = ob;
          _totalDebit = td;
          _totalCredit = tc;
          _closingBalance = cb;
          _isLoadingEntries = false;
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
        setState(() => _isLoadingEntries = false);
      }
    }
  }

  List<AccountModel> get _filteredAccounts {
    if (_searchQuery.isEmpty) return _accounts;
    return _accounts.where((a) {
      return a.code.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          a.nameAr.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          a.name.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();
  }

  Future<void> _printLedger() async {
    if (_selectedAccount == null || _ledgerEntries.isEmpty) return;

    if (!mounted) return;

    setState(() => _isExporting = true);

    try {
      final details = _ledgerEntries
          .where((e) => !e.isOpening)
          .map((e) => JournalDetailModel(
                entryId: '',
                accountId: _selectedAccount!.id!,
                debit: e.debit,
                credit: e.credit,
                description: e.description,
                createdAt: e.date,
                partyId: e.partyId,
                party: e.party,
              ))
          .toList();

      final sp = _settings;
      final authService = Provider.of<AuthService>(context, listen: false);

      _pdfGenerator.initContext(
        userId: authService.currentUser?.id,
        companyId: _companyId,
        branchId: authService.currentBranchId,
      );

      await _pdfGenerator.generateStatement(
        type: StatementType.ledger,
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

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('pdf_generated_successfully'.tr()),
            backgroundColor: Colors.green,
          ),
        );
      }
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
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _selectDateRange() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: DateTimeRange(
        start: _startDate ?? DateTime.now().subtract(const Duration(days: 30)),
        end: _endDate ?? DateTime.now(),
      ),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      locale: context.locale,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.fromSeed(
            seedColor: ThemeHelper.primaryColor,
            brightness: isDark ? Brightness.dark : Brightness.light,
          ),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
      _loadLedgerEntries();
    }
  }

  Widget _buildPartyFilterChip(bool isDark) {
    return GestureDetector(
      onTap: () => _showPartyFilterDialog(isDark),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: _selectedParty != null
              ? ThemeHelper.primaryColor.withValues(alpha: 0.2)
              : isDark
                  ? Theme.of(context).colorScheme.surfaceContainerHighest
                  : Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _selectedParty != null
                ? ThemeHelper.primaryColor
                : isDark
                    ? Theme.of(context).colorScheme.outlineVariant
                    : Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.people,
              size: 14,
              color: _selectedParty != null
                  ? ThemeHelper.primaryColor
                  : isDark
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              _selectedParty != null
                  ? _selectedParty!.displayName
                  : 'all_parties'.tr(),
              style: TextStyle(
                fontSize: 11,
                color: _selectedParty != null
                    ? ThemeHelper.primaryColor
                    : isDark
                        ? Theme.of(context).colorScheme.onSurfaceVariant
                        : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (_selectedParty != null) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.close,
                size: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showPartyFilterDialog(bool isDark) async {
    final PartyModel? selected = await showDialog<PartyModel>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          'filter_by_party'.tr(),
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: RadioGroup<PartyModel?>(
            groupValue: _selectedParty,
            onChanged: (value) => Navigator.pop(ctx, value),
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  'all_parties'.tr(),
                  style:
                      TextStyle(color: Theme.of(context).colorScheme.onSurface),
                ),
                leading: Radio<PartyModel?>(
                  value: null,
                  activeColor: ThemeHelper.primaryColor,
                ),
                onTap: () => Navigator.pop(ctx, null),
              ),
              const Divider(),
              Expanded(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _parties.length,
                  itemBuilder: (_, i) {
                    final party = _parties[i];
                    return ListTile(
                      title: Text(
                        party.displayName,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        party.rolesDisplayAr,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      leading: Radio<PartyModel?>(
                        value: party,
                        activeColor: ThemeHelper.primaryColor,
                      ),
                      onTap: () => Navigator.pop(ctx, party),
                    );
                  },
                ),
              ),
            ],
          ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: Text(
              'close'.tr(),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );

    if (selected != _selectedParty) {
      setState(() => _selectedParty = selected);
      _loadLedgerEntries();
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
        title: Text('general_ledger'.tr()),
        centerTitle: true,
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
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _buildPartyFilterChip(isDark),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: () async {
              await _loadData();
              await _loadParties();
              if (_selectedAccount != null) await _loadLedgerEntries();
            },
            tooltip: 'refresh'.tr(),
          ),
          if (_selectedAccount != null && _ledgerEntries.isNotEmpty)
            IconButton(
              icon: _isExporting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.print, color: Colors.white),
              onPressed: _isExporting ? null : _printLedger,
              tooltip: 'print'.tr(),
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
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
          width: 350,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border(
              right: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          child: _buildAccountsPanel(settings, isDark, pc),
        ),
        Expanded(
          child: _selectedAccount == null
              ? _buildSelectAccountPrompt(isDark)
              : _buildLedgerView(settings, isDark),
        ),
      ],
    );
  }

  Widget _buildMobileLayout(SettingsProvider settings, bool isDark, Color pc) {
    if (_selectedAccount == null) {
      return _buildAccountsPanel(settings, isDark, pc);
    }
    return _buildLedgerView(settings, isDark);
  }

  Widget _buildAccountsPanel(SettingsProvider settings, bool isDark, Color pc) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
            decoration: InputDecoration(
              hintText: 'search_account'.tr(),
              prefixIcon: Icon(
                Icons.search,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: Icon(
                        Icons.clear,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      onPressed: () => setState(() => _searchQuery = ''),
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _selectDateRange,
                  icon: const Icon(Icons.calendar_month, size: 16),
                  label: Text(
                    _startDate == null && _endDate == null
                        ? 'select_period'.tr()
                        : '${_formatDate(_startDate)} - ${_formatDate(_endDate)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _loadLedgerEntries,
                icon: const Icon(Icons.search, size: 16),
                label: Text('show'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Row(
            children: [
              Icon(
                Icons.account_tree,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Text(
                'accounts_count'
                    .tr(args: [_filteredAccounts.length.toString()]),
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: _filteredAccounts.length,
            itemBuilder: (_, i) {
              final account = _filteredAccounts[i];
              final isSelected = _selectedAccount?.id == account.id;

              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                padding: EdgeInsets.only(right: account.level * 16.0),
                child: ListTile(
                  selected: isSelected,
                  selectedTileColor: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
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
                    '${account.code} - ${account.getDisplayName(context)}',
                    style: TextStyle(
                      fontWeight: account.isParent
                          ? FontWeight.bold
                          : FontWeight.normal,
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  subtitle: Text(
                    account.typeNameAr,
                    style: TextStyle(
                      fontSize: 11,
                      color: account.typeColor,
                    ),
                  ),
                  onTap: () {
                    setState(() => _selectedAccount = account);
                    _loadLedgerEntries();
                  },
                ),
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
              Icons.book,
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

  Widget _buildLedgerView(SettingsProvider settings, bool isDark) {
    final pc = ThemeHelper.primaryColor;

    return Column(
      children: [
        Container(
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
                    if (_selectedParty != null)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              ThemeHelper.primaryColor.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${'party'.tr()}: ${_selectedParty!.displayName}',
                          style: TextStyle(
                            fontSize: 12,
                            color: ThemeHelper.primaryColor,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // ✅ استخدام formatMoney
              Text(
                settings.formatMoney(_closingBalance),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: _closingBalance >= 0 ? Colors.green : Colors.red,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLoadingEntries
              ? Center(child: CircularProgressIndicator(color: pc))
              : _ledgerEntries.isEmpty
                  ? _buildEmptyLedger(isDark, pc)
                  : _buildLedgerTable(settings, isDark),
        ),
      ],
    );
  }

  Widget _buildEmptyLedger(bool isDark, Color pc) {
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
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _loadLedgerEntries,
              icon: const Icon(Icons.refresh),
              label: Text('refresh'.tr()),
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

  Widget _buildLedgerTable(SettingsProvider settings, bool isDark) {

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DataTable(
              columnSpacing: 24,
              headingRowColor: WidgetStateProperty.all(
                Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
              headingTextStyle: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              dataTextStyle: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
              ),
              columns: [
                DataColumn(label: Text('date'.tr())),
                DataColumn(label: Text('description'.tr())),
                DataColumn(label: Text('reference'.tr())),
                DataColumn(label: Text('debit'.tr()), numeric: true),
                DataColumn(label: Text('credit'.tr()), numeric: true),
                DataColumn(label: Text('balance'.tr()), numeric: true),
              ],
              rows: _buildDataRows(settings, isDark),
            ),
            Divider(color: Theme.of(context).colorScheme.outlineVariant),
            _buildSummaryCards(settings, isDark),
          ],
        ),
      ),
    );
  }

  List<DataRow> _buildDataRows(SettingsProvider settings, bool isDark) {
    final rows = <DataRow>[];

    // ✅ عرض الرصيد الافتتاحي من البيانات المسترجعة
    // إذا كان هناك سطر isOpening، استخدمه، وإلا استخدم القيمة المحسوبة
    final hasOpeningEntry = _ledgerEntries.any((e) => e.isOpening);

    rows.add(
      DataRow(
        color: WidgetStateProperty.all(
          Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
        cells: [
          const DataCell(Text('—')),
          DataCell(
            Text(
              hasOpeningEntry ? 'opening_balance'.tr() : 'opening_balance'.tr(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const DataCell(Text('—')),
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

    for (var entry in _ledgerEntries) {
      // ✅ تخطي سطر الرصيد الافتتاحي إذا كان موجوداً (تم عرضه أعلاه)
      if (entry.isOpening) continue;

      rows.add(
        DataRow(
          cells: [
            DataCell(Text(_formatDate(entry.date))),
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
            DataCell(Text(entry.reference ?? '—')),
            DataCell(
              Text(entry.debit > 0 ? settings.formatMoney(entry.debit) : '—'),
            ),
            DataCell(
              Text(entry.credit > 0 ? settings.formatMoney(entry.credit) : '—'),
            ),
            DataCell(
              Text(
                settings.formatMoney(entry.balance),
                style: TextStyle(
                  color: entry.balance >= 0 ? Colors.green : Colors.red,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return rows;
  }

  Widget _buildSummaryCards(SettingsProvider settings, bool isDark) {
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
          Text(
            settings.formatMoney(value),
            style: TextStyle(
              fontSize: isBold ? 22 : 18,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              color: cardColor,
            ),
          ),
        ],
      ),
    );
  }
}
