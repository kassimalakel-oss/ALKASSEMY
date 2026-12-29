// lib/screens/vouchers/add_payment_voucher_screen.dart

import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';

import '../../providers/permission_provider.dart';
import '../../providers/filter_provider.dart';
import '../../providers/settings_provider.dart';

import '../../services/auth_service.dart';
import '../../services/voucher_service.dart';
import '../../services/party_service.dart';
import '../../services/accounting_service.dart';
import '../../services/branch_service.dart';
import '../../services/cash_box_service.dart';
import '../../services/cost_center_service.dart';
import '../../services/period_service.dart';

// ✅ خدمات الطباعة والتصدير للسندات
import '../../services/pdf/voucher_pdf_generator.dart';
import '../../services/pdf/warehouse_report_exporter.dart';

import '../../models/party_model.dart';
import '../../models/branch_model.dart';
import '../../models/cash_box_model.dart';
import '../../models/cost_center_model.dart';
import '../../models/fiscal_period_model.dart';
import '../../models/currency_model.dart';
import '../../models/payment_voucher_model.dart';

import '../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
import '../dashboard/workspace_navigation_scope.dart';

class AddPaymentVoucherScreen extends StatefulWidget {
  const AddPaymentVoucherScreen({super.key});

  @override
  State<AddPaymentVoucherScreen> createState() =>
      _AddPaymentVoucherScreenState();
}

class _AddPaymentVoucherScreenState extends State<AddPaymentVoucherScreen> {
  // ============================================================
  // Controllers
  // ============================================================

  final _formKey = GlobalKey<FormState>();

  final _amountController = TextEditingController();
  final _referenceController = TextEditingController();
  final _bankNameController = TextEditingController();
  final _notesController = TextEditingController();
  final _partySearchController = TextEditingController();

  DateTime _selectedDate = DateTime.now();

  String _paymentMethod = 'cash';

  String? _selectedBranchId;
  String? _selectedCashBoxId;
  String? _selectedCostCenterId;
  String? _selectedPeriodId;

  List<PartyModel> _parties = [];
  List<BranchModel> _branches = [];
  List<CashBoxModel> _cashBoxes = [];
  List<CostCenterModel> _costCenters = [];
  List<FiscalPeriodModel> _periods = [];

  bool _isLoading = false;
  bool _isSaving = false;
  bool _isLoadingBalance = false;
  bool _initialized = false;

  double _partyBalance = 0;

  PartyModel? _selectedParty;

  // ✅ استخدام SettingsProvider بدلاً من المتغيرات المحلية
  double get _exchangeRate => context.read<SettingsProvider>().exchangeRate;
  String get _selectedCurrency => context.read<SettingsProvider>().currencyCode;
  List<CurrencyModel> get _currencies =>
      context.read<SettingsProvider>().currencies;

  final VoucherService _voucherService = VoucherService();
  final PartyService _partyService = PartyService();
  final AccountingService _accountingService = AccountingService();

  final BranchService _branchService = BranchService();
  final CashBoxService _cashBoxService = CashBoxService();
  final CostCenterService _costCenterService = CostCenterService();
  final PeriodService _periodService = PeriodService();

  // ============================================================
  // ✅ Dynamic Theme Colors (من ThemeHelper)
  // ============================================================

  Color get _themeColor => ThemeHelper.primaryColor;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  Color get _surfaceColor =>
      _isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard;

  Color get _borderColor =>
      _isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

