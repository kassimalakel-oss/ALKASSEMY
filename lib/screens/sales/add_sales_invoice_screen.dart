// lib/screens/sales/add_sales_invoice_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/permission_provider.dart';
import '../../providers/currency_provider.dart';
import '../../providers/filter_provider.dart';
import '../../services/auth_service.dart';
import '../../services/sales_service.dart';
import '../../services/stock_movement_service.dart';
import '../../services/party_service.dart';
import '../../services/warehouse_service.dart';
import '../../services/product_service.dart';
import '../../services/tax_service.dart';
import '../../services/branch_service.dart';
import '../../services/barcode_service.dart';
import '../../services/exchange_rate_service.dart';
import '../../services/cash_box_service.dart';
import '../../services/cost_center_service.dart';
import '../../services/period_service.dart';
import '../../models/party_model.dart';
import '../../models/warehouse_model.dart';
import '../../models/product_model.dart';
import '../../models/product_uom_model.dart';
import '../../screens/products/product_uom_selection_screen.dart';
import '../../models/branch_model.dart';
import '../../models/sales_invoice_item_model.dart';
import '../../models/tax_setting_model.dart';
import '../../models/sales_invoice_model.dart';
import '../../models/cash_box_model.dart';
import '../../models/cost_center_model.dart';
import '../../models/fiscal_period_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import '../products/barcode_scanner_screen.dart';

class AddSalesInvoiceScreen extends StatefulWidget {
  const AddSalesInvoiceScreen({super.key});

  @override
  State<AddSalesInvoiceScreen> createState() => _AddSalesInvoiceScreenState();
}

