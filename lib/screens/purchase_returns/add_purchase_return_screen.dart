// lib/screens/purchase_returns/add_purchase_return_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/auth_service.dart';
import '../../services/purchase_return_service.dart';
import '../../services/purchase_service.dart';
import '../../services/party_service.dart';
import '../../services/warehouse_service.dart';
import '../../services/period_service.dart';
import '../../models/party_model.dart';
import '../../models/warehouse_model.dart';
import '../../models/purchase_model.dart';
import '../../models/purchase_return_item_model.dart';
import '../../models/purchase_item_model.dart';
import '../../models/fiscal_period_model.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/currency_selector.dart';
import 'package:alqasemysoft/widgets/currency_display_badge.dart';

class AddPurchaseReturnScreen extends StatefulWidget {
  const AddPurchaseReturnScreen({super.key});

  @override
  State<AddPurchaseReturnScreen> createState() =>
      _AddPurchaseReturnScreenState();
}

class _AddPurchaseReturnScreenState extends State<AddPurchaseReturnScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  final _dateController = TextEditingController();

  DateTime _selectedDate = DateTime.now();
  String? _selectedPartyId;
  String? _selectedBranchId;
  String? _selectedWarehouseId;
  String? _selectedPurchaseId;
  String? _selectedPeriodId;

  String _selectedCurrency = 'YER';
  double _exchangeRate = 1.0;
  final List<Map<String, dynamic>> _currencies = PurchaseModel.supportedCurrencies;

  List<PartyModel> _parties = [];
  List<WarehouseModel> _warehouses = [];
  List<PurchaseModel> _purchases = [];
  List<PurchaseItemModel> _purchaseItems = [];
  List<PurchaseReturnItemModel> _returnItems = [];
  List<FiscalPeriodModel> _periods = [];

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;
  bool _initialized = false;

  final PurchaseReturnService _purchaseReturnService = PurchaseReturnService();
  final PartyService _partyService = PartyService();
  final WarehouseService _warehouseService = WarehouseService();
  final PurchaseService _purchaseService = PurchaseService();
  final PeriodService _periodService = PeriodService();

  bool get _isBaseCurrency => _selectedCurrency == 'YER';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _dateController.text = _formatDate(_selectedDate);
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reasonController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) setState(() {});
  }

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
        'tr_local_fcbc1f'.tr()
      ];
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  double get _subtotal => _returnItems.fold(0.0, (s, i) => s + i.subtotal);
  double get _discountAmount =>
      _returnItems.fold(0.0, (s, i) => s + i.discountAmount);
  double get _taxAmount => _returnItems.fold(0.0, (s, i) => s + i.taxAmount);
  double get _totalAmount => _subtotal - _discountAmount + _taxAmount;
  double get _baseTotalAmount => _totalAmount * _exchangeRate;

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _selectedBranchId = authService.currentBranchId;
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final parties = await _partyService.getPartiesForPurchases(companyId);
        final warehouses = await _warehouseService.getWarehouses(companyId);
        final periods = await _periodService.getOpenPeriods(companyId);
        if (mounted) {
          setState(() {
            _parties = parties;
            _warehouses = warehouses;
            _periods = periods;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      debugPrint('Error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _onCurrencyChanged(String? code) async {
    if (code == null) return;
    setState(() => _selectedCurrency = code);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId == null) throw StateError('تعذر تحديد الشركة الحالية.');
      final rate = await _purchaseService.getExchangeRate(code, companyId: companyId);
      if (mounted) setState(() => _exchangeRate = rate);
    } catch (e) {
      debugPrint('Error loading purchase return exchange rate: $e');
    }
  }

  Future<void> _loadSupplierPurchases() async {
    if (_selectedPartyId == null) return;
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final allPurchases = await _purchaseService.getPurchases(companyId);
        final supplierPurchases =
            allPurchases.where((p) => p.partyId == _selectedPartyId).toList();
        if (mounted) {
          setState(() {
            _purchases = supplierPurchases;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      debugPrint('Error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadPurchaseItems() async {
    if (_selectedPurchaseId == null) return;
    setState(() => _isLoading = true);
    try {
      final items = await _purchaseReturnService
          .getOriginalPurchaseItems(_selectedPurchaseId!);
      if (mounted) {
        setState(() {
          _purchaseItems = items;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _addReturnItem(PurchaseItemModel pi) =>
      setState(() => _returnItems.add(PurchaseReturnItemModel(
          returnId: '',
          productId: pi.productId,
          sourceItemId: pi.id,
          productName: pi.productName,
          quantity: pi.quantity,
          unitPrice: pi.unitPrice,
          discountAmount: pi.discountAmount,
          taxAmount: pi.taxAmount,
          total: pi.total,
          selectedUnitId: pi.selectedUnitId,
          selectedUnitName: pi.selectedUnitName,
          selectedQuantity: pi.selectedQuantity,
          unitFactorToBase: pi.unitFactorToBase,
          createdAt: DateTime.now())));
  Future<void> _editReturnItemQuantity(int index) async {
    if (index < 0 || index >= _returnItems.length) return;
    final current = _returnItems[index];
    final source = _purchaseItems.firstWhere((item) => item.id == current.sourceItemId);
    final factor = current.unitFactorToBase ?? 1;
    final maximum = source.selectedQuantity ?? source.quantity / factor;
    final controller = TextEditingController(
      text: (current.selectedQuantity ?? current.quantity / factor).toString(),
    );
    final selectedQuantity = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('quantity'.tr()),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'quantity'.tr()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text('cancel'.tr()),
          ),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(controller.text.trim());
              if (value == null || !value.isFinite || value <= 0 || value > maximum) {
                return;
              }
              Navigator.pop(dialogContext, value);
            },
            child: Text('save'.tr()),
          ),
        ],
      ),
    );
    controller.dispose();
    if (selectedQuantity == null || !mounted) return;

    final baseQuantity = selectedQuantity * factor;
    final ratio = baseQuantity / source.quantity;
    final discount = source.discountAmount * ratio;
    final tax = source.taxAmount * ratio;
    setState(() {
      _returnItems[index] = PurchaseReturnItemModel(
        id: current.id,
        returnId: current.returnId,
        productId: current.productId,
        sourceItemId: current.sourceItemId,
        productName: current.productName,
        quantity: baseQuantity,
        unitPrice: current.unitPrice,
        discountAmount: discount,
        taxAmount: tax,
        total: baseQuantity * current.unitPrice - discount + tax,
        reason: current.reason,
        createdAt: current.createdAt,
        product: current.product,
        selectedUnitId: current.selectedUnitId,
        selectedUnitName: current.selectedUnitName,
        selectedQuantity: selectedQuantity,
        unitFactorToBase: factor,
      );
    });
  }

  void _removeReturnItem(int i) => setState(() => _returnItems.removeAt(i));

  Future<void> _saveReturn() async {
    if (!_formKey.currentState!.validate()) return;

    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('purchase_returns.create')) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('permission_denied'.tr()),
          backgroundColor: Colors.red));
      return;
    }

    if (_selectedBranchId == null) {
      setState(() => _error = 'no_branch_selected'.tr());
      return;
    }
    if (_selectedPartyId == null) {
      setState(() => _error = 'supplier_required'.tr());
      return;
    }
    if (_selectedWarehouseId == null) {
      setState(() => _error = 'warehouse_required'.tr());
      return;
    }
    if (_selectedPurchaseId == null) {
      setState(() => _error = 'purchase_invoice_required'.tr());
      return;
    }
    if (_selectedPeriodId == null) {
      setState(() => _error = 'period_required'.tr());
      return;
    }
    if (_returnItems.isEmpty) {
      setState(() => _error = 'min_one_product_required'.tr());
      return;
    }
    if (!mounted) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      final userId = authService.currentUser?.id;
      if (companyId == null) throw Exception('company_not_found'.tr());

      final result = await _purchaseReturnService.createPurchaseReturn(
        purchaseId:
            _selectedPurchaseId!, // ⬅️ تم التعديل هنا ليتطابق مع الاسم الجديد
        partyId: _selectedPartyId!,
        branchId: _selectedBranchId!,
        warehouseId: _selectedWarehouseId!,
        returnDate: _selectedDate,
        items: _returnItems,
        currency: _selectedCurrency,
        exchangeRate: _exchangeRate,
        reason:
            _reasonController.text.isNotEmpty ? _reasonController.text : null,
        companyId: companyId,
        userId: userId ?? '',
        periodId: _selectedPeriodId,
      );

      if (result != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('purchase_return_created'.tr()),
            backgroundColor: Colors.green));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _selectDate() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final p = await showDatePicker(
        context: context,
        initialDate: _selectedDate,
        firstDate: DateTime(2020),
        lastDate: DateTime.now(),
        locale: context.locale,
        builder: (context, child) => Theme(
            data: Theme.of(context).copyWith(
                colorScheme: ColorScheme.fromSeed(
                    seedColor: ThemeHelper.primaryColor,
                    brightness: isDark ? Brightness.dark : Brightness.light)),
            child: child!));
    if (p != null) {
      setState(() {
        _selectedDate = p;
        _dateController.text = _formatDate(p);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    const sc = ThemeHelper.secondaryColor;

    // ✅ تحويل المبالغ للعملة المعروضة
    final displaySubtotal = settings.convertToDisplayCurrency(_subtotal);
    final displayDiscount = settings.convertToDisplayCurrency(_discountAmount);
    final displayTax = settings.convertToDisplayCurrency(_taxAmount);
    final displayTotal = settings.convertToDisplayCurrency(_totalAmount);
    final displayBaseTotal =
        settings.convertToDisplayCurrency(_baseTotalAmount);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('add_purchase_return'.tr()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: const [
          CurrencySelector(),
          CurrencyDisplayBadge(),
        ],
      ),
      body: Stack(children: [
        SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
                key: _formKey,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ✅ بطاقة العملة (محدثة)
                      Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                              gradient: LinearGradient(
                                  colors: isDark
                                      ? [
                                          pc.withValues(alpha: 0.9),
                                          sc.withValues(alpha: 0.9)
                                        ]
                                      : [
                                          pc.withValues(alpha: 0.8),
                                          sc.withValues(alpha: 0.8)
                                        ]),
                              borderRadius: BorderRadius.circular(12)),
                          child: Row(children: [
                            Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8)),
                                child: const Icon(Icons.currency_exchange,
                                    color: Colors.white, size: 20)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        _isBaseCurrency
                                            ? 'base_currency'.tr()
                                            : 'invoice_currency'.tr(),
                                        style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 12)),
                                    Text(
                                        '${settings.displayCurrencyCode} (${settings.currencySymbol})',
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold)),
                                    if (settings.isDisplayCurrencyDifferent)
                                      Text(
                                          '1 ${settings.currencyCode} = ${settings.displayExchangeRate.toStringAsFixed(2)} ${settings.displayCurrencyCode}',
                                          style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11)),
                                  ]),
                            ),
                          ])),
                      _tf(
                          c: _dateController,
                          l: 'return_date'.tr(),
                          i: Icons.calendar_today,
                          ro: true,
                          ot: _selectDate,
                          v: (v) => v == null || v.isEmpty
                              ? 'date_required'.tr()
                              : null,
                          dark: isDark,
                          pc: pc),
                      const SizedBox(height: 16),
                      _dd<String>(
                          val: _selectedCurrency,
                          l: '${'currency'.tr()} *',
                          i: Icons.currency_exchange,
                          items: _currencies
                              .map((c) => DropdownMenuItem<String>(
                                  value: c['code'] as String,
                                  child: Text('${c['name']} (${c['code']})')))
                              .toList(),
                          oc: _onCurrencyChanged,
                          v: (v) => v == null ? 'required'.tr() : null,
                          dark: isDark),
                      const SizedBox(height: 16),
                      _dd<String>(
                          val: _selectedPartyId,
                          l: 'select_party'.tr(),
                          i: Icons.people,
                          items: [
                            DropdownMenuItem(
                                value: null, child: Text('select_party'.tr())),
                            ..._parties.map((p) => DropdownMenuItem(
                                value: p.id, child: Text(p.displayName)))
                          ],
                          oc: (v) {
                            setState(() {
                              _selectedPartyId = v;
                              _selectedPurchaseId = null;
                              _purchaseItems = [];
                              _returnItems = [];
                            });
                            _loadSupplierPurchases();
                          },
                          v: (v) => v == null ? 'party_required'.tr() : null,
                          dark: isDark),
                      const SizedBox(height: 16),
                      _dd<String>(
                          val: _selectedWarehouseId,
                          l: 'warehouse'.tr(),
                          i: Icons.warehouse,
                          items: [
                            DropdownMenuItem(
                                value: null,
                                child: Text('select_warehouse'.tr())),
                            ..._warehouses.map((w) => DropdownMenuItem(
                                value: w.id, child: Text(w.name)))
                          ],
                          oc: (v) => setState(() => _selectedWarehouseId = v),
                          v: (v) =>
                              v == null ? 'warehouse_required'.tr() : null,
                          dark: isDark),
                      const SizedBox(height: 16),
                      _dd<String>(
                          val: _selectedPeriodId,
                          l: 'fiscal_period'.tr(),
                          i: Icons.calendar_month,
                          items: [
                            DropdownMenuItem(
                                value: null, child: Text('select_period'.tr())),
                            ..._periods.map((p) => DropdownMenuItem(
                                value: p.id, child: Text(p.fullName)))
                          ],
                          oc: (v) => setState(() => _selectedPeriodId = v),
                          v: (v) => v == null ? 'period_required'.tr() : null,
                          dark: isDark),
                      const SizedBox(height: 16),
                      _dd<String>(
                          val: _selectedPurchaseId,
                          l: 'original_purchase_invoice'.tr(),
                          i: Icons.receipt,
                          items: [
                            DropdownMenuItem(
                                value: null,
                                child: Text('select_invoice'.tr())),
                            ..._purchases.map((p) => DropdownMenuItem(
                                value: p.id,
                                child: Text(
                                    '${p.purchaseNumber} - ${p.formattedTotal}')))
                          ],
                          oc: (v) {
                            setState(() {
                              _selectedPurchaseId = v;
                              _purchaseItems = [];
                              _returnItems = [];
                            });
                            _loadPurchaseItems();
                          },
                          v: (v) => v == null ? 'invoice_required'.tr() : null,
                          dark: isDark),
                      const SizedBox(height: 16),
                      if (_purchaseItems.isNotEmpty)
                        Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('invoice_products'.tr(),
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87)),
                              const SizedBox(height: 8),
                              ..._purchaseItems.map((item) => Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  color: isDark
                                      ? ThemeHelper.darkCard
                                      : Colors.white,
                                  child: ListTile(
                                      title: Text(item.product?.displayName ?? item.productName ?? 'no_product'.tr(),
                                          style: TextStyle(
                                              color: isDark
                                                  ? Colors.white
                                                  : Colors.black87)),
                                      subtitle: Text('${'quantity'.tr()}: ${item.quantity.toStringAsFixed(0)} × ${settings.formatMoney(item.unitPrice)}',
                                          style: TextStyle(
                                              color: isDark
                                                  ? Colors.grey[400]
                                                  : Colors.grey[600])),
                                      trailing: IconButton(
                                          icon: const Icon(Icons.add_circle,
                                              color: Colors.green),
                                          onPressed: () => _addReturnItem(item),
                                          tooltip: 'add'.tr()))))
                            ]),
                      const SizedBox(height: 16),
                      if (_returnItems.isNotEmpty)
                        Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('return_products'.tr(),
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87)),
                              const SizedBox(height: 8),
                              ..._returnItems.asMap().entries.map((e) => Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  color: isDark
                                      ? ThemeHelper.darkCard
                                      : Colors.white,
                                  child: ListTile(
                                      title:
                                          Text(e.value.product?.displayName ?? e.value.productName ?? 'no_product'.tr(),
                                              style: TextStyle(
                                                  color: isDark
                                                      ? Colors.white
                                                      : Colors.black87)),
                                      subtitle: Text(
                                          '${'quantity'.tr()}: ${e.value.quantity.toStringAsFixed(0)} × ${settings.formatMoney(e.value.unitPrice)}',
                                          style: TextStyle(
                                              color: isDark
                                                  ? Colors.grey[400]
                                                  : Colors.grey[600])),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            icon: const Icon(Icons.edit_outlined),
                                            onPressed: () => _editReturnItemQuantity(e.key),
                                            tooltip: 'quantity'.tr(),
                                          ),
                                          IconButton(
                                            icon: const Icon(Icons.delete, color: Colors.red),
                                            onPressed: () => _removeReturnItem(e.key),
                                            tooltip: 'delete'.tr(),
                                          ),
                                        ],
                                      ))))
                            ]),
                      const SizedBox(height: 16),
                      if (_returnItems.isNotEmpty)
                        Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                                color: Colors.blue
                                    .withValues(alpha: isDark ? 0.2 : 0.05),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: Colors.blue.withValues(
                                        alpha: isDark ? 0.4 : 0.2))),
                            child: Column(children: [
                              _row('subtotal'.tr(),
                                  settings.formatMoney(displaySubtotal),
                                  isDark: isDark),
                              _row('discount'.tr(),
                                  '-${settings.formatMoney(displayDiscount)}',
                                  isNeg: true, isDark: isDark),
                              _row('tax'.tr(), settings.formatMoney(displayTax),
                                  isDark: isDark),
                              Divider(
                                  color: isDark
                                      ? Colors.grey[600]
                                      : Colors.grey[300]),
                              _row('total'.tr(),
                                  settings.formatMoney(displayTotal),
                                  isBold: true, isDark: isDark),
                              if (!_isBaseCurrency)
                                _row('base_amount'.tr(),
                                    settings.formatMoney(displayBaseTotal),
                                    isDark: isDark),
                            ])),
                      const SizedBox(height: 16),
                      _tf(
                          c: _reasonController,
                          l: 'return_reason'.tr(),
                          i: Icons.description,
                          ml: 3,
                          dark: isDark,
                          pc: pc),
                      const SizedBox(height: 24),
                      if (_error != null)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Text(_error!,
                                style: const TextStyle(color: Colors.red),
                                textAlign: TextAlign.center)),
                      ElevatedButton(
                          onPressed: _isSaving ? null : _saveReturn,
                          style: ElevatedButton.styleFrom(
                              backgroundColor: pc,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor:
                                  pc.withValues(alpha: 0.6),
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              elevation: isDark ? 2 : 4),
                          child: _isSaving
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                      color: Colors.white, strokeWidth: 2))
                              : Text('save'.tr(),
                                  style: const TextStyle(
                                      fontSize: 18, color: Colors.white))),
                      const SizedBox(height: 16),
                    ]))),
        if (_isLoading)
          Container(
              color: Colors.black.withValues(alpha: 0.3),
              child: Center(child: CircularProgressIndicator(color: pc))),
      ]),
    );
  }

  Widget _tf(
      {required TextEditingController c,
      required String l,
      required IconData i,
      bool ro = false,
      VoidCallback? ot,
      String? Function(String?)? v,
      int ml = 1,
      required bool dark,
      required Color pc}) {
    return TextFormField(
        controller: c,
        readOnly: ro,
        maxLines: ml,
        style: TextStyle(color: dark ? Colors.white : Colors.black87),
        decoration: InputDecoration(
            labelText: l,
            labelStyle: TextStyle(color: dark ? Colors.grey[400] : null),
            prefixIcon: Icon(i, color: dark ? Colors.grey[400] : null),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                    color: dark ? Colors.grey[700]! : Colors.grey[300]!)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: pc, width: 2)),
            filled: true,
            fillColor: dark ? const Color(0xFF2C2C2C) : Colors.white),
        onTap: ot,
        validator: v);
  }

  Widget _dd<T>(
      {required T? val,
      required String l,
      required IconData i,
      required List<DropdownMenuItem<T>> items,
      required void Function(T?) oc,
      String? Function(T?)? v,
      required bool dark}) {
    return DropdownButtonFormField<T>(
        initialValue: val,
        decoration: InputDecoration(
            labelText: l,
            labelStyle: TextStyle(color: dark ? Colors.grey[400] : null),
            prefixIcon: Icon(i, color: dark ? Colors.grey[400] : null),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                    color: dark ? Colors.grey[700]! : Colors.grey[300]!)),
            filled: true,
            fillColor: dark ? const Color(0xFF2C2C2C) : Colors.white),
        dropdownColor: dark ? ThemeHelper.darkCard : Colors.white,
        style: TextStyle(color: dark ? Colors.white : Colors.black87),
        items: items,
        onChanged: oc,
        validator: v);
  }

  Widget _row(String l, String v,
      {bool isNeg = false, bool isBold = false, required bool isDark}) {
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child:
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(l,
              style: TextStyle(
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  color: isDark ? Colors.white70 : Colors.black87)),
          Text(v,
              style: TextStyle(
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  color: isNeg
                      ? Colors.red
                      : (isDark ? Colors.white : Colors.black87)))
        ]));
  }
}
