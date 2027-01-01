// lib/screens/journal/edit_journal_entry_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:alqasemysoft/providers/settings_provider.dart';
import 'package:alqasemysoft/providers/currency_provider.dart';
import 'package:alqasemysoft/providers/permission_provider.dart';
import 'package:alqasemysoft/providers/filter_provider.dart';
import 'package:alqasemysoft/services/auth_service.dart';
import 'package:alqasemysoft/services/accounting_service.dart';
import 'package:alqasemysoft/services/cash_box_service.dart';
import 'package:alqasemysoft/services/period_service.dart';
import 'package:alqasemysoft/services/branch_service.dart';
import 'package:alqasemysoft/services/cost_center_service.dart';
import 'package:alqasemysoft/services/party_service.dart';
import 'package:alqasemysoft/models/account_model.dart';
import 'package:alqasemysoft/models/party_model.dart';
import 'package:alqasemysoft/models/journal_entry_model.dart';
import 'package:alqasemysoft/models/journal_detail_model.dart';
import 'package:alqasemysoft/models/cash_box_model.dart';
import 'package:alqasemysoft/models/fiscal_period_model.dart';
import 'package:alqasemysoft/config/supabase_config.dart';
import 'package:alqasemysoft/utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'package:alqasemysoft/widgets/currency_selector.dart';
import 'package:alqasemysoft/widgets/currency_display_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class EditJournalEntryScreen extends StatefulWidget {
  final CompleteJournalEntry entry;
  const EditJournalEntryScreen({super.key, required this.entry});

  @override
  State<EditJournalEntryScreen> createState() => _EditJournalEntryScreenState();
}

