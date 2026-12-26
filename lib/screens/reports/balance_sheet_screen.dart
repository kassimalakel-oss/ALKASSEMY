// lib/screens/reports/balance_sheet_screen.dart
// ============================================================
// 📊 شاشة الميزانية العمومية - النسخة المحدثة باستخدام شريط الفلاتر المدمج
// ============================================================

import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:printing/printing.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/filter_provider.dart';
import '../../services/auth_service.dart';
import '../../services/reports_service.dart';
import '../../services/period_service.dart';
import '../../models/fiscal_period_model.dart';
import '../../services/cash_box_service.dart';
import '../../services/branch_service.dart';
import '../../services/cost_center_service.dart';
import '../../models/cash_box_model.dart';
import '../../models/branch_model.dart';
import '../../models/cost_center_model.dart';
import '../../services/pdf/balance_sheet_pdf_generator.dart';
import '../../models/financial_report_model.dart';
import '../../utils/theme_helper.dart';
// ❌ تم حذف استيراد CurrencySelector
// ✅ استيراد شريط الفلاتر المدمج الجديد
import '../../widgets/filters/filter_bar_widget.dart';
import 'period_selection_screen.dart';
// ❌ تم حذف استيراد CurrencyDisplayBadge

// ✅ Extension لقراءة الثيم من Context بسهولة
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
}

class BalanceSheetScreen extends StatefulWidget {
  const BalanceSheetScreen({super.key});

  @override
  State<BalanceSheetScreen> createState() => _BalanceSheetScreenState();
}

class _BalanceSheetScreenState extends State<BalanceSheetScreen>
    with WidgetsBindingObserver {
  // ✅ البيانات
  BalanceSheet? _balanceSheet;

  bool _isLoading = true;
  bool _isPrinting = false;
  String? _error;

  DateTime _asOfDate = DateTime.now();
  String? _companyId;
  String? _periodId;
  String? _cashBoxId;
  String? _branchId;
  String? _costCenterId;
  Uint8List? _pdfBytes;

  // ✅ الفلاتر المتاحة
  List<FiscalPeriodModel> _periods = [];
  List<CashBoxModel> _cashBoxes = [];
  List<BranchModel> _branches = [];
  List<CostCenterModel> _costCenters = [];

  late final ReportsService _reportsService;
  final BalanceSheetPdfGenerator _pdfGenerator = BalanceSheetPdfGenerator();

  // ✅ خصائص الفلاتر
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
      _loadBalanceSheet();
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

  SettingsProvider get _settings =>
      Provider.of<SettingsProvider>(context, listen: false);

  // ✅ تحميل الفلاتر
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

  String _formatFileName(DateTime date) {
    return '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // ✅ دالة مساعدة لاستخراج القيم double بأمان
  // ============================================================
  double _getDouble(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0.0;
  }

  // ============================================================
  // ✅ تحميل الميزانية العمومية
  // ============================================================
  Future<void> _loadBalanceSheet() async {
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
          _asOfDate = currentPeriod.endDate;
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

      final result = await _reportsService.getBalanceSheet(
        companyId: _companyId!,
        asOfDate: _asOfDate,
        periodId: finalPeriodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );

      if (!result['success']) {
        setState(() {
          _error = result['error'] ?? 'lbl_خطأ_جلب_الميزانية_العمومية'.tr();
          _isLoading = false;
        });
        return;
      }

      final balanceSheet = _convertToBalanceSheet(result);

      if (mounted) {
        setState(() {
          _balanceSheet = balanceSheet;
          _periodId = finalPeriodId;
          _cashBoxId = cashBoxId;
          _branchId = branchId;
          _costCenterId = costCenterId;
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

  // ============================================================
  // 🔄 تحويل نتيجة ReportsService إلى BalanceSheet
  // ============================================================
  BalanceSheet _convertToBalanceSheet(Map<String, dynamic> result) {
    final assets = result['assets'] as List? ?? [];
    final liabilities = result['liabilities'] as List? ?? [];
    final equity = result['equity'] as List? ?? [];

    final totalAssets = _getDouble(result, 'totalAssets');
    final totalLiabilities = _getDouble(result, 'totalLiabilities');
    final totalEquity = _getDouble(result, 'totalEquity');

    final currentAssets = <FinancialReportRaw>[];
    final fixedAssets = <BalanceSheetItem>[];

    for (var item in assets) {
      final code =
          item['account_code']?.toString() ?? item['code']?.toString() ?? '';

      double amount = _getDouble(item, 'balance');
      if (amount == 0.0) amount = _getDouble(item, 'amount');

      final nameAr = item['account_name_ar']?.toString() ??
          item['account_name']?.toString() ??
          item['name_ar']?.toString() ??
          item['name']?.toString() ??
          'tr_local_fbfdf0'.tr();

      if (amount == 0.0) continue;

      if (code.startsWith('11') || code.startsWith('12')) {
        currentAssets.add(FinancialReportRaw(
          companyId: _companyId!,
          companyName: '',
          companyCurrency: _settings.currencyCode,
          accountId:
              item['account_id']?.toString() ?? item['id']?.toString() ?? '',
          accountCode: code,
          accountName: nameAr,
          accountType: 'asset',
          balanceDate: _asOfDate.toIso8601String().split('T').first,
          openingDebit: 0,
          openingCredit: 0,
          periodDebit: 0,
          periodCredit: 0,
          closingDebit: amount,
          closingCredit: 0,
          netClosingBalance: amount,
        ));
      } else {
        fixedAssets.add(BalanceSheetItem(
          accountCode: code,
          accountName: nameAr,
          accountNameAr: nameAr,
          category: 'fixed',
          amount: amount,
          currency: _settings.currencyCode,
          currencySymbol: _settings.currencySymbol,
        ));
      }
    }

    final currentLiabilities = <FinancialReportRaw>[];
    final longTermLiabilities = <BalanceSheetItem>[];

    for (var item in liabilities) {
      final code =
          item['account_code']?.toString() ?? item['code']?.toString() ?? '';

      double amount = _getDouble(item, 'balance');
      if (amount == 0.0) amount = _getDouble(item, 'amount');

      final nameAr = item['account_name_ar']?.toString() ??
          item['account_name']?.toString() ??
          item['name_ar']?.toString() ??
          item['name']?.toString() ??
          'tr_local_fbfdf0'.tr();

      if (amount == 0.0) continue;

      if (code.startsWith('21')) {
        currentLiabilities.add(FinancialReportRaw(
          companyId: _companyId!,
          companyName: '',
          companyCurrency: _settings.currencyCode,
          accountId:
              item['account_id']?.toString() ?? item['id']?.toString() ?? '',
          accountCode: code,
          accountName: nameAr,
          accountType: 'liability',
          balanceDate: _asOfDate.toIso8601String().split('T').first,
          openingDebit: 0,
          openingCredit: 0,
          periodDebit: 0,
          periodCredit: 0,
          closingDebit: 0,
          closingCredit: amount,
          netClosingBalance: -amount,
        ));
      } else {
        longTermLiabilities.add(BalanceSheetItem(
          accountCode: code,
          accountName: nameAr,
          accountNameAr: nameAr,
          category: 'long_term',
          amount: amount,
          currency: _settings.currencyCode,
          currencySymbol: _settings.currencySymbol,
        ));
      }
    }

    final equityItems = <FinancialReportRaw>[];
    for (var item in equity) {
      final code =
          item['account_code']?.toString() ?? item['code']?.toString() ?? '';

      double amount = _getDouble(item, 'balance');
      if (amount == 0.0) amount = _getDouble(item, 'amount');

      final nameAr = item['account_name_ar']?.toString() ??
          item['account_name']?.toString() ??
          item['name_ar']?.toString() ??
          item['name']?.toString() ??
          'tr_local_fbfdf0'.tr();

      if (amount == 0.0) continue;

      equityItems.add(FinancialReportRaw(
        companyId: _companyId!,
        companyName: '',
        companyCurrency: _settings.currencyCode,
        accountId:
            item['account_id']?.toString() ?? item['id']?.toString() ?? '',
        accountCode: code,
        accountName: nameAr,
        accountType: 'equity',
        balanceDate: _asOfDate.toIso8601String().split('T').first,
        openingDebit: 0,
        openingCredit: 0,
        periodDebit: 0,
        periodCredit: 0,
        closingDebit: 0,
        closingCredit: amount,
        netClosingBalance: amount,
      ));
    }

    return BalanceSheet(
      currentAssets: currentAssets,
      fixedAssets: fixedAssets,
      currentLiabilities: currentLiabilities,
      longTermLiabilities: longTermLiabilities,
      equity: equityItems,
      totalAssets: totalAssets,
      totalLiabilities: totalLiabilities,
      totalEquity: totalEquity,
      asOfDate: _asOfDate,
      periodId: _periodId,
      periodName: '',
      companyCurrency: _settings.currencyCode,
      baseCurrency: _settings.currencyCode,
    );
  }

  // ============================================================
  // 📅 اختيار التاريخ/الفترة
  // ============================================================
  Future<void> _selectPeriod() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PeriodSelectionScreen(
          initialStartDate: _asOfDate,
          initialEndDate: _asOfDate,
        ),
      ),
    );

    if (result != null && result is Map<String, dynamic>) {
      setState(() {
        _asOfDate = result['endDate'] ?? _asOfDate;
        _periodId = result['periodId'];
      });
      _loadBalanceSheet();
    }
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

  // ============================================================
  // 📄 توليد PDF
  // ============================================================
  Future<Uint8List> _generatePdf() async {
    final sp = _settings;
    final authService = Provider.of<AuthService>(context, listen: false);

    _pdfGenerator.initContext(
      userId: authService.currentUser?.id,
      companyId: await authService.getCurrentCompanyId(),
      branchId: authService.currentBranchId,
    );

    return await _pdfGenerator.generateBalanceSheet(
      balanceSheet: _balanceSheet!,
      asOfDate: _asOfDate,
      settingsProvider: sp,
    );
  }

  // ============================================================
  // 🖨️ دوال الطباعة
  // ============================================================
  Future<void> _showPrintPreview() async {
    if (_balanceSheet == null) return;
    setState(() => _isPrinting = true);
    try {
      _pdfBytes ??= await _generatePdf();
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => _PrintPreviewScreen(
            pdfBytes: _pdfBytes!,
            fileName:
                '${'balance_sheet'.tr()}_${_formatFileName(_asOfDate)}.pdf',
            onPrint: () async {
              final freshPdf = await _generatePdf();
              await Printing.layoutPdf(onLayout: (format) async => freshPdf);
            },
            onShare: () async {
              final freshPdf = await _generatePdf();
              await Printing.sharePdf(
                bytes: freshPdf,
                filename:
                    '${'balance_sheet'.tr()}_${_formatFileName(_asOfDate)}.pdf',
              );
            },
          ),
        ),
      );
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
    if (_balanceSheet == null) return;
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
    if (_balanceSheet == null) return;
    setState(() => _isPrinting = true);
    try {
      final pdfBytes = await _generatePdf();
      if (!mounted) return;
      await Printing.sharePdf(
        bytes: pdfBytes,
        filename: '${'balance_sheet'.tr()}_${_formatFileName(_asOfDate)}.pdf',
      );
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

  // ============================================================
  // 🏗️ واجهة المستخدم
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDesktop = MediaQuery.of(context).size.width > 800;
    final isDark = context.isDark;
    final pc = context.primaryColor;

    return Scaffold(
      backgroundColor: context.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('balance_sheet'.tr()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          // ❌ تم حذف CurrencySelector
          // ❌ تم حذف CurrencyDisplayBadge
          // ✅ زر اختيار الفترة
          IconButton(
            icon: const Icon(Icons.calendar_today, color: Colors.white),
            onPressed: _selectPeriod,
            tooltip: 'select_period'.tr(),
          ),
          // ✅ زر الطباعة (يظهر فقط عند وجود بيانات)
          if (_balanceSheet != null)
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
          // ✅ زر التحديث
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadBalanceSheet,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: Column(
        children: [
          // ✅ شريط الفلاتر المدمج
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
                    if (period != null) _asOfDate = period.endDate;
                  });
                  _loadBalanceSheet();
                }
              });
            },
            onBranchChanged: (branch) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() => _branchId = branch?.id);
                  _loadBalanceSheet();
                }
              });
            },
            onCashBoxChanged: (cashBox) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() => _cashBoxId = cashBox?.id);
                  _loadBalanceSheet();
                }
              });
            },
            onCostCenterChanged: (center) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() => _costCenterId = center?.id);
                  _loadBalanceSheet();
                }
              });
            },
          ),

          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: pc))
                : _error != null
                    ? _buildErrorWidget(pc)
                    : _balanceSheet == null
                        ? _buildEmptyWidget(isDark)
                        : SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                // ❌ تم حذف _buildCurrencyHeader
                                _buildHeader(isDark),
                                const SizedBox(height: 16),
                                isDesktop
                                    ? _buildDesktopLayout(settings, isDark)
                                    : _buildMobileLayout(settings, isDark),
                                _buildFooter(settings, isDark),
                              ],
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 🧩 الواجهات المساعدة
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
              onPressed: _loadBalanceSheet,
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

  Widget _buildEmptyWidget(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.account_balance,
                size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
            const SizedBox(height: 16),
            Text('no_data'.tr(),
                style: TextStyle(
                    fontSize: 18,
                    color: isDark ? Colors.white70 : Colors.black54)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: isDark ? Colors.grey[900] : Colors.grey.shade100,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.calendar_today,
              size: 16, color: isDark ? Colors.grey[400] : Colors.grey),
          const SizedBox(width: 8),
          Text('${'as_of_date'.tr()}: ${_formatDate(_asOfDate)}',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : Colors.black87)),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout(SettingsProvider settings, bool isDark) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: _buildAssetsCard(settings, isDark)),
      const SizedBox(width: 16),
      Expanded(child: _buildLiabilitiesCard(settings, isDark)),
    ]);
  }

  Widget _buildMobileLayout(SettingsProvider settings, bool isDark) {
    return Column(children: [
      _buildAssetsCard(settings, isDark),
      const SizedBox(height: 16),
      _buildLiabilitiesCard(settings, isDark),
    ]);
  }

  Widget _buildAssetsCard(SettingsProvider settings, bool isDark) {
    final bs = _balanceSheet!;
    final totalCA = _sumRaw(bs.currentAssets);
    final totalFA = _sumItem(bs.fixedAssets);
    final totalAssets = totalCA + totalFA;

    return Card(
      elevation: isDark ? 3 : 4,
      color: context.cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(8)),
              child: Icon(Icons.account_balance_wallet,
                  color: Colors.green.shade700, size: 24),
            ),
            const SizedBox(width: 8),
            Text('assets'.tr(),
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.green[300] : Colors.green.shade700)),
          ]),
          Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
          const SizedBox(height: 8),
          _buildSectionTitle('current_assets'.tr(), isDark),
          if (bs.currentAssets.isEmpty)
            _buildEmptyItem(isDark)
          else
            ...bs.currentAssets
                .map((item) => _buildRawRow(item, settings, isDark)),
          _buildTotalRow(
              'total_current_assets'.tr(), totalCA, settings, isDark),
          const SizedBox(height: 16),
          _buildSectionTitle('fixed_assets'.tr(), isDark),
          if (bs.fixedAssets.isEmpty)
            _buildEmptyItem(isDark)
          else
            ...bs.fixedAssets
                .map((item) => _buildItemRow(item, settings, isDark)),
          _buildTotalRow('total_fixed_assets'.tr(), totalFA, settings, isDark),
          Divider(
              thickness: 1,
              color: isDark ? Colors.grey[600] : Colors.grey[400]),
          _buildTotalRow('total_assets'.tr(), totalAssets, settings, isDark,
              isBold: true,
              color: isDark ? Colors.green[300] : Colors.green.shade700),
        ]),
      ),
    );
  }

  Widget _buildLiabilitiesCard(SettingsProvider settings, bool isDark) {
    final bs = _balanceSheet!;
    final totalCL = _sumRaw(bs.currentLiabilities);
    final totalLTL = _sumItem(bs.longTermLiabilities);
    final totalLiabilities = totalCL + totalLTL;
    final totalEquity = _sumRaw(bs.equity);
    final totalLE = totalLiabilities + totalEquity;

    return Card(
      elevation: isDark ? 3 : 4,
      color: context.cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(8)),
              child: Icon(Icons.account_balance,
                  color: Colors.red.shade700, size: 24),
            ),
            const SizedBox(width: 8),
            Text('liabilities_equity'.tr(),
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.red[300] : Colors.red.shade700)),
          ]),
          Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
          const SizedBox(height: 8),
          _buildSectionTitle('current_liabilities'.tr(), isDark),
          if (bs.currentLiabilities.isEmpty)
            _buildEmptyItem(isDark)
          else
            ...bs.currentLiabilities
                .map((item) => _buildRawRow(item, settings, isDark)),
          _buildTotalRow(
              'total_current_liabilities'.tr(), totalCL, settings, isDark),
          const SizedBox(height: 16),
          _buildSectionTitle('long_term_liabilities'.tr(), isDark),
          if (bs.longTermLiabilities.isEmpty)
            _buildEmptyItem(isDark)
          else
            ...bs.longTermLiabilities
                .map((item) => _buildItemRow(item, settings, isDark)),
          _buildTotalRow(
              'total_long_term_liabilities'.tr(), totalLTL, settings, isDark),
          Divider(color: isDark ? Colors.grey[600] : Colors.grey[400]),
          _buildTotalRow(
              'total_liabilities'.tr(), totalLiabilities, settings, isDark,
              color: isDark ? Colors.red[300] : Colors.red.shade700),
          const SizedBox(height: 16),
          _buildSectionTitle('equity'.tr(), isDark),
          if (bs.equity.isEmpty)
            _buildEmptyItem(isDark)
          else
            ...bs.equity.map((item) => _buildRawRow(item, settings, isDark)),
          _buildTotalRow('total_equity'.tr(), totalEquity, settings, isDark),
          Divider(
              thickness: 1,
              color: isDark ? Colors.grey[600] : Colors.grey[400]),
          _buildTotalRow(
              'total_liabilities_equity'.tr(), totalLE, settings, isDark,
              isBold: true,
              color: isDark ? Colors.blue[300] : Colors.blue.shade700),
        ]),
      ),
    );
  }

  double _sumRaw(List<FinancialReportRaw> items) {
    return items.fold(0.0, (sum, item) => sum + item.netClosingBalance.abs());
  }

  double _sumItem(List<BalanceSheetItem> items) {
    return items.fold(0.0, (sum, item) => sum + item.amount.abs());
  }

  Widget _buildSectionTitle(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(title,
          style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.grey[400] : Colors.grey[600])),
    );
  }

  Widget _buildEmptyItem(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      child: Text('000'.tr(),
          style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.grey[600] : Colors.grey[400])),
    );
  }

  Widget _buildItemRow(
      BalanceSheetItem item, SettingsProvider settings, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Expanded(
            child: Text(item.accountNameAr,
                style: TextStyle(fontSize: 14, color: context.textSecondary))),
        Text(settings.formatMoney(item.amount.abs()),
            style: TextStyle(fontSize: 14, color: context.textPrimary)),
      ]),
    );
  }

  Widget _buildRawRow(
      FinancialReportRaw item, SettingsProvider settings, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Expanded(
            child: Text(item.accountName,
                style: TextStyle(fontSize: 14, color: context.textSecondary))),
        Text(settings.formatMoney(item.netClosingBalance.abs()),
            style: TextStyle(fontSize: 14, color: context.textPrimary)),
      ]),
    );
  }

  Widget _buildTotalRow(
      String label, double amount, SettingsProvider settings, bool isDark,
      {bool isBold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: isBold ? 16 : 14,
                    fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
                    color: color ?? context.textPrimary))),
        Text(settings.formatMoney(amount.abs()),
            style: TextStyle(
                fontSize: isBold ? 16 : 14,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
                color: color ?? context.textPrimary)),
      ]),
    );
  }

  Widget _buildFooter(SettingsProvider settings, bool isDark) {
    final bs = _balanceSheet!;
    final diff = (bs.totalAssets - bs.totalLiabilities - bs.totalEquity).abs();
    final isBalanced = diff <= 0.01;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.grey.shade100,
        border: Border(
            top: BorderSide(
                color: isDark ? Colors.grey[700]! : Colors.grey.shade300)),
      ),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isBalanced
              ? Colors.green.withValues(alpha: isDark ? 0.2 : 0.1)
              : Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: isBalanced
                  ? Colors.green.withValues(alpha: isDark ? 0.4 : 0.3)
                  : Colors.red.withValues(alpha: isDark ? 0.4 : 0.3)),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(isBalanced ? Icons.check_circle : Icons.warning_amber,
              color: isBalanced ? Colors.green : Colors.red, size: 20),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              isBalanced
                  ? 'balance_sheet_balanced'.tr()
                  : '${'balance_sheet_unbalanced'.tr()}: ${settings.formatMoney(diff)}',
              style: TextStyle(
                  color: isBalanced ? Colors.green : Colors.red,
                  fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
          ),
        ]),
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
