// lib/screens/reports/trial_balance_screen.dart
// ============================================================
// 📊 شاشة ميزان المراجعة - النسخة النظيفة والنهائية
// ============================================================

import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:printing/printing.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../providers/settings_provider.dart';
import '../../providers/filter_provider.dart';
import '../../services/auth_service.dart';
import '../../services/period_service.dart';
import '../../services/reports_service.dart';
import '../../services/pdf/trial_balance_pdf_generator.dart';
import '../../services/cash_box_service.dart';
import '../../services/branch_service.dart';
import '../../services/cost_center_service.dart';
import '../../models/trial_balance_model.dart';
import '../../models/fiscal_period_model.dart';
import '../../models/cash_box_model.dart';
import '../../models/branch_model.dart';
import '../../models/cost_center_model.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/filters/filter_bar_widget.dart';
import 'period_selection_screen.dart';

// Extension لقراءة الثيم من Context بسهولة
extension ThemeExtensions on BuildContext {
  Color get primaryColor => Theme.of(this).primaryColor;
  Color get scaffoldBackgroundColor => Theme.of(this).scaffoldBackgroundColor;
  Brightness get brightness => Theme.of(this).brightness;
  bool get isDark => brightness == Brightness.dark;
  Color get cardColor => isDark ? ThemeHelper.darkCard : Colors.white;
  Color get borderColor =>
      isDark ? const Color(0xFF334155) : Colors.grey.shade200;
  Color get textPrimary => isDark ? Colors.white : Colors.black87;
  Color get textSecondary => isDark ? Colors.grey[400]! : Colors.grey[600]!;
  Color get textHint => isDark ? Colors.grey[500]! : Colors.grey[400]!;
}

class TrialBalanceScreen extends StatefulWidget {
  const TrialBalanceScreen({super.key});

  @override
  State<TrialBalanceScreen> createState() => _TrialBalanceScreenState();
}