class _AddSalesInvoiceScreenState extends State<AddSalesInvoiceScreen>
    with WidgetsBindingObserver {
  // ============================================================
  // المتغيرات والتحكم
  // ============================================================
  final _formKey = GlobalKey<FormState>();
  final _notesController = TextEditingController();
  final _dateController = TextEditingController();
  final _dueDateController = TextEditingController();
  final _paidAmountController = TextEditingController();
  final _partySearchController = TextEditingController();
  final _barcodeSearchController = TextEditingController();
  final FocusNode _partyFocusNode = FocusNode();
  final FocusNode _barcodeSearchFocusNode = FocusNode();

  // الخدمات
  final BarcodeService _barcodeService = BarcodeService();
  final SalesService _salesService = SalesService();
  final StockMovementService _stockMovementService = StockMovementService();
  final PartyService _partyService = PartyService();
  final WarehouseService _warehouseService = WarehouseService();
  final ProductService _productService = ProductService();
  final Map<String, Future<List<ProductUomModel>>> _productUomFutures = {};
  final TaxService _taxService = TaxService();
  final BranchService _branchService = BranchService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();
  final CashBoxService _cashBoxService = CashBoxService();
  final CostCenterService _costCenterService = CostCenterService();
  final PeriodService _periodService = PeriodService();

  // ============================================================
  // المتغيرات الأساسية للبيانات
  // ============================================================
  DateTime _selectedDate = DateTime.now();
  DateTime? _dueDate;
  String? _selectedPartyId;
  String? _selectedPartyName;
  String? _selectedBranchId;
  String? _selectedWarehouseId;
  String _paymentMethod = 'cash';
  double _paidAmount = 0;
  String _paymentStatus = 'paid';
  double _discountPercent = 0;
  double _taxRate = 0;
  String? _selectedTaxId;
  String _selectedCurrency = 'USD';
  double _exchangeRate = 1.0;
  final double _bonusPercent = 0;
  final double _bonusAmount = 0;
  final String _bonusType = 'percent';

  // الفلاتر
  String? _selectedPeriodId;
  String? _selectedCashBoxId;
  String? _selectedCostCenterId;

  // أرصدة المنتجات للمخزن المختار
  final Map<String, double> _stockBalances = {};

  // ============================================================
  // القوائم
  // ============================================================
  List<Map<String, dynamic>> _currencies = [];
  List<TaxSettingModel> _taxSettings = [];
  final List<SalesInvoiceItemModel> _items = [];
  List<PartyModel> _parties = [];
  List<WarehouseModel> _warehouses = [];
  List<ProductModel> _products = [];
  List<BranchModel> _branches = [];
  List<FiscalPeriodModel> _periods = [];
  List<CashBoxModel> _cashBoxes = [];
  List<CostCenterModel> _costCenters = [];

  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  String? _companyId;
  String? _baseCurrencyCode;

  final List<TextEditingController> _quantityControllers = [];
  final List<TextEditingController> _priceControllers = [];
  final List<TextEditingController> _discountControllers = [];

  // ============================================================
  // دورة الحياة
  // ============================================================
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dateController.text = _formatDate(_selectedDate);
    _paidAmountController.text = '0';
    _buildCurrencyList();
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notesController.dispose();
    _dateController.dispose();
    _dueDateController.dispose();
    _paidAmountController.dispose();
    _partySearchController.dispose();
    _partyFocusNode.dispose();
    _barcodeSearchController.dispose();
    _barcodeSearchFocusNode.dispose();
    for (var c in _quantityControllers) {
      c.dispose();
    }
    for (var c in _priceControllers) {
      c.dispose();
    }
    for (var c in _discountControllers) {
      c.dispose();
    }
    super.dispose();
  }

  // ============================================================
  // الدوال المساعدة
  // ============================================================
  void _buildCurrencyList() {
    _currencies = [
      {'code': 'USD', 'name': 'tr_local_8f18ae'.tr(), 'symbol': '\$'},
      {'code': 'SAR', 'name': 'tr_local_69582c'.tr(), 'symbol': '_pdf_fragment_0129'.tr()},
      {'code': 'YER', 'name': 'tr_local_c52e48'.tr(), 'symbol': '﷼'},
      {'code': 'AED', 'name': 'tr_local_e8b3c7'.tr(), 'symbol': 'tr_local_9f8d2c'.tr()},
      {'code': 'EGP', 'name': 'tr_local_214423'.tr(), 'symbol': 'tr_local_3c1111'.tr()},
      {'code': 'EUR', 'name': 'tr_local_a3e54b'.tr(), 'symbol': '€'},
      {'code': 'GBP', 'name': 'tr_local_cd7b59'.tr(), 'symbol': '£'},
      {'code': 'KWD', 'name': 'tr_local_6fa9aa'.tr(), 'symbol': 'tr_local_e560a3'.tr()},
    ];
  }

  String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  String get _currencySymbol =>
      SalesInvoiceModel.getCurrencySymbol(_selectedCurrency);

  bool get _isBaseCurrency => _selectedCurrency == _baseCurrencyCode;

  double _convertPrice(double priceInBaseCurrency) {
    if (_isBaseCurrency || _exchangeRate <= 0) return priceInBaseCurrency;
    return priceInBaseCurrency * _exchangeRate;
  }

  // ============================================================
  // ✅ جديد: دوال فحص الصلاحية
  // ============================================================
  bool _isExpired(DateTime? expiry) {
    if (expiry == null) return false;
    return expiry.isBefore(DateTime.now());
  }

  bool _isExpiringSoon(DateTime? expiry) {
    if (expiry == null) return false;
    final days = expiry.difference(DateTime.now()).inDays;
    return days >= 0 && days < 30;
  }

  int _daysRemaining(DateTime? expiry) {
    if (expiry == null) return 0;
    return expiry.difference(DateTime.now()).inDays;
  }

  Color _getExpiryColor(DateTime? expiry) {
    if (expiry == null) return Colors.grey;
    if (_isExpired(expiry)) return Colors.red;
    if (_isExpiringSoon(expiry)) return Colors.orange;
    return Colors.green;
  }

  String _getExpiryStatusText(DateTime? expiry) {
    if (expiry == null) return 'no_expiry'.tr();
    if (_isExpired(expiry)) {
      final days = _daysRemaining(expiry).abs();
      return '${'expired'.tr()} ($days ${'days_ago'.tr()})';
    }
    if (_isExpiringSoon(expiry)) {
      final days = _daysRemaining(expiry);
      return '$days ${'days_remaining'.tr()}';
    }
    return 'valid'.tr();
  }

  // ============================================================
  // جلب أرصدة المخزن المختار
  // ============================================================
  Future<void> _loadStockBalances() async {
    if (_companyId == null ||
        _selectedWarehouseId == null ||
        _products.isEmpty) {
      return;
    }
    final Map<String, double> tmp = {};
    for (final p in _products) {
      if (p.id == null) continue;
      try {
        tmp[p.id!] = await _stockMovementService.getWarehouseBalance(
          productId: p.id!,
          warehouseId: _selectedWarehouseId!,
          companyId: _companyId!,
        );
      } catch (_) {
        tmp[p.id!] = 0;
      }
    }
    if (mounted) {
      setState(() => _stockBalances
        ..clear()
        ..addAll(tmp));
    }
  }

  double _availableQty(String? productId) =>
      productId == null ? 0 : (_stockBalances[productId] ?? 0);

  // ============================================================
  // حساب المبالغ
  // ============================================================
  double get _subtotal =>
      _items.fold(0, (s, i) => s + (i.quantity * i.unitPrice));
  double get _discountAmount => _subtotal * (_discountPercent / 100);
  double get _afterDiscount => _subtotal - _discountAmount;
  double get _calculatedBonusAmount => _bonusType == 'fixed'
      ? _bonusAmount
      : _afterDiscount * (_bonusPercent / 100);
  double get _afterBonus => _afterDiscount - _calculatedBonusAmount;
  double get _calculatedTaxAmount => _afterBonus * (_taxRate / 100);
  double get _totalAmount => _afterBonus + _calculatedTaxAmount;
  double get _remainingAmount => _totalAmount - _paidAmount;
  // ============================================================
  // ✅ الإصلاح 1: تصفير paidAmount عند credit
  // ============================================================
  void _syncPaymentValues() {
    if (_paymentMethod == 'credit') {
      _paidAmount = 0;
      _paidAmountController.text = '0';
      _paymentStatus = 'unpaid';
    } else if (_paymentMethod == 'cash' ||
        _paymentMethod == 'bank' ||
        _paymentMethod == 'check') {
      _paidAmount = _totalAmount;
      _paidAmountController.text = _totalAmount.toStringAsFixed(2);
      _paymentStatus = 'paid';
    }
  }

  // ============================================================
  // ✅ الإصلاح 2: احترام paymentMethod
  // ============================================================
  void _updatePaymentStatus() {
    if (_paymentMethod == 'credit') {
      _paymentStatus = _paidAmount <= 0
          ? 'unpaid'
          : (_paidAmount >= _totalAmount ? 'paid' : 'partial');
    } else {
      _paymentStatus = _paidAmount >= _totalAmount ? 'paid' : 'partial';
    }
  }

  // ============================================================
  // تحميل البيانات
  // ============================================================
  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final filterProvider =
          Provider.of<FilterProvider>(context, listen: false);
      final currencyProvider =
          Provider.of<CurrencyProvider>(context, listen: false);

      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;
      if (companyId == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      _companyId = companyId;

      _selectedPeriodId = filterProvider.selectedPeriod?.id;
      _selectedCashBoxId = filterProvider.selectedCashBox?.id;
      _selectedCostCenterId = filterProvider.selectedCostCenter?.id;

      await currencyProvider.initialize(companyId: companyId);
      _baseCurrencyCode = currencyProvider.baseCurrency?.code;

      final results = await Future.wait([
        _branchService.getBranches(companyId),
        _partyService.getPartiesForSales(companyId),
        _warehouseService.getWarehouses(companyId),
        _productService.getProducts(companyId),
        _taxService.getActiveTaxSettings(companyId),
        _periodService.getOpenPeriods(companyId),
        _cashBoxService.getActiveCashBoxes(companyId),
        _costCenterService.getActiveCostCenters(companyId),
      ]);

      if (!mounted) return;

      setState(() {
        _branches = results[0] as List<BranchModel>;
        _parties = results[1] as List<PartyModel>;
        _warehouses = results[2] as List<WarehouseModel>;
        _products = results[3] as List<ProductModel>;
        _taxSettings = results[4] as List<TaxSettingModel>;
        _periods = results[5] as List<FiscalPeriodModel>;
        _cashBoxes = results[6] as List<CashBoxModel>;
        _costCenters = results[7] as List<CostCenterModel>;

        if (_branches.isNotEmpty && _selectedBranchId == null) {
          _selectedBranchId = _branches.first.id;
        }
        if (_warehouses.isNotEmpty && _selectedWarehouseId == null) {
          _warehouses.sort(
              (a, b) => (b.isDefault ? 1 : 0).compareTo(a.isDefault ? 1 : 0));
          _selectedWarehouseId = _warehouses.first.id;
        }
        if (_taxSettings.isNotEmpty && _selectedTaxId == null) {
          final d = _taxSettings.firstWhere((t) => t.isDefault,
              orElse: () => _taxSettings.first);
          _selectedTaxId = d.id;
          _taxRate = d.rate;
        }

        if (_cashBoxes.isNotEmpty && _selectedCashBoxId == null) {
          final defaultBox = _cashBoxes.firstWhere(
            (b) => b.isDefault,
            orElse: () => _cashBoxes.first,
          );
          _selectedCashBoxId = defaultBox.id;
        }

        if (_periods.isNotEmpty && _selectedPeriodId == null) {
          final currentP = _periods.firstWhere(
            (p) => p.isOpen,
            orElse: () => _periods.first,
          );
          _selectedPeriodId = currentP.id;
        }

        _selectedCurrency = _baseCurrencyCode ?? 'USD';
        _isLoading = false;
      });

      await _loadStockBalances();
      await _loadExchangeRate(_baseCurrencyCode ?? 'USD');
    } catch (e) {
      debugPrint('Error loading data: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadExchangeRate(String currencyCode) async {
    if (_companyId == null || _baseCurrencyCode == null) return;
    if (_isBaseCurrency) {
      if (mounted) setState(() => _exchangeRate = 1.0);
      return;
    }
    try {
      final rate = await _exchangeRateService.getExchangeRateValue(
        fromCurrencyCode: _baseCurrencyCode!,
        toCurrencyCode: currencyCode,
        companyId: _companyId!,
      );
      if (rate == null || !rate.isFinite || rate <= 0) {
        throw StateError('offline_exchange_rate_missing'.tr());
      }
      if (mounted) setState(() => _exchangeRate = rate);
    } catch (e) {
      debugPrint('Error loading exchange rate: $e');
      if (mounted) {
        setState(() {
          _selectedCurrency = _baseCurrencyCode!;
          _exchangeRate = 1.0;
          _error = 'offline_exchange_rate_missing'.tr();
        });
      }
    }
  }

  Future<void> _onCurrencyChanged(String? code) async {
    if (code == null || code == _selectedCurrency) return;
    setState(() => _selectedCurrency = code);
    await _loadExchangeRate(code);
    _updateAllProductPrices();
  }

  void _updateAllProductPrices() async {
    for (int i = 0; i < _items.length; i++) {
      final item = _items[i];
      final productId = item.productId;
      if (productId == null) continue;
      try {
        final product = _products.firstWhere((p) => p.id == productId);
        final units = await _getProductUoms(productId);
        ProductUomModel? selectedUnit;
        for (final unit in units) {
          if (unit.id == item.selectedUnitId) {
            selectedUnit = unit;
            break;
          }
        }
        final factor = item.unitFactorToBase ?? 1;
        final selectedPrice = selectedUnit?.sellingPrice != null
            ? _convertPrice(selectedUnit!.sellingPrice!)
            : _convertPrice(product.sellingPrice) * factor;
        if (!mounted || i >= _items.length || _items[i].productId != productId) continue;
        _priceControllers[i].text = selectedPrice.toStringAsFixed(4);
        _updateItem(i, unitPrice: selectedPrice);
      } catch (_) {}
    }
  }

  // ============================================================
  // إدارة وحدات القياس
  // ============================================================
  Future<List<ProductUomModel>> _getProductUoms(String productId) {
    final companyId = _companyId;
    if (companyId == null) return Future.value(const []);
    return _productUomFutures.putIfAbsent(
      productId,
      () => _productService.getProductUnits(
        productId,
        companyId: companyId,
        activeOnly: true,
      ),
    );
  }

  void _changeItemUnit(int index, ProductUomModel unit) {
    if (index < 0 || index >= _items.length || unit.factorToBase <= 0) return;
    final old = _items[index];
    final factor = unit.factorToBase;
    // On the first selection, the default quantity is one selected package.
    // When switching an already-selected UoM, preserve the stock quantity.
    final selectedQuantity = ProductUomLineConversion.selectedQuantity(
      currentBaseQuantity: old.quantity,
      currentSelectedQuantity: old.selectedQuantity ?? old.quantity,
      alreadyHasSelectedUnit: old.selectedUnitId != null ||
          (double.tryParse(_quantityControllers[index].text.trim()) ?? 1) != 1,
      factorToBase: factor,
    );
    final baseQuantity = ProductUomLineConversion.baseQuantity(
      selectedQuantity: selectedQuantity,
      factorToBase: factor,
    );
    final selectedPrice = unit.sellingPrice != null
        ? _convertPrice(unit.sellingPrice!)
        : old.unitPrice * factor;
    final basePrice = ProductUomLineConversion.baseUnitPrice(
      selectedUnitPrice: selectedPrice,
      factorToBase: factor,
    );
    setState(() {
      _items[index] = SalesInvoiceItemModel(
        invoiceId: old.invoiceId,
        productId: old.productId,
        productName: old.productName,
        quantity: baseQuantity,
        unitPrice: basePrice,
        discountPercent: old.discountPercent,
        discountAmount: old.discountAmount,
        taxRate: old.taxRate,
        taxAmount: old.taxAmount,
        total: old.total,
        costPerUnitBase: old.costPerUnitBase,
        costCurrencyCode: old.costCurrencyCode,
        createdAt: old.createdAt,
        expiryDate: old.expiryDate,
        selectedUnitId: unit.id,
        selectedUnitName: unit.name,
        selectedQuantity: selectedQuantity,
        unitFactorToBase: factor,
      );
      _quantityControllers[index].text = selectedQuantity.toStringAsFixed(4);
      _priceControllers[index].text = selectedPrice.toStringAsFixed(4);
      _syncPaymentValues();
    });
  }

  // ============================================================
  // إدارة المنتجات
  // ============================================================
  Future<void> _handleProductSelected(int index, String? productId) async {
    _updateItem(index, productId: productId);
    await _openProductUomSelection(index);
  }

  /// Opens the product catalogue unit picker without resetting the invoice line.
  Future<void> _openProductUomSelection(int index) async {
    if (index < 0 || index >= _items.length || _companyId == null) return;
    final productId = _items[index].productId;
    if (productId == null) return;
    try {
      final units = await _getProductUoms(productId);
      if (!mounted || index >= _items.length || _items[index].productId != productId) return;
      final product = _products.firstWhere((item) => item.id == productId);
      final selected = await Navigator.of(context).push<ProductUomModel>(
        MaterialPageRoute(
          builder: (_) => ProductUomSelectionScreen(
            productName: product.displayName,
            baseUnitName: product.unit,
            units: units,
            transactionType: ProductUomTransactionType.sale,
            currencySymbol: _currencySymbol,
            convertPrice: _convertPrice,
          ),
        ),
      );
      if (selected != null && mounted && index < _items.length && _items[index].productId == productId) {
        _changeItemUnit(index, selected);
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  void _addItem() {
    setState(() {
      _items.add(SalesInvoiceItemModel(
        invoiceId: '',
        productId: null,
        productName: null,
        quantity: 1,
        unitPrice: 0,
        discountPercent: 0,
        taxRate: _taxRate,
        createdAt: DateTime.now(),
        expiryDate: null,
      ));
      _quantityControllers.add(TextEditingController(text: '1'));
      _priceControllers.add(TextEditingController(text: '0'));
      _discountControllers.add(TextEditingController(text: '0'));
      _syncPaymentValues();
    });
  }

  void _removeItem(int i) {
    setState(() {
      _items.removeAt(i);
      _quantityControllers[i].dispose();
      _priceControllers[i].dispose();
      _discountControllers[i].dispose();
      _quantityControllers.removeAt(i);
      _priceControllers.removeAt(i);
      _discountControllers.removeAt(i);
      _syncPaymentValues();
    });
  }

  void _updateItem(
    int i, {
    String? productId,
    double? quantity,
    double? unitPrice,
    double? discountPercent,
    double? taxRate,
  }) {
    setState(() {
      final old = _items[i];
      String? pid = old.productId, pn = old.productName;
      double up = old.unitPrice, qty = old.quantity;
      double factor = old.unitFactorToBase ?? 1;
      double selectedQty = old.selectedQuantity ?? old.quantity;
      String? selectedUnitId = old.selectedUnitId;
      String? selectedUnitName = old.selectedUnitName;
      DateTime? expiry = old.expiryDate;

      if (productId != null) {
        final p = _products.firstWhere((x) => x.id == productId);
        pid = productId;
        pn = p.displayName;
        up = _convertPrice(p.sellingPrice);
        qty = old.quantity;
        factor = 1;
        selectedQty = qty;
        selectedUnitId = null;
        selectedUnitName = null;
        // ✅ جديد: اسحب تاريخ الانتهاء من المنتج
        expiry = p.expiryDate;
        _priceControllers[i].text = up.toStringAsFixed(2);
        _quantityControllers[i].text = qty.toStringAsFixed(0);
      }
      if (unitPrice != null) {
        up = unitPrice / factor;
        _priceControllers[i].text = unitPrice.toStringAsFixed(4);
      }
      if (quantity != null) {
        selectedQty = quantity;
        qty = quantity * factor;
        _quantityControllers[i].text = quantity.toStringAsFixed(4);
      }
      if (discountPercent != null) {
        _discountControllers[i].text = discountPercent.toStringAsFixed(2);
      }

      _items[i] = SalesInvoiceItemModel(
        invoiceId: old.invoiceId,
        productId: pid,
        productName: pn,
        quantity: qty,
        unitPrice: up,
        discountPercent: discountPercent ?? old.discountPercent,
        taxRate: taxRate ?? old.taxRate,
        discountAmount: old.discountAmount,
        taxAmount: old.taxAmount,
        total: old.total,
        createdAt: old.createdAt,
        expiryDate: expiry,
        selectedUnitId: selectedUnitId,
        selectedUnitName: selectedUnitName,
        selectedQuantity: selectedUnitId == null ? null : selectedQty,
        unitFactorToBase: selectedUnitId == null ? null : factor,
      );

      _syncPaymentValues();
    });
  }

  // ============================================================
  // البحث بالباركود — مع سحب تاريخ الانتهاء تلقائياً
  // ============================================================
  Future<void> _searchAndAddByBarcode(String barcode) async {
    if (barcode.isEmpty || _companyId == null) return;
    final cleanBarcode = barcode.trim().replaceAll(RegExp(r'\s+'), '');

    final product = await _barcodeService.findByBarcode(
      companyId: _companyId!,
      barcode: cleanBarcode,
    );

    if (!mounted) return;

    // A packaging barcode resolves to one selected selling unit, while the
    // line quantity and price remain normalized to the stock base unit.
    if (product == null) {
      final unit = await _productService.findProductUnitByBarcode(
        companyId: _companyId!,
        barcode: cleanBarcode,
      );
      if (!mounted) return;
      if (unit != null) {
        ProductModel? fullProduct;
        for (final candidate in _products) {
          if (candidate.id == unit.productId) {
            fullProduct = candidate;
            break;
          }
        }
        if (fullProduct == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('barcode_not_found'.tr()), backgroundColor: Colors.red),
          );
          return;
        }
        final matchedProduct = fullProduct;
        final factor = unit.factorToBase;
        final available = _availableQty(unit.productId);
        if (available + 0.000001 < factor) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('❌ ${fullProduct.displayName} — ${'tr_local_a9b1af'.tr()}'),
              backgroundColor: Colors.orange,
            ),
          );
          return;
        }
        final selectedPrice = _convertPrice(
          unit.sellingPrice ?? (fullProduct.sellingPrice * factor),
        );
        final basePrice = selectedPrice / factor;
        setState(() {
          _items.add(SalesInvoiceItemModel(
            invoiceId: '',
            productId: matchedProduct.id,
            productName: matchedProduct.displayName,
            quantity: factor,
            unitPrice: basePrice,
            discountPercent: 0,
            taxRate: _taxRate,
            createdAt: DateTime.now(),
            expiryDate: matchedProduct.expiryDate,
            selectedUnitId: unit.id,
            selectedUnitName: unit.name,
            selectedQuantity: 1,
            unitFactorToBase: factor,
          ));
          _quantityControllers.add(TextEditingController(text: '1'));
          _priceControllers.add(TextEditingController(text: selectedPrice.toStringAsFixed(4)));
          _discountControllers.add(TextEditingController(text: '0'));
          _barcodeSearchController.clear();
          _syncPaymentValues();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'product_added'.tr()}: ${matchedProduct.displayName}'), backgroundColor: Colors.green),
        );
        return;
      }
    }

    if (product != null) {
      final available = _availableQty(product.productId);
      if (available <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ ${product.productName} — '
                'tr_local_a9b1af'.tr()),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
      final convertedPrice = _convertPrice(product.sellingPrice ?? 0);

      // ✅ جديد: ابحث عن المنتج الكامل لسحب تاريخ الانتهاء
      DateTime? expiryDate;
      try {
        final fullProduct =
            _products.firstWhere((p) => p.id == product.productId);
        expiryDate = fullProduct.expiryDate;
      } catch (_) {
        expiryDate = null;
      }

      // ✅ تحذير إذا كان المنتج منتهي الصلاحية
      if (_isExpired(expiryDate)) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.error, color: Colors.red),
                const SizedBox(width: 8),
                Text('warning'.tr()),
              ],
            ),
            content: Text(
              '⚠️ ${product.productName}\n'
              '${'expired'.tr()} — ${_formatDate(expiryDate!)}\n\n'
              'tr_local_6b833e'.tr(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('cancel'.tr()),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                child: Text('continue_anyway'.tr()),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      }

      setState(() {
        _items.add(SalesInvoiceItemModel(
          invoiceId: '',
          productId: product.productId,
          productName: product.productName,
          quantity: 1,
          unitPrice: convertedPrice,
          discountPercent: 0,
          taxRate: _taxRate,
          createdAt: DateTime.now(),
          expiryDate: expiryDate, // ✅ تمرير التاريخ
        ));
        _quantityControllers.add(TextEditingController(text: '1'));
        _priceControllers.add(
            TextEditingController(text: convertedPrice.toStringAsFixed(2)));
        _discountControllers.add(TextEditingController(text: '0'));
        _barcodeSearchController.clear();
        _syncPaymentValues();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                'barcode_product_available'.tr(args: [product.productName, available.toStringAsFixed(0)])),
            backgroundColor: Colors.green),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('barcode_not_registered'.tr(args: [cleanBarcode])),
            backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _openBarcodeScanner() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (result != null && result.isNotEmpty && mounted) {
      _barcodeSearchController.text = result;
      _searchAndAddByBarcode(result);
    }
  }

  // ============================================================
  // اختيار التواريخ
  // ============================================================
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

  Future<void> _selectDueDate() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final p = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? _selectedDate.add(const Duration(days: 30)),
      firstDate: _selectedDate,
      lastDate: DateTime(2030),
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
        _dueDate = p;
        _dueDateController.text = _formatDate(p);
      });
    }
  }

  // ============================================================
  // ✅ جديد: نافذة تأكيد البيع مع المنتجات المنتهية
  // ============================================================
  Future<bool> _confirmExpiredItems() async {
    final expiredItems = _items
        .where((i) => i.expiryDate != null && _isExpired(i.expiryDate))
        .toList();

    if (expiredItems.isEmpty) return true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.error, color: Colors.red, size: 28),
            const SizedBox(width: 8),
            Text('warning'.tr(),
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'expired_products_in_invoice'.tr(args: ['${expiredItems.length}']),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ...expiredItems.map((i) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        const Icon(Icons.circle, size: 6, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${i.productName} — ${_formatDate(i.expiryDate!)}',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.red),
                          ),
                        ),
                      ],
                    ),
                  )),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: Colors.orange, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'tr_local_d7e5d2'.tr(),
                        style: const TextStyle(fontSize: 11, color: Colors.orange),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'tr_local_eab2b7'.tr(),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: Text('continue_anyway'.tr()),
          ),
        ],
      ),
    );

    return confirmed == true;
  }

  // ============================================================
  // ✅ جديد: نافذة تحذير المنتجات القريبة من الانتهاء
  // ============================================================
  Future<bool> _confirmExpiringSoonItems() async {
    final soonItems = _items
        .where((i) =>
            i.expiryDate != null &&
            _isExpiringSoon(i.expiryDate) &&
            !_isExpired(i.expiryDate))
        .toList();

    if (soonItems.isEmpty) return true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.schedule, color: Colors.orange, size: 28),
            const SizedBox(width: 8),
            Text('warning'.tr()),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'products_near_expiry_in_invoice'.tr(args: ['${soonItems.length}']),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ...soonItems.map((i) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        const Icon(Icons.circle, size: 6, color: Colors.orange),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${i.productName} — ${_formatDate(i.expiryDate!)} (${_daysRemaining(i.expiryDate)} ${'days_remaining'.tr()})',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.orange),
                          ),
                        ),
                      ],
                    ),
                  )),
              const SizedBox(height: 12),
              Text(
                'tr_local_4681e0'.tr(),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange, foregroundColor: Colors.white),
            child: Text('continue'.tr()),
          ),
        ],
      ),
    );

    return confirmed == true;
  }

  // ============================================================
  // حفظ الفاتورة — مع التحقق من الصلاحية
  // ============================================================
  Future<void> _saveInvoice() async {
    if (!_formKey.currentState!.validate()) return;

    if (!Provider.of<PermissionProvider>(context, listen: false)
        .hasPermission('sales.create')) {
      _showPermissionDeniedMessage();
      return;
    }
    if (_selectedPartyId == null) {
      _showError('select_party'.tr());
      return;
    }
    if (_selectedWarehouseId == null) {
      _showError('select_warehouse'.tr());
      return;
    }
    if (_items.isEmpty) {
      _showError('add_at_least_one_product'.tr());
      return;
    }
    for (var item in _items) {
      if (item.productId == null) {
        _showError('select_product_all_lines'.tr());
        return;
      }
    }

    // تحقق محلي من الأرصدة
    final Map<String, double> requiredByProduct = {};
    for (var item in _items) {
      if (item.productId != null) {
        requiredByProduct[item.productId!] =
            (requiredByProduct[item.productId!] ?? 0) + item.quantity;
      }
    }
    for (final entry in requiredByProduct.entries) {
      final available = _availableQty(entry.key);
      if (available < entry.value) {
        String? name;
        try {
          name = _products.firstWhere((p) => p.id == entry.key).displayName;
        } catch (_) {}
        _showError('insufficient_stock_details'.tr(args: [name ?? '', available.toStringAsFixed(2), entry.value.toStringAsFixed(2)]));
        return;
      }
    }

    // التحقق المحاسبي للفاتورة النقدية
    if (_paymentMethod == 'cash' || _paymentMethod == 'bank') {
      if (_selectedCashBoxId == null || _selectedCashBoxId!.isEmpty) {
        _showError('tr_local_b49f7a'.tr());
        return;
      }
      if (_paidAmount < _totalAmount) {
        _showError(
            'cash_invoice_full_payment_required'.tr(args: [_totalAmount.toStringAsFixed(2)]));
        return;
      }
    }

    if (_paymentMethod == 'credit' && _dueDate == null) {
      _showError('select_due_date'.tr());
      return;
    }

    // ✅ جديد: التحقق من تاريخ الانتهاء — تحذير أولاً
    final expiredConfirmed = await _confirmExpiredItems();
    if (!expiredConfirmed) return;

    final soonConfirmed = await _confirmExpiringSoonItems();
    if (!soonConfirmed || !mounted) return;

    if (_isSaving) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      final userId = authService.currentUser?.id;
      if (companyId == null) throw Exception('company_required'.tr());

      if (_baseCurrencyCode == null || _baseCurrencyCode!.trim().isEmpty) {
        setState(() => _error = 'offline_base_currency_missing'.tr());
        return;
      }

      _syncPaymentValues();

      final invoice = await _salesService.createSalesInvoice(
        partyId: _selectedPartyId!,
        branchId: _selectedBranchId ?? '',
        warehouseId: _selectedWarehouseId!,
        date: _selectedDate,
        dueDate: _dueDate,
        items: _items,
        discountPercent: _discountPercent,
        taxRate: _taxRate,
        bonusPercent: _bonusType == 'percent' ? _bonusPercent : 0,
        bonusAmount: _bonusType == 'fixed' ? _bonusAmount : 0,
        currency: _selectedCurrency,
        exchangeRate: _exchangeRate,
        paymentMethod: _paymentMethod,
        paidAmount: _paidAmount,
        paymentStatus: _paymentStatus,
        notes: _notesController.text.isNotEmpty ? _notesController.text : null,
        companyId: companyId,
        userId: userId ?? '',
        periodId: _selectedPeriodId,
        cashBoxId: _selectedCashBoxId,
        costCenterId: _selectedCostCenterId,
        baseCurrencyCode: _baseCurrencyCode!,
      );

      if (!mounted) return;

      if (invoice != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('invoice_created'.tr(args: [invoice.invoiceNumber])),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
        final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
      } else {
        setState(() => _error = 'invoice_create_failed'.tr());
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('permission_denied_sales'.tr()),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showError(String msg) {
    setState(() => _error = msg);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ============================================================
  // واجهة المستخدم
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    const sc = ThemeHelper.secondaryColor;

    if (!permissionProvider.hasPermission('sales.create')) {
      return _buildPermissionDenied(isDark, pc);
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('new_sales_invoice'.tr()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.currency_exchange,
                    size: 14, color: Colors.white),
                const SizedBox(width: 4),
                Text(
                  '$_selectedCurrency ($_currencySymbol)',
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : ResponsivePageContent(child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // شريط العملة
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [pc, sc]),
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
                            child: const Icon(Icons.currency_exchange,
                                color: Colors.white, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$_selectedCurrency ($_currencySymbol)',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold),
                                ),
                                if (!_isBaseCurrency)
                                  Text(
                                    '1 $_selectedCurrency = ${_exchangeRate.toStringAsFixed(2)} $_baseCurrencyCode',
                                    style: const TextStyle(
                                        color: Colors.white70, fontSize: 11),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    _buildFilterBar(isDark),
                    const SizedBox(height: 16),

                    // بطاقة معلومات الفاتورة
                    Card(
                      color: isDark ? ThemeHelper.darkCard : Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            _buildTextField(
                              controller: _dateController,
                              label: '${'date'.tr()} *',
                              icon: Icons.calendar_today,
                              readOnly: true,
                              onTap: _selectDate,
                              validator: (v) => v == null || v.isEmpty
                                  ? 'required'.tr()
                                  : null,
                              isDark: isDark,
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildTextField(
                                    controller: _barcodeSearchController,
                                    label: 'barcode_search'.tr(),
                                    icon: Icons.qr_code,
                                    keyboardType: TextInputType.number,
                                    onChanged: (v) {
                                      if (v.length >= 8) {
                                        _searchAndAddByBarcode(v);
                                      }
                                    },
                                    isDark: isDark,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: Icon(Icons.qr_code_scanner,
                                      color: Colors.teal.shade700, size: 28),
                                  onPressed: _openBarcodeScanner,
                                  tooltip: 'scan_barcode'.tr(),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _buildClientSearchField(isDark),
                            const SizedBox(height: 16),
                            _buildDropdownField<String?>(
                              value: _selectedWarehouseId,
                              label: '${'warehouse'.tr()} *',
                              icon: Icons.warehouse,
                              items: [
                                DropdownMenuItem<String?>(
                                    value: null, child: Text('lbl_اختر_المستودع'.tr())),
                                ..._warehouses.map((w) =>
                                    DropdownMenuItem<String?>(
                                        value: w.id, child: Text(w.name))),
                              ],
                              onChanged: (v) async {
                                setState(() => _selectedWarehouseId = v);
                                await _loadStockBalances();
                              },
                              validator: (v) =>
                                  v == null ? 'required'.tr() : null,
                              isDark: isDark,
                            ),
                            const SizedBox(height: 16),
                            _buildDropdownField<String?>(
                              value: _selectedBranchId,
                              label: '${'branch'.tr()} *',
                              icon: Icons.store,
                              items: [
                                DropdownMenuItem<String?>(
                                    value: null, child: Text('filter_choose_branch'.tr())),
                                ..._branches.map((b) =>
                                    DropdownMenuItem<String?>(
                                        value: b.id,
                                        child: Text(b.displayName))),
                              ],
                              onChanged: (v) =>
                                  setState(() => _selectedBranchId = v),
                              validator: (v) =>
                                  v == null ? 'required'.tr() : null,
                              isDark: isDark,
                            ),
                            const SizedBox(height: 16),
                            _buildDropdownField<String>(
                              value: _selectedCurrency,
                              label: '${'currency'.tr()} *',
                              icon: Icons.currency_exchange,
                              items: _currencies
                                  .map((c) => DropdownMenuItem<String>(
                                        value: c['code'] as String,
                                        child:
                                            Text('${c['name']} (${c['code']})'),
                                      ))
                                  .toList(),
                              onChanged: _onCurrencyChanged,
                              validator: (v) =>
                                  v == null ? 'required'.tr() : null,
                              isDark: isDark,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // طريقة الدفع
                    Card(
                      color: isDark ? ThemeHelper.darkCard : Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('payment_method'.tr(),
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87)),
                            const SizedBox(height: 12),
                            SegmentedButton<String>(
                              segments: [
                                ButtonSegment(
                                    value: 'cash',
                                    label: Text('cash'.tr()),
                                    icon: const Icon(Icons.money)),
                                ButtonSegment(
                                    value: 'credit',
                                    label: Text('credit'.tr()),
                                    icon: const Icon(Icons.calendar_month)),
                                ButtonSegment(
                                    value: 'bank',
                                    label: Text('bank_transfer'.tr()),
                                    icon: const Icon(Icons.account_balance)),
                                ButtonSegment(
                                    value: 'check',
                                    label: Text('receipt'.tr()),
                                    icon: const Icon(Icons.receipt)),
                              ],
                              selected: {_paymentMethod},
                              onSelectionChanged: (v) => setState(() {
                                _paymentMethod = v.first;
                                _syncPaymentValues();
                              }),
                            ),
                            const SizedBox(height: 16),
                            if (_paymentMethod == 'credit')
                              _buildTextField(
                                controller: _dueDateController,
                                label: '${'due_date'.tr()} *',
                                icon: Icons.event,
                                readOnly: true,
                                onTap: _selectDueDate,
                                validator: (v) => v == null || v.isEmpty
                                    ? 'required'.tr()
                                    : null,
                                isDark: isDark,
                              )
                            else
                              _buildTextField(
                                controller: _paidAmountController,
                                label: 'paid_amount'.tr(),
                                icon: Icons.payments,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                suffixText: _currencySymbol,
                                onChanged: (v) {
                                  setState(() {
                                    _paidAmount = double.tryParse(v) ?? 0;
                                    _updatePaymentStatus();
                                  });
                                },
                                isDark: isDark,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // قسم المنتجات
                    Row(
                      children: [
                        Text('products'.tr(),
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87)),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${_stockBalances.values.where((q) => q > 0).length} ${'available_products'.tr()}',
                            style: TextStyle(
                                fontSize: 11, color: Colors.green.shade700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon:
                              const Icon(Icons.add_circle, color: Colors.green),
                          onPressed: _addItem,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_items.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(
                            child: Text('lbl_اضغط_لإضافة_منتج'.tr(),
                                style: TextStyle(
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey[600])),
                          ),
                        ),
                      ),
                    ...List.generate(
                      _items.length,
                      (i) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        // ✅ تمييز المنتجات المنتهية بخلفية حمراء
                        color: _items[i].expiryDate != null &&
                                _isExpired(_items[i].expiryDate)
                            ? Colors.red.withValues(alpha: 0.1)
                            : (isDark ? ThemeHelper.darkCard : Colors.white),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                      child: _buildSearchableProductDropdown(
                                          i, isDark)),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'uom_selected_unit'.tr(),
                                    icon: const Icon(Icons.inventory_2_outlined),
                                    color: ThemeHelper.primaryColor,
                                    onPressed: _items[i].productId == null
                                        ? null
                                        : () => _openProductUomSelection(i),
                                  ),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    icon: const Icon(Icons.delete,
                                        color: Colors.red),
                                    onPressed: () => _removeItem(i),
                                  ),
                                ],
                              ),
                              if (_items[i].productId != null)
                                FutureBuilder<List<ProductUomModel>>(
                                  future: _getProductUoms(_items[i].productId!),
                                  builder: (context, snapshot) {
                                    final units = snapshot.data ?? const <ProductUomModel>[];
                                    if (snapshot.connectionState != ConnectionState.done) {
                                      return const LinearProgressIndicator();
                                    }
                                    if (units.isEmpty) {
                                      final product = _products.firstWhere(
                                        (p) => p.id == _items[i].productId,
                                      );
                                      return InputDecorator(
                                        decoration: InputDecoration(
                                          labelText: 'uom_selected_unit'.tr(),
                                          border: const OutlineInputBorder(),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.scale, size: 18),
                                            const SizedBox(width: 8),
                                            Expanded(child: Text(product.unit)),
                                            Text(
                                              'uom_management_title'.tr(),
                                              style: Theme.of(context).textTheme.bodySmall,
                                            ),
                                          ],
                                        ),
                                      );
                                    }
                                    ProductUomModel? baseUnit;
                                    for (final unit in units) { if (unit.isBase) { baseUnit = unit; break; } }
                                    final selectedId = _items[i].selectedUnitId ?? baseUnit?.id;
                                    return DropdownButtonFormField<String>(
                                      key: ValueKey('${_items[i].productId}:$selectedId'),
                                      initialValue: units.any((u) => u.id == selectedId) ? selectedId : null,
                                      decoration: InputDecoration(labelText: 'uom_selected_unit'.tr(), border: const OutlineInputBorder()),
                                      items: units.where((unit) => unit.id != null).map((unit) => DropdownMenuItem<String>(
                                        value: unit.id!,
                                        child: Text('${unit.name} · ×${unit.factorToBase}'),
                                      )).toList(),
                                      onChanged: (id) {
                                        for (final unit in units) { if (unit.id == id) { _changeItemUnit(i, unit); break; } }
                                      },
                                    );
                                  },
                                ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    flex: 1,
                                    child: _buildQuantityField(i, isDark),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    flex: 2,
                                    child: _buildTextField(
                                      controller: _priceControllers[i],
                                      label: 'selling_price'.tr(),
                                      icon: Icons.sell,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                              decimal: true),
                                      suffixText: _currencySymbol,
                                      onChanged: (v) => _updateItem(i,
                                          unitPrice: double.tryParse(v) ?? 0),
                                      isDark: isDark,
                                    ),
                                  ),
                                ],
                              ),
                              // ✅ جديد: عرض تاريخ الانتهاء
                              if (_items[i].expiryDate != null) ...[
                                const SizedBox(height: 8),
                                _buildExpiryInfo(_items[i].expiryDate, isDark),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // الخصم والضريبة
                    Row(
                      children: [
                        Expanded(
                          child: _buildTextField(
                            controller: TextEditingController(
                                text: _discountPercent.toString()),
                            label: 'discount_percent'.tr(),
                            icon: Icons.discount,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            onChanged: (v) => setState(() {
                              _discountPercent = double.tryParse(v) ?? 0;
                              _syncPaymentValues();
                            }),
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildDropdownField<String?>(
                            value: _selectedTaxId,
                            label: 'tax'.tr(),
                            icon: Icons.receipt,
                            items: _taxSettings
                                .map((t) => DropdownMenuItem<String?>(
                                      value: t.id,
                                      child: Text('${t.name} (${t.rate}%)'),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              setState(() {
                                _selectedTaxId = v;
                                if (v != null) {
                                  _taxRate = _taxSettings
                                      .firstWhere((t) => t.id == v)
                                      .rate;
                                  for (int j = 0; j < _items.length; j++) {
                                    _updateItem(j, taxRate: _taxRate);
                                  }
                                }
                                _syncPaymentValues();
                              });
                            },
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // ملخص الفاتورة
                    Card(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      color: isDark ? ThemeHelper.darkCard : Colors.white,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            _buildSummaryRow(
                                'subtotal'.tr(),
                                '${_subtotal.toStringAsFixed(2)} $_currencySymbol',
                                isDark),
                            _buildSummaryRow(
                                'discount'.tr(),
                                '- ${_discountAmount.toStringAsFixed(2)} $_currencySymbol',
                                isDark,
                                isNegative: true),
                            _buildSummaryRow(
                                'tax'.tr(),
                                '${_calculatedTaxAmount.toStringAsFixed(2)} $_currencySymbol',
                                isDark),
                            const Divider(),
                            _buildSummaryRow(
                              'total'.tr(),
                              '${_totalAmount.toStringAsFixed(2)} $_currencySymbol',
                              isDark,
                              isBold: true,
                              color: ThemeHelper.primaryColor,
                              fontSize: 18,
                            ),
                            if (_paidAmount > 0)
                              _buildSummaryRow(
                                'remaining_amount'.tr(),
                                '${_remainingAmount.toStringAsFixed(2)} $_currencySymbol',
                                isDark,
                                isBold: true,
                                color: _remainingAmount <= 0
                                    ? Colors.green
                                    : Colors.red,
                                fontSize: 16,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // الملاحظات
                    _buildTextField(
                      controller: _notesController,
                      label: 'notes'.tr(),
                      icon: Icons.note,
                      maxLines: 3,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 24),

                    if (_error != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(_error!,
                            style: const TextStyle(color: Colors.red)),
                      ),

                    // زر الحفظ
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _isSaving ? null : _saveInvoice,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: _isSaving
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2))
                            : Text('save_invoice'.tr(),
                                style: const TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            )),
    );
  }

  // ============================================================
  // ✅ جديد: بطاقة عرض معلومات الصلاحية
  // ============================================================
  Widget _buildExpiryInfo(DateTime? expiry, bool isDark) {
    if (expiry == null) return const SizedBox.shrink();

    final expired = _isExpired(expiry);
    final soon = _isExpiringSoon(expiry);
    final color = _getExpiryColor(expiry);
    final icon = expired
        ? Icons.error
        : soon
            ? Icons.warning_amber
            : Icons.event_available;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            '${'expiry_date'.tr()}: ',
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          Text(
            _formatDate(expiry),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _getExpiryStatusText(expiry),
              style: const TextStyle(
                fontSize: 9,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // حقل الكمية مع تحذير تجاوز الرصيد
  // ============================================================
  Widget _buildQuantityField(int i, bool isDark) {
    final item = _items[i];
    final available = _availableQty(item.productId);
    final insufficient = item.productId != null && item.quantity > available;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: _quantityControllers[i],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: TextStyle(
            color: insufficient
                ? Colors.red
                : (isDark ? Colors.white : Colors.black87),
          ),
          decoration: InputDecoration(
            labelText: 'quantity'.tr(),
            prefixIcon: Icon(
              Icons.production_quantity_limits,
              color: insufficient
                  ? Colors.red
                  : (isDark ? Colors.grey[400] : null),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            filled: true,
            fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
          ),
          onChanged: (v) => _updateItem(i, quantity: double.tryParse(v) ?? 0),
        ),
        if (item.productId != null) ...[
          const SizedBox(height: 4),
          Text(
            insufficient
                ? '❌ ${'insufficient_stock'.tr()} (${available.toStringAsFixed(0)})'
                : '${'available'.tr()}: ${available.toStringAsFixed(0)}',
            style: TextStyle(
              fontSize: 10,
              color: insufficient
                  ? Colors.red
                  : (isDark ? Colors.grey[500] : Colors.grey[600]),
            ),
          ),
        ],
      ],
    );
  }

  // ============================================================
  // شريط الفلاتر
  // ============================================================
  Widget _buildFilterBar(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: isDark ? Colors.grey[800]! : Colors.grey[200]!, width: 1),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.start,
        children: [
          _buildFilterDropdown(
            value: _selectedCashBoxId,
            label: 'tr_local_00b818'.tr(),
            icon: Icons.account_balance_wallet,
            items: [
              DropdownMenuItem<String>(
                  value: null, child: Text('select_cashbox'.tr())),
              ..._cashBoxes.map((b) => DropdownMenuItem<String>(
                    value: b.id,
                    child: Text(b.displayName),
                  )),
            ],
            onChanged: (v) => setState(() => _selectedCashBoxId = v),
            isDark: isDark,
          ),
          _buildFilterDropdown(
            value: _selectedPeriodId,
            label: 'filter_report_period'.tr(),
            icon: Icons.calendar_month,
            items: [
              DropdownMenuItem<String>(
                  value: null, child: Text('select_period_hint'.tr())),
              ..._periods.map((p) => DropdownMenuItem<String>(
                    value: p.id,
                    child: Text(p.periodName),
                  )),
            ],
            onChanged: (v) => setState(() => _selectedPeriodId = v),
            isDark: isDark,
          ),
          _buildFilterDropdown(
            value: _selectedCostCenterId,
            label: 'filter_cost_center'.tr(),
            icon: Icons.account_tree,
            items: [
              DropdownMenuItem<String>(
                  value: null, child: Text('without_cost_center'.tr())),
              ..._costCenters.map((c) => DropdownMenuItem<String>(
                    value: c.id,
                    child: Text(c.displayName),
                  )),
            ],
            onChanged: (v) => setState(() => _selectedCostCenterId = v),
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildFilterDropdown<T>({
    required T? value,
    required String label,
    required IconData icon,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
    required bool isDark,
  }) {
    return SizedBox(
      width: 180,
      child: DropdownButtonFormField<T>(
        initialValue: value,
        decoration: InputDecoration(
          labelText: label,
          labelStyle:
              TextStyle(color: isDark ? Colors.grey[400] : null, fontSize: 12),
          prefixIcon:
              Icon(icon, color: isDark ? Colors.grey[400] : null, size: 18),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          filled: true,
          fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        ),
        dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
        style: TextStyle(
            color: isDark ? Colors.white : Colors.black87, fontSize: 12),
        items: items,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildSearchableProductDropdown(int index, bool isDark) {
    return _SearchableSalesProductDropdown(
      products: _products,
      selectedProductId: _items[index].productId,
      currencySymbol: _currencySymbol,
      isDark: isDark,
      stockBalances: _stockBalances,
      onProductSelected: (productId) =>
          _handleProductSelected(index, productId),
      onCreateNew: _addItem,
      convertPrice: _convertPrice,
    );
  }

  Widget _buildClientSearchField(bool isDark) {
    return InkWell(
      onTap: _showClientSearchSheet,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2C2C2C) : Colors.grey[50],
          borderRadius: BorderRadius.circular(10),
          border:
              Border.all(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
        ),
        child: Row(
          children: [
            Icon(Icons.search, color: isDark ? Colors.grey[400] : Colors.grey),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _selectedPartyName ?? 'search_client'.tr(),
                style: TextStyle(
                  color: _selectedPartyName != null
                      ? (isDark ? Colors.white : Colors.black87)
                      : (isDark ? Colors.grey[500] : Colors.grey),
                  fontSize: 14,
                ),
              ),
            ),
            if (_selectedPartyName != null)
              IconButton(
                icon: const Icon(Icons.close, color: Colors.grey, size: 20),
                onPressed: () {
                  setState(() {
                    _selectedPartyId = null;
                    _selectedPartyName = null;
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showClientSearchSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.grey[400],
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            Text('select_client'.tr(),
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            TextField(
              controller: _partySearchController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'search_client'.tr(),
                prefixIcon: const Icon(Icons.search),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(
                children: _parties
                    .where((p) =>
                        p.displayName.toLowerCase().contains(
                            _partySearchController.text.toLowerCase()) &&
                        p.isCustomer)
                    .map((client) => ListTile(
                          leading:
                              const CircleAvatar(child: Icon(Icons.person)),
                          title: Text(client.displayName),
                          onTap: () {
                            setState(() {
                              _selectedPartyId = client.id;
                              _selectedPartyName = client.displayName;
                              _partySearchController.text = client.displayName;
                            });
                            Navigator.pop(context);
                          },
                        ))
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool readOnly = false,
    VoidCallback? onTap,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
    void Function(String)? onChanged,
    String? suffixText,
    int maxLines = 1,
    required bool isDark,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      keyboardType: keyboardType,
      maxLines: maxLines,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: isDark ? Colors.grey[400] : null),
        prefixIcon: Icon(icon, color: isDark ? Colors.grey[400] : null),
        suffixText: suffixText,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      onTap: onTap,
      validator: validator,
      onChanged: onChanged,
    );
  }

  Widget _buildDropdownField<T>({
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
        prefixIcon: Icon(icon, color: isDark ? Colors.grey[400] : null),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      items: items,
      onChanged: onChanged,
    );
  }

  Widget _buildSummaryRow(String label, String value, bool isDark,
      {bool isNegative = false,
      bool isBold = false,
      Color? color,
      double fontSize = 14}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  fontSize: fontSize,
                  color: isDark ? Colors.grey[300] : Colors.grey[700])),
          Text(value,
              style: TextStyle(
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  fontSize: fontSize,
                  color: color ??
                      (isNegative
                          ? Colors.red
                          : (isDark ? Colors.white : Colors.black87)))),
        ],
      ),
    );
  }

  Widget _buildPermissionDenied(bool isDark, Color pc) {
    return Scaffold(
      appBar:
          AppBar(title: Text('new_sales_invoice'.tr()), backgroundColor: pc),
      body: Center(child: Text('permission_denied_sales'.tr())),
    );
  }
}

// ============================================================
// قائمة منسدلة للبحث عن المنتجات
// ============================================================
class _SearchableSalesProductDropdown extends StatefulWidget {
  final List<ProductModel> products;
  final String? selectedProductId;
  final String currencySymbol;
  final bool isDark;
  final Map<String, double> stockBalances;
  final Function(String?) onProductSelected;
  final VoidCallback onCreateNew;
  final double Function(double) convertPrice;

  const _SearchableSalesProductDropdown({
    required this.products,
    this.selectedProductId,
    required this.currencySymbol,
    required this.isDark,
    required this.stockBalances,
    required this.onProductSelected,
    required this.onCreateNew,
    required this.convertPrice,
  });

  @override
  State<_SearchableSalesProductDropdown> createState() =>
      _SearchableSalesProductDropdownState();
}

class _SearchableSalesProductDropdownState
    extends State<_SearchableSalesProductDropdown> {
  final TextEditingController _searchController = TextEditingController();
  List<ProductModel> _filteredProducts = [];
  bool _showDropdown = false;
  ProductModel? _selectedProduct;

  @override
  void initState() {
    super.initState();
    _filteredProducts = widget.products;
    if (widget.selectedProductId != null) {
      _selectedProduct = widget.products.firstWhere(
        (p) => p.id == widget.selectedProductId,
        orElse: () => widget.products.first,
      );
      _searchController.text = _selectedProduct?.displayName ?? '';
    }
  }

  @override
  void didUpdateWidget(covariant _SearchableSalesProductDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stockBalances != widget.stockBalances) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextFormField(
          controller: _searchController,
          decoration: InputDecoration(
            labelText: 'product'.tr(),
            hintText: 'search_product'.tr(),
            prefixIcon: const Icon(Icons.search),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_searchController.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _filteredProducts = widget.products;
                        _selectedProduct = null;
                        _showDropdown = false;
                      });
                      widget.onProductSelected(null);
                    },
                  ),
                IconButton(
                  icon: const Icon(Icons.add_circle,
                      color: Colors.green, size: 20),
                  onPressed: widget.onCreateNew,
                ),
              ],
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            filled: true,
            fillColor: widget.isDark ? const Color(0xFF2C2C2C) : Colors.white,
          ),
          onChanged: (v) => setState(() {
            _filteredProducts = widget.products
                .where((p) =>
                    p.name.toLowerCase().contains(v.toLowerCase()) ||
                    p.code.toLowerCase().contains(v.toLowerCase()))
                .toList();
            _showDropdown = _filteredProducts.isNotEmpty;
          }),
          onTap: () => setState(() {
            _filteredProducts = widget.products;
            _showDropdown = true;
          }),
        ),
        if (_showDropdown)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 200),
            decoration: BoxDecoration(
              color: widget.isDark ? ThemeHelper.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey[300]!),
              boxShadow: const [
                BoxShadow(color: Colors.black12, blurRadius: 4)
              ],
            ),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _filteredProducts.length,
              itemBuilder: (context, index) {
                final p = _filteredProducts[index];
                final convertedPrice = widget.convertPrice(p.sellingPrice);
                final stock = (widget.stockBalances[p.id] ?? 0);
                final hasStock = stock > 0;
                final isExpired = p.expiryDate != null &&
                    p.expiryDate!.isBefore(DateTime.now());

                return ListTile(
                  title: Row(
                    children: [
                      Expanded(child: Text(p.displayName)),
                      if (isExpired)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'expired'.tr(),
                            style:
                                const TextStyle(fontSize: 9, color: Colors.red),
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    '${convertedPrice.toStringAsFixed(2)} ${widget.currencySymbol}'
                    '  •  ${'available'.tr()}: ${stock.toStringAsFixed(0)}'
                    '${p.expiryDate != null ? '  •  ${p.expiryDate!.year}-${p.expiryDate!.month.toString().padLeft(2, '0')}-${p.expiryDate!.day.toString().padLeft(2, '0')}' : ''}',
                    style: TextStyle(
                      color: isExpired
                          ? Colors.red
                          : (hasStock
                              ? (widget.isDark
                                  ? Colors.grey[400]
                                  : Colors.grey[600])
                              : Colors.red),
                    ),
                  ),
                  leading: hasStock
                      ? null
                      : const Icon(Icons.block, color: Colors.red, size: 18),
                  onTap: () {
                    if (!hasStock) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('⚠️ ${p.displayName} — '
                              '${'insufficient_stock'.tr()} (0)'),
                          backgroundColor: Colors.orange,
                        ),
                      );
                    }
                    setState(() {
                      _selectedProduct = p;
                      _searchController.text = p.displayName;
                      _showDropdown = false;
                    });
                    widget.onProductSelected(p.id);
                  },
                );
              },
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}