class _EditJournalEntryScreenState extends State<EditJournalEntryScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _referenceController = TextEditingController();
  final _dateController = TextEditingController();

  DateTime _selectedDate = DateTime.now();
  List<AccountModel> _accounts = [];
  List<PartyModel> _customers = [];
  List<PartyModel> _suppliers = [];
  List<JournalDetailModel> _details = [];

  // بيانات التوجيه المالي
  String? _selectedCashBoxId;
  String? _selectedPeriodId;
  String? _selectedBranchId;
  String? _selectedCostCenterId;

  List<CashBoxModel> _cashBoxes = [];
  List<FiscalPeriodModel> _periods = [];

  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  String? _companyId;
  String? _currentUserId;

  String? _baseCurrencyCode = 'YER';

  late final AccountingService _accountingService;
  final CashBoxService _cashBoxService = CashBoxService();
  final PeriodService _periodService = PeriodService();
  final BranchService _branchService = BranchService();
  final CostCenterService _costCenterService = CostCenterService();
  final PartyService _partyService = PartyService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _accountingService = AccountingService();
    _selectedDate = widget.entry.entry.date;
    _dateController.text = _formatDate(_selectedDate);
    _descriptionController.text = widget.entry.entry.description;
    _referenceController.text = widget.entry.entry.reference ?? '';
    _selectedCashBoxId = widget.entry.entry.cashBoxId;
    _selectedPeriodId = widget.entry.entry.periodId;
    _selectedBranchId = widget.entry.entry.branchId;
    _selectedCostCenterId = widget.entry.entry.costCenterId;

    _details = widget.entry.details
        .map(
          (d) => JournalDetailModel(
            id: d.id,
            entryId: d.entryId,
            accountId: d.accountId,
            debit: d.debit,
            credit: d.credit,
            description: d.description,
            cashBoxId: d.cashBoxId,
            partyId: d.partyId,
            partyType: d.partyType,
            account: d.account,
            createdAt: d.createdAt,
          ),
        )
        .toList();
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _descriptionController.dispose();
    _referenceController.dispose();
    _dateController.dispose();
    _partyService.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadBaseCurrency() async {
    try {
      final currencyProvider = Provider.of<CurrencyProvider>(
        context,
        listen: false,
      );
      if (_companyId != null) {
        await currencyProvider.initialize(companyId: _companyId);
        final baseCurrency = currencyProvider.baseCurrency;
        if (baseCurrency != null) {
          _baseCurrencyCode = baseCurrency.code;
        }
      }
    } catch (e) {
      debugPrint('Error loading base currency: $e');
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final filterProvider = Provider.of<FilterProvider>(
        context,
        listen: false,
      );
      _companyId = await authService.getCurrentCompanyId();
      _currentUserId = authService.currentUser?.id;

      if (_companyId != null) {
        await _loadBaseCurrency();

        final results = await Future.wait([
          _accountingService.getAccountTree(_companyId!),
          _cashBoxService.getActiveCashBoxes(_companyId!),
          _periodService.getOpenPeriods(_companyId!),
          _branchService.getBranches(_companyId!),
          _costCenterService.getActiveCostCenters(_companyId!),
        ]);
        final partyResults = await Future.wait([
          _partyService.getCustomers(_companyId!),
          _partyService.getSuppliers(_companyId!),
        ]);

        if (mounted) {
          setState(() {
            _accounts = results[0] as List<AccountModel>;
            _cashBoxes = results[1] as List<CashBoxModel>;
            _periods = results[2] as List<FiscalPeriodModel>;
            _customers = partyResults[0];
            _suppliers = partyResults[1];

            _selectedCashBoxId ??= filterProvider.selectedCashBox?.id;
            _selectedPeriodId ??= filterProvider.selectedPeriod?.id;
            _selectedBranchId ??= filterProvider.selectedBranch?.id;
            _selectedCostCenterId ??= filterProvider.selectedCostCenter?.id;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _addDetail() => setState(
    () => _details.add(
      JournalDetailModel(
        entryId: widget.entry.entry.id ?? '',
        accountId: '',
        debit: 0,
        credit: 0,
        cashBoxId: _selectedCashBoxId,
        createdAt: DateTime.now(),
      ),
    ),
  );

  void _removeDetail(int i) => setState(() => _details.removeAt(i));

  void _updateDetail(
    int i, {
    String? accountId,
    double? debit,
    double? credit,
    String? description,
    String? partyId,
    String? partyType,
    bool clearParty = false,
  }) {
    setState(() {
      final d = _details[i];
      AccountModel? acc = d.account;
      if (accountId != null && accountId.isNotEmpty) {
        try {
          acc = _accounts.firstWhere((a) => a.id == accountId);
        } catch (_) {
          acc = null;
        }
      }

      double nd = debit ?? d.debit, nc = credit ?? d.credit;
      if (debit != null && debit > 0) nc = 0;
      if (credit != null && credit > 0) nd = 0;

      String? lineCashBoxId = d.cashBoxId ?? _selectedCashBoxId;
      if (acc != null &&
          (acc.code.startsWith('1100') || acc.code.startsWith('1110'))) {
        lineCashBoxId = _selectedCashBoxId;
      } else if (accountId != null) {
        lineCashBoxId = null;
      }

      String? inferredPartyType;
      if (acc != null && acc.code.startsWith('1300')) {
        inferredPartyType = 'customer';
      } else if (acc != null && acc.code.startsWith('2100')) {
        inferredPartyType = 'supplier';
      }
      var nextPartyId = accountId != null ? null : d.partyId;
      var nextPartyType = accountId != null ? inferredPartyType : d.partyType;
      if (partyId != null || clearParty) {
        nextPartyId = clearParty ? null : partyId;
        nextPartyType = clearParty ? inferredPartyType : partyType;
      }

      _details[i] = JournalDetailModel(
        id: d.id,
        entryId: d.entryId,
        accountId: accountId ?? d.accountId,
        debit: nd,
        credit: nc,
        description: description ?? d.description,
        cashBoxId: lineCashBoxId,
        partyId: nextPartyId,
        partyType: nextPartyType,
        account: acc,
        createdAt: d.createdAt,
      );
    });
  }

  AccountModel? _accountForDetail(JournalDetailModel detail) {
    if (detail.account != null) return detail.account;
    for (final account in _accounts) {
      if (account.id == detail.accountId) return account;
    }
    return null;
  }

  List<PartyModel> _partiesForAccount(AccountModel account) {
    if (account.code == '1300') return _customers;
    if (account.code.startsWith('1300')) {
      return _customers
          .where((party) => party.customerAccountId == account.id)
          .toList();
    }
    if (account.code == '2100') return _suppliers;
    if (account.code.startsWith('2100')) {
      return _suppliers
          .where((party) => party.supplierAccountId == account.id)
          .toList();
    }
    return const [];
  }

  double get _totalDebit => _details.fold(0, (s, d) => s + d.debit);
  double get _totalCredit => _details.fold(0, (s, d) => s + d.credit);
  bool get _isBalanced => (_totalDebit - _totalCredit).abs() < 0.001;

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;

    final permissionProvider = Provider.of<PermissionProvider>(
      context,
      listen: false,
    );
    if (!permissionProvider.hasPermission('journals.edit')) {
      _showSnackBar('permission_denied_edit_journal'.tr(), isError: true);
      return;
    }

    if (_details.isEmpty) {
      _showSnackBar('add_at_least_one_line'.tr(), isError: true);
      return;
    }
    for (var d in _details) {
      final accountCode = _accountForDetail(d)?.code ?? '';
      final requiredPartyType = accountCode.startsWith('1300')
          ? 'customer'
          : accountCode.startsWith('2100')
          ? 'supplier'
          : null;
      final partyList = requiredPartyType == 'customer'
          ? _customers
          : requiredPartyType == 'supplier'
          ? _suppliers
          : const <PartyModel>[];
      PartyModel? selectedParty;
      for (final party in partyList) {
        if (party.id == d.partyId) {
          selectedParty = party;
          break;
        }
      }
      final partyMatchesSubaccount =
          requiredPartyType == null ||
          accountCode == (requiredPartyType == 'customer' ? '1300' : '2100') ||
          (requiredPartyType == 'customer'
              ? selectedParty?.customerAccountId == d.accountId
              : selectedParty?.supplierAccountId == d.accountId);
      if (requiredPartyType != null &&
          (d.partyId == null ||
              d.partyType != requiredPartyType ||
              selectedParty == null ||
              !partyMatchesSubaccount)) {
        _showSnackBar(
          requiredPartyType == 'customer'
              ? 'حدد العميل المطابق لحساب الذمم قبل حفظ القيد.'
              : 'حدد المورد المطابق لحساب الذمم قبل حفظ القيد.',
          isError: true,
        );
        return;
      }
      if (d.accountId.isEmpty) {
        _showSnackBar('account_required'.tr(), isError: true);
        return;
      }
      if (d.debit == 0 && d.credit == 0) {
        _showSnackBar('amount_required'.tr(), isError: true);
        return;
      }
    }
    if (!_isBalanced) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
          title: Text(
            'entry_unbalanced_title'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${'debit'.tr()}: ${_totalDebit.toStringAsFixed(2)}',
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              Text(
                '${'credit'.tr()}: ${_totalCredit.toStringAsFixed(2)}',
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'continue_anyway'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'cancel'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('continue_'.tr()),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    setState(() => _isSaving = true);
    try {
      // تجهيز التفاصيل وإسناد الصندوق لسطور النقدية
      final processedDetails = _details.map((d) {
        final acc = d.account;
        final isCashAccount =
            acc != null &&
            (acc.code.startsWith('1100') || acc.code.startsWith('1110'));
        return JournalDetailModel(
          id: d.id,
          entryId: d.entryId,
          accountId: d.accountId,
          debit: d.debit,
          credit: d.credit,
          description: d.description,
          cashBoxId: isCashAccount
              ? (_selectedCashBoxId ?? d.cashBoxId)
              : d.cashBoxId,
          partyId: d.partyId,
          partyType: d.partyType,
          createdAt: d.createdAt,
        );
      }).toList();

      // حذف القيد القديم قبل إعادة الترحيل
      await _supabase
          .from(SupabaseConfig.tableJournalEntries)
          .delete()
          .eq('id', widget.entry.entry.id!);

      final result = await _accountingService.postJournalEntry(
        companyId: _companyId!,
        date: _selectedDate,
        description: _descriptionController.text.trim(),
        reference: _referenceController.text.trim().isEmpty
            ? null
            : _referenceController.text.trim(),
        createdBy: _currentUserId,
        details: processedDetails,
        currency: _baseCurrencyCode ?? 'YER',
        cashBoxId: _selectedCashBoxId,
        periodId: _selectedPeriodId,
        costCenterId: _selectedCostCenterId,
      );

      if (mounted) {
        if (result['success'] == true) {
          _showSnackBar('entry_updated_success'.tr(), isSuccess: true);
          final workspace = WorkspaceNavigationScope.maybeOf(context);
          if (workspace != null) {
            workspace.closeCurrentPage();
          } else {
            Navigator.pop(context, true);
          }
        } else {
          _showSnackBar(
            '${result['error'] ?? 'entry_update_failed'.tr()}',
            isError: true,
          );
        }
      }
    } catch (e) {
      _showSnackBar('${'error'.tr()}: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnackBar(String m, {bool isError = false, bool isSuccess = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(m),
        backgroundColor: isError
            ? Colors.red
            : (isSuccess ? Colors.green : null),
      ),
    );
  }

  SupabaseClient get _supabase => SupabaseConfig.client;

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
        'tr_local_fcbc1f'.tr(),
      ];
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _selectDate() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      locale: context.locale,
      builder: (context, child) {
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
        _selectedDate = picked;
        _dateController.text = _formatDate(picked);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;

    final displayTotalDebit = settings.convertToDisplayCurrency(_totalDebit);
    final displayTotalCredit = settings.convertToDisplayCurrency(_totalCredit);
    final displayDifference = settings.convertToDisplayCurrency(
      (_totalDebit - _totalCredit).abs(),
    );

    final canEditJournal =
        permissionProvider.hasPermission('journals.edit') ||
        permissionProvider.isAdmin;

    if (!canEditJournal) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(
            '${'edit_journal_entry'.tr()} #${widget.entry.entry.displayNumber}',
          ),
          centerTitle: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
        ),
        body: Center(
          child: Text(
            'no_permission_edit_journal'.tr(),
            style: const TextStyle(color: Colors.red, fontSize: 18),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          '${'edit_journal_entry'.tr()} #${widget.entry.entry.displayNumber}',
        ),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          const CurrencySelector(),
          const CurrencyDisplayBadge(),
          IconButton(
            icon: Icon(Icons.save, color: Theme.of(context).colorScheme.onSurface),
            onPressed: _isSaving ? null : _saveChanges,
            tooltip: 'save'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : _error != null
          ? _buildErrorWidget(primaryColor)
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // بطاقة العملة
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isDark
                              ? [
                                  primaryColor.withValues(alpha: 0.9),
                                  secondaryColor.withValues(alpha: 0.9),
                                ]
                              : [
                                  primaryColor.withValues(alpha: 0.8),
                                  secondaryColor.withValues(alpha: 0.8),
                                ],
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
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'base_currency'.tr(),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                '${settings.displayCurrencyCode} (${settings.currencySymbol})',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          if (settings.isDisplayCurrencyDifferent)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '1 ${settings.currencyCode} = ${settings.displayExchangeRate.toStringAsFixed(2)} ${settings.displayCurrencyCode}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    // ✅ قسم التوجيه المالي (الصندوق، الفترة، الفرع، مركز التكلفة)
                    _buildRoutingSection(isDark, primaryColor),
                    const SizedBox(height: 16),

                    // بطاقة المعلومات الأساسية
                    Card(
                      color: isDark ? ThemeHelper.darkCard : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _dateController,
                              style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                              decoration: InputDecoration(
                                labelText: '${'date'.tr()} *',
                                prefixIcon: const Icon(Icons.calendar_today),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                filled: true,
                                fillColor: isDark
                                    ? const Color(0xFF2C2C2C)
                                    : Colors.white,
                              ),
                              readOnly: true,
                              onTap: _selectDate,
                              validator: (v) => v == null || v.isEmpty
                                  ? 'date_required'.tr()
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _descriptionController,
                              style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                              decoration: InputDecoration(
                                labelText: '${'entry_description'.tr()} *',
                                prefixIcon: const Icon(Icons.description),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                filled: true,
                                fillColor: isDark
                                    ? const Color(0xFF2C2C2C)
                                    : Colors.white,
                              ),
                              maxLines: 2,
                              validator: (v) => v == null || v.isEmpty
                                  ? 'description_required'.tr()
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _referenceController,
                              style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                              decoration: InputDecoration(
                                labelText:
                                    '${'entry_reference'.tr()} (${'optional'.tr()})',
                                prefixIcon: const Icon(Icons.link),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                filled: true,
                                fillColor: isDark
                                    ? const Color(0xFF2C2C2C)
                                    : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // تفاصيل القيد
                    Row(
                      children: [
                        Text(
                          'entry_details'.tr(),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(
                            Icons.add_circle,
                            color: Colors.green,
                          ),
                          onPressed: _addDetail,
                          tooltip: 'add_line'.tr(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    if (_details.isEmpty)
                      Card(
                        color: isDark ? ThemeHelper.darkCard : Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(child: Text('press_plus_to_add'.tr())),
                        ),
                      )
                    else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _details.length,
                        itemBuilder: (_, i) {
                          final d = _details[i];
                          final selectedAccount = _accountForDetail(d);
                          return Card(
                            color: isDark ? ThemeHelper.darkCard : Colors.white,
                            margin: const EdgeInsets.only(bottom: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        flex: 2,
                                        child: DropdownButtonFormField<String>(
                                          initialValue: d.accountId.isEmpty
                                              ? null
                                              : d.accountId,
                                          decoration: InputDecoration(
                                            labelText: 'account'.tr(),
                                            border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            filled: true,
                                            fillColor: isDark
                                                ? const Color(0xFF2C2C2C)
                                                : Colors.white,
                                          ),
                                          dropdownColor: isDark
                                              ? ThemeHelper.darkCard
                                              : Colors.white,
                                          style: TextStyle(
                                            color: isDark
                                                ? Colors.white
                                                : Colors.black87,
                                          ),
                                          items: [
                                            DropdownMenuItem<String>(
                                              value: null,
                                              child: Text(
                                                'select_account'.tr(),
                                              ),
                                            ),
                                            ..._accounts.map(
                                              (a) => DropdownMenuItem<String>(
                                                value: a.id,
                                                child: Text(
                                                  '${a.code} - ${a.getDisplayName(context)}',
                                                ),
                                              ),
                                            ),
                                          ],
                                          onChanged: (v) =>
                                              _updateDetail(i, accountId: v),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete,
                                          color: Colors.red,
                                        ),
                                        onPressed: () => _removeDetail(i),
                                      ),
                                    ],
                                  ),
                                  if (selectedAccount != null &&
                                      (selectedAccount.code.startsWith(
                                            '1300',
                                          ) ||
                                          selectedAccount.code.startsWith(
                                            '2100',
                                          ))) ...[
                                    const SizedBox(height: 8),
                                    DropdownButtonFormField<String>(
                                      initialValue:
                                          _partiesForAccount(
                                            selectedAccount,
                                          ).any(
                                            (party) => party.id == d.partyId,
                                          )
                                          ? d.partyId
                                          : null,
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                        labelText: 'select_party'.tr(),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      items: [
                                        DropdownMenuItem<String>(
                                          value: null,
                                          child: Text('select_party'.tr()),
                                        ),
                                        ..._partiesForAccount(
                                          selectedAccount,
                                        ).map(
                                          (party) => DropdownMenuItem<String>(
                                            value: party.id,
                                            child: Text(
                                              '${party.displayName} — ${party.code}',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                      ],
                                      onChanged: (value) => _updateDetail(
                                        i,
                                        partyId: value,
                                        partyType:
                                            selectedAccount.code.startsWith(
                                              '1300',
                                            )
                                            ? 'customer'
                                            : 'supplier',
                                        clearParty: value == null,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          initialValue: d.debit > 0
                                              ? d.debit.toString()
                                              : '',
                                          style: TextStyle(
                                            color: isDark
                                                ? Colors.white
                                                : Colors.black87,
                                          ),
                                          decoration: InputDecoration(
                                            labelText: 'debit'.tr(),
                                            border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            suffixText:
                                                settings.displayCurrencyCode,
                                            filled: true,
                                            fillColor: isDark
                                                ? const Color(0xFF2C2C2C)
                                                : Colors.white,
                                          ),
                                          keyboardType: TextInputType.number,
                                          onChanged: (v) => _updateDetail(
                                            i,
                                            debit: double.tryParse(v) ?? 0,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextFormField(
                                          initialValue: d.credit > 0
                                              ? d.credit.toString()
                                              : '',
                                          style: TextStyle(
                                            color: isDark
                                                ? Colors.white
                                                : Colors.black87,
                                          ),
                                          decoration: InputDecoration(
                                            labelText: 'credit'.tr(),
                                            border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            suffixText:
                                                settings.displayCurrencyCode,
                                            filled: true,
                                            fillColor: isDark
                                                ? const Color(0xFF2C2C2C)
                                                : Colors.white,
                                          ),
                                          keyboardType: TextInputType.number,
                                          onChanged: (v) => _updateDetail(
                                            i,
                                            credit: double.tryParse(v) ?? 0,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 16),

                    // ملخص القيد
                    Card(
                      color: isDark ? ThemeHelper.darkCard : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            _buildSummaryRow(
                              settings,
                              'total_debit'.tr(),
                              displayTotalDebit,
                              color: Colors.red,
                              isDark: isDark,
                            ),
                            _buildSummaryRow(
                              settings,
                              'total_credit'.tr(),
                              displayTotalCredit,
                              color: Colors.green,
                              isDark: isDark,
                            ),
                            Divider(
                              color: isDark
                                  ? Colors.grey[700]
                                  : Colors.grey[300],
                            ),
                            _buildSummaryRow(
                              settings,
                              'difference'.tr(),
                              displayDifference,
                              isBold: true,
                              isDark: isDark,
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: _isBalanced
                                    ? Colors.green.withValues(
                                        alpha: isDark ? 0.3 : 0.1,
                                      )
                                    : Colors.red.withValues(
                                        alpha: isDark ? 0.3 : 0.1,
                                      ),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                _isBalanced
                                    ? 'balanced'.tr()
                                    : 'unbalanced'.tr(),
                                style: TextStyle(
                                  color: _isBalanced
                                      ? Colors.green
                                      : Colors.red,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // زر حفظ التعديلات
                    ElevatedButton.icon(
                      onPressed: _isSaving ? null : _saveChanges,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.save),
                      label: Text(
                        _isSaving ? 'saving'.tr() : 'save_changes'.tr(),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildRoutingSection(bool isDark, Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet, color: primaryColor, size: 18),
              const SizedBox(width: 6),
              Text(
                'tr_local_bc8010'.tr(),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: primaryColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedCashBoxId,
                  decoration: InputDecoration(
                    labelText: 'lbl_الصندوق_المالي'.tr(),
                    prefixIcon: const Icon(Icons.wallet),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text('without_cashbox'.tr()),
                    ),
                    ..._cashBoxes.map(
                      (b) => DropdownMenuItem(
                        value: b.id,
                        child: Text(b.displayName),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _selectedCashBoxId = v),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedPeriodId,
                  decoration: InputDecoration(
                    labelText: 'filter_report_period'.tr(),
                    prefixIcon: const Icon(Icons.calendar_month),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text('current_period'.tr()),
                    ),
                    ..._periods.map(
                      (p) => DropdownMenuItem(
                        value: p.id,
                        child: Text(p.periodName),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _selectedPeriodId = v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildErrorWidget(Color primaryColor) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(_error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _loadData,
            style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
            child: Text('retry'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(
    SettingsProvider settings,
    String label,
    double amount, {
    Color? color,
    bool isBold = false,
    bool isDark = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          Text(
            settings.formatMoney(amount),
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: color ?? (isDark ? Colors.white : Colors.black87),
            ),
          ),
        ],
      ),
    );
  }
}