class _TrialBalanceScreenState extends State<TrialBalanceScreen>
    with WidgetsBindingObserver {
  List<TrialBalanceModel> _trialBalance = [];
  bool _isLoading = true;
  bool _isPrinting = false;
  String? _error;
  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _endDate = DateTime.now();
  String? _companyId;
  Uint8List? _pdfBytes;

  String? _periodId;
  String? _cashBoxId;
  String? _branchId;
  String? _costCenterId;

  // إحصائيات الميزان
  double _totalOpeningDebit = 0;
  double _totalOpeningCredit = 0;
  double _totalPeriodDebit = 0;
  double _totalPeriodCredit = 0;
  double _totalClosingDebit = 0;
  double _totalClosingCredit = 0;
  bool _isBalanced = true;
  double _difference = 0;

  late final ReportsService _reportsService;
  final TrialBalancePdfGenerator _pdfGenerator = TrialBalancePdfGenerator();

  // الفلاتر المتاحة
  List<FiscalPeriodModel> _periods = [];
  List<CashBoxModel> _cashBoxes = [];
  List<BranchModel> _branches = [];
  List<CostCenterModel> _costCenters = [];

  bool get _hasMultiplePeriods => _periods.length > 1;
  bool get _hasMultipleCashBoxes => _cashBoxes.length > 1;
  bool get _hasMultipleBranches => _branches.length > 1;
  bool get _hasMultipleCostCenters => _costCenters.length > 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reportsService = ReportsService();
    _loadFilters();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadTrialBalance();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reportsService.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) setState(() {});
  }

  Future<void> _loadFilters() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId == null) return;

      final periodService = PeriodService();
      final cashBoxService = CashBoxService();
      final branchService = BranchService();
      final costCenterService = CostCenterService();

      final periods = await periodService.getOpenPeriods(companyId);
      final cashBoxes = await cashBoxService.getActiveCashBoxes(companyId);
      final branches = await branchService.getBranches(companyId);
      final costCenters =
          await costCenterService.getActiveCostCenters(companyId);

      if (mounted) {
        setState(() {
          _periods = periods;
          _cashBoxes = cashBoxes;
          _branches = branches;
          _costCenters = costCenters;
        });
      }
    } catch (e) {
      debugPrint('❌ Error loading filters: $e');
    }
  }

  String _formatDate(DateTime date) {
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

  void _calculateTotals() {
    _totalOpeningDebit =
        _trialBalance.fold(0.0, (sum, item) => sum + item.openingBalanceDebit);
    _totalOpeningCredit =
        _trialBalance.fold(0.0, (sum, item) => sum + item.openingBalanceCredit);
    _totalPeriodDebit =
        _trialBalance.fold(0.0, (sum, item) => sum + item.periodDebit);
    _totalPeriodCredit =
        _trialBalance.fold(0.0, (sum, item) => sum + item.periodCredit);
    _totalClosingDebit =
        _trialBalance.fold(0.0, (sum, item) => sum + item.closingBalanceDebit);
    _totalClosingCredit =
        _trialBalance.fold(0.0, (sum, item) => sum + item.closingBalanceCredit);
    _difference = (_totalClosingDebit - _totalClosingCredit).abs();
    _isBalanced = _difference < 0.001;
  }

  Future<FiscalPeriodModel?> _getCurrentPeriod(String companyId) async {
    try {
      final periodService = PeriodService();
      return await periodService.getCurrentPeriod(companyId);
    } catch (e) {
      debugPrint('❌ Error getting current period: $e');
      return null;
    }
  }

  Future<void> _loadTrialBalance() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
      _pdfBytes = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final filterProvider =
          Provider.of<FilterProvider>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;

      if (_companyId == null) {
        setState(() {
          _error = 'tr_local_0bc9b9'.tr();
          _isLoading = false;
        });
        return;
      }

      String? finalPeriodId = _periodId;
      if (finalPeriodId == null || finalPeriodId.isEmpty) {
        final currentPeriod = await _getCurrentPeriod(_companyId!);
        if (currentPeriod != null) {
          finalPeriodId = currentPeriod.id;
          _startDate = currentPeriod.startDate;
          _endDate = currentPeriod.endDate;
        }
      }

      final cashBoxId = _cashBoxId ?? filterProvider.selectedCashBox?.id;
      final branchId = _branchId ?? filterProvider.selectedBranch?.id;
      final costCenterId =
          _costCenterId ?? filterProvider.selectedCostCenter?.id;

      if (finalPeriodId == null || finalPeriodId.isEmpty) {
        setState(() {
          _error = 'tr_local_714f10'.tr();
          _isLoading = false;
        });
        return;
      }

      final result = await _reportsService.getTrialBalance(
        companyId: _companyId!,
        startDate: _startDate,
        asOfDate: _endDate,
        periodId: finalPeriodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      if (!result['success']) {
        setState(() {
          _error = result['error'] ?? '_pdf_dynamic_label_0226'.tr();
          _isLoading = false;
        });
        return;
      }

      final accounts = result['accounts'] as List? ?? [];

      final items = accounts.map((account) {
        return TrialBalanceModel(
          accountId: account['account_id']?.toString() ?? '',
          accountCode: account['account_code']?.toString() ?? '',
          accountName: account['account_name']?.toString() ?? '',
          accountNameAr: account['account_name_ar']?.toString() ??
              account['account_name']?.toString() ??
              '',
          accountType: account['account_type']?.toString() ??
              account['type']?.toString() ??
              'asset',
          openingBalanceDebit: _getDouble(account, 'opening_debit'),
          openingBalanceCredit: _getDouble(account, 'opening_credit'),
          periodDebit: _getDouble(account, 'period_debit'),
          periodCredit: _getDouble(account, 'period_credit'),
          closingBalanceDebit: _getDouble(account, 'closing_debit'),
          closingBalanceCredit: _getDouble(account, 'closing_credit'),
        );
      }).toList();

      if (mounted) {
        setState(() {
          _trialBalance = items;
          _periodId = finalPeriodId;
          _cashBoxId = cashBoxId;
          _branchId = branchId;
          _costCenterId = costCenterId;
          _calculateTotals();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  double _getDouble(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0.0;
  }

  Future<void> _selectPeriod() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PeriodSelectionScreen(
          initialStartDate: _startDate,
          initialEndDate: _endDate,
        ),
      ),
    );

    if (result != null && result is Map<String, dynamic>) {
      setState(() {
        _startDate = result['startDate']!;
        _endDate = result['endDate']!;
        _periodId = result['periodId'];
      });
      _loadTrialBalance();
    }
  }

  Future<Uint8List> _generatePdf() async {
    final settingsProvider =
        Provider.of<SettingsProvider>(context, listen: false);
    final authService = Provider.of<AuthService>(context, listen: false);

    _pdfGenerator.initContext(
      userId: authService.currentUser?.id,
      companyId: await authService.getCurrentCompanyId(),
      branchId: authService.currentBranchId,
    );

    final summary = TrialBalanceSummary(
      items: _trialBalance,
      startDate: _startDate,
      endDate: _endDate,
    );

    return await _pdfGenerator.generateTrialBalance(
      summary: summary,
      showZeroBalance: true,
      settingsProvider: settingsProvider,
    );
  }

  Future<void> _showPrintPreview() async {
    if (_trialBalance.isEmpty) return _showEmptyDataWarning();
    setState(() => _isPrinting = true);
    try {
      _pdfBytes ??= await _generatePdf();
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => _PrintPreviewScreen(
            pdfBytes: _pdfBytes!,
            fileName:
                '${'trial_balance'.tr()}_${_formatDate(_startDate)}_${_formatDate(_endDate)}.pdf',
            onPrint: () async {
              final freshPdf = await _generatePdf();
              await Printing.layoutPdf(onLayout: (format) async => freshPdf);
            },
            onShare: () async {
              final freshPdf = await _generatePdf();
              await Printing.sharePdf(
                bytes: freshPdf,
                filename:
                    '${'trial_balance'.tr()}_${_formatDate(_startDate)}_${_formatDate(_endDate)}.pdf',
              );
            },
          ),
        ),
      );
    } catch (e) {
      _showErrorSnackBar(e);
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _printDirectly() async {
    if (_trialBalance.isEmpty) return _showEmptyDataWarning();
    setState(() => _isPrinting = true);
    try {
      final pdfBytes = await _generatePdf();
      if (!mounted) return;
      await Printing.layoutPdf(onLayout: (format) async => pdfBytes);
    } catch (e) {
      _showErrorSnackBar(e);
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _sharePdf() async {
    if (_trialBalance.isEmpty) return _showEmptyDataWarning();
    setState(() => _isPrinting = true);
    try {
      final pdfBytes = await _generatePdf();
      if (!mounted) return;
      await Printing.sharePdf(
        bytes: pdfBytes,
        filename:
            '${'trial_balance'.tr()}_${_formatDate(_startDate)}_${_formatDate(_endDate)}.pdf',
      );
    } catch (e) {
      _showErrorSnackBar(e);
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  void _showEmptyDataWarning() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('no_data_to_print'.tr()),
            backgroundColor: Colors.orange),
      );
    }
  }

  void _showErrorSnackBar(dynamic error) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('${'print_error'.tr()}: $error'),
            backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDark = context.isDark;
    final pc = context.primaryColor;
    final isDesktop = MediaQuery.of(context).size.width > 800;

    return Scaffold(
      backgroundColor: context.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('trial_balance'.tr()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_today, color: Colors.white),
            onPressed: _selectPeriod,
            tooltip: 'select_period'.tr(),
          ),
          if (_trialBalance.isNotEmpty)
            PopupMenuButton<String>(
              icon: _isPrinting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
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
                    title: Text('lbl_معاينة_قبل_الطباعة'.tr()),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'direct_print',
                  child: ListTile(
                    leading: const Icon(Icons.print),
                    title: Text('direct_print'.tr()),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'share',
                  child: ListTile(
                    leading: const Icon(Icons.share),
                    title: Text('share_pdf'.tr()),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadTrialBalance,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: Column(
        children: [
          FilterBarWidget(
            showPeriod: _hasMultiplePeriods,
            showBranch: _hasMultipleBranches,
            showCashBox: _hasMultipleCashBoxes,
            showCostCenter: _hasMultipleCostCenters,
            onPeriodChanged: (period) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() {
                    _periodId = period?.id;
                    if (period != null) {
                      _startDate = period.startDate;
                      _endDate = period.endDate;
                    }
                  });
                  _loadTrialBalance();
                }
              });
            },
            onBranchChanged: (branch) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() => _branchId = branch?.id);
                  _loadTrialBalance();
                }
              });
            },
            onCashBoxChanged: (cashBox) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() => _cashBoxId = cashBox?.id);
                  _loadTrialBalance();
                }
              });
            },
            onCostCenterChanged: (center) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() => _costCenterId = center?.id);
                  _loadTrialBalance();
                }
              });
            },
          ),
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: pc))
                : _error != null
                    ? _buildErrorWidget(pc)
                    : Column(
                        children: [
                          _buildPeriodHeader(isDark),
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  isDesktop
                                      ? _buildDesktopTable(settings, isDark)
                                      : _buildMobileList(settings, isDark),
                                  _buildSummaryFooter(settings, isDark),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodHeader(bool isDark) {
    final hasFilters =
        _cashBoxId != null || _branchId != null || _costCenterId != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: isDark ? Colors.grey[900] : Colors.grey.shade100,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.calendar_today,
                      size: 14, color: isDark ? Colors.grey[400] : Colors.grey),
                  const SizedBox(width: 4),
                  Text(
                    '${'from'.tr()}: ${_formatDate(_startDate)}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.calendar_today,
                      size: 14, color: isDark ? Colors.grey[400] : Colors.grey),
                  const SizedBox(width: 4),
                  Text(
                    '${'to'.tr()}: ${_formatDate(_endDate)}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: ThemeHelper.primaryColor
                      .withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'accounts_count'.tr(args: [_trialBalance.length.toString()]),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ),
              if (hasFilters)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.filter_alt,
                          size: 12, color: Colors.blue),
                      const SizedBox(width: 4),
                      Text(
                        'filtered'.tr(),
                        style: const TextStyle(
                            fontSize: 11,
                            color: Colors.blue,
                            fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopTable(SettingsProvider sp, bool isDark) {
    final pc = context.primaryColor;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 16,
        headingRowColor: WidgetStateProperty.resolveWith(
          (_) => pc.withValues(alpha: isDark ? 0.2 : 0.1),
        ),
        headingTextStyle: TextStyle(
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.white : Colors.black87,
        ),
        dataTextStyle: TextStyle(
          color: isDark ? Colors.white70 : Colors.black87,
        ),
        columns: [
          const DataColumn(label: Text('')),
          DataColumn(label: Text('account_code'.tr())),
          DataColumn(label: Text('account_name'.tr())),
          DataColumn(label: Text('opening_debit'.tr())),
          DataColumn(label: Text('opening_credit'.tr())),
          DataColumn(label: Text('period_debit'.tr())),
          DataColumn(label: Text('period_credit'.tr())),
          DataColumn(label: Text('closing_debit'.tr())),
          DataColumn(label: Text('closing_credit'.tr())),
        ],
        rows: _trialBalance.map((item) {
          return DataRow(
            cells: [
              DataCell(
                Container(
                  width: 4,
                  height: 20,
                  decoration: BoxDecoration(
                    color: item.typeColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              DataCell(Text(item.accountCode)),
              DataCell(
                Text(
                  item.accountNameAr,
                  style: TextStyle(
                    fontWeight:
                        ['1', '2', '3', '4', '5'].contains(item.accountCode)
                            ? FontWeight.bold
                            : FontWeight.normal,
                  ),
                ),
              ),
              DataCell(Text(
                  sp.formatMoneyWithDisplayCurrency(item.openingBalanceDebit),
                  style: const TextStyle(color: Colors.blue))),
              DataCell(Text(
                  sp.formatMoneyWithDisplayCurrency(item.openingBalanceCredit),
                  style: const TextStyle(color: Colors.purple))),
              DataCell(Text(sp.formatMoneyWithDisplayCurrency(item.periodDebit),
                  style: const TextStyle(color: Colors.red))),
              DataCell(Text(
                  sp.formatMoneyWithDisplayCurrency(item.periodCredit),
                  style: const TextStyle(color: Colors.green))),
              DataCell(Text(
                  sp.formatMoneyWithDisplayCurrency(item.closingBalanceDebit),
                  style: TextStyle(
                      color: Colors.red.shade700,
                      fontWeight: FontWeight.w500))),
              DataCell(Text(
                  sp.formatMoneyWithDisplayCurrency(item.closingBalanceCredit),
                  style: TextStyle(
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.w500))),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildMobileList(SettingsProvider sp, bool isDark) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      itemCount: _trialBalance.length,
      itemBuilder: (context, index) {
        final item = _trialBalance[index];

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          color: context.cardColor,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: ExpansionTile(
            leading: Container(
              width: 4,
              decoration: BoxDecoration(
                color: item.typeColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            title: Text(
              '${item.accountCode} - ${item.accountNameAr}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: context.textPrimary,
              ),
            ),
            subtitle: Text(
              item.typeNameAr,
              style: TextStyle(fontSize: 11, color: item.typeColor),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _buildSectionTitle('opening_balances'.tr(), isDark),
                    _buildMobileRow('debit'.tr(), item.openingBalanceDebit,
                        Colors.blue, sp),
                    _buildMobileRow('credit'.tr(), item.openingBalanceCredit,
                        Colors.purple, sp),
                    const Divider(color: Colors.grey),
                    _buildSectionTitle('period_movements'.tr(), isDark),
                    _buildMobileRow(
                        'debit'.tr(), item.periodDebit, Colors.red, sp),
                    _buildMobileRow(
                        'credit'.tr(), item.periodCredit, Colors.green, sp),
                    const Divider(color: Colors.grey),
                    _buildSectionTitle('closing_balances'.tr(), isDark),
                    _buildMobileRow(
                        'debit'.tr(), item.closingBalanceDebit, Colors.red, sp,
                        isBold: true),
                    _buildMobileRow('credit'.tr(), item.closingBalanceCredit,
                        Colors.green, sp,
                        isBold: true),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSectionTitle(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.grey[400] : Colors.grey,
        ),
      ),
    );
  }

  Widget _buildMobileRow(
      String label, double value, Color color, SettingsProvider sp,
      {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            sp.formatMoneyWithDisplayCurrency(value),
            style: TextStyle(
              color: color,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryFooter(SettingsProvider sp, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.grey.shade100,
        border: Border(
            top: BorderSide(
                color: isDark ? Colors.grey[700]! : Colors.grey.shade300)),
      ),
      child: Column(
        children: [
          if (MediaQuery.of(context).size.width > 600)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Text(
                    'total'.tr(),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  Text(sp.formatMoneyWithDisplayCurrency(_totalOpeningDebit),
                      style: const TextStyle(color: Colors.blue)),
                  Text(sp.formatMoneyWithDisplayCurrency(_totalOpeningCredit),
                      style: const TextStyle(color: Colors.purple)),
                  Text(sp.formatMoneyWithDisplayCurrency(_totalPeriodDebit),
                      style: const TextStyle(color: Colors.red)),
                  Text(sp.formatMoneyWithDisplayCurrency(_totalPeriodCredit),
                      style: const TextStyle(color: Colors.green)),
                  Text(sp.formatMoneyWithDisplayCurrency(_totalClosingDebit),
                      style: const TextStyle(
                          color: Colors.red, fontWeight: FontWeight.bold)),
                  Text(sp.formatMoneyWithDisplayCurrency(_totalClosingCredit),
                      style: const TextStyle(
                          color: Colors.green, fontWeight: FontWeight.bold)),
                ],
              ),
            )
          else
            Column(
              children: [
                _buildMobileRow('total_opening_debit'.tr(), _totalOpeningDebit,
                    Colors.blue, sp),
                _buildMobileRow('total_opening_credit'.tr(),
                    _totalOpeningCredit, Colors.purple, sp),
                _buildMobileRow('total_period_debit'.tr(), _totalPeriodDebit,
                    Colors.red, sp),
                _buildMobileRow('total_period_credit'.tr(), _totalPeriodCredit,
                    Colors.green, sp),
                _buildMobileRow('total_closing_debit'.tr(), _totalClosingDebit,
                    Colors.red, sp),
                _buildMobileRow('total_closing_credit'.tr(),
                    _totalClosingCredit, Colors.green, sp),
              ],
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _isBalanced
                  ? Colors.green.withValues(alpha: isDark ? 0.2 : 0.1)
                  : Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _isBalanced
                    ? Colors.green.withValues(alpha: isDark ? 0.4 : 0.3)
                    : Colors.red.withValues(alpha: isDark ? 0.4 : 0.3),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _isBalanced ? Icons.check_circle : Icons.warning_amber,
                  color: _isBalanced ? Colors.green : Colors.red,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _isBalanced
                        ? 'trial_balance_balanced'.tr()
                        : '${'trial_balance_unbalanced'.tr()}: ${sp.formatMoneyWithDisplayCurrency(_difference)}',
                    style: TextStyle(
                      color: _isBalanced ? Colors.green : Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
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
              onPressed: _loadTrialBalance,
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

// ============================================================
// 📄 شاشة معاينة الطباعة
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
    final isDark = context.isDark;
    final pc = context.primaryColor;

    return Scaffold(
      backgroundColor: context.scaffoldBackgroundColor,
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
