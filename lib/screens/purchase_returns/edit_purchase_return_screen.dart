// lib/screens/purchase_returns/edit_purchase_return_screen.dart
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
import '../../models/purchase_return_model.dart';
import '../../models/purchase_return_item_model.dart';
import '../../models/purchase_item_model.dart';
import '../../models/fiscal_period_model.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/currency_selector.dart';
import 'package:alqasemysoft/widgets/currency_display_badge.dart';

class EditPurchaseReturnScreen extends StatefulWidget {
  final PurchaseReturnModel purchaseReturn;
  const EditPurchaseReturnScreen({super.key, required this.purchaseReturn});

  @override
  State<EditPurchaseReturnScreen> createState() =>
      _EditPurchaseReturnScreenState();
}

class _EditPurchaseReturnScreenState extends State<EditPurchaseReturnScreen>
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

  final PurchaseReturnService _purchaseReturnService = PurchaseReturnService();
  final PartyService _partyService = PartyService();
  final WarehouseService _warehouseService = WarehouseService();
  final PeriodService _periodService = PeriodService();

  bool get _isBaseCurrency => _selectedCurrency == 'YER';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeData();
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

  void _initializeData() {
    final pr = widget.purchaseReturn;
    _selectedDate = pr.returnDate;
    _dateController.text = _formatDate(_selectedDate);
    _selectedPartyId = pr.partyId;
    _selectedBranchId = pr.branchId;
    _selectedWarehouseId = pr.warehouseId;
    _selectedPurchaseId = pr.purchaseId; // ✅ تم التعديل هنا
    _selectedPeriodId = pr.periodId;
    _reasonController.text = pr.reason ?? '';
    _selectedCurrency = pr.currency;
    _exchangeRate = pr.exchangeRate;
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
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final parties = await _partyService.getPartiesForPurchases(companyId);
        final warehouses = await _warehouseService.getWarehouses(companyId);
        final periods = await _periodService.getOpenPeriods(companyId);
        final existingItems = await _purchaseReturnService
            .getPurchaseReturnItems(widget.purchaseReturn.id!);

        if (mounted) {
          setState(() {
            _parties = parties;
            _warehouses = warehouses;
            _periods = periods;
            _returnItems = existingItems;
            _isLoading = false;
          });
        }

        if (_selectedPartyId != null) await _loadSupplierPurchases();
        if (_selectedPurchaseId != null) await _loadPurchaseItems();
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
      final rate = await _purchaseReturnService.getExchangeRate(code);
      if (mounted) setState(() => _exchangeRate = rate);
    } catch (e) {
      debugPrint('Error loading purchase return exchange rate: $e');
    }
  }

  Future<void> _loadSupplierPurchases() async {
    if (_selectedPartyId == null) return;
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final purchaseService = PurchaseService();
        final allPurchases = await purchaseService.getPurchases(companyId);
        final supplierPurchases =
            allPurchases.where((p) => p.partyId == _selectedPartyId).toList();
        if (mounted) setState(() => _purchases = supplierPurchases);
      }
    } catch (e) {
      debugPrint('Error loading supplier purchases: $e');
    }
  }

  Future<void> _loadPurchaseItems() async {
    if (_selectedPurchaseId == null) return;
    try {
      final items = await _purchaseReturnService
          .getOriginalPurchaseItems(_selectedPurchaseId!);
      if (mounted) setState(() => _purchaseItems = items);
    } catch (e) {
      debugPrint('Error loading purchase items: $e');
    }
  }

  void _addReturnItem(PurchaseItemModel pi) {
    final exists = _returnItems.any((item) => item.productId == pi.productId);
    if (exists) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('product_already_added'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    setState(() => _returnItems.add(PurchaseReturnItemModel(
          returnId: widget.purchaseReturn.id!,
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
          createdAt: DateTime.now(),
        )));
  }

  void _removeReturnItem(int i) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('remove_product'.tr()),
        content: Text('confirm_remove_product'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('cancel'.tr()),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() => _returnItems.removeAt(i));
            },
            child:
                Text('delete'.tr(), style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Future<void> _updateReturn() async {
    if (!_formKey.currentState!.validate()) return;

    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('purchase_returns.edit')) {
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

      final result = await _purchaseReturnService.updatePurchaseReturn(
        returnId: widget.purchaseReturn.id!,
        purchaseId: _selectedPurchaseId!, // ✅ تم التعديل هنا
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('purchase_return_updated'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteReturn() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            const Icon(Icons.warning_amber, color: Colors.red, size: 28),
            const SizedBox(width: 8),
            Text(
              'delete_return'.tr(),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${'confirm_delete_return'.tr()} "${widget.purchaseReturn.returnNumber}"?',
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning, color: Colors.red, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'delete_return_warning'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.red[200] : Colors.red[800],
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
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.delete, size: 18),
            label: Text('delete'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await _purchaseReturnService
          .deletePurchaseReturn(widget.purchaseReturn.id!);
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('purchase_return_deleted'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
        Navigator.pop(context, true);
      }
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
            brightness: isDark ? Brightness.dark : Brightness.light,
          ),
        ),
        child: child!,
      ),
    );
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
        title: Text(
          '${'edit_purchase_return'.tr()}: ${widget.purchaseReturn.returnNumber}',
        ),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          const CurrencySelector(),
          const CurrencyDisplayBadge(),
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: _deleteReturn,
            tooltip: 'delete_return'.tr(),
          ),
        ],
      ),
      body: Stack(
        children: [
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
                              if (settings.isDisplayCurrencyDifferent)
                                Text(
                                  '1 ${settings.currencyCode} = ${settings.displayExchangeRate.toStringAsFixed(2)} ${settings.displayCurrencyCode}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // ✅ التاريخ
                  _buildTextField(
                    controller: _dateController,
                    label: 'return_date'.tr(),
                    icon: Icons.calendar_today,
                    readOnly: true,
                    onTap: _selectDate,
                    validator: (v) =>
                        v == null || v.isEmpty ? 'date_required'.tr() : null,
                    isDark: isDark,
                    primaryColor: pc,
                  ),
                  const SizedBox(height: 16),
                  // ✅ العملة
                  _buildDropdown<String>(
                    value: _selectedCurrency,
                    label: '${'currency'.tr()} *',
                    icon: Icons.currency_exchange,
                    items: _currencies
                        .map((c) => DropdownMenuItem<String>(
                              value: c['code'] as String,
                              child: Text('${c['name']} (${c['code']})'),
                            ))
                        .toList(),
                    onChanged: _onCurrencyChanged,
                    validator: (v) => v == null ? 'required'.tr() : null,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 16),
                  // ✅ المورد
                  _buildDropdown<String>(
                    value: _selectedPartyId,
                    label: 'supplier'.tr(),
                    icon: Icons.business,
                    items: [
                      DropdownMenuItem<String>(
                        value: null,
                        child: Text('select_supplier'.tr()),
                      ),
                      ..._parties.map((p) => DropdownMenuItem<String>(
                            value: p.id,
                            child: Text(p.displayName),
                          )),
                    ],
                    onChanged: (v) {
                      setState(() {
                        _selectedPartyId = v;
                        _selectedPurchaseId = null;
                        _purchaseItems = [];
                      });
                      _loadSupplierPurchases();
                    },
                    validator: (v) =>
                        v == null ? 'supplier_required'.tr() : null,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 16),
                  // ✅ المستودع
                  _buildDropdown<String>(
                    value: _selectedWarehouseId,
                    label: 'warehouse'.tr(),
                    icon: Icons.warehouse,
                    items: [
                      DropdownMenuItem<String>(
                        value: null,
                        child: Text('select_warehouse'.tr()),
                      ),
                      ..._warehouses.map((w) => DropdownMenuItem<String>(
                            value: w.id,
                            child: Text(w.name),
                          )),
                    ],
                    onChanged: (v) => setState(() => _selectedWarehouseId = v),
                    validator: (v) =>
                        v == null ? 'warehouse_required'.tr() : null,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 16),
                  // ✅ الفترة المالية
                  _buildDropdown<String>(
                    value: _selectedPeriodId,
                    label: 'fiscal_period'.tr(),
                    icon: Icons.calendar_month,
                    items: [
                      DropdownMenuItem<String>(
                        value: null,
                        child: Text('select_period'.tr()),
                      ),
                      ..._periods.map((p) => DropdownMenuItem<String>(
                            value: p.id,
                            child: Text(p.fullName),
                          )),
                    ],
                    onChanged: (v) => setState(() => _selectedPeriodId = v),
                    validator: (v) => v == null ? 'period_required'.tr() : null,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 16),
                  // ✅ فاتورة الشراء الأصلية
                  _buildDropdown<String>(
                    value: _selectedPurchaseId,
                    label: 'original_purchase_invoice'.tr(),
                    icon: Icons.receipt,
                    items: [
                      DropdownMenuItem<String>(
                        value: null,
                        child: Text('select_invoice'.tr()),
                      ),
                      ..._purchases.map((p) => DropdownMenuItem<String>(
                            value: p.id,
                            child: Text(
                                '${p.purchaseNumber} - ${p.formattedTotal}'),
                          )),
                    ],
                    onChanged: (v) {
                      setState(() {
                        _selectedPurchaseId = v;
                        _purchaseItems = [];
                      });
                      _loadPurchaseItems();
                    },
                    validator: (v) =>
                        v == null ? 'invoice_required'.tr() : null,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 16),
                  // ✅ منتجات الفاتورة
                  if (_purchaseItems.isNotEmpty)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'invoice_products'.tr(),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ..._purchaseItems.map((item) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              color:
                                  isDark ? ThemeHelper.darkCard : Colors.white,
                              child: ListTile(
                                title: Text(
                                  item.product?.displayName ??
                                      item.productName ??
                                      'no_product'.tr(),
                                  style: TextStyle(
                                    color:
                                        isDark ? Colors.white : Colors.black87,
                                  ),
                                ),
                                subtitle: Text(
                                  '${'quantity'.tr()}: ${item.displayQuantityLabel} × ${settings.formatMoneyWithDisplayCurrency(item.displayUnitPrice)}',
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey[600],
                                  ),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.add_circle,
                                      color: Colors.green),
                                  onPressed: () => _addReturnItem(item),
                                  tooltip: 'add'.tr(),
                                ),
                              ),
                            )),
                      ],
                    ),
                  const SizedBox(height: 16),
                  // ✅ منتجات المرتجع
                  if (_returnItems.isNotEmpty)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'return_products'.tr(),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${_returnItems.length} ${'items'.tr()}',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ..._returnItems.asMap().entries.map((e) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              color:
                                  isDark ? ThemeHelper.darkCard : Colors.white,
                              child: ListTile(
                                title: Text(
                                  e.value.product?.displayName ??
                                      e.value.productName ??
                                      'no_product'.tr(),
                                  style: TextStyle(
                                    color:
                                        isDark ? Colors.white : Colors.black87,
                                  ),
                                ),
                                subtitle: Text(
                                  '${'quantity'.tr()}: ${e.value.displayQuantityLabel} × ${settings.formatMoneyWithDisplayCurrency(e.value.displayUnitPrice)}',
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey[600],
                                  ),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete,
                                      color: Colors.red),
                                  onPressed: () => _removeReturnItem(e.key),
                                  tooltip: 'delete'.tr(),
                                ),
                              ),
                            )),
                      ],
                    ),
                  const SizedBox(height: 16),
                  // ✅ ملخص المرتجع (مع العملة المعروضة)
                  if (_returnItems.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color:
                            Colors.blue.withValues(alpha: isDark ? 0.2 : 0.05),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color:
                              Colors.blue.withValues(alpha: isDark ? 0.4 : 0.2),
                        ),
                      ),
                      child: Column(
                        children: [
                          _buildSummaryRow(
                            'subtotal'.tr(),
                            settings.formatMoney(displaySubtotal),
                            isDark: isDark,
                          ),
                          _buildSummaryRow(
                            'discount'.tr(),
                            '-${settings.formatMoney(displayDiscount)}',
                            isNeg: true,
                            isDark: isDark,
                          ),
                          _buildSummaryRow(
                            'tax'.tr(),
                            settings.formatMoney(displayTax),
                            isDark: isDark,
                          ),
                          Divider(
                            color: isDark ? Colors.grey[600] : Colors.grey[300],
                          ),
                          _buildSummaryRow(
                            'total'.tr(),
                            settings.formatMoney(displayTotal),
                            isBold: true,
                            isDark: isDark,
                          ),
                          if (!_isBaseCurrency)
                            _buildSummaryRow(
                              'base_amount'.tr(),
                              settings.formatMoney(displayBaseTotal),
                              isDark: isDark,
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  // ✅ سبب المرتجع
                  _buildTextField(
                    controller: _reasonController,
                    label: 'return_reason'.tr(),
                    icon: Icons.description,
                    maxLines: 3,
                    isDark: isDark,
                    primaryColor: pc,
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
                  // ✅ زر الحفظ
                  ElevatedButton(
                    onPressed: _isSaving ? null : _updateReturn,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: pc,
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
                        : Text(
                            'save_changes'.tr(),
                            style: const TextStyle(
                              fontSize: 18,
                              color: Colors.white,
                            ),
                          ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          if (_isLoading)
            Container(
              color: Colors.black.withValues(alpha: 0.3),
              child: Center(child: CircularProgressIndicator(color: pc)),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // 🧩 دوال بناء الواجهة
  // ============================================================

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool readOnly = false,
    VoidCallback? onTap,
    String? Function(String?)? validator,
    int maxLines = 1,
    required bool isDark,
    required Color primaryColor,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      maxLines: maxLines,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: isDark ? Colors.grey[400] : null),
        prefixIcon: Icon(icon, color: isDark ? Colors.grey[400] : null),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: primaryColor, width: 2),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      onTap: onTap,
      validator: validator,
    );
  }

  Widget _buildDropdown<T>({
    required T? value,
    required String label,
    required IconData icon,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
    String? Function(T?)? validator,
    required bool isDark,
  }) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: isDark ? Colors.grey[400] : null),
        prefixIcon: Icon(icon, color: isDark ? Colors.grey[400] : null),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
          ),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      items: items,
      onChanged: onChanged,
      validator: validator,
    );
  }

  Widget _buildSummaryRow(
    String label,
    String value, {
    bool isNeg = false,
    bool isBold = false,
    required bool isDark,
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
            value,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color:
                  isNeg ? Colors.red : (isDark ? Colors.white : Colors.black87),
            ),
          ),
        ],
      ),
    );
  }
}
