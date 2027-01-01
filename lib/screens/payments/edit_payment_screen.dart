// lib/screens/payments/edit_payment_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/auth_service.dart';
import '../../services/payment_service.dart';
import '../../services/party_service.dart';
import '../../services/accounting_service.dart';
import '../../services/sales_service.dart';
import '../../services/purchase_service.dart';
import '../../services/branch_service.dart';
import '../../services/cash_box_service.dart';
import '../../services/cost_center_service.dart';
import '../../services/period_service.dart';
import '../../models/party_model.dart';
import '../../models/sales_invoice_model.dart';
import '../../models/purchase_model.dart';
import '../../models/payment_model.dart';
import '../../models/branch_model.dart';
import '../../models/cash_box_model.dart';
import '../../models/cost_center_model.dart';
import '../../models/fiscal_period_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';

class EditPaymentScreen extends StatefulWidget {
  final String paymentId;
  const EditPaymentScreen({super.key, required this.paymentId});

  @override
  State<EditPaymentScreen> createState() => _EditPaymentScreenState();
}

class _EditPaymentScreenState extends State<EditPaymentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _referenceController = TextEditingController();
  final _bankNameController = TextEditingController();
  final _notesController = TextEditingController();
  final _partySearchController = TextEditingController();

  DateTime _selectedDate = DateTime.now();
  String _paymentType = PaymentModel.typeReceipt;
  String _paymentMethod = PaymentModel.methodCash;

  String? _selectedPartyId;
  String? _selectedInvoiceId;
  String? _selectedPurchaseId;
  String? _selectedBranchId;
  String? _selectedCashBoxId;
  String? _selectedCostCenterId;
  String? _selectedPeriodId;

  List<PartyModel> _parties = [];
  List<SalesInvoiceModel> _invoices = [];
  List<PurchaseModel> _purchases = [];
  List<BranchModel> _branches = [];
  List<CashBoxModel> _cashBoxes = [];
  List<CostCenterModel> _costCenters = [];
  List<FiscalPeriodModel> _periods = [];

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isLoadingBalance = false;

  double _partyBalance = 0;
  PartyModel? _selectedParty;
  PaymentModel? _payment;

  final PaymentService _paymentService = PaymentService();
  final PartyService _partyService = PartyService();
  final AccountingService _accountingService = AccountingService();
  final SalesService _salesService = SalesService();
  final PurchaseService _purchaseService = PurchaseService();
  final BranchService _branchService = BranchService();
  final CashBoxService _cashBoxService = CashBoxService();
  final CostCenterService _costCenterService = CostCenterService();
  final PeriodService _periodService = PeriodService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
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

  String _formatDateStatic(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _loadData() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId == null) throw Exception('company_required'.tr());

      _payment = await _paymentService.getPaymentById(widget.paymentId);
      if (_payment == null) throw Exception('payment_not_found'.tr());

      _paymentType = _payment?.paymentType ?? PaymentModel.typeReceipt;
      _paymentMethod = _payment?.paymentMethod ?? PaymentModel.methodCash;

      await _loadPartiesForType(companyId);
      final inv = await _salesService.getSalesInvoices(companyId);
      final pur = await _purchaseService.getPurchases(companyId);
      _branches = await _branchService.getBranches(companyId);
      _cashBoxes = await _cashBoxService.getActiveCashBoxes(companyId);
      _costCenters = await _costCenterService.getActiveCostCenters(companyId);
      _periods = await _periodService.getOpenPeriods(companyId);

      _selectedDate = _payment!.paymentDate;
      _selectedPartyId = _payment!.partyId;
      _selectedBranchId = _payment!.branchId;
      _selectedCashBoxId = _payment!.cashBoxId;
      _selectedPeriodId = _payment!.periodId;
      _selectedCostCenterId = _payment!.costCenterId;

      _amountController.text = _payment!.amount.toString();
      _referenceController.text = _payment!.referenceNumber ?? '';
      _bankNameController.text = _payment!.bankName ?? '';
      _notesController.text = _payment!.notes ?? '';

      if (_payment!.invoiceId != null) {
        _selectedInvoiceId = _payment!.invoiceId;
      } else if (_payment!.purchaseId != null) {
        _selectedPurchaseId = _payment!.purchaseId;
      }

      _invoices = inv.where((i) => i.remainingAmount > 0 || i.id == _selectedInvoiceId).toList();
      _purchases = pur.where((p) => p.remainingAmount > 0 || p.id == _selectedPurchaseId).toList();

      if (_selectedPartyId != null) {
        try {
          _selectedParty = _parties.firstWhere((p) => p.id == _selectedPartyId);
          _partySearchController.text = _selectedParty!.displayName;
          await _loadPartyBalance(_selectedParty!);
        } catch (_) {}
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadPartiesForType(String companyId) async {
    if (_paymentType == PaymentModel.typeReceipt) {
      _parties = await _partyService.getPartiesForSales(companyId);
    } else {
      _parties = await _partyService.getPartiesForPurchases(companyId);
    }
  }

  Future<void> _loadPartyBalance(PartyModel party) async {
    setState(() {
      _selectedParty = party;
      _selectedPartyId = party.id;
      _isLoadingBalance = true;
    });

    try {
      final balance = await _accountingService.getPartyBalance(
        partyId: party.id!,
        partyType: party.isSupplier ? 'supplier' : 'customer',
        periodId: _selectedPeriodId,
        cashBoxId: _paymentMethod == PaymentModel.methodCash ? _selectedCashBoxId : null,
        branchId: _selectedBranchId,
        costCenterId: _selectedCostCenterId,
      );
      if (mounted) setState(() => _partyBalance = balance);
    } catch (e) {
      debugPrint('Error loading party balance: $e');
    } finally {
      if (mounted) setState(() => _isLoadingBalance = false);
    }
  }

  String? _validatePartyBalance() {
    if (_selectedParty == null) return null;
    final amount = double.tryParse(_amountController.text) ?? 0;
    if (amount <= 0) return null;

    final isSupplier = _selectedParty!.isSupplier;
    final absBalance = _partyBalance.abs();

    if (_paymentType == PaymentModel.typeReceipt) {
      if (isSupplier && _partyBalance < 0 && amount > absBalance) {
        return 'receipt_exceeds_supplier_debt'.tr(args: [absBalance.toString()]);
      } else if (!isSupplier && _partyBalance > 0 && amount > _partyBalance) {
        return 'receipt_exceeds_customer_debt'.tr(args: [_partyBalance.toString()]);
      }
    } else {
      if (isSupplier && _partyBalance > 0 && amount > _partyBalance) {
        return 'payment_exceeds_supplier_balance'.tr(args: [_partyBalance.toString()]);
      } else if (!isSupplier && _partyBalance < 0 && amount > absBalance) {
        return 'payment_exceeds_customer_credit'.tr(args: [absBalance.toString()]);
      }
    }
    return null;
  }

  Future<void> _savePayment() async {
    if (!_formKey.currentState!.validate()) return;

    final balanceError = _validatePartyBalance();
    if (balanceError != null) {
      _showSnackBar(balanceError, Colors.red);
      return;
    }

    setState(() => _isSaving = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final settings = context.read<SettingsProvider>();
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;
      final amount = double.tryParse(_amountController.text) ?? 0;

      // عكس السند القديم أولاً ثم إنشاء الجديد لضمان سلامة القيود المحاسبية
      await _paymentService.deletePayment(_payment!.id!);

      dynamic result;
      if (_paymentType == PaymentModel.typeReceipt) {
        if (_selectedPartyId == null || _selectedInvoiceId == null) {
          throw Exception('tr_local_33333e'.tr());
        }
        result = await _paymentService.createPartyReceipt(
          partyId: _selectedPartyId!,
          invoiceId: _selectedInvoiceId!,
          branchId: _selectedBranchId ?? '',
          amount: amount,
          paymentMethod: _paymentMethod,
          paymentDate: _selectedDate,
          referenceNumber: _referenceController.text.isNotEmpty ? _referenceController.text : null,
          bankName: _bankNameController.text.isNotEmpty ? _bankNameController.text : null,
          notes: _notesController.text.isNotEmpty ? _notesController.text : null,
          companyId: companyId!,
          userId: authService.currentUser?.id ?? '',
          currencyCode: settings.displayCurrencyCode,
          exchangeRate: settings.displayExchangeRate,
          cashBoxId: _selectedCashBoxId,
          periodId: _selectedPeriodId,
          costCenterId: _selectedCostCenterId,
        );
      } else {
        if (_selectedPartyId == null || _selectedPurchaseId == null) {
          throw Exception('tr_local_bc338d'.tr());
        }
        result = await _paymentService.createPartyPayment(
          partyId: _selectedPartyId!,
          purchaseId: _selectedPurchaseId!,
          branchId: _selectedBranchId ?? '',
          amount: amount,
          paymentMethod: _paymentMethod,
          paymentDate: _selectedDate,
          referenceNumber: _referenceController.text.isNotEmpty ? _referenceController.text : null,
          bankName: _bankNameController.text.isNotEmpty ? _bankNameController.text : null,
          notes: _notesController.text.isNotEmpty ? _notesController.text : null,
          companyId: companyId!,
          userId: authService.currentUser?.id ?? '',
          currencyCode: settings.displayCurrencyCode,
          exchangeRate: settings.displayExchangeRate,
          cashBoxId: _selectedCashBoxId,
          periodId: _selectedPeriodId,
          costCenterId: _selectedCostCenterId,
        );
      }

      if (result != null && mounted) {
        _showSnackBar('tr_local_97069c'.tr(), Colors.green);
        final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
      } else {
        throw Exception('tr_local_3cf5fe'.tr());
      }
    } catch (e) {
      _showSnackBar(e.toString(), Colors.red);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color, duration: const Duration(seconds: 3)),
    );
  }

  // ============================================================
  // بناء الواجهة
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final permissionProvider = context.watch<PermissionProvider>();
    final canEdit = permissionProvider.hasPermission('payments.edit') || permissionProvider.isAdmin;

    if (!canEdit) {
      return Scaffold(
        appBar: AppBar(title: Text('lbl_تعديل_دفعة'.tr()), backgroundColor: Theme.of(context).colorScheme.surface, foregroundColor: Theme.of(context).colorScheme.onSurface),
        body: Center(
          child: Text('lbl_ليس_لديك_صلاحية_لتعديل_الدفعات'.tr(), style: const TextStyle(color: Colors.red, fontSize: 18)),
        ),
      );
    }

    final themeColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _buildAppBar(themeColor),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: themeColor))
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                children: [
                  _buildTopBanner(isDark, themeColor),
                  const SizedBox(height: 16),
                  _buildTypeToggle(themeColor, isDark),
                  const SizedBox(height: 16),
                  _buildRoutingSection(isDark, themeColor),
                  const SizedBox(height: 16),
                  _buildPartyAndInvoiceSection(isDark, themeColor),
                  const SizedBox(height: 16),
                  _buildPaymentSection(isDark, themeColor),
                  const SizedBox(height: 16),
                  _buildNotesSection(isDark, themeColor),
                  const SizedBox(height: 16),
                  _buildAccountingPreviewTable(isDark),
                  const SizedBox(height: 24),
                ],
              ),
            ),
      bottomNavigationBar: _isLoading ? null : _buildBottomActions(isDark, themeColor),
    );
  }

  AppBar _buildAppBar(Color themeColor) {
    final title = _paymentType == PaymentModel.typeReceipt ? 'edit_receipt_voucher'.tr() : 'tr_local_c47230'.tr();
    return AppBar(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      centerTitle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      elevation: 0,
      iconTheme: IconThemeData(color: Theme.of(context).colorScheme.onSurface),
    );
  }

  Widget _buildTopBanner(bool isDark, Color themeColor) {
    final isReceipt = _paymentType == PaymentModel.typeReceipt;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: 1),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, shape: BoxShape.circle),
            child: Icon(Icons.edit_note, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'edit_mode_label'.tr(args: [isReceipt ? 'receipt_voucher_label'.tr() : '_pdf_dynamic_label_0250'.tr()]),
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_payment?.paymentNumber != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: themeColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '#${_payment!.paymentNumber}',
                          style: TextStyle(color: themeColor, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                  ],
                ),
                Text(
                  'tr_local_3de2ec'.tr(),
                  style: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600], fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions(bool isDark, Color themeColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, -3)),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.close, size: 18),
              label: Text('unlink'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.grey[700],
                side: BorderSide(color: Colors.grey[400]!, width: 1.2),
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _isSaving ? null : () => Navigator.pop(context),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                icon: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.save, size: 20),
                label: Text('lbl_تحديث_السند'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: themeColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _isSaving ? null : _savePayment,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeToggle(Color themeColor, bool isDark) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: SegmentedButton<String>(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Theme.of(context).colorScheme.primary : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Theme.of(context).colorScheme.onPrimary : Theme.of(context).colorScheme.onSurface,
          ),
          side: WidgetStateProperty.all(BorderSide.none),
          shape: WidgetStateProperty.all(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        ),
        segments: [
          ButtonSegment(
            value: PaymentModel.typeReceipt,
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text('receipt_voucher_customer'.tr(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            ),
            icon: const Icon(Icons.arrow_downward, size: 18),
          ),
          ButtonSegment(
            value: PaymentModel.typePayment,
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text('payment_voucher_supplier'.tr(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            ),
            icon: const Icon(Icons.arrow_upward, size: 18),
          ),
        ],
        selected: {_paymentType},
        onSelectionChanged: (s) async {
          setState(() {
            _paymentType = s.first;
            _selectedInvoiceId = null;
            _selectedPurchaseId = null;
          });
          final authService = Provider.of<AuthService>(context, listen: false);
          final companyId = await authService.getCurrentCompanyId();
          if (companyId != null) {
            await _loadPartiesForType(companyId);
            setState(() {});
          }
        },
      ),
    );
  }

  Widget _buildRoutingSection(bool isDark, Color themeColor) {
    return _buildSectionCard(
      isDark: isDark,
      title: 'primary_accounting_routing'.tr(),
      icon: Icons.account_tree,
      themeColor: themeColor,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedCashBoxId,
                  decoration: _inputDecoration(
                    isDark,
                    _paymentMethod == PaymentModel.methodCash ? 'cash_box_account'.tr() : 'bank_account'.tr(),
                    Icons.account_balance_wallet,
                    themeColor,
                  ),
                  items: [
                    DropdownMenuItem(value: null, child: Text('select_cashbox'.tr())),
                    ..._cashBoxes.map((b) => DropdownMenuItem(value: b.id, child: Text(b.displayName))),
                  ],
                  validator: (v) => v == null ? 'required_field'.tr() : null,
                  onChanged: (v) => setState(() => _selectedCashBoxId = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedPeriodId,
                  decoration: _inputDecoration(isDark, 'filter_report_period'.tr(), Icons.calendar_month, themeColor),
                  items: [
                    DropdownMenuItem(value: null, child: Text('select_period_hint'.tr())),
                    ..._periods.map((p) => DropdownMenuItem(value: p.id, child: Text(p.periodName))),
                  ],
                  validator: (v) => v == null ? 'required_field'.tr() : null,
                  onChanged: (v) => setState(() => _selectedPeriodId = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedBranchId,
                  decoration: _inputDecoration(isDark, 'filter_branch'.tr(), Icons.storefront, themeColor),
                  items: [
                    DropdownMenuItem(value: null, child: Text('select_branch'.tr())),
                    ..._branches.map((b) => DropdownMenuItem(value: b.id, child: Text(b.displayName))),
                  ],
                  validator: (v) => v == null ? 'required_field'.tr() : null,
                  onChanged: (v) => setState(() => _selectedBranchId = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedCostCenterId,
                  decoration: _inputDecoration(isDark, 'tr_local_9f9a64'.tr(), Icons.pie_chart, themeColor),
                  items: [
                    DropdownMenuItem(value: null, child: Text('without_cost_center'.tr())),
                    ..._costCenters.map((c) => DropdownMenuItem(value: c.id, child: Text(c.displayName))),
                  ],
                  onChanged: (v) => setState(() => _selectedCostCenterId = v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPartyAndInvoiceSection(bool isDark, Color themeColor) {
    final settings = context.watch<SettingsProvider>();

    List<dynamic> availableInvoices = [];
    if (_selectedParty != null) {
      if (_paymentType == PaymentModel.typeReceipt) {
        availableInvoices = _invoices
            .where((i) => i.partyId == _selectedParty!.id || i.id == _selectedInvoiceId)
            .toList();
      } else {
        availableInvoices = _purchases
            .where((p) => p.partyId == _selectedParty!.id || p.id == _selectedPurchaseId)
            .toList();
      }
    }

    return _buildSectionCard(
      isDark: isDark,
      title: _paymentType == PaymentModel.typeReceipt ? 'customer_invoice_data'.tr() : 'tr_local_945935'.tr(),
      icon: Icons.person,
      themeColor: themeColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Autocomplete<PartyModel>(
            initialValue: TextEditingValue(text: _selectedParty?.displayName ?? ''),
            displayStringForOption: (party) => party.displayName,
            optionsBuilder: (textEditingValue) {
              if (textEditingValue.text.isEmpty) return const Iterable<PartyModel>.empty();
              return _parties.where((p) => p.displayName.toLowerCase().contains(textEditingValue.text.toLowerCase()));
            },
            onSelected: (party) {
              setState(() {
                _selectedInvoiceId = null;
                _selectedPurchaseId = null;
              });
              _loadPartyBalance(party);
            },
            fieldViewBuilder: (context, controller, focusNode, onEditingComplete) {
              if (controller.text.isEmpty && _partySearchController.text.isNotEmpty) {
                controller.text = _partySearchController.text;
              }
              return TextFormField(
                controller: controller,
                focusNode: focusNode,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                decoration: _inputDecoration(
                  isDark,
                  _paymentType == PaymentModel.typeReceipt ? 'search_customer_name'.tr() : 'tr_local_6d4129'.tr(),
                  Icons.search,
                  themeColor,
                ).copyWith(
                  filled: true,
                  fillColor: isDark ? Colors.grey[800] : themeColor.withValues(alpha: 0.04),
                  suffixIcon: controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            controller.clear();
                            _partySearchController.clear();
                            setState(() {
                              _selectedParty = null;
                              _selectedPartyId = null;
                              _partyBalance = 0;
                            });
                          },
                        )
                      : null,
                ),
                validator: (v) => _selectedParty == null ? 'select_party_first'.tr() : null,
                onChanged: (val) => _partySearchController.text = val,
              );
            },
          ),
          if (_selectedParty != null) ...[
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[850] : Colors.grey[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: isDark ? Colors.grey[800]! : Colors.grey[200]!),
              ),
              child: Row(
                children: [
                  const Icon(Icons.account_balance_wallet, color: Colors.grey, size: 18),
                  const SizedBox(width: 8),
                  Text('current_balance'.tr(), style: const TextStyle(color: Colors.grey, fontSize: 13)),
                  const Spacer(),
                  if (_isLoadingBalance)
                    const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  else
                    Text(
                      '${NumberFormat('#,##0.00').format(_partyBalance.abs())} ${_partyBalance > 0 ? (_selectedParty!.isSupplier ? '_pdf_fragment_0127'.tr() : '_pdf_dynamic_label_0319'.tr()) : (_selectedParty!.isSupplier ? '_pdf_dynamic_label_0319'.tr() : '_pdf_fragment_0127'.tr())}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: _partyBalance > 0 ? Colors.green : Colors.red,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _paymentType == PaymentModel.typeReceipt ? _selectedInvoiceId : _selectedPurchaseId,
              decoration: _inputDecoration(
                isDark,
                _paymentType == PaymentModel.typeReceipt ? 'allocate_to_sales_invoice'.tr() : 'tr_local_970293'.tr(),
                Icons.receipt_long,
                themeColor,
              ),
              dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
              items: [
                DropdownMenuItem(value: null, child: Text('lbl_بدون_تخصيص_دفعة_مقدمة'.tr())),
                ...availableInvoices.map((inv) {
                  final isSales = inv is SalesInvoiceModel;
                  final num = isSales ? inv.invoiceNumber : (inv as PurchaseModel).purchaseNumber;
                  final remain = inv.remainingAmount;
                  return DropdownMenuItem<String>(
                    value: inv.id,
                    child: Text('invoice_remaining_amount'.tr(args: [num, settings.formatMoney(remain)])),
                  );
                }),
              ],
              onChanged: (v) {
                setState(() {
                  if (_paymentType == PaymentModel.typeReceipt) {
                    _selectedInvoiceId = v;
                  } else {
                    _selectedPurchaseId = v;
                  }
                  if (v != null) {
                    final inv = availableInvoices.firstWhere((i) => i.id == v);
                    if (_amountController.text.isEmpty ||
                        _amountController.text == '0' ||
                        _amountController.text == '0.0') {
                      _amountController.text = inv.remainingAmount.toString();
                    }
                  }
                });
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPaymentSection(bool isDark, Color themeColor) {
    final settings = context.watch<SettingsProvider>();

    return _buildSectionCard(
      isDark: isDark,
      title: 'amount_and_payment_details'.tr(),
      icon: Icons.payments,
      themeColor: themeColor,
      child: Column(
        children: [
          TextFormField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: themeColor),
            decoration: _inputDecoration(isDark, '_pdf_dynamic_label_0126'.tr(), null, themeColor).copyWith(
              contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              suffixText: settings.displayCurrencyCode,
              suffixStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            onChanged: (v) => setState(() {}),
            validator: (v) {
              final val = double.tryParse(v ?? '') ?? 0;
              if (val <= 0) return 'tr_local_85bfed'.tr();
              return null;
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: TextEditingController(text: _formatDateStatic(_selectedDate)),
                  readOnly: true,
                  decoration: _inputDecoration(isDark, 'voucherDate'.tr(), Icons.calendar_today, themeColor),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                    );
                    if (d != null) setState(() => _selectedDate = d);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _paymentMethod,
                  decoration: _inputDecoration(isDark, '_pdf_dynamic_label_0266'.tr(), Icons.account_balance, themeColor),
                  items: [
                    DropdownMenuItem(value: PaymentModel.methodCash, child: Text('cash_cashbox'.tr())),
                    DropdownMenuItem(value: PaymentModel.methodBankTransfer, child: Text('bank_cheque'.tr())),
                  ],
                  onChanged: (v) => setState(() => _paymentMethod = v!),
                ),
              ),
            ],
          ),
          if (_paymentMethod == PaymentModel.methodBankTransfer) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _referenceController,
                    decoration: _inputDecoration(isDark, 'tr_local_c4f073'.tr(), Icons.tag, themeColor),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _bankNameController,
                    decoration: _inputDecoration(isDark, 'bankName'.tr(), Icons.comment_bank, themeColor),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNotesSection(bool isDark, Color themeColor) {
    return _buildSectionCard(
      isDark: isDark,
      title: 'notes_and_statement'.tr(),
      icon: Icons.notes,
      themeColor: themeColor,
      child: TextFormField(
        controller: _notesController,
        maxLines: 2,
        decoration: _inputDecoration(isDark, 'tr_local_f711a6'.tr(), null, themeColor),
      ),
    );
  }

  Widget _buildAccountingPreviewTable(bool isDark) {
    final amount = double.tryParse(_amountController.text) ?? 0;
    if (amount <= 0 || _selectedParty == null) return const SizedBox.shrink();

    final partyAccount = _selectedParty!.displayName;
    final paymentAccount = _paymentMethod == PaymentModel.methodCash ? 'cash_box'.tr() : '_pdf_dynamic_label_0058'.tr();

    final debitAccount = _paymentType == PaymentModel.typeReceipt ? paymentAccount : partyAccount;
    final creditAccount = _paymentType == PaymentModel.typeReceipt ? partyAccount : paymentAccount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('lbl_المعاينة_المحاسبية_القيد_الآلي'.tr(),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey)),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isDark ? Colors.grey[850]! : Colors.grey[200]!),
          ),
          child: DataTable(
            horizontalMargin: 12,
            headingRowHeight: 40,
            dataRowMaxHeight: 45,
            headingRowColor: WidgetStateProperty.all(isDark ? Colors.grey[900] : Colors.grey[50]),
            columns: [
              DataColumn(label: Text('_pdf_dynamic_label_0066'.tr(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
              DataColumn(label: Text('_pdf_dynamic_label_0319'.tr(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
              DataColumn(label: Text('_pdf_fragment_0127'.tr(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
            ],
            rows: [
              DataRow(cells: [
                DataCell(Text(debitAccount, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12))),
                DataCell(Text(NumberFormat('#,##0.00').format(amount),
                    style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 12))),
                const DataCell(Text('-', style: TextStyle(fontSize: 12))),
              ]),
              DataRow(cells: [
                DataCell(Text(creditAccount, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12))),
                const DataCell(Text('-', style: TextStyle(fontSize: 12))),
                DataCell(Text(NumberFormat('#,##0.00').format(amount),
                    style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 12))),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectionCard({
    required bool isDark,
    required String title,
    required IconData icon,
    required Color themeColor,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? Colors.grey[850]! : Colors.grey[200]!),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.01), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: themeColor, size: 20),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(bool isDark, String label, IconData? icon, Color focusColor) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600], fontSize: 12),
      prefixIcon: icon != null ? Icon(icon, color: isDark ? Colors.grey[500] : Colors.grey[400], size: 18) : null,
      filled: true,
      fillColor: isDark ? const Color(0xFF1E1E1E) : Colors.grey[50],
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: isDark ? Colors.grey[850]! : Colors.grey[200]!),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: focusColor, width: 1.2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.red.shade300),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }
}