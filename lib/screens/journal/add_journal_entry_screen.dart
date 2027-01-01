// lib/screens/journal/add_journal_entry_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'package:alqasemysoft/providers/settings_provider.dart';
import 'package:alqasemysoft/providers/currency_provider.dart';
import 'package:alqasemysoft/providers/permission_provider.dart';
import 'package:alqasemysoft/providers/filter_provider.dart';
import 'package:alqasemysoft/services/auth_service.dart';
import 'package:alqasemysoft/services/accounting_service.dart';
import 'package:alqasemysoft/services/cash_box_service.dart';
import 'package:alqasemysoft/services/period_service.dart';
import 'package:alqasemysoft/services/party_service.dart';
import 'package:alqasemysoft/models/party_model.dart';
import 'package:alqasemysoft/models/account_model.dart';
import 'package:alqasemysoft/models/journal_detail_model.dart';
import 'package:alqasemysoft/models/cash_box_model.dart';
import 'package:alqasemysoft/models/fiscal_period_model.dart';
import 'package:alqasemysoft/data/offline/offline_operation_id.dart';
import 'package:alqasemysoft/utils/theme_helper.dart';
import 'package:alqasemysoft/widgets/currency_selector.dart';
import 'package:alqasemysoft/widgets/currency_display_badge.dart';

class AddJournalEntryScreen extends StatefulWidget {
  const AddJournalEntryScreen({super.key});

  @override
  State<AddJournalEntryScreen> createState() => _AddJournalEntryScreenState();
}

