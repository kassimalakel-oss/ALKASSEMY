// lib/screens/reports/income_statement_screen.dart
// ============================================================
// 📊 شاشة قائمة الدخل - النسخة المحدثة (إصلاح أخطاء Build وتوافق الفلاتر)
// ============================================================

import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:printing/printing.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/filter_provider.dart';
import '../../services/auth_service.dart';
import '../../services/accounting_service.dart';
import '../../services/reports_service.dart';
import '../../services/pdf/income_statement_pdf_generator.dart';
import '../../models/financial_report_model.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/currency_selector.dart';
import 'package:alqasemysoft/widgets/currency_display_badge.dart';

// ✅ استيراد شريط الفلاتر المدمج
import '../../widgets/filters/filter_bar_widget.dart';
import 'period_selection_screen.dart';

class IncomeStatementScreen extends StatefulWidget {
  const IncomeStatementScreen({super.key});

  @override
  State<IncomeStatementScreen> createState() => _IncomeStatementScreenState();
}

class _IncomeStatementScreenState extends State<IncomeStatementScreen>
    with WidgetsBindingObserver {
  // ✅ البيانات
  List<IncomeStatementItemModel> _revenues = [];
  List<IncomeStatementItemModel> _expenses = [];
  List<IncomeStatementItemModel> _taxes = [];

  // ✅ الإحصائيات
  double _totalRevenues = 0;
  double _totalExpenses = 0;
  double _totalTaxes = 0;
  double _netIncomeBeforeTax = 0;
  double _netIncome = 0;

  bool _isLoading = true;
  bool _isPrinting = false;
  String? _error;

  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _endDate = DateTime.now();
  Uint8List? _pdfBytes;
  String? _periodId;
  String? _companyId;
  String? _cashBoxId;
  String? _branchId;
  String? _costCenterId;

  final AccountingService _accountingService = AccountingService();
  late final ReportsService _reportsService;
  final IncomeStatementPdfGenerator _pdfGenerator =
      IncomeStatementPdfGenerator();

  // ✅ للتحقق من تعدد الخيارات في الفلاتر
  bool _hasMultiplePeriods = true;
  bool _hasMultipleCashBoxes = true;
  bool _hasMultipleBranches = true;
  bool _hasMultipleCostCenters = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reportsService = ReportsService();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadIncomeStatement();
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
    if (mounted) {
      setState(() {});
    }
  }

  String _formatDate(DateTime date) {
    final locale = context.locale.languageCode;
    if (locale == 'ar') {
      final months = [
        'tr_local_268db6'.tr(), 'tr_local_00c75a'.tr(), 'tr_local_1b4c6e'.tr(), 'tr_local_be5752'.tr(), 'tr_local_12b6fc'.tr(), 'tr_local_168bed'.tr(),
        'tr_local_081d25'.tr(), 'tr_local_ad5310'.tr(), 'tr_local_827210'.tr(), 'tr_local_be1964'.tr(), 'tr_local_4f4173'.tr(), 'tr_local_fcbc1f'.tr()
      ];
      return '${date.day} ${months[date.month - 1]} ${date.year}';
    }
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String _formatFileName(DateTime date) {
    return '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
  }

  double _getDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0.0;
  }

  Future<void> _loadIncomeStatement() async {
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
        final currentPeriod =
            await _accountingService.getCurrentPeriod(_companyId!);
        if (currentPeriod != null) {
          finalPeriodId = currentPeriod.id;
          _startDate = currentPeriod.startDate;
          _endDate = currentPeriod.endDate;
        }
      }

      // Financial statements must not inherit global dashboard filters.
      // Only filters explicitly selected in this report may restrict its ledger.
      final cashBoxId = _cashBoxId;
      final branchId = _branchId;
      final costCenterId = _costCenterId;

      if (finalPeriodId == null || finalPeriodId.isEmpty) {
        setState(() {
          _error = 'tr_local_714f10'.tr();
          _isLoading = false;
        });
        return;
      }

      final result = await _reportsService.getIncomeStatement(
        companyId: _companyId!,
        startDate: _startDate,
        endDate: _endDate,
        periodId: finalPeriodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      if (!result['success']) {
        setState(() {
          _error = result['error'] ?? 'lbl_خطأ_جلب_قائمة_الدخل'.tr();
          _isLoading = false;
        });
        return;
      }

      final rawRevenues = result['revenue'] as List? ?? [];
      final rawExpenses = result['expenses'] as List? ?? [];

      final revenueItems = _convertToList(rawRevenues, 'revenue', false);
      final expenseItems = _convertToList(rawExpenses, 'expense', true);

      final (revenues, expenses, taxes) = _separateTaxes(
        revenueItems: revenueItems,
        expenseItems: expenseItems,
      );

      if (mounted) {
        setState(() {
          _revenues = revenues;
          _expenses = expenses;
          _taxes = taxes;
          _totalRevenues = _getDouble(result['totalRevenue']);
          _totalExpenses = _getDouble(result['totalExpenses']);

          _totalTaxes = taxes.fold(0.0, (sum, item) => sum + item.amount);

          _netIncomeBeforeTax = _totalRevenues - (_totalExpenses - _totalTaxes);
          _netIncome = _getDouble(result['netIncome']);

          _periodId = finalPeriodId;
          _cashBoxId = cashBoxId;
          _branchId = branchId;
          _costCenterId = costCenterId;
          
          // تحديد ما إذا كان يجب إظهار الفلاتر بناءً على البيانات المتوفرة في المزود
          _hasMultiplePeriods = filterProvider.availablePeriods.isNotEmpty;
          _hasMultipleBranches = filterProvider.availableBranches.isNotEmpty;
          _hasMultipleCashBoxes = filterProvider.availableCashBoxes.isNotEmpty;
          _hasMultipleCostCenters = filterProvider.availableCostCenters.isNotEmpty;
          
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

  List<IncomeStatementItemModel> _convertToList(
      List<dynamic> items, String type, bool isDebitNormal) {
    return items
        .map((item) {
          final code = item['account_code']?.toString() ??
              item['code']?.toString() ??
              '';
          final name = item['account_name']?.toString() ??
              item['name']?.toString() ??
              '';
          final nameAr = item['account_name_ar']?.toString() ?? name;

          double amount = _getDouble(item['balance']);
          if (amount == 0.0) amount = _getDouble(item['amount']);

          return IncomeStatementItemModel(
            id: item['account_id']?.toString() ?? '',
            code: code,
            name: name,
            nameAr: nameAr,
            type: type,
            amount: amount.abs(),
            isDebitNormal: isDebitNormal,
          );
        })
        .where((item) => item.amount > 0)
        .toList();
  }

  (
    List<IncomeStatementItemModel>,
    List<IncomeStatementItemModel>,
    List<IncomeStatementItemModel>
  ) _separateTaxes({
    required List<IncomeStatementItemModel> revenueItems,
    required List<IncomeStatementItemModel> expenseItems,
  }) {
    const taxKeywords = ['ضريبة', 'ضرائب', 'tax', 'vat', 'zakat', 'زكاة'];

    final taxes = <IncomeStatementItemModel>[];
    final expenses = <IncomeStatementItemModel>[];

    for (var item in expenseItems) {
      final nameLower = item.nameAr.toLowerCase();
      final isTax = taxKeywords.any((keyword) => nameLower.contains(keyword));

      if (isTax) {
        taxes.add(item);
      } else {
        expenses.add(item);
      }
    }

    return (revenueItems, expenses, taxes);
  }

  Future<void> _selectPeriod() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PeriodSelectionScreen(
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
      _loadIncomeStatement();
    }
  }

  Future<Uint8List> _generatePdf() async {
    final sp = Provider.of<SettingsProvider>(context, listen: false);
    final authService = Provider.of<AuthService>(context, listen: false);

    _pdfGenerator.initContext(
      userId: authService.currentUser?.id,
      companyId: await authService.getCurrentCompanyId(),
      branchId: authService.currentBranchId,
    );

    final statement = IncomeStatement(
      revenues: _revenues
          .map((r) => IncomeStatementItem(
              accountCode: r.code,
              accountName: r.name,
              accountNameAr: r.nameAr,
              type: r.type,
              amount: r.amount))
          .toList(),
      expenses: _expenses
          .map((e) => IncomeStatementItem(
              accountCode: e.code,
              accountName: e.name,
              accountNameAr: e.nameAr,
              type: e.type,
              amount: e.amount))
          .toList(),
      totalRevenues: _totalRevenues,
      totalExpenses: _totalExpenses,
      netIncome: _netIncome,
      startDate: _startDate,
      endDate: _endDate,
      taxes: _taxes
          .map((t) => IncomeStatementItem(
              accountCode: t.code,
              accountName: t.name,
              accountNameAr: t.nameAr,
              type: 'tax',
              amount: t.amount))
          .toList(),
      totalTaxes: _totalTaxes,
      netIncomeBeforeTax: _netIncomeBeforeTax,
      netIncomeAfterTax: _netIncome,
    );

    return await _pdfGenerator.generateIncomeStatement(
      statement: statement,
      settingsProvider: sp,
    );
  }

  Future<void> _showPrintPreview() async {
    if (_revenues.isEmpty && _expenses.isEmpty) return;

    setState(() => _isPrinting = true);
    try {
      _pdfBytes ??= await _generatePdf();
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (context) => _PrintPreviewScreen(
          pdfBytes: _pdfBytes!,
          fileName:
              '${'income_statement'.tr()}_${_formatFileName(_startDate)}_${_formatFileName(_endDate)}.pdf',
          onPrint: () async {
            final freshPdf = await _generatePdf();
            await Printing.layoutPdf(onLayout: (format) async => freshPdf);
          },
          onShare: () async {
            final freshPdf = await _generatePdf();
            await Printing.sharePdf(
                bytes: freshPdf,
                filename:
                    '${'income_statement'.tr()}_${_formatFileName(_startDate)}.pdf');
          },
        ),
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'print_error'.tr()}: $e'),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _printDirectly() async {
    if (_revenues.isEmpty && _expenses.isEmpty) return;
    setState(() => _isPrinting = true);
    try {
      final pdfBytes = await _generatePdf();
      if (!mounted) return;
      await Printing.layoutPdf(onLayout: (format) async => pdfBytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'print_error'.tr()}: $e'),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _sharePdf() async {
    if (_revenues.isEmpty && _expenses.isEmpty) return;
    setState(() => _isPrinting = true);
    try {
      final pdfBytes = await _generatePdf();
      if (!mounted) return;
      await Printing.sharePdf(
          bytes: pdfBytes,
          filename:
              '${'income_statement'.tr()}_${_formatFileName(_startDate)}.pdf');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'print_error'.tr()}: $e'),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDesktop = MediaQuery.of(context).size.width > 600;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('income_statement'.tr()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          const CurrencySelector(),
          const CurrencyDisplayBadge(),
          IconButton(
            icon: const Icon(Icons.calendar_today, color: Colors.white),
            onPressed: _selectPeriod,
            tooltip: 'select_period'.tr(),
          ),
          if (_revenues.isNotEmpty || _expenses.isNotEmpty)
            PopupMenuButton<String>(
              icon: _isPrinting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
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
                        contentPadding: EdgeInsets.zero)),
                PopupMenuItem(
                    value: 'direct_print',
                    child: ListTile(
                        leading: const Icon(Icons.print),
                        title: Text('direct_print'.tr()),
                        contentPadding: EdgeInsets.zero)),
                PopupMenuItem(
                    value: 'share',
                    child: ListTile(
                        leading: const Icon(Icons.share),
                        title: Text('share_pdf'.tr()),
                        contentPadding: EdgeInsets.zero)),
              ],
            ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadIncomeStatement,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: Column(
        children: [
          // ✅ شريط الفلاتر المدمج - مع تأجيل (addPostFrameCallback) لحل مشكلة Build Phase
          FilterBarWidget(
            isolateFilters: true,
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
                  _loadIncomeStatement();
                }
              });
            },
            onBranchChanged: (branch) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() => _branchId = branch?.id);
                  _loadIncomeStatement();
                }
              });
            },
            onCashBoxChanged: (cashBox) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() => _cashBoxId = cashBox?.id);
                  _loadIncomeStatement();
                }
              });
            },
            onCostCenterChanged: (center) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() => _costCenterId = center?.id);
                  _loadIncomeStatement();
                }
              });
            },
          ),
          
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: pc))
                : _error != null
                    ? _buildErrorWidget(pc)
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch, 
                          children: [
                            _buildTitleHeader(isDark, pc),
                            const SizedBox(height: 24),
                            _buildCategoryCard(
                              title: 'revenues'.tr(),
                              items: _revenues,
                              total: _totalRevenues,
                              icon: Icons.trending_up,
                              color: Colors.green,
                              isDesktop: isDesktop,
                              settings: settings,
                              isDark: isDark,
                            ),
                            const SizedBox(height: 16),
                            _buildCategoryCard(
                              title: 'expenses'.tr(),
                              items: _expenses,
                              total: _totalExpenses,
                              icon: Icons.trending_down,
                              color: Colors.red,
                              isDesktop: isDesktop,
                              settings: settings,
                              isDark: isDark,
                            ),
                            if (_taxes.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              _buildCategoryCard(
                                title: 'taxes'.tr(),
                                items: _taxes,
                                total: _totalTaxes,
                                icon: Icons.receipt_long,
                                color: Colors.orange,
                                isDesktop: isDesktop,
                                settings: settings,
                                isDark: isDark,
                                initiallyExpanded: false,
                              ),
                            ],
                            const SizedBox(height: 24),
                            _buildNetIncomeCard(settings, isDark),
                            const SizedBox(height: 16),
                            _buildSummaryCards(settings, isDark),
                            const SizedBox(height: 32),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 🧩 واجهات مساعدة
  // ============================================================

  Widget _buildErrorWidget(Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(_error!,
                style: const TextStyle(color: Colors.red),
                textAlign: TextAlign.center),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadIncomeStatement,
              icon: const Icon(Icons.refresh),
              label: Text('retry'.tr()),
              style: ElevatedButton.styleFrom(
                  backgroundColor: pc, foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTitleHeader(bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  pc.withValues(alpha: 0.9),
                  ThemeHelper.secondaryColor.withValues(alpha: 0.9)
                ]
              : [pc, ThemeHelper.secondaryColor],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: pc.withValues(alpha: isDark ? 0.3 : 0.2),
              blurRadius: 10,
              offset: const Offset(0, 5))
        ],
      ),
      child: Column(children: [
        Text('income_statement'.tr(),
            style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.white)),
        const SizedBox(height: 8),
        Text(
            '${'period_from'.tr()}: ${_formatDate(_startDate)} ${'to'.tr()} ${_formatDate(_endDate)}',
            style: const TextStyle(color: Colors.white70),
            textAlign: TextAlign.center),
      ]),
    );
  }

  Widget _buildCategoryCard({
    required String title,
    required List<IncomeStatementItemModel> items,
    required double total,
    required IconData icon,
    required Color color,
    required bool isDesktop,
    required SettingsProvider settings,
    required bool isDark,
    bool initiallyExpanded = true,
  }) {
    return Card(
      elevation: isDark ? 3 : 4,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        childrenPadding: EdgeInsets.zero,
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: color.withValues(alpha: isDark ? 0.3 : 0.1),
                borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Text(title,
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface)),
          const Spacer(),
          Text(settings.formatMoney(total),
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold, color: color)),
        ]),
        children: [
          Divider(color: Theme.of(context).colorScheme.outlineVariant),
          if (items.isEmpty)
            Padding(
                padding: const EdgeInsets.all(16),
                child: Text('no_data'.tr(),
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant)))
          else if (isDesktop)
            _buildDesktopTable(items, color, settings, isDark)
          else
            _buildMobileList(items, color, settings, isDark),
        ],
      ),
    );
  }

  Widget _buildDesktopTable(List<IncomeStatementItemModel> items, Color color,
      SettingsProvider settings, bool isDark) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 20,
        headingRowColor: WidgetStateProperty.all(
            Theme.of(context).colorScheme.surfaceContainerHighest),
        headingTextStyle: TextStyle(
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.onSurface),
        dataTextStyle:
            TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        columns: [
          DataColumn(label: Text('account_code'.tr())),
          DataColumn(label: Text('account_name'.tr())),
          DataColumn(label: Text('amount'.tr()), numeric: true),
        ],
        rows: items.map((item) {
          return DataRow(cells: [
            DataCell(Text(item.code)),
            DataCell(Text(item.nameAr)),
            DataCell(Text(settings.formatMoney(item.amount),
                style: TextStyle(color: color, fontWeight: FontWeight.w500))),
          ]);
        }).toList(),
      ),
    );
  }

  Widget _buildMobileList(List<IncomeStatementItemModel> items, Color color,
      SettingsProvider settings, bool isDark) {
    return ListView.builder(
      shrinkWrap: true, // ✅ لحماية القائمة من الاختفاء
      physics: const NeverScrollableScrollPhysics(), // ✅ منع التمرير الداخلي
      itemCount: items.length,
      itemBuilder: (_, index) {
        final item = items[index];
        return ListTile(
          leading: Container(
              width: 4,
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(2))),
          title: Text(item.nameAr,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          subtitle: Text(item.code,
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          trailing: Text(settings.formatMoney(item.amount),
              style: TextStyle(color: color, fontWeight: FontWeight.w500)),
        );
      },
    );
  }

  Widget _buildNetIncomeCard(SettingsProvider settings, bool isDark) {
    final isPositive = _netIncome >= 0;
    final gradientColor = isPositive ? Colors.green : Colors.red;
    return Card(
      elevation: isDark ? 3 : 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
              colors: [gradientColor.shade700, gradientColor.shade500]),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(children: [
          Text(
              isPositive
                  ? 'net_profit_after_tax'.tr()
                  : 'net_loss_after_tax'.tr(),
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white70)),
          const SizedBox(height: 8),
          Text(settings.formatMoney(_netIncome.abs()),
              style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.white)),
          if (_taxes.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
                '${'before_tax'.tr()}: ${settings.formatMoney(_netIncomeBeforeTax)}',
                style: TextStyle(
                    fontSize: 14, color: Colors.white.withValues(alpha: 0.7))),
          ],
          const SizedBox(height: 8),
          Text(
              '${'period_from'.tr()}: ${_formatDate(_startDate)} ${'to'.tr()} ${_formatDate(_endDate)}',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.8))),
        ]),
      ),
    );
  }

  Widget _buildSummaryCards(SettingsProvider settings, bool isDark) {
    final profitMargin =
        _totalRevenues > 0 ? (_netIncome / _totalRevenues) * 100 : 0.0;
    return Column(children: [
      if (_taxes.isNotEmpty) ...[
        _buildTaxSummaryCard(settings, isDark),
        const SizedBox(height: 16),
      ],
      _buildProfitMarginCard(settings, isDark, profitMargin),
      const SizedBox(height: 16),
      _buildBottomSummary(settings, isDark),
    ]);
  }

  Widget _buildTaxSummaryCard(SettingsProvider settings, bool isDark) {
    return Card(
      elevation: isDark ? 3 : 4,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.receipt_long,
                  color: Colors.orange, size: 20),
            ),
            const SizedBox(width: 8),
            Text('tax_summary'.tr(),
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface)),
          ]),
          const SizedBox(height: 12),
          _buildSummaryRow(
              label: 'net_income_before_tax'.tr(),
              value: settings.formatMoney(_netIncomeBeforeTax),
              isDark: isDark),
          _buildSummaryRow(
              label: 'total_taxes'.tr(),
              value: settings.formatMoney(_totalTaxes),
              isDark: isDark,
              valueColor: Colors.orange),
          Divider(color: Theme.of(context).colorScheme.outlineVariant),
          _buildSummaryRow(
              label: 'net_income_after_tax'.tr(),
              value: settings.formatMoney(_netIncome),
              isDark: isDark,
              isBold: true,
              valueColor: _netIncome >= 0 ? Colors.green : Colors.red),
          if (_netIncomeBeforeTax > 0) ...[
            const SizedBox(height: 8),
            Text(
                '${'effective_tax_rate'.tr()}: ${(_totalTaxes / _netIncomeBeforeTax * 100).toStringAsFixed(2)}%',
                style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic)),
          ],
        ]),
      ),
    );
  }

  Widget _buildProfitMarginCard(
      SettingsProvider settings, bool isDark, double profitMargin) {
    return Card(
      elevation: isDark ? 3 : 4,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('profit_margin'.tr(),
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface)),
          const SizedBox(height: 12),
          _buildSummaryRow(
              label: 'revenues'.tr(),
              value: settings.formatMoney(_totalRevenues),
              isDark: isDark),
          const SizedBox(height: 8),
          _buildSummaryRow(
              label: 'net_profit'.tr(),
              value: settings.formatMoney(_netIncome),
              isDark: isDark,
              valueColor: _netIncome >= 0 ? Colors.green : Colors.red),
          Divider(color: Theme.of(context).colorScheme.outlineVariant),
          _buildSummaryRow(
              label: 'profit_margin_percentage'.tr(),
              value: '${profitMargin.toStringAsFixed(2)}%',
              isDark: isDark,
              isBold: true,
              valueColor: profitMargin >= 0 ? Colors.green : Colors.red),
        ]),
      ),
    );
  }

  Widget _buildBottomSummary(SettingsProvider settings, bool isDark) {
    final isPositive = _netIncome >= 0;
    return Card(
      elevation: isDark ? 3 : 4,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _buildMiniSummary(
              label: 'revenues'.tr(),
              value: settings.formatMoney(_totalRevenues),
              icon: Icons.arrow_upward,
              color: Colors.green),
          Container(
              width: 1,
              height: 40,
              color: Theme.of(context).colorScheme.outlineVariant),
          _buildMiniSummary(
              label: 'expenses'.tr(),
              value: settings.formatMoney(_totalExpenses),
              icon: Icons.arrow_downward,
              color: Colors.red),
          if (_taxes.isNotEmpty) ...[
            Container(
                width: 1,
                height: 40,
                color: isDark ? Colors.grey[700] : Colors.grey.shade300),
            _buildMiniSummary(
                label: 'taxes'.tr(),
                value: settings.formatMoney(_totalTaxes),
                icon: Icons.receipt,
                color: Colors.orange),
          ],
          Container(
              width: 1,
              height: 40,
              color: isDark ? Colors.grey[700] : Colors.grey.shade300),
          _buildMiniSummary(
              label: 'net'.tr(),
              value:
                  '${isPositive ? '' : '-'}${settings.formatMoney(_netIncome.abs())}',
              icon: isPositive ? Icons.trending_up : Icons.trending_down,
              color: isPositive ? Colors.green : Colors.red),
        ]),
      ),
    );
  }

  Widget _buildMiniSummary(
      {required String label,
      required String value,
      required IconData icon,
      required Color color}) {
    return Column(children: [
      Icon(icon, color: color, size: 20),
      const SizedBox(height: 4),
      Text(label, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 2),
      Text(value,
          style: TextStyle(
              fontSize: 14, fontWeight: FontWeight.bold, color: color)),
    ]);
  }

  Widget _buildSummaryRow(
      {required String label,
      required String value,
      required bool isDark,
      bool isBold = false,
      Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label,
            style: TextStyle(
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        Text(value,
            style: TextStyle(
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                color: valueColor ?? (Theme.of(context).colorScheme.onSurface))),
      ]),
    );
  }
}

class IncomeStatementItemModel {
  final String id;
  final String code;
  final String name;
  final String nameAr;
  final String type;
  final double amount;
  final bool isDebitNormal;

  IncomeStatementItemModel({
    required this.id,
    required this.code,
    required this.name,
    required this.nameAr,
    required this.type,
    required this.amount,
    this.isDebitNormal = false,
  });
}

class _PrintPreviewScreen extends StatelessWidget {
  final Uint8List pdfBytes;
  final String fileName;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  const _PrintPreviewScreen(
      {required this.pdfBytes,
      required this.fileName,
      required this.onPrint,
      required this.onShare});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      appBar: AppBar(
        title: Text('print_preview'.tr()),
        backgroundColor: pc,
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
        ],
      ),
      body: PdfPreview(
        build: (format) => pdfBytes,
        pdfFileName: fileName,
        canChangeOrientation: true,
        canChangePageFormat: true,
        canDebug: false,
        scrollViewDecoration:
            BoxDecoration(color: isDark ? Colors.grey[900] : Colors.grey[300]),
      ),
    );
  }
}