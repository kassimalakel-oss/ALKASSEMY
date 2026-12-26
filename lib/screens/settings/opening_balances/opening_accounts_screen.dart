// lib/screens/settings/opening_balances/opening_accounts_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../services/auth_service.dart';
import '../../../services/accounting_service.dart';
import '../../../providers/settings_provider.dart';
import '../../../models/account_model.dart';
import '../../../utils/theme_helper.dart';

class OpeningAccountsScreen extends StatefulWidget {
  const OpeningAccountsScreen({super.key});

  @override
  State<OpeningAccountsScreen> createState() => _OpeningAccountsScreenState();
}

class _OpeningAccountsScreenState extends State<OpeningAccountsScreen>
    with WidgetsBindingObserver {
  List<AccountModel> _accounts = [];
  final Map<String, TextEditingController> _debitControllers = {};
  final Map<String, TextEditingController> _creditControllers = {};
  bool _isLoading = true;
  bool _isSaving = false;
  String? _companyId;
  String? _userId;
  String _searchQuery = '';
  DateTime _openingDate = DateTime.now();
  late final AccountingService _accountingService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _accountingService = AccountingService();
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (var c in _debitControllers.values) {
      c.dispose();
    }
    for (var c in _creditControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    // إعادة بناء الواجهة عند تغيير اللغة
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;

    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();
      _userId = authService.currentUser?.id;

      if (_companyId != null) {
        final accounts = await _accountingService.getAccounts(_companyId!);
        final validAccounts = accounts
            .where((a) =>
                a.type == 'asset' ||
                a.type == 'liability' ||
                a.type == 'equity')
            .toList();

        if (mounted) {
          // تنظيف المتحكمات القديمة
          for (var c in _debitControllers.values) {
            c.dispose();
          }
          for (var c in _creditControllers.values) {
            c.dispose();
          }
          _debitControllers.clear();
          _creditControllers.clear();

          setState(() {
            _accounts = validAccounts;
            for (var a in _accounts) {
              _debitControllers[a.id!] = TextEditingController();
              _creditControllers[a.id!] = TextEditingController();
            }
            _isLoading = false;
          });

          await _loadCurrentBalances();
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

  Future<void> _loadCurrentBalances() async {
    for (var a in _accounts) {
      final balance =
          await _accountingService.getAccountBalance(accountId: a.id!);
      if (balance != 0) {
        if (a.isDebitNormal && balance > 0) {
          _debitControllers[a.id]?.text = balance.abs().toString();
        } else if (a.isCreditNormal && balance > 0) {
          _creditControllers[a.id]?.text = balance.abs().toString();
        } else if (balance < 0) {
          if (a.isDebitNormal) {
            _creditControllers[a.id]?.text = balance.abs().toString();
          } else {
            _debitControllers[a.id]?.text = balance.abs().toString();
          }
        }
      }
    }
    if (mounted) setState(() {});
  }

  // دوال مساعدة
  List<AccountModel> get _filteredAccounts {
    if (_searchQuery.isEmpty) return _accounts;
    return _accounts.where((a) {
      return a.code.contains(_searchQuery) ||
          a.nameAr.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          a.name.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();
  }

  double get _totalDebit {
    double total = 0;
    for (var entry in _debitControllers.entries) {
      total += double.tryParse(entry.value.text) ?? 0;
    }
    return total;
  }

  double get _totalCredit {
    double total = 0;
    for (var entry in _creditControllers.entries) {
      total += double.tryParse(entry.value.text) ?? 0;
    }
    return total;
  }

  bool get _isBalanced => (_totalDebit - _totalCredit).abs() < 0.001;

  int get _accountsWithBalances {
    return _accounts.where((a) {
      final debit = double.tryParse(_debitControllers[a.id]?.text ?? '') ?? 0;
      final credit = double.tryParse(_creditControllers[a.id]?.text ?? '') ?? 0;
      return debit > 0 || credit > 0;
    }).length;
  }

  String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _selectDate() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final picked = await showDatePicker(
      context: context,
      initialDate: _openingDate,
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
    if (picked != null) setState(() => _openingDate = picked);
  }

  Future<void> _saveAll() async {
    if (!_isBalanced) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('unbalanced_warning'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    bool hasValues = false;
    for (var a in _accounts) {
      if ((double.tryParse(_debitControllers[a.id]?.text ?? '') ?? 0) > 0 ||
          (double.tryParse(_creditControllers[a.id]?.text ?? '') ?? 0) > 0) {
        hasValues = true;
        break;
      }
    }

    if (!hasValues) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('no_balances_entered'.tr())),
        );
      }
      return;
    }

    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            Icon(Icons.save, color: pc),
            const SizedBox(width: 8),
            Text(
              'confirm_save_opening_balances'.tr(),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${'save_balances_date'.tr()} ${_formatDate(_openingDate)}?',
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: pc),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'opening_balances_info'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'cancel'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.save, size: 18),
            label: Text('save'.tr()),
            style: ElevatedButton.styleFrom(backgroundColor: pc),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _isSaving = true);

    try {
      final balances = <Map<String, dynamic>>[];
      for (var a in _accounts) {
        final debit = double.tryParse(_debitControllers[a.id]?.text ?? '') ?? 0;
        final credit =
            double.tryParse(_creditControllers[a.id]?.text ?? '') ?? 0;

        if (debit > 0) {
          balances.add({
            'account_id': a.id,
            'amount': debit,
            'is_debit': true,
            'description': '${'opening_balance_label'.tr()} - ${a.nameAr}',
          });
        } else if (credit > 0) {
          balances.add({
            'account_id': a.id,
            'amount': credit,
            'is_debit': false,
            'description': '${'opening_balance_label'.tr()} - ${a.nameAr}',
          });
        }
      }

      final result = await _accountingService.postOpeningBalanceJournalEntry(
        companyId: _companyId!,
        userId: _userId!,
        date: _openingDate,
        balances: balances,
      );

      if (mounted) {
        if (result['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'saved_entry_number'
                    .tr(args: [result['entry_number'].toString()]),
              ),
              backgroundColor: Colors.green,
            ),
          );
          Navigator.pop(context);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${'error'.tr()}: ${result['error'] ?? 'failed'.tr()}',
              ),
              backgroundColor: Colors.red,
            ),
          );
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
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _clearAll() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text(
          'clear_all_balances'.tr(),
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: Text(
          'confirm_clear_balances'.tr(),
          style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'cancel'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                for (var c in _debitControllers.values) {
                  c.clear();
                }
                for (var c in _creditControllers.values) {
                  c.clear();
                }
              });
              Navigator.pop(context);
            },
            child: Text(
              'clear'.tr(),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // هذا السطر مهم جداً - يجعل الواجهة تستمع لتغييرات اللغة
    final _ = context.locale;

    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('opening_accounts_title'.tr()),
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.search, color: Colors.white),
            onPressed: () => _showSearchDialog(isDark),
            tooltip: 'search'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
            tooltip: 'refresh'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.clear_all, color: Colors.white),
            onPressed: _clearAll,
            tooltip: 'clear_all'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : Column(
              children: [
                _buildSummaryCard(settings),
                Expanded(
                  child: _accounts.isEmpty
                      ? _buildEmptyWidget(isDark, pc)
                      : _filteredAccounts.isEmpty
                          ? _buildNoResultsWidget(isDark)
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                              itemCount: _filteredAccounts.length,
                              itemBuilder: (_, i) => _buildAccountCard(
                                _filteredAccounts[i],
                                settings,
                                isDark,
                              ),
                            ),
                ),
                _buildBottomBar(settings, isDark, pc),
              ],
            ),
    );
  }

  Widget _buildSummaryCard(SettingsProvider settings) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _isBalanced
              ? [Colors.green.shade700, Colors.green.shade900]
              : [Colors.red.shade700, Colors.red.shade900],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: (_isBalanced ? Colors.green : Colors.red)
                .withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          // اختيار التاريخ
          InkWell(
            onTap: _selectDate,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.calendar_today,
                      color: Colors.white, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    _formatDate(_openingDate),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_drop_down,
                      color: Colors.white, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // المدين والدائن
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildSummaryItem(
                label: 'total_debit'.tr(),
                value: settings.formatMoney(_totalDebit),
                icon: Icons.arrow_upward,
              ),
              Container(
                width: 1,
                height: 40,
                color: Colors.white.withValues(alpha: 0.3),
              ),
              _buildSummaryItem(
                label: 'total_credit'.tr(),
                value: settings.formatMoney(_totalCredit),
                icon: Icons.arrow_downward,
              ),
            ],
          ),
          const SizedBox(height: 16),
          // حالة التوازن
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isBalanced ? Icons.check_circle : Icons.error,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _isBalanced
                        ? 'opening_balance_equal'.tr()
                        : '${'opening_balance_unequal'.tr()} (${settings.formatMoney((_totalDebit - _totalCredit).abs())})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
          // عدد الحسابات
          if (_accountsWithBalances > 0) ...[
            const SizedBox(height: 12),
            Text(
              'accounts_with_balances'
                  .tr(args: [_accountsWithBalances.toString()]),
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryItem({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: Colors.white70, size: 20),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildAccountCard(
    AccountModel account,
    SettingsProvider settings,
    bool isDark,
  ) {
    final hasDebit =
        (double.tryParse(_debitControllers[account.id]?.text ?? '') ?? 0) > 0;
    final hasCredit =
        (double.tryParse(_creditControllers[account.id]?.text ?? '') ?? 0) > 0;
    final hasBalance = hasDebit || hasCredit;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: hasBalance ? 2 : 1,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: hasBalance
            ? BorderSide(
                color: account.typeColor.withValues(alpha: 0.5),
                width: 1,
              )
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            // معلومات الحساب
            Row(
              children: [
                Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                    color:
                        account.typeColor.withValues(alpha: isDark ? 0.3 : 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(account.typeIcon,
                      color: account.typeColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.nameAr,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${account.code} - ${account.typeNameAr}',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: account.typeColor
                              .withValues(alpha: isDark ? 0.2 : 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${'account_nature'.tr()}: ${account.natureName}',
                          style: TextStyle(
                            fontSize: 10,
                            color: account.typeColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // حقول المدين والدائن
            Row(
              children: [
                Expanded(
                  child: _buildBalanceField(
                    controller: _debitControllers[account.id]!,
                    label: 'debit'.tr(),
                    icon: Icons.arrow_upward,
                    color: Colors.green,
                    currencySymbol: settings.currencySymbol,
                    isDark: isDark,
                    hasValue: hasDebit,
                    onChanged: (v) {
                      if (v.isNotEmpty) _creditControllers[account.id]?.clear();
                      setState(() {});
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildBalanceField(
                    controller: _creditControllers[account.id]!,
                    label: 'credit'.tr(),
                    icon: Icons.arrow_downward,
                    color: Colors.red,
                    currencySymbol: settings.currencySymbol,
                    isDark: isDark,
                    hasValue: hasCredit,
                    onChanged: (v) {
                      if (v.isNotEmpty) _debitControllers[account.id]?.clear();
                      setState(() {});
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required Color color,
    required String currencySymbol,
    required bool isDark,
    required bool hasValue,
    required Function(String) onChanged,
  }) {
    return TextFormField(
      controller: controller,
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black87,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: hasValue ? color : (isDark ? Colors.grey[500] : Colors.grey),
          fontSize: 12,
        ),
        prefixIcon: Icon(
          icon,
          size: 16,
          color: hasValue ? color : (isDark ? Colors.grey[500] : Colors.grey),
        ),
        suffixText: currencySymbol,
        suffixStyle: TextStyle(
          color: isDark ? Colors.grey[400] : Colors.grey[600],
          fontSize: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: hasValue
                ? color.withValues(alpha: 0.5)
                : (isDark ? Colors.grey[700]! : Colors.grey[300]!),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: color, width: 2),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.grey[50],
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: onChanged,
    );
  }

  Widget _buildBottomBar(SettingsProvider settings, bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.12),
            blurRadius: 4,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: ElevatedButton(
          onPressed: _isSaving ? null : _saveAll,
          style: ElevatedButton.styleFrom(
            backgroundColor: _isBalanced ? pc : Colors.grey,
            foregroundColor: Colors.white,
            disabledBackgroundColor: pc.withValues(alpha: 0.6),
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: isDark ? 2 : 4,
          ),
          child: _isSaving
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _isBalanced ? Icons.save : Icons.warning,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _isBalanced
                          ? 'save_opening_balances'.tr()
                          : 'balance_must_match'.tr(),
                      style: const TextStyle(
                        fontSize: 16,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildEmptyWidget(bool isDark, Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.account_balance,
              size: 64,
              color: isDark ? Colors.grey[400] : Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              'no_accounts'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'no_accounts_message'.tr(),
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.grey[500] : Colors.grey[600],
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () async {
                if (_companyId != null) {
                  await _accountingService
                      .createDefaultChartOfAccounts(_companyId!);
                  await _loadData();
                }
              },
              icon: const Icon(Icons.add),
              label: Text('create_default_accounts'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: pc,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoResultsWidget(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off,
              size: 64,
              color: isDark ? Colors.grey[400] : Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              'no_search_results'.tr(),
              style: TextStyle(
                fontSize: 18,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => setState(() => _searchQuery = ''),
              child: Text('clear_search'.tr()),
            ),
          ],
        ),
      ),
    );
  }

  void _showSearchDialog(bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
          title: Row(
            children: [
              Icon(Icons.search, color: ThemeHelper.primaryColor),
              const SizedBox(width: 8),
              Text(
                'search_account'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          content: TextField(
            autofocus: true,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              hintText: 'search_by_code_name'.tr(),
              hintStyle: TextStyle(
                color: isDark ? Colors.grey[500] : Colors.grey,
              ),
              prefixIcon: Icon(
                Icons.search,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                ),
              ),
              filled: true,
              fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
            ),
            onChanged: (v) {
              _searchQuery = v;
              setDialogState(() {});
              setState(() {});
            },
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                setState(() => _searchQuery = '');
                Navigator.pop(ctx);
              },
              icon: const Icon(Icons.clear, size: 18),
              label: Text(
                'clear'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54),
              ),
            ),
            TextButton.icon(
              onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close, size: 18),
              label: Text(
                'close'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