class _AddJournalEntryScreenState extends State<AddJournalEntryScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _dateController = TextEditingController();
  final _referenceController = TextEditingController();
  final _notesController = TextEditingController();

  DateTime _selectedDate = DateTime.now();
  String _entryType = 'normal';
  final List<JournalDetailModel> _details = [];
  List<AccountModel> _accounts = [];
  List<PartyModel> _customers = [];
  List<PartyModel> _suppliers = [];

  // بيانات التوجيه المالي
  String? _selectedCashBoxId;
  String? _selectedPeriodId;
  String? _selectedCostCenterId;

  List<CashBoxModel> _cashBoxes = [];
  List<FiscalPeriodModel> _periods = [];

  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  int? _nextEntryNumber;
  String? _companyId;
  String? _currentUserId;

  String? _baseCurrencyCode = 'YER';
  bool _baseCurrencyResolved = false;

  late final AccountingService _accountingService;
  final CashBoxService _cashBoxService = CashBoxService();
  final PeriodService _periodService = PeriodService();
  final PartyService _partyService = PartyService();

  List<Map<String, dynamic>> get _entryTypes => [
    {'value': 'normal', 'label': 'normal_entry'.tr(), 'icon': Icons.receipt},
    {
      'value': 'reversal',
      'label': 'reversal_entry'.tr(),
      'icon': Icons.swap_horiz,
    },
    {'value': 'opening', 'label': 'opening_entry'.tr(), 'icon': Icons.start},
    {
      'value': 'closing',
      'label': 'closing_entry'.tr(),
      'icon': Icons.stop_circle,
    },
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _accountingService = AccountingService();
    _dateController.text = _formatDate(_selectedDate);
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _descriptionController.dispose();
    _dateController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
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
        await currencyProvider
            .initialize(companyId: _companyId)
            .timeout(const Duration(seconds: 3));
        final baseCurrency = currencyProvider.baseCurrency;
        if (baseCurrency != null) {
          _baseCurrencyCode = baseCurrency.code;
          _baseCurrencyResolved = true;
        }
      }
    } catch (e) {
      debugPrint('Error loading base currency: $e');
    }
  }

  Future<void> _loadData() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final filterProvider = Provider.of<FilterProvider>(
        context,
        listen: false,
      );
      _companyId = await authService.getCurrentCompanyId();
      _currentUserId = authService.currentUser?.id;
      if (_companyId == null || _companyId!.isEmpty) {
        throw StateError('company_required'.tr());
      }

      await _loadBaseCurrency().timeout(
        const Duration(seconds: 3),
        onTimeout: () {},
      );
      // The chart is hydrated from SQLite first by AccountingService. Do not
      // block it behind unrelated online-only selectors or a journal COUNT.
      final accounts = await _accountingService.getAccountTree(_companyId!);
      if (mounted) {
        setState(() {
          _accounts = accounts;
          _selectedPeriodId = filterProvider.selectedPeriod?.id;
          _selectedCashBoxId = filterProvider.selectedCashBox?.id;
          _selectedCostCenterId = filterProvider.selectedCostCenter?.id;
          _isLoading = false;
        });
      }

      final results = await Future.wait([
        _cashBoxService
            .getActiveCashBoxes(_companyId!)
            .timeout(const Duration(seconds: 4))
            .catchError((_) => <CashBoxModel>[]),
        _periodService
            .getOpenPeriods(_companyId!)
            .timeout(const Duration(seconds: 4))
            .catchError((_) => <FiscalPeriodModel>[]),
      ]);
      final partyResults = await Future.wait([
        _partyService
            .getCustomers(_companyId!)
            .timeout(const Duration(seconds: 4))
            .catchError((_) => <PartyModel>[]),
        _partyService
            .getSuppliers(_companyId!)
            .timeout(const Duration(seconds: 4))
            .catchError((_) => <PartyModel>[]),
      ]);

      if (mounted) {
        setState(() {
          _cashBoxes = results[0] as List<CashBoxModel>;
          _periods = results[1] as List<FiscalPeriodModel>;
          _customers = partyResults[0];
          _suppliers = partyResults[1];
          // The server, not a local COUNT, assigns the official journal number.
          _nextEntryNumber = null;
          _selectedCashBoxId ??= _cashBoxes.isNotEmpty
              ? _cashBoxes
                    .firstWhere(
                      (box) => box.isDefault,
                      orElse: () => _cashBoxes.first,
                    )
                    .id
              : null;
          _selectedPeriodId ??= _periods.isNotEmpty ? _periods.first.id : null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = 'data_load_failed'.tr(args: [error.toString()]),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _addDetail() {
    setState(() {
      _details.add(
        JournalDetailModel(
          entryId: '',
          accountId: '',
          debit: 0,
          credit: 0,
          cashBoxId:
              null, // لا تربط الصندوق افتراضياً إلا إذا كان الحساب نقدياً
        ),
      );
    });
  }

  void _removeDetail(int index) {
    setState(() {
      _details.removeAt(index);
    });
  }

  void _updateDetail(
    int index, {
    String? accountId,
    double? debit,
    double? credit,
    String? partyId,
    String? partyType,
    bool clearParty = false,
  }) {
    setState(() {
      final detail = _details[index];
      final newAccountId = accountId ?? detail.accountId;
      AccountModel? newAccount = detail.account;

      if (accountId != null && accountId.isNotEmpty) {
        try {
          newAccount = _accounts.firstWhere((a) => a.id == accountId);
        } catch (_) {
          newAccount = null;
        }
      }

      final newDebit = debit ?? detail.debit;
      var newCredit = credit ?? detail.credit;
      var adjustedDebit = newDebit;
      if (debit != null && debit > 0) newCredit = 0;
      if (credit != null && credit > 0) adjustedDebit = 0;

      String? inferredPartyType;
      if (newAccount != null && newAccount.code.startsWith('1300')) {
        inferredPartyType = 'customer';
      } else if (newAccount != null && newAccount.code.startsWith('2100')) {
        inferredPartyType = 'supplier';
      }

      var nextPartyType = accountId != null
          ? inferredPartyType
          : detail.partyType;
      // Changing the account requires selecting its matching party again.
      var nextPartyId = accountId != null ? null : detail.partyId;
      if (partyId != null || clearParty) {
        nextPartyId = clearParty ? null : partyId;
        nextPartyType = clearParty ? inferredPartyType : partyType;
      }

      // Cash-box routing is restricted to cash/bank account lines.
      final isCashAccount =
          newAccount != null &&
          (newAccount.code.startsWith('1100') ||
              newAccount.code.startsWith('1110'));
      final lineCashBoxId = isCashAccount ? _selectedCashBoxId : null;

      _details[index] = JournalDetailModel(
        id: detail.id,
        entryId: detail.entryId,
        accountId: newAccountId,
        debit: adjustedDebit,
        credit: newCredit,
        description: detail.description,
        cashBoxId: lineCashBoxId,
        account: newAccount,
        partyId: nextPartyId,
        partyType: nextPartyType,
        createdAt: detail.createdAt,
      );
    });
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

  void _copyPreviousLine(int index) {
    if (index > 0) {
      final previous = _details[index - 1];
      setState(() {
        _details[index] = JournalDetailModel(
          entryId: _details[index].entryId,
          accountId: previous.accountId,
          debit: previous.debit,
          credit: previous.credit,
          description: previous.description,
          cashBoxId: previous.cashBoxId,
          account: previous.account,
          partyId: previous.partyId,
          partyType: previous.partyType,
          createdAt: _details[index].createdAt,
        );
      });
    }
  }

  double get _totalDebit => _details.fold(0, (sum, d) => sum + d.debit);
  double get _totalCredit => _details.fold(0, (sum, d) => sum + d.credit);
  bool get _isBalanced => (_totalDebit - _totalCredit).abs() < 0.001;
  double get _difference => (_totalDebit - _totalCredit).abs();

  bool _isNetworkFailure(dynamic error) {
    final message = error?.toString().toLowerCase() ?? '';
    return message.contains('socketexception') ||
        message.contains('failed host lookup') ||
        message.contains('network is unreachable') ||
        message.contains('connection refused') ||
        message.contains('connection reset') ||
        message.contains('clientexception') ||
        message.contains('timeoutexception') ||
        message.contains('timed out') ||
        message.contains('no address associated with hostname') ||
        message.contains('fetch failed');
  }

  Future<void> _saveEntry() async {
    if (!_formKey.currentState!.validate()) return;

    final permissionProvider = Provider.of<PermissionProvider>(
      context,
      listen: false,
    );
    if (!permissionProvider.hasPermission('journals.create')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('permission_denied_journal'.tr()),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (_details.isEmpty) {
      setState(() => _error = 'details_required'.tr());
      return;
    }

    for (var detail in _details) {
      final accountCode = detail.account?.code ?? '';
      final requiredPartyType = accountCode.startsWith('1300')
          ? 'customer'
          : accountCode.startsWith('2100')
          ? 'supplier'
          : null;
      final customerMatches = _customers.where(
        (party) => party.id == detail.partyId,
      );
      final supplierMatches = _suppliers.where(
        (party) => party.id == detail.partyId,
      );
      final selectedParty = requiredPartyType == 'customer'
          ? (customerMatches.isEmpty ? null : customerMatches.first)
          : requiredPartyType == 'supplier'
          ? (supplierMatches.isEmpty ? null : supplierMatches.first)
          : null;
      final partyMatchesSubaccount =
          requiredPartyType == null ||
          accountCode == (requiredPartyType == 'customer' ? '1300' : '2100') ||
          (requiredPartyType == 'customer'
              ? selectedParty?.customerAccountId == detail.accountId
              : selectedParty?.supplierAccountId == detail.accountId);
      if (requiredPartyType != null &&
          (detail.partyId == null ||
              detail.partyId!.isEmpty ||
              detail.partyType != requiredPartyType ||
              selectedParty == null ||
              !partyMatchesSubaccount)) {
        setState(
          () => _error = requiredPartyType == 'customer'
              ? 'حدد العميل لسطر حسابات العملاء قبل ترحيل القيد.'
              : 'حدد المورد لسطر حسابات الموردين قبل ترحيل القيد.',
        );
        return;
      }
      if (detail.accountId.isEmpty) {
        setState(() => _error = 'account_required'.tr());
        return;
      }
      if (detail.debit == 0 && detail.credit == 0) {
        setState(() => _error = 'amount_required'.tr());
        return;
      }
    }

    if (!_isBalanced) {
      setState(
        () => _error = 'entry_unbalanced'.tr(
          args: [_totalDebit.toString(), _totalCredit.toString()],
        ),
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      if (_companyId == null) throw Exception('company_required'.tr());

      String description = _descriptionController.text.trim();
      if (_notesController.text.isNotEmpty) {
        description = '$description - ${_notesController.text.trim()}';
      }

      // تجهيز التفاصيل للتأكد من ربط الحسابات النقدية حصراً بالصندوق
      final processedDetails = _details.map((d) {
        final acc = d.account;
        final isCashAccount =
            acc != null &&
            (acc.code.startsWith('1100') || acc.code.startsWith('1110'));
        return JournalDetailModel(
          id: d.id,
          entryId: d.entryId,
          accountId: d.accountId,
          account: d.account,
          debit: d.debit,
          credit: d.credit,
          description: d.description,
          cashBoxId: isCashAccount ? (_selectedCashBoxId ?? d.cashBoxId) : null,
          partyId: d.partyId,
          partyType: d.partyType,
          createdAt: d.createdAt,
        );
      }).toList();

      final idempotencyKey = newOfflineOperationId();
      final filters = Provider.of<FilterProvider>(context, listen: false);
      final selectedBranchId = filters.selectedBranch?.id;
      final rpcEntryType = switch (_entryType) {
        'opening' => 'OPENING',
        'closing' => 'CLOSING',
        'reversal' => 'ADJUSTMENT',
        _ => 'MANUAL',
      };
      var result = await _accountingService.postJournalEntry(
        companyId: _companyId!,
        date: _selectedDate,
        description: description,
        reference: _referenceController.text.trim().isEmpty
            ? null
            : _referenceController.text.trim(),
        createdBy: _currentUserId,
        details: processedDetails,
        entryType: rpcEntryType,
        currency: _baseCurrencyCode ?? 'YER',
        cashBoxId: _selectedCashBoxId,
        periodId: _selectedPeriodId,
        costCenterId: _selectedCostCenterId,
        idempotencyKey: idempotencyKey,
        branchId: selectedBranchId,
      );

      // Only transport failures are queued. Permission and accounting-rule
      // failures remain visible. The same key is retained in both paths so a
      // lost HTTP response cannot cause a duplicate journal when retried.
      if (result['success'] != true && _isNetworkFailure(result['error'])) {
        if (!_baseCurrencyResolved) {
          result = {
            'success': false,
            'error':
                'لا يمكن حفظ القيد دون اتصال قبل تحميل العملة الأساسية للشركة.',
          };
        } else if (_selectedPeriodId == null || _selectedPeriodId!.isEmpty) {
          result = {
            'success': false,
            'error':
                'لا يمكن حفظ القيد دون فترة مالية محفوظة محلياً. اتصل بالشبكة لتحميل الفترة أولاً.',
          };
        } else if (_currentUserId == null || _currentUserId!.isEmpty) {
          result = {
            'success': false,
            'error': 'تعذر التحقق من هوية المستخدم لحفظ القيد دون اتصال.',
          };
        } else {
          result = await _accountingService.queueJournalEntry(
            companyId: _companyId!,
            userId: _currentUserId!,
            date: _selectedDate,
            description: description,
            reference: _referenceController.text.trim().isEmpty
                ? null
                : _referenceController.text.trim(),
            details: processedDetails,
            periodId: _selectedPeriodId!,
            idempotencyKey: idempotencyKey,
            entryType: rpcEntryType,
            currency: _baseCurrencyCode ?? 'YER',
            cashBoxId: _selectedCashBoxId,
            costCenterId: _selectedCostCenterId,
            branchId: selectedBranchId,
          );
        }
      }

      if (mounted) {
        if (result['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                result['queued'] == true
                    ? 'تم حفظ القيد محلياً برقم ${result['entry_number']}، وسيتم ترحيله تلقائياً عند عودة الاتصال.'
                    : 'entry_created_success'.tr(
                        args: [result['entry_number']?.toString() ?? ''],
                      ),
              ),
              backgroundColor: Colors.green,
            ),
          );
          final workspace = WorkspaceNavigationScope.maybeOf(context);
          if (workspace != null) {
            workspace.closeCurrentPage();
          } else {
            Navigator.pop(context, true);
          }
        } else {
          setState(
            () => _error = result['error'] ?? 'entry_create_failed'.tr(),
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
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

  Future<void> _showAccountSelectionDialog(int detailIndex) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    final searchController = TextEditingController();
    List<AccountModel> dialogFilteredAccounts = List.from(_accounts);

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Container(
                height: MediaQuery.of(context).size.height * 0.8,
                width: MediaQuery.of(context).size.width * 0.9,
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.account_tree, color: primaryColor),
                        const SizedBox(width: 8),
                        Text(
                          'select_account_title'.tr(),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: Icon(
                            Icons.close,
                            color: isDark ? Colors.white70 : null,
                          ),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: searchController,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      decoration: InputDecoration(
                        hintText: 'search_account_hint'.tr(),
                        hintStyle: TextStyle(
                          color: isDark ? Colors.grey[500] : Colors.grey,
                        ),
                        prefixIcon: Icon(
                          Icons.search,
                          color: isDark ? Colors.grey[400] : null,
                        ),
                        suffixIcon: searchController.text.isNotEmpty
                            ? IconButton(
                                icon: Icon(
                                  Icons.clear,
                                  color: isDark ? Colors.grey[400] : null,
                                ),
                                onPressed: () {
                                  searchController.clear();
                                  setDialogState(() {
                                    dialogFilteredAccounts = List.from(
                                      _accounts,
                                    );
                                  });
                                },
                              )
                            : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF2C2C2C)
                            : Colors.grey.shade50,
                      ),
                      onChanged: (value) {
                        setDialogState(() {
                          if (value.isEmpty) {
                            dialogFilteredAccounts = List.from(_accounts);
                          } else {
                            dialogFilteredAccounts = _accounts.where((account) {
                              return account.code.toLowerCase().contains(
                                    value.toLowerCase(),
                                  ) ||
                                  account.nameAr.toLowerCase().contains(
                                    value.toLowerCase(),
                                  ) ||
                                  account.name.toLowerCase().contains(
                                    value.toLowerCase(),
                                  );
                            }).toList();
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.builder(
                        itemCount: dialogFilteredAccounts.length,
                        itemBuilder: (context, index) {
                          final account = dialogFilteredAccounts[index];
                          final indent = account.level * 16.0;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            padding: EdgeInsets.only(right: indent),
                            child: ListTile(
                              leading: Icon(
                                account.typeIcon,
                                color: account.typeColor,
                                size: 18,
                              ),
                              title: Text(
                                '${account.code} - ${account.getDisplayName(context)}',
                                style: TextStyle(
                                  fontWeight: account.isParent
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              onTap: () {
                                _updateDetail(
                                  detailIndex,
                                  accountId: account.id,
                                );
                                Navigator.pop(context);
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    final canCreateJournal =
        permissionProvider.hasPermission('journals.create') ||
        permissionProvider.isAdmin;

    if (!canCreateJournal) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('add_journal_entry'.tr()),
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
        ),
        body: Center(
          child: Text(
            'no_permission_journal'.tr(),
            style: const TextStyle(color: Colors.red, fontSize: 18),
          ),
        ),
      );
    }

    final displayDifference = settings.convertToDisplayCurrency(_difference);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('add_journal_entry'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: const [CurrencySelector(), CurrencyDisplayBadge()],
      ),
      body: ResponsivePageContent(
        child: _isLoading
            ? Center(child: CircularProgressIndicator(color: primaryColor))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildRoutingSection(isDark, primaryColor),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 15,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF2C2C2C)
                                    : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.numbers,
                                    color: primaryColor,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '# ${_nextEntryNumber?.toString() ?? '...'}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: primaryColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _entryType,
                              decoration: _inputDecoration(
                                isDark,
                                'entry_type'.tr(),
                                Icons.category,
                                primaryColor,
                              ),
                              dropdownColor: isDark
                                  ? ThemeHelper.darkCard
                                  : Colors.white,
                              items: _entryTypes.map((type) {
                                return DropdownMenuItem<String>(
                                  value: type['value'] as String,
                                  child: Text(type['label'] as String),
                                );
                              }).toList(),
                              onChanged: (value) =>
                                  setState(() => _entryType = value!),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _dateController,
                              readOnly: true,
                              decoration: _inputDecoration(
                                isDark,
                                'date'.tr(),
                                Icons.calendar_today,
                                primaryColor,
                              ),
                              onTap: _selectDate,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _referenceController,
                              decoration: _inputDecoration(
                                isDark,
                                'reference'.tr(),
                                Icons.receipt,
                                primaryColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _descriptionController,
                        maxLines: 2,
                        decoration: _inputDecoration(
                          isDark,
                          'entry_description'.tr(),
                          Icons.description,
                          primaryColor,
                        ),
                        validator: (v) => v == null || v.isEmpty
                            ? 'description_required'.tr()
                            : null,
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Text(
                            'entry_details'.tr(),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          const Spacer(),
                          ElevatedButton.icon(
                            onPressed: _addDetail,
                            icon: const Icon(Icons.add, size: 16),
                            label: Text('add_line'.tr()),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (_details.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: isDark ? ThemeHelper.darkCard : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isDark
                                  ? Colors.grey[800]!
                                  : Colors.grey[200]!,
                            ),
                          ),
                          child: Center(child: Text('press_plus_to_add'.tr())),
                        )
                      else
                        ...List.generate(_details.length, (index) {
                          final detail = _details[index];
                          final selectedAccount = detail.account;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            color: isDark ? ThemeHelper.darkCard : Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 12,
                                        backgroundColor: primaryColor
                                            .withValues(alpha: 0.1),
                                        child: Text(
                                          '${index + 1}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: primaryColor,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: InkWell(
                                          onTap: () =>
                                              _showAccountSelectionDialog(
                                                index,
                                              ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 12,
                                            ),
                                            decoration: BoxDecoration(
                                              border: Border.all(
                                                color: isDark
                                                    ? Colors.grey[700]!
                                                    : Colors.grey[300]!,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              selectedAccount != null
                                                  ? '${selectedAccount.code} - ${selectedAccount.getDisplayName(context)}'
                                                  : 'select_account'.tr(),
                                              style: TextStyle(
                                                color: selectedAccount != null
                                                    ? (isDark
                                                          ? Colors.white
                                                          : Colors.black87)
                                                    : Colors.grey,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.copy,
                                          size: 18,
                                          color: Colors.blue,
                                        ),
                                        onPressed: () =>
                                            _copyPreviousLine(index),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete,
                                          size: 18,
                                          color: Colors.red,
                                        ),
                                        onPressed: () => _removeDetail(index),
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
                                    const SizedBox(height: 10),
                                    DropdownButtonFormField<String>(
                                      initialValue:
                                          _partiesForAccount(
                                            selectedAccount,
                                          ).any(
                                            (party) =>
                                                party.id == detail.partyId,
                                          )
                                          ? detail.partyId
                                          : null,
                                      isExpanded: true,
                                      decoration: _inputDecoration(
                                        isDark,
                                        'select_party'.tr(),
                                        Icons.people_alt_outlined,
                                        primaryColor,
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
                                        index,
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
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          initialValue: detail.debit > 0
                                              ? detail.debit.toString()
                                              : '',
                                          keyboardType: TextInputType.number,
                                          decoration: _inputDecoration(
                                            isDark,
                                            'debit'.tr(),
                                            null,
                                            primaryColor,
                                          ),
                                          onChanged: (v) => _updateDetail(
                                            index,
                                            debit: double.tryParse(v) ?? 0,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: TextFormField(
                                          initialValue: detail.credit > 0
                                              ? detail.credit.toString()
                                              : '',
                                          keyboardType: TextInputType.number,
                                          decoration: _inputDecoration(
                                            isDark,
                                            'credit'.tr(),
                                            null,
                                            primaryColor,
                                          ),
                                          onChanged: (v) => _updateDetail(
                                            index,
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
                        }),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _isBalanced
                              ? Colors.green.withValues(
                                  alpha: isDark ? 0.2 : 0.08,
                                )
                              : Colors.red.withValues(
                                  alpha: isDark ? 0.2 : 0.08,
                                ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isBalanced ? Colors.green : Colors.red,
                          ),
                        ),
                        child: Column(
                          children: [
                            _buildSummaryRow(
                              'total_debit'.tr(),
                              settings.formatMoneyWithDisplayCurrency(
                                _totalDebit,
                              ),
                              isDark,
                            ),
                            const SizedBox(height: 6),
                            _buildSummaryRow(
                              'total_credit'.tr(),
                              settings.formatMoneyWithDisplayCurrency(
                                _totalCredit,
                              ),
                              isDark,
                            ),
                            const Divider(),
                            _buildSummaryRow(
                              'difference'.tr(),
                              settings.formatMoneyWithDisplayCurrency(
                                displayDifference,
                              ),
                              isDark,
                              valueColor: _isBalanced
                                  ? Colors.green
                                  : Colors.red,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(
                            _error!,
                            style: const TextStyle(color: Colors.red),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ElevatedButton.icon(
                        onPressed: _isSaving ? null : _saveEntry,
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
                          'save_entry'.tr(),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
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
                      const SizedBox(height: 20),
                    ],
                  ),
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
                  decoration: _inputDecoration(
                    isDark,
                    'lbl_الصندوق_المالي'.tr(),
                    Icons.wallet,
                    primaryColor,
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
                  decoration: _inputDecoration(
                    isDark,
                    'filter_report_period'.tr(),
                    Icons.calendar_month,
                    primaryColor,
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

  InputDecoration _inputDecoration(
    bool isDark,
    String label,
    IconData? icon,
    Color primaryColor,
  ) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        color: isDark ? Colors.grey[400] : Colors.grey[600],
        fontSize: 13,
      ),
      prefixIcon: icon != null
          ? Icon(icon, color: isDark ? Colors.grey[400] : null, size: 18)
          : null,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: primaryColor, width: 1.5),
      ),
      filled: true,
      fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  Widget _buildSummaryRow(
    String label,
    String value,
    bool isDark, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: valueColor ?? (isDark ? Colors.white : Colors.black87),
          ),
        ),
      ],
    );
  }
}