  Color get _primaryTextColor =>
      _isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);

  Color get _secondaryTextColor =>
      _isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

  Color get _inputColor =>
      _isDark ? ThemeHelper.darkBackground : const Color(0xFFF1F5F9);

  // ============================================================
  // Lifecycle
  // ============================================================

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_initialized) {
      _initialized = true;
      _loadData();
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    _bankNameController.dispose();
    _notesController.dispose();
    _partySearchController.dispose();

    super.dispose();
  }

  // ============================================================
  // Helpers
  // ============================================================

  String _formatDateStatic(DateTime date) {
    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // Load Data
  // ============================================================

  Future<void> _loadData() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
      });
    }

    try {
      final authService = Provider.of<AuthService>(context, listen: false);

      final filterProvider = Provider.of<FilterProvider>(
        context,
        listen: false,
      );

      _selectedBranchId =
          authService.currentBranchId ?? filterProvider.selectedBranch?.id;

      _selectedCashBoxId = filterProvider.selectedCashBox?.id;
      _selectedCostCenterId = filterProvider.selectedCostCenter?.id;
      _selectedPeriodId = filterProvider.selectedPeriod?.id;

      final companyId = await authService.getCurrentCompanyId();

      if (companyId != null) {
        // Reference data is independent; load in parallel so offline
        // fallback is bounded by one timeout window rather than five.
        final referenceData = await Future.wait<dynamic>([
          _partyService.getPartiesForPurchases(companyId),
          _branchService.getBranches(companyId),
          _cashBoxService.getActiveCashBoxes(companyId),
          _costCenterService.getActiveCostCenters(companyId),
          _periodService.getOpenPeriods(companyId),
        ]);
        _parties = referenceData[0] as List<PartyModel>;
        _branches = referenceData[1] as List<BranchModel>;
        _cashBoxes = referenceData[2] as List<CashBoxModel>;
        _costCenters = referenceData[3] as List<CostCenterModel>;
        _periods = referenceData[4] as List<FiscalPeriodModel>;

        if (_cashBoxes.isNotEmpty && _selectedCashBoxId == null) {
          final defBox = _cashBoxes.firstWhere(
            (b) => b.isDefault,
            orElse: () => _cashBoxes.first,
          );
          _selectedCashBoxId = defBox.id;
        }

        if (_periods.isNotEmpty && _selectedPeriodId == null) {
          final openP = _periods.firstWhere(
            (p) => p.isOpen,
            orElse: () => _periods.first,
          );
          _selectedPeriodId = openP.id;
        }
      }
    } catch (e) {
      debugPrint('Error loading payment voucher data: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // Party Balance
  // ============================================================

  Future<void> _loadPartyBalance(PartyModel party) async {
    if (!mounted) return;

    setState(() {
      _selectedParty = party;
      _isLoadingBalance = true;
    });

    try {
      const partyTypeStr = 'supplier';
      final balance = await _accountingService.getPartyBalance(
        partyId: party.id!,
        partyType: partyTypeStr,
      ).timeout(const Duration(seconds: 2), onTimeout: () => 0.0);

      if (!mounted) return;

      setState(() {
        _partyBalance = balance;
      });
    } catch (e) {
      debugPrint('Error loading party balance: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingBalance = false;
        });
      }
    }
  }

  // ============================================================
  // Save Voucher
  // ============================================================

  Future<PaymentVoucherModel?> _saveVoucherInternal() async {
    if (!_formKey.currentState!.validate()) {
      return null;
    }

    if (_selectedParty == null) {
      _showSnackBar('tr_local_4ab8dc'.tr(), ThemeHelper.errorColor);
      return null;
    }

    if (_selectedBranchId == null ||
        _selectedPeriodId == null ||
        _selectedCashBoxId == null) {
      _showSnackBar('tr_local_92355a'.tr(), ThemeHelper.errorColor);
      return null;
    }

    final amount = double.tryParse(_amountController.text) ?? 0;

    if (_selectedParty!.isSupplier &&
        _partyBalance > 0 &&
        amount > _partyBalance) {
      _showSnackBar(
        'payment_exceeds_supplier_due'.tr(
          args: [amount.toStringAsFixed(2), _partyBalance.toStringAsFixed(2)],
        ),
        ThemeHelper.errorColor,
      );
      return null;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId == null) {
        throw Exception('tr_local_c316ec'.tr());
      }

      final voucher = await _voucherService.createPaymentVoucher(
        date: _selectedDate,
        branchId: _selectedBranchId ?? '',
        partyId: _selectedParty!.id,
        partyName: _selectedParty!.displayName,
        amount: amount,
        paymentMethod: _paymentMethod,
        referenceNumber: _referenceController.text.trim().isNotEmpty
            ? _referenceController.text.trim()
            : null,
        bankName: _bankNameController.text.trim().isNotEmpty
            ? _bankNameController.text.trim()
            : null,
        notes: _notesController.text.trim().isNotEmpty
            ? _notesController.text.trim()
            : null,
        companyId: companyId,
        userId: authService.currentUser?.id ?? '',
        currency: _selectedCurrency,
        exchangeRate: _exchangeRate,
        periodId: _selectedPeriodId,
        cashBoxId: _selectedCashBoxId,
        costCenterId: _selectedCostCenterId,
      );

      return voucher;
    } catch (e) {
      _showSnackBar(
        '${'error_prefix'.tr()}: ${ThemeHelper.getErrorMessage(e)}',
        ThemeHelper.errorColor,
      );
      return null;
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _saveVoucher() async {
    final voucher = await _saveVoucherInternal();
    if (voucher != null && mounted) {
      _showSnackBar('tr_local_7b463e'.tr(), ThemeHelper.successColor);
      final workspace = WorkspaceNavigationScope.maybeOf(context);
      if (workspace != null) {
        workspace.closeCurrentPage();
      } else {
        Navigator.pop(context, true);
      }
    }
  }

  // ============================================================
  // Print (محدث لتوليد ومعاينة وطباعة ملف الـ PDF الحقيقي للسند)
  // ============================================================
  Future<void> _printVoucher({PaymentVoucherModel? savedVoucher}) async {
    if (_selectedParty == null || _amountController.text.isEmpty) {
      _showSnackBar('tr_local_2e1fb1'.tr(), ThemeHelper.warningColor);
      return;
    }

    final amount = double.tryParse(_amountController.text) ?? 0;
    if (amount <= 0) {
      _showSnackBar('tr_local_04e289'.tr(), ThemeHelper.warningColor);
      return;
    }

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final settingsProvider = Provider.of<SettingsProvider>(
        context,
        listen: false,
      );
      final companyId = await authService.getCurrentCompanyId();

      final pdfGenerator = VoucherPdfGenerator();
      pdfGenerator.initContext(
        userId: authService.currentUser?.id,
        companyId: companyId,
      );

      // استخدام السند المحفوظ أو بناء كائن مؤقت للطباعة الفورية
      final voucherToPrint =
          savedVoucher ??
          PaymentVoucherModel(
            id: 'temp',
            voucherNumber:
                'TEMP-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
            date: _selectedDate,
            branchId: _selectedBranchId ?? '',
            partyId: _selectedParty!.id,
            amount: amount,
            paymentMethod: _paymentMethod,
            referenceNumber: _referenceController.text.trim().isNotEmpty
                ? _referenceController.text.trim()
                : null,
            bankName: _bankNameController.text.trim().isNotEmpty
                ? _bankNameController.text.trim()
                : null,
            notes: _notesController.text.trim().isNotEmpty
                ? _notesController.text.trim()
                : null,
            status: 'posted',
            companyId: companyId ?? '',
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          );

      final pdfBytes = await pdfGenerator.generatePaymentVoucher(
        voucher: voucherToPrint,
        settingsProvider: settingsProvider,
      );

      if (!mounted) return;

      final filename = 'payment_voucher_${voucherToPrint.voucherNumber}.pdf';
      await WarehouseReportExporter.showExportOptions(
        context: context,
        pdfBytes: pdfBytes,
        filename: filename,
        userId: authService.currentUser?.id,
        companyId: companyId,
      );
    } catch (e) {
      debugPrint('Error printing voucher: $e');
      _showSnackBar(
        'print_setup_error'.tr(args: [e.toString()]),
        ThemeHelper.errorColor,
      );
    }
  }

  // ============================================================
  // Share
  // ============================================================

  void _shareVoucher() {
    if (_selectedParty == null || _amountController.text.isEmpty) {
      _showSnackBar('tr_local_1476b9'.tr(), ThemeHelper.warningColor);
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final isDark = Theme.of(sheetContext).brightness == Brightness.dark;

        return Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: BoxDecoration(
            color: isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF475569)
                          : const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'tr_local_57d3ac'.tr(),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                ListTile(
                  leading: Icon(Icons.copy_rounded, color: _themeColor),
                  title: Text('lbl_نسخ_البيانات_إلى_الحافظة'.tr()),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showSnackBar(
                      'tr_local_a31db7'.tr(),
                      ThemeHelper.successColor,
                    );
                  },
                ),
                ListTile(
                  leading: Icon(Icons.share_rounded, color: _themeColor),
                  title: Text('lbl_تطبيقات_التواصل_الاجتماعي'.tr()),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showSnackBar(
                      'tr_local_a172fd'.tr(),
                      ThemeHelper.infoColor,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // SnackBar
  // ============================================================

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ============================================================
  // Build
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final permissionProvider = context.watch<PermissionProvider>();

    final canCreate =
        permissionProvider.hasPermission('payment_vouchers.create') ||
        permissionProvider.isAdmin;

    if (!canCreate) {
      return Scaffold(
        appBar: AppBar(
          title: Text('new_payment_voucher'.tr()),
          backgroundColor: _themeColor,
          foregroundColor: Colors.white,
        ),
        body: _buildNoPermissionView(),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _buildAppBar(),
      body: ResponsivePageContent(
        child: _isLoading
            ? Center(child: CircularProgressIndicator(color: _themeColor))
            : Column(
                children: [
                  _buildTopBanner(isDark),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1200),
                        child: Form(
                          key: _formKey,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              if (constraints.maxWidth > 850) {
                                return _buildWideScreenLayout(isDark);
                              }
                              return _buildMobileScreenLayout(isDark);
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
      bottomNavigationBar: canCreate && !_isLoading
          ? _buildBottomActions(isDark)
          : null,
    );
  }

  // ============================================================
  // No Permission
  // ============================================================

  Widget _buildNoPermissionView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: ThemeHelper.errorColor.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lock_outline_rounded,
                color: ThemeHelper.errorColor,
                size: 38,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'tr_local_1a64e7'.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _primaryTextColor,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // AppBar
  // ============================================================

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: Text(
        'tr_local_c51010'.tr(),
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
      ),
      centerTitle: false,
      backgroundColor: _themeColor,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      iconTheme: const IconThemeData(color: Colors.white),
      flexibleSpace: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              _themeColor,
              Color.lerp(_themeColor, Colors.black, 0.12) ?? _themeColor,
            ],
          ),
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.print_rounded),
          tooltip: 'tr_local_e4d731'.tr(),
          onPressed: () => _printVoucher(),
        ),
        IconButton(
          icon: const Icon(Icons.share_rounded),
          tooltip: 'tr_local_aa395a'.tr(),
          onPressed: _shareVoucher,
        ),
        const SizedBox(width: 6),
      ],
    );
  }

  // ============================================================
  // Top Banner
  // ============================================================

  Widget _buildTopBanner(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard,
        border: Border(bottom: BorderSide(color: _borderColor, width: 0.8)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _themeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.arrow_upward_rounded,
              color: _themeColor,
              size: 23,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'tr_local_656f3f'.tr(),
                  style: TextStyle(
                    color: _primaryTextColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'tr_local_d8035e'.tr(),
                  style: TextStyle(color: _secondaryTextColor, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Desktop / Tablet
  // ============================================================

  Widget _buildWideScreenLayout(bool isDark) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 6,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildRoutingSection(isDark),
              const SizedBox(height: 16),
              _buildPartySection(isDark),
              const SizedBox(height: 100),
            ],
          ),
        ),
        Container(width: 1, color: _borderColor),
        Expanded(
          flex: 6,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildPaymentSection(isDark),
              const SizedBox(height: 16),
              _buildNotesSection(isDark),
              const SizedBox(height: 24),
              _buildAccountingPreviewTable(isDark),
              const SizedBox(height: 100),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // Mobile
  // ============================================================

  Widget _buildMobileScreenLayout(bool isDark) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildRoutingSection(isDark),
        const SizedBox(height: 16),
        _buildPartySection(isDark),
        const SizedBox(height: 16),
        _buildPaymentSection(isDark),
        const SizedBox(height: 16),
        _buildNotesSection(isDark),
        const SizedBox(height: 24),
        _buildAccountingPreviewTable(isDark),
        const SizedBox(height: 100),
      ],
    );
  }

  // ============================================================
  // Bottom Actions (محدث ليعمل زر حفظ وطباعة فعلياً)
  // ============================================================

  Widget _buildBottomActions(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard,
        border: Border(top: BorderSide(color: _borderColor, width: 0.8)),
        boxShadow: isDark ? null : ThemeHelper.defaultShadow,
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: _isSaving ? null : _saveVoucher,
                icon: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.save_rounded, size: 20),
                label: Text(
                  _isSaving ? 'tr_local_c41cc0'.tr() : 'tr_local_047fd4'.tr(),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _themeColor,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isSaving
                    ? null
                    : () async {
                        final voucher = await _saveVoucherInternal();
                        if (voucher != null && mounted) {
                          _showSnackBar(
                            'tr_local_604984'.tr(),
                            ThemeHelper.successColor,
                          );
                          await _printVoucher(savedVoucher: voucher);
                          if (mounted) {
                            final workspace = WorkspaceNavigationScope.maybeOf(
                              context,
                            );
                            if (workspace != null) {
                              workspace.closeCurrentPage();
                            } else {
                              Navigator.pop(context, true);
                            }
                          }
                        }
                      },
                icon: const Icon(Icons.print_rounded, size: 18),
                label: Text('lbl_حفظ_وطباعة'.tr()),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _themeColor,
                  side: BorderSide(color: _themeColor, width: 1.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // Routing
  // ============================================================

  Widget _buildRoutingSection(bool isDark) {
    return _buildSectionCard(
      isDark: isDark,
      title: 'primary_accounting_routing'.tr(),
      icon: Icons.account_tree_rounded,
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedCashBoxId,
                  isExpanded: true,
                  decoration: _inputDecoration(
                    isDark,
                    _paymentMethod == 'cash'
                        ? 'cash_box_account'.tr()
                        : 'bank_account'.tr(),
                    Icons.account_balance_wallet_rounded,
                  ),
                  items: [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text('select_cashbox'.tr()),
                    ),
                    ..._cashBoxes.map(
                      (cashBox) => DropdownMenuItem<String>(
                        value: cashBox.id,
                        child: Text(
                          cashBox.displayName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  validator: (value) =>
                      value == null ? 'required_field'.tr() : null,
                  onChanged: (value) {
                    setState(() {
                      _selectedCashBoxId = value;
                    });
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedPeriodId,
                  isExpanded: true,
                  decoration: _inputDecoration(
                    isDark,
                    'filter_report_period'.tr(),
                    Icons.calendar_month_rounded,
                  ),
                  items: [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text('select_period_hint'.tr()),
                    ),
                    ..._periods.map(
                      (period) => DropdownMenuItem<String>(
                        value: period.id,
                        child: Text(
                          period.periodName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  validator: (value) =>
                      value == null ? 'required_field'.tr() : null,
                  onChanged: (value) {
                    setState(() {
                      _selectedPeriodId = value;
                    });
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedBranchId,
                  isExpanded: true,
                  decoration: _inputDecoration(
                    isDark,
                    'filter_branch'.tr(),
                    Icons.storefront_rounded,
                  ),
                  items: [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text('select_branch'.tr()),
                    ),
                    ..._branches.map(
                      (branch) => DropdownMenuItem<String>(
                        value: branch.id,
                        child: Text(
                          branch.displayName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  validator: (value) =>
                      value == null ? 'required_field'.tr() : null,
                  onChanged: (value) {
                    setState(() {
                      _selectedBranchId = value;
                    });
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedCostCenterId,
                  isExpanded: true,
                  decoration: _inputDecoration(
                    isDark,
                    'tr_local_9f9a64'.tr(),
                    Icons.pie_chart_rounded,
                  ),
                  items: [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text('without_cost_center'.tr()),
                    ),
                    ..._costCenters.map(
                      (center) => DropdownMenuItem<String>(
                        value: center.id,
                        child: Text(
                          center.displayName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedCostCenterId = value;
                    });
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Party
  // ============================================================

  Widget _buildPartySection(bool isDark) {
    return _buildSectionCard(
      isDark: isDark,
      title: 'lbl_بيانات_المستفيد_المستلم_للأموال'.tr(),
      icon: Icons.person_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Autocomplete<PartyModel>(
            displayStringForOption: (party) => party.displayName,
            optionsBuilder: (textEditingValue) {
              if (textEditingValue.text.trim().isEmpty) {
                return const Iterable<PartyModel>.empty();
              }
              final query = textEditingValue.text.trim().toLowerCase();
              return _parties.where(
                (party) => party.displayName.toLowerCase().contains(query),
              );
            },
            onSelected: (party) {
              _partySearchController.text = party.displayName;
              _loadPartyBalance(party);
            },
            fieldViewBuilder:
                (context, controller, focusNode, onEditingComplete) {
                  if (controller.text.isEmpty &&
                      _partySearchController.text.isNotEmpty) {
                    controller.text = _partySearchController.text;
                  }

                  return TextFormField(
                    controller: controller,
                    focusNode: focusNode,
                    style: TextStyle(
                      color: _primaryTextColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                    decoration:
                        _inputDecoration(
                          isDark,
                          'tr_local_017779'.tr(),
                          Icons.search_rounded,
                        ).copyWith(
                          suffixIcon: controller.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    controller.clear();
                                    _partySearchController.clear();
                                    setState(() {
                                      _selectedParty = null;
                                      _partyBalance = 0;
                                    });
                                  },
                                )
                              : null,
                        ),
                    validator: (_) =>
                        _selectedParty == null ? 'tr_local_d32c3e'.tr() : null,
                    onChanged: (value) {
                      _partySearchController.text = value;
                      if (_selectedParty != null &&
                          value != _selectedParty!.displayName) {
                        setState(() {
                          _selectedParty = null;
                          _partyBalance = 0;
                        });
                      } else {
                        setState(() {});
                      }
                    },
                  );
                },
          ),
          if (_selectedParty != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: _isDark
                    ? ThemeHelper.darkBackground
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _borderColor),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: _themeColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      Icons.account_balance_wallet_rounded,
                      color: _themeColor,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'tr_local_56fa22'.tr(),
                    style: TextStyle(color: _secondaryTextColor, fontSize: 12),
                  ),
                  const Spacer(),
                  if (_isLoadingBalance)
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _themeColor,
                      ),
                    )
                  else
                    Text(
                      '${NumberFormat('#,##0.00').format(_partyBalance.abs())} '
                      '${_partyBalance > 0 ? (_selectedParty!.isSupplier ? '_pdf_dynamic_label_0227'.tr() : '_pdf_dynamic_label_0319'.tr()) : (_selectedParty!.isSupplier ? 'debit'.tr() : '_pdf_fragment_0127'.tr())}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _partyBalance > 0
                            ? ThemeHelper.successColor
                            : _partyBalance < 0
                            ? ThemeHelper.errorColor
                            : _secondaryTextColor,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _buildPartyTypeBadge(),
          ],
        ],
      ),
    );
  }

  Widget _buildPartyTypeBadge() {
    if (_selectedParty == null) return const SizedBox.shrink();
    final color = _themeColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _selectedParty!.isSupplier
                ? Icons.local_shipping_rounded
                : Icons.person_outline_rounded,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 6),
          Text(
            _selectedParty!.isSupplier
                ? 'supplier'.tr()
                : 'tr_local_96e74f'.tr(),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Payment
  // ============================================================

  Widget _buildPaymentSection(bool isDark) {
    return _buildSectionCard(
      isDark: isDark,
      title: 'lbl_المبلغ_وطريقة_الدفع'.tr(),
      icon: Icons.payments_rounded,
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: _themeColor,
                  ),
                  decoration: _inputDecoration(
                    isDark,
                    'tr_local_3c81f1'.tr(),
                    null,
                  ).copyWith(suffixText: _selectedCurrency),
                  onChanged: (_) => setState(() {}),
                  validator: (value) {
                    final amount = double.tryParse(value ?? '') ?? 0;
                    if (amount <= 0) return 'tr_local_85bfed'.tr();
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedCurrency,
                  isExpanded: true,
                  decoration: _inputDecoration(
                    isDark,
                    '_pdf_dynamic_label_0099'.tr(),
                    Icons.currency_exchange_rounded,
                  ),
                  dropdownColor: _surfaceColor,
                  items: _currencies
                      .where((c) => c.isActive)
                      .map(
                        (currency) => DropdownMenuItem<String>(
                          value: currency.code,
                          child: Text(
                            '${currency.code} (${currency.symbol ?? currency.code})',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      context.read<SettingsProvider>().changeDisplayCurrency(
                        value,
                      );
                    });
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _selectDate,
                  child: InputDecorator(
                    decoration: _inputDecoration(
                      isDark,
                      'voucherDate'.tr(),
                      Icons.calendar_today_rounded,
                    ),
                    child: Text(_formatDateStatic(_selectedDate)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _paymentMethod,
                  isExpanded: true,
                  decoration: _inputDecoration(
                    isDark,
                    '_pdf_dynamic_label_0266'.tr(),
                    Icons.account_balance_rounded,
                  ),
                  items: [
                    DropdownMenuItem<String>(
                      value: 'cash',
                      child: Text('cash_cashbox'.tr()),
                    ),
                    DropdownMenuItem<String>(
                      value: 'bank',
                      child: Text('bank_cheque'.tr()),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _paymentMethod = value;
                    });
                  },
                ),
              ),
            ],
          ),
          if (_paymentMethod == 'bank') ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _referenceController,
                    decoration: _inputDecoration(
                      isDark,
                      'tr_local_f7f0b0'.tr(),
                      Icons.tag_rounded,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _bankNameController,
                    decoration: _inputDecoration(
                      isDark,
                      'bankName'.tr(),
                      Icons.account_balance_rounded,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _selectDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date != null && mounted) {
      setState(() {
        _selectedDate = date;
      });
    }
  }

  // ============================================================
  // Notes
  // ============================================================

  Widget _buildNotesSection(bool isDark) {
    return _buildSectionCard(
      isDark: isDark,
      title: '_pdf_dynamic_label_0059'.tr(),
      icon: Icons.notes_rounded,
      child: TextFormField(
        controller: _notesController,
        minLines: 2,
        maxLines: 4,
        decoration: _inputDecoration(isDark, 'tr_local_cbb561'.tr(), null),
      ),
    );
  }

  // ============================================================
  // Accounting Preview
  // ============================================================

  Widget _buildAccountingPreviewTable(bool isDark) {
    final amount = double.tryParse(_amountController.text) ?? 0;
    if (amount <= 0 || _selectedParty == null) {
      return const SizedBox.shrink();
    }

    final partyAccount = _selectedParty!.displayName;
    final paymentAccount = _paymentMethod == 'cash'
        ? 'cashAccount'.tr()
        : 'bankAccount'.tr();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: _themeColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.receipt_long_rounded,
                color: _themeColor,
                size: 17,
              ),
            ),
            const SizedBox(width: 9),
            Text(
              'lbl_المعاينة_المحاسبية_القيد_الآلي'.tr(),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _primaryTextColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _borderColor, width: 0.8),
            boxShadow: isDark ? null : ThemeHelper.defaultShadow,
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              horizontalMargin: 14,
              columnSpacing: 30,
              headingRowHeight: 42,
              dataRowMaxHeight: 46,
              headingRowColor: WidgetStateProperty.all(
                _themeColor.withValues(alpha: isDark ? 0.10 : 0.06),
              ),
              columns: [
                DataColumn(
                  label: Text(
                    '_pdf_dynamic_label_0066'.tr(),
                    style: TextStyle(
                      color: _primaryTextColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
                DataColumn(
                  label: Text(
                    '_pdf_dynamic_label_0319'.tr(),
                    style: TextStyle(
                      color: _primaryTextColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
                DataColumn(
                  label: Text(
                    '_pdf_fragment_0127'.tr(),
                    style: TextStyle(
                      color: _primaryTextColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
              rows: [
                DataRow(
                  cells: [
                    DataCell(
                      Text(
                        partyAccount,
                        style: TextStyle(
                          color: _primaryTextColor,
                          fontWeight: FontWeight.w500,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        NumberFormat('#,##0.00').format(amount),
                        style: const TextStyle(
                          color: ThemeHelper.successColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    DataCell(
                      Text('-', style: TextStyle(color: _secondaryTextColor)),
                    ),
                  ],
                ),
                DataRow(
                  cells: [
                    DataCell(
                      Text(
                        paymentAccount,
                        style: TextStyle(
                          color: _primaryTextColor,
                          fontWeight: FontWeight.w500,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    DataCell(
                      Text('-', style: TextStyle(color: _secondaryTextColor)),
                    ),
                    DataCell(
                      Text(
                        NumberFormat('#,##0.00').format(amount),
                        style: const TextStyle(
                          color: ThemeHelper.errorColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // Section Card
  // ============================================================

  Widget _buildSectionCard({
    required bool isDark,
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderColor, width: 0.8),
        boxShadow: isDark ? null : ThemeHelper.defaultShadow,
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _themeColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: _themeColor, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: _primaryTextColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    );
  }

  // ============================================================
  // Input Decoration
  // ============================================================

  InputDecoration _inputDecoration(bool isDark, String label, IconData? icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        color: _secondaryTextColor,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      prefixIcon: icon != null
          ? Icon(icon, color: _secondaryTextColor, size: 18)
          : null,
      filled: true,
      fillColor: _inputColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: _borderColor, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: _themeColor, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: ThemeHelper.errorColor, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: ThemeHelper.errorColor, width: 2),
      ),
    );
  }
}
