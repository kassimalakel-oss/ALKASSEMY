// lib/screens/purchases/add_purchase_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/currency_provider.dart';
import '../../providers/permission_provider.dart';
import '../../providers/filter_provider.dart';
import '../../services/auth_service.dart';
import '../../services/purchase_service.dart';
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
import '../../models/purchase_item_model.dart';
import '../../models/tax_setting_model.dart';
import '../../models/purchase_model.dart';
import '../../models/cash_box_model.dart';
import '../../models/cost_center_model.dart';
import '../../models/fiscal_period_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import '../products/barcode_scanner_screen.dart';

class AddPurchaseScreen extends StatefulWidget {
  const AddPurchaseScreen({super.key});

  @override
  State<AddPurchaseScreen> createState() => _AddPurchaseScreenState();
}

class _AddPurchaseScreenState extends State<AddPurchaseScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _notesController = TextEditingController();
  final _dateController = TextEditingController();
  final _dueDateController = TextEditingController();
  final _paidAmountController = TextEditingController();
  final TextEditingController _partySearchController = TextEditingController();
  final TextEditingController _barcodeSearchController =
      TextEditingController();
  final FocusNode _barcodeSearchFocusNode = FocusNode();
  final FocusNode _partyFocusNode = FocusNode();

  final BarcodeService _barcodeService = BarcodeService();
  final PurchaseService _purchaseService = PurchaseService();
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

  List<PartyModel> _filteredParties = [];
  bool _showPartyDropdown = false;

  DateTime _selectedDate = DateTime.now();
  DateTime? _dueDate;
  String? _selectedPartyId;
  String? _selectedBranchId;
  String? _selectedWarehouseId;
  String _paymentMethod = 'cash'; // القيمة الافتراضية
  double _paidAmount = 0;
  String _paymentStatus = 'paid';
  double _discountPercent = 0;
  double _taxRate = 0;
  String? _selectedTaxId;

  // الفلاتر والتوجيه
  String? _selectedPeriodId;
  String? _selectedCashBoxId;
  String? _selectedCostCenterId;

  String _selectedCurrency = 'USD';
  String _baseCurrencyCode = 'YER';
  double _exchangeRate = 1.0;
  double _bonusPercent = 0;
  double _bonusAmount = 0;
  String _bonusType = 'percent';
  List<Map<String, dynamic>> _currencies = [];

  List<TaxSettingModel> _taxSettings = [];
  final List<PurchaseItemModel> _items = [];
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

  final List<TextEditingController> _quantityControllers = [];
  final List<TextEditingController> _priceControllers = [];
  // ✅ جديد: متحكمات تاريخ الانتهاء
  final List<TextEditingController> _expiryDateControllers = [];
  // ✅ جديد: قائمة تواريخ الانتهاء الفعلية
  final List<DateTime?> _expiryDates = [];
  // ✅ جديد: مفاتيح FocusNode لتاريخ الانتهاء
  final List<FocusNode> _expiryDateFocusNodes = [];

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
    // ✅ جديد
    for (var c in _expiryDateControllers) {
      c.dispose();
    }
    for (var fn in _expiryDateFocusNodes) {
      fn.dispose();
    }
    super.dispose();
  }

  void _buildCurrencyList() {
    _currencies = [
      {'code': 'USD', 'name': 'tr_local_8f18ae'.tr(), 'symbol': '\$'},
      {
        'code': 'SAR',
        'name': 'tr_local_69582c'.tr(),
        'symbol': '_pdf_fragment_0129'.tr(),
      },
      {'code': 'YER', 'name': 'tr_local_c52e48'.tr(), 'symbol': '﷼'},
      {
        'code': 'AED',
        'name': 'tr_local_e8b3c7'.tr(),
        'symbol': 'tr_local_9f8d2c'.tr(),
      },
      {
        'code': 'EGP',
        'name': 'tr_local_214423'.tr(),
        'symbol': 'tr_local_3c1111'.tr(),
      },
      {'code': 'EUR', 'name': 'tr_local_a3e54b'.tr(), 'symbol': '€'},
      {'code': 'GBP', 'name': 'tr_local_cd7b59'.tr(), 'symbol': '£'},
      {
        'code': 'KWD',
        'name': 'tr_local_6fa9aa'.tr(),
        'symbol': 'tr_local_e560a3'.tr(),
      },
    ];
  }

  String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  String get _currencySymbol =>
      PurchaseModel.getCurrencySymbol(_selectedCurrency);
  bool get _isBaseCurrency => _selectedCurrency == _baseCurrencyCode;

  double _convertPrice(double priceInBaseCurrency) {
    if (_isBaseCurrency || _exchangeRate <= 0) {
      return priceInBaseCurrency;
    }
    return priceInBaseCurrency * _exchangeRate;
  }

  Future<void> _loadExchangeRate(String currencyCode) async {
    if (_companyId == null) return;
    try {
      if (currencyCode == _baseCurrencyCode) {
        if (mounted) setState(() => _exchangeRate = 1.0);
        return;
      }
      final rate = await _exchangeRateService.getExchangeRateValue(
        fromCurrencyCode: _baseCurrencyCode,
        toCurrencyCode: currencyCode,
        companyId: _companyId!,
      );
      if (mounted && rate != null && rate > 0) {
        setState(() => _exchangeRate = rate);
      }
    } catch (e) {
      debugPrint('Error loading exchange rate: $e');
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
        final selectedPrice = selectedUnit?.purchasePrice != null
            ? _convertPrice(selectedUnit!.purchasePrice!)
            : _convertPrice(product.purchasePrice) * factor;
        if (!mounted || i >= _items.length || _items[i].productId != productId) {
          continue;
        }
        _priceControllers[i].text = selectedPrice.toStringAsFixed(4);
        _updateItem(i, unitPrice: selectedPrice);
      } catch (_) {}
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final filterProvider = Provider.of<FilterProvider>(
        context,
        listen: false,
      );

      final currencyProvider = Provider.of<CurrencyProvider>(
        context,
        listen: false,
      );
      final companyId = await authService.getCurrentCompanyId();
      if (companyId == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      _companyId = companyId;

      _selectedPeriodId = filterProvider.selectedPeriod?.id;
      _selectedCashBoxId = filterProvider.selectedCashBox?.id;
      _selectedCostCenterId = filterProvider.selectedCostCenter?.id;

      await currencyProvider.initialize(companyId: companyId);
      _baseCurrencyCode = currencyProvider.baseCurrency?.code ?? 'YER';
      _selectedCurrency = _baseCurrencyCode;

      final results = await Future.wait([
        _branchService.getBranches(companyId),
        _partyService.getPartiesForPurchases(companyId),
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
          _selectedWarehouseId = _warehouses.first.id;
        }
        if (_taxSettings.isNotEmpty && _selectedTaxId == null) {
          final d = _taxSettings.firstWhere(
            (t) => t.isDefault,
            orElse: () => _taxSettings.first,
          );
          _selectedTaxId = d.id;
          _taxRate = d.rate;
        }

        // ✅ التحديد التلقائي للصندوق الافتراضي
        if (_cashBoxes.isNotEmpty && _selectedCashBoxId == null) {
          final defaultBox = _cashBoxes.firstWhere(
            (b) => b.isDefault,
            orElse: () => _cashBoxes.first,
          );
          _selectedCashBoxId = defaultBox.id;
        }

        // ✅ التحديد التلقائي للفترة المفتوحة
        if (_periods.isNotEmpty && _selectedPeriodId == null) {
          final currentP = _periods.firstWhere(
            (p) => p.isOpen,
            orElse: () => _periods.first,
          );
          _selectedPeriodId = currentP.id;
        }

        _isLoading = false;
      });

      await _loadExchangeRate(_selectedCurrency);
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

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
    // First selection means one package by default; subsequent unit changes
    // preserve the already-entered stock quantity.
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
    final selectedPrice = unit.purchasePrice != null
        ? _convertPrice(unit.purchasePrice!)
        : old.unitPrice * factor;
    final basePrice = ProductUomLineConversion.baseUnitPrice(
      selectedUnitPrice: selectedPrice,
      factorToBase: factor,
    );
    setState(() {
      _items[index] = old.copyWith(
        quantity: baseQuantity,
        unitPrice: basePrice,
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
            transactionType: ProductUomTransactionType.purchase,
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
      _items.add(
        PurchaseItemModel(
          purchaseId: '',
          productId: null,
          productName: null,
          quantity: 1,
          unitPrice: 0,
          discountPercent: 0,
          taxRate: _taxRate,
          createdAt: DateTime.now(),
          expiryDate: null,
        ),
      );
      _quantityControllers.add(TextEditingController(text: '1'));
      _priceControllers.add(TextEditingController(text: '0'));
      // ✅ جديد
      _expiryDateControllers.add(TextEditingController(text: ''));
      _expiryDates.add(null);
      _expiryDateFocusNodes.add(FocusNode());
      _syncPaymentValues();
    });
  }

  void _removeItem(int i) {
    setState(() {
      _items.removeAt(i);
      _quantityControllers[i].dispose();
      _priceControllers[i].dispose();
      // ✅ جديد
      _expiryDateControllers[i].dispose();
      _expiryDateFocusNodes[i].dispose();
      _quantityControllers.removeAt(i);
      _priceControllers.removeAt(i);
      // ✅ جديد
      _expiryDateControllers.removeAt(i);
      _expiryDates.removeAt(i);
      _expiryDateFocusNodes.removeAt(i);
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
    DateTime? expiryDate,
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
        up = _convertPrice(p.purchasePrice);
        qty = old.quantity;
        factor = 1;
        selectedQty = qty;
        selectedUnitId = null;
        selectedUnitName = null;
        // ✅ جديد: استخدم تاريخ انتهاء المنتج من قاعدة البيانات إن وُجد
        expiry = p.expiryDate ?? expiry;
        _priceControllers[i].text = up.toStringAsFixed(2);
        _quantityControllers[i].text = qty.toStringAsFixed(0);
        // ✅ جديد: عرض تاريخ الانتهاء في الحقل
        if (expiry != null) {
          _expiryDateControllers[i].text = _formatDate(expiry);
          _expiryDates[i] = expiry;
        }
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
      // ✅ جديد: تحديث تاريخ الانتهاء يدوياً
      if (expiryDate != null) {
        expiry = expiryDate;
        _expiryDateControllers[i].text = _formatDate(expiryDate);
        _expiryDates[i] = expiryDate;
      }

      _items[i] = PurchaseItemModel(
        purchaseId: old.purchaseId,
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

  void _updatePaymentStatus() {
    if (_paidAmount <= 0) {
      _paymentStatus = 'unpaid';
    } else if (_paidAmount >= _totalAmount) {
      _paymentStatus = 'paid';
    } else {
      _paymentStatus = 'partial';
    }
  }

  bool get isDark => Theme.of(context).brightness == Brightness.dark;

  // ============================================================
  // البحث بالباركود
  // ============================================================
  Future<void> _searchAndAddByBarcode(String barcode) async {
    if (barcode.isEmpty || _companyId == null) return;
    final cleanBarcode = barcode.trim().replaceAll(RegExp(r'\s+'), '');
    final product = await _barcodeService.findByBarcode(
      companyId: _companyId!,
      barcode: cleanBarcode,
    );
    if (!mounted) return;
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
            SnackBar(
              content: Text('barcode_not_found'.tr()),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }
        final matchedProduct = fullProduct;
        final factor = unit.factorToBase;
        final selectedPrice = _convertPrice(
          unit.purchasePrice ?? (matchedProduct.purchasePrice * factor),
        );
        final basePrice = selectedPrice / factor;
        final expiry = matchedProduct.expiryDate;
        setState(() {
          _items.add(
            PurchaseItemModel(
              purchaseId: '',
              productId: matchedProduct.id,
              productName: matchedProduct.displayName,
              quantity: factor,
              unitPrice: basePrice,
              discountPercent: 0,
              taxRate: _taxRate,
              createdAt: DateTime.now(),
              expiryDate: expiry,
              selectedUnitId: unit.id,
              selectedUnitName: unit.name,
              selectedQuantity: 1,
              unitFactorToBase: factor,
            ),
          );
          _quantityControllers.add(TextEditingController(text: '1'));
          _priceControllers.add(
            TextEditingController(text: selectedPrice.toStringAsFixed(4)),
          );
          _expiryDateControllers.add(
            TextEditingController(
              text: expiry != null ? _formatDate(expiry) : '',
            ),
          );
          _expiryDates.add(expiry);
          _expiryDateFocusNodes.add(FocusNode());
          _barcodeSearchController.clear();
          _syncPaymentValues();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${'product_added'.tr()}: ${matchedProduct.displayName}',
            ),
            backgroundColor: Colors.green,
          ),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('barcode_not_found'.tr()),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    final existingProduct = _products.firstWhere(
      (p) => p.id == product.productId,
      orElse: () => ProductModel(
        id: product.productId,
        code: product.productCode,
        name: product.productName,
        purchasePrice: 0,
        companyId: _companyId!,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
    final convertedPrice = _convertPrice(existingProduct.purchasePrice);
    setState(() {
      _items.add(
        PurchaseItemModel(
          purchaseId: '',
          productId: product.productId,
          productName: product.productName,
          quantity: 1,
          unitPrice: convertedPrice,
          discountPercent: 0,
          taxRate: _taxRate,
          createdAt: DateTime.now(),
          expiryDate: existingProduct.expiryDate,
        ),
      );
      _quantityControllers.add(TextEditingController(text: '1'));
      _priceControllers.add(
        TextEditingController(text: convertedPrice.toStringAsFixed(2)),
      );
      // ✅ جديد
      final expiry = existingProduct.expiryDate;
      _expiryDateControllers.add(
        TextEditingController(text: expiry != null ? _formatDate(expiry) : ''),
      );
      _expiryDates.add(expiry);
      _expiryDateFocusNodes.add(FocusNode());
      _barcodeSearchController.clear();
      _syncPaymentValues();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${'product_added'.tr()}: ${product.productName}'),
        backgroundColor: Colors.green,
      ),
    );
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

  Future<void> _selectDate() async {
    final p = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      locale: context.locale,
    );
    if (p != null) {
      setState(() {
        _selectedDate = p;
        _dateController.text = _formatDate(p);
      });
    }
  }

  Future<void> _selectDueDate() async {
    final p = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? _selectedDate.add(const Duration(days: 30)),
      firstDate: _selectedDate,
      lastDate: DateTime(2030),
      locale: context.locale,
    );
    if (p != null) {
      setState(() {
        _dueDate = p;
        _dueDateController.text = _formatDate(p);
      });
    }
  }

  // ✅ جديد: اختيار تاريخ انتهاء المنتج
  Future<void> _selectExpiryDate(int index) async {
    final now = DateTime.now();
    final currentExpiry = _expiryDates[index];

    final picked = await showDatePicker(
      context: context,
      initialDate: currentExpiry ?? now.add(const Duration(days: 365)),
      firstDate: now,
      lastDate: DateTime(2100),
      locale: context.locale,
      helpText: 'expiry_date'.tr(),
      cancelText: 'cancel'.tr(),
      confirmText: 'confirm'.tr(),
    );

    if (picked != null) {
      _updateItem(index, expiryDate: picked);
    }
  }

  // ✅ جديد: لون البطاقة حسب حالة الصلاحية
  Color? _getProductCardColor(int i, bool isDark) {
    final expiry = _expiryDates[i];
    if (expiry == null) return isDark ? ThemeHelper.darkCard : Colors.white;

    final daysLeft = expiry.difference(DateTime.now()).inDays;
    if (daysLeft < 0) {
      return isDark ? Colors.red.withValues(alpha: 0.2) : Colors.red.shade50;
    } else if (daysLeft < 30) {
      return isDark
          ? Colors.orange.withValues(alpha: 0.2)
          : Colors.orange.shade50;
    }
    return isDark ? ThemeHelper.darkCard : Colors.white;
  }

  // ============================================================
  // حفظ فاتورة الشراء (مع التحقق الصارم من الصندوق والمدفوع)
  // ============================================================
  Future<void> _savePurchase() async {
    if (!_formKey.currentState!.validate()) return;
    if (!Provider.of<PermissionProvider>(
      context,
      listen: false,
    ).hasPermission('purchases.create')) {
      _showPermissionDeniedMessage();
      return;
    }
    if (_selectedBranchId == null) {
      _showError('no_branch_selected'.tr());
      return;
    }
    if (_selectedPartyId == null) {
      _showError('select_party'.tr());
      return;
    }
    // The same party may hold customer, supplier and employee roles.
    // A purchase requires the supplier role, not a supplier-only identity.
    if (!_parties.any(
      (party) => party.id == _selectedPartyId && party.canBuyFrom,
    )) {
      _showError(
        'المورد المحدد لا يحمل دور المورد لهذه الشركة. حدّث قائمة الجهات ثم أعد الاختيار.',
      );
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

    // 🔒 التحقق المحاسبي: الفاتورة النقدية تتطلب صندوقاً وسداداً كاملاً
    if (_paymentMethod == 'cash' || _paymentMethod == 'bank') {
      if (_selectedCashBoxId == null || _selectedCashBoxId!.isEmpty) {
        _showError('tr_local_42f7c9'.tr());
        return;
      }
      if (_paidAmount < _totalAmount) {
        _showError(
          'cash_invoice_full_payment_required'.tr(
            args: [_totalAmount.toStringAsFixed(2)],
          ),
        );
        return;
      }
    }

    if (_paymentMethod == 'credit' && _dueDate == null) {
      _showError('select_due_date'.tr());
      return;
    }
    // ✅ إلزامي: التحقق من إدخال تاريخ انتهاء لكل منتج
    for (int i = 0; i < _items.length; i++) {
      if (_items[i].expiryDate == null) {
        final productName =
            _items[i].productName ?? 'numbered_product'.tr(args: ['${i + 1}']);
        _showError(
          'product_expiry_date_required'.tr(args: [productName, '${i + 1}']),
        );
        return;
      }
    }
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

      _updatePaymentStatus();

      final purchase = await _purchaseService.createPurchase(
        partyId: _selectedPartyId!,
        branchId: _selectedBranchId!,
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
      );

      if (!mounted) return;

      if (purchase != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'purchase_created'.tr(args: [purchase.purchaseNumber]),
            ),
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
        setState(() => _error = 'purchase_create_failed'.tr());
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
        content: Text('permission_denied_purchases'.tr()),
        backgroundColor: Colors.red,
      ),
    );
  }

  void _showError(String msg) {
    setState(() => _error = msg);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.orange),
    );
  }

  @override
  Widget build(BuildContext context) {
    final permissionProvider = context.watch<PermissionProvider>();
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;

    if (!permissionProvider.hasPermission('purchases.create')) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('new_purchase_invoice'.tr()),
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
        ),
        body: Center(child: Text('permission_denied_purchases'.tr())),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('new_purchase_invoice'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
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
                Text(
                  _currencySymbol,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  _selectedCurrency,
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : ResponsivePageContent(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // بطاقة العملة الحالية
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [primaryColor, secondaryColor],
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
                                    '$_selectedCurrency ($_currencySymbol)',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (!_isBaseCurrency)
                                    Text(
                                      '1 $_selectedCurrency = ${_exchangeRate.toStringAsFixed(2)} USD',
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

                      // ✅ شريط الفلاتر والتوجيه (الصندوق والفترة ومركز التكلفة)
                      _buildFilterBar(isDark),
                      const SizedBox(height: 16),

                      // بطاقة المعلومات الأساسية
                      Card(
                        color: isDark ? ThemeHelper.darkCard : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              _tf(
                                c: _dateController,
                                l: '${'date'.tr()} *',
                                i: Icons.calendar_today,
                                ro: true,
                                ot: _selectDate,
                                v: (v) => v == null || v.isEmpty
                                    ? 'required'.tr()
                                    : null,
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Expanded(
                                    child: _tf(
                                      c: _barcodeSearchController,
                                      l: 'barcode_search'.tr(),
                                      i: Icons.qr_code,
                                      kt: TextInputType.number,
                                      oc: (v) {
                                        if (v.length >= 8) {
                                          _searchAndAddByBarcode(v);
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    icon: Icon(
                                      Icons.qr_code_scanner,
                                      color: Colors.teal.shade700,
                                      size: 28,
                                    ),
                                    onPressed: _openBarcodeScanner,
                                    tooltip: 'scan_barcode'.tr(),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              _buildPartySearchField(),
                              const SizedBox(height: 16),
                              _buildDropdown<String?>(
                                value: _selectedWarehouseId,
                                label: '${'warehouse'.tr()} *',
                                icon: Icons.warehouse,
                                items: [
                                  DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text('select_warehouse'.tr()),
                                  ),
                                  ..._warehouses.map(
                                    (w) => DropdownMenuItem<String?>(
                                      value: w.id,
                                      child: Text(w.name),
                                    ),
                                  ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _selectedWarehouseId = v),
                                validator: (v) =>
                                    v == null ? 'required'.tr() : null,
                              ),
                              const SizedBox(height: 16),
                              _buildBranchDropdown(),
                              const SizedBox(height: 16),
                              _buildDropdown<String>(
                                value: _selectedCurrency,
                                label: '${'currency'.tr()} *',
                                icon: Icons.currency_exchange,
                                items: _currencies
                                    .map(
                                      (c) => DropdownMenuItem<String>(
                                        value: c['code'] as String,
                                        child: Text(
                                          '${c['name']} (${c['code']})',
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: _onCurrencyChanged,
                                validator: (v) =>
                                    v == null ? 'required'.tr() : null,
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
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'payment_method'.tr(),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 12),
                              SegmentedButton<String>(
                                segments: [
                                  ButtonSegment(
                                    value: 'cash',
                                    label: Text('cash'.tr()),
                                    icon: const Icon(Icons.money),
                                  ),
                                  ButtonSegment(
                                    value: 'credit',
                                    label: Text('credit'.tr()),
                                    icon: const Icon(Icons.calendar_month),
                                  ),
                                  ButtonSegment(
                                    value: 'bank',
                                    label: Text('bank_transfer'.tr()),
                                    icon: const Icon(Icons.account_balance),
                                  ),
                                  ButtonSegment(
                                    value: 'check',
                                    label: Text('check'.tr()),
                                    icon: const Icon(Icons.receipt),
                                  ),
                                ],
                                selected: {_paymentMethod},
                                onSelectionChanged: (v) => setState(() {
                                  _paymentMethod = v.first;
                                  _syncPaymentValues();
                                }),
                              ),
                              const SizedBox(height: 16),
                              if (_paymentMethod == 'credit')
                                _tf(
                                  c: _dueDateController,
                                  l: '${'due_date'.tr()} *',
                                  i: Icons.event,
                                  ro: true,
                                  ot: _selectDueDate,
                                )
                              else
                                _tf(
                                  c: _paidAmountController,
                                  l: 'paid_amount'.tr(),
                                  i: Icons.payments,
                                  sfx: _currencySymbol,
                                  kt: const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  oc: (v) => setState(() {
                                    _paidAmount = double.tryParse(v) ?? 0;
                                    _updatePaymentStatus();
                                  }),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // البونص
                      Card(
                        color: isDark ? ThemeHelper.darkCard : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.card_giftcard,
                                    color: primaryColor,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'bonus'.tr(),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              RadioGroup<String>(
                                groupValue: _bonusType,
                                onChanged: (v) =>
                                    setState(() => _bonusType = v!),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: RadioListTile<String>(
                                        title: Text('bonus_percent'.tr()),
                                        value: 'percent',
                                        dense: true,
                                      ),
                                    ),
                                    Expanded(
                                      child: RadioListTile<String>(
                                        title: Text('bonus_fixed'.tr()),
                                        value: 'fixed',
                                        dense: true,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              _tf(
                                c: TextEditingController(
                                  text: _bonusType == 'percent'
                                      ? _bonusPercent.toString()
                                      : _bonusAmount.toString(),
                                ),
                                l: _bonusType == 'percent'
                                    ? 'bonus_percent'.tr()
                                    : 'bonus_amount'.tr(),
                                i: Icons.card_giftcard,
                                sfx: _bonusType == 'percent'
                                    ? '%'
                                    : _currencySymbol,
                                kt: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                oc: (v) => setState(() {
                                  final val = double.tryParse(v) ?? 0;
                                  if (_bonusType == 'percent') {
                                    _bonusPercent = val;
                                  } else {
                                    _bonusAmount = val;
                                  }
                                  _syncPaymentValues();
                                }),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // المنتجات
                      Row(
                        children: [
                          Text(
                            'products'.tr(),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: const Icon(
                              Icons.add_circle,
                              color: Colors.green,
                            ),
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
                              child: Text(
                                'lbl_اضغط_لإضافة_منتج'.tr(),
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ...List.generate(
                        _items.length,
                        (i) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          // ✅ تمييز المنتجات القريبة من الانتهاء
                          color: _getProductCardColor(i, isDark),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildSearchableProductDropdown(i),
                                    ),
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
                                      icon: const Icon(
                                        Icons.delete,
                                        color: Colors.red,
                                      ),
                                      onPressed: () => _removeItem(i),
                                    ),
                                  ],
                                ),
                                if (_items[i].productId != null)
                                  FutureBuilder<List<ProductUomModel>>(
                                    future: _getProductUoms(
                                      _items[i].productId!,
                                    ),
                                    builder: (context, snapshot) {
                                      final units =
                                          snapshot.data ??
                                          const <ProductUomModel>[];
                                      if (snapshot.connectionState !=
                                          ConnectionState.done) {
                                        return const LinearProgressIndicator();
                                      }
                                      if (units.isEmpty) {
                                        return const SizedBox.shrink();
                                      }
                                      ProductUomModel? baseUnit;
                                      for (final unit in units) {
                                        if (unit.isBase) {
                                          baseUnit = unit;
                                          break;
                                        }
                                      }
                                      final selectedId =
                                          _items[i].selectedUnitId ??
                                          baseUnit?.id;
                                      return DropdownButtonFormField<String>(
                                        key: ValueKey('${_items[i].productId}:$selectedId'),
                                        initialValue:
                                            units.any((u) => u.id == selectedId)
                                            ? selectedId
                                            : null,
                                        decoration: InputDecoration(
                                          labelText: 'uom_selected_unit'.tr(),
                                          border: const OutlineInputBorder(),
                                        ),
                                        items: units
                                            .where((unit) => unit.id != null)
                                            .map(
                                              (
                                                unit,
                                              ) => DropdownMenuItem<String>(
                                                value: unit.id!,
                                                child: Text(
                                                  '${unit.name} · ×${unit.factorToBase}',
                                                ),
                                              ),
                                            )
                                            .toList(),
                                        onChanged: (id) {
                                          for (final unit in units) {
                                            if (unit.id == id) {
                                              _changeItemUnit(i, unit);
                                              break;
                                            }
                                          }
                                        },
                                      );
                                    },
                                  ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 1,
                                      child: _tf(
                                        c: _quantityControllers[i],
                                        l: 'quantity'.tr(),
                                        i: Icons.production_quantity_limits,
                                        kt: const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                        oc: (v) => _updateItem(
                                          i,
                                          quantity: double.tryParse(v) ?? 0,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 2,
                                      child: _tf(
                                        c: _priceControllers[i],
                                        l: 'purchase_price'.tr(),
                                        i: Icons.sell,
                                        sfx: _currencySymbol,
                                        kt: const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                        oc: (v) => _updateItem(
                                          i,
                                          unitPrice: double.tryParse(v) ?? 0,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                // ✅ جديد: حقل تاريخ انتهاء الصلاحية
                                _tf(
                                  c: _expiryDateControllers[i],
                                  l: 'expiry_date'.tr(),
                                  i: Icons.event_available,
                                  ro: true,
                                  ot: () => _selectExpiryDate(i),
                                  sfx:
                                      _expiryDates[i] != null &&
                                          _expiryDates[i]!.isBefore(
                                            DateTime.now(),
                                          )
                                      ? 'expired'.tr()
                                      : null,
                                ),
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
                            child: _tf(
                              c: TextEditingController(
                                text: _discountPercent.toString(),
                              ),
                              l: 'discount_percent'.tr(),
                              i: Icons.discount,
                              kt: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              oc: (v) => setState(() {
                                _discountPercent = double.tryParse(v) ?? 0;
                                _syncPaymentValues();
                              }),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _buildDropdown<String>(
                              value: _selectedTaxId,
                              label: 'tax'.tr(),
                              icon: Icons.receipt,
                              items: _taxSettings
                                  .map(
                                    (t) => DropdownMenuItem<String>(
                                      value: t.id,
                                      child: Text('${t.name} (${t.rate}%)'),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) => setState(() {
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
                              }),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // ملخص الفاتورة
                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        color: isDark ? ThemeHelper.darkCard : Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              _sumRow(
                                'subtotal'.tr(),
                                '${_subtotal.toStringAsFixed(2)} $_currencySymbol',
                              ),
                              _sumRow(
                                'discount'.tr(),
                                '-${_discountAmount.toStringAsFixed(2)} $_currencySymbol',
                                isNeg: true,
                              ),
                              _sumRow(
                                'after_discount'.tr(),
                                '${_afterDiscount.toStringAsFixed(2)} $_currencySymbol',
                              ),
                              if (_calculatedBonusAmount > 0)
                                _sumRow(
                                  'bonus'.tr(),
                                  '-${_calculatedBonusAmount.toStringAsFixed(2)} $_currencySymbol',
                                  isNeg: true,
                                  icon: Icons.card_giftcard,
                                ),
                              _sumRow(
                                'tax'.tr(),
                                '${_calculatedTaxAmount.toStringAsFixed(2)} $_currencySymbol',
                              ),
                              const Divider(),
                              _sumRow(
                                'total'.tr(),
                                '${_totalAmount.toStringAsFixed(2)} $_currencySymbol',
                                isBold: true,
                                fs: 18,
                              ),
                              if (_paidAmount > 0)
                                _sumRow(
                                  'remaining_amount'.tr(),
                                  '${_remainingAmount.toStringAsFixed(2)} $_currencySymbol',
                                  c: _remainingAmount <= 0
                                      ? Colors.green
                                      : Colors.red,
                                  isBold: true,
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      _tf(
                        c: _notesController,
                        l: 'notes'.tr(),
                        i: Icons.note,
                        maxLines: 3,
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
                          child: Text(
                            _error!,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),

                      // زر الحفظ
                      SizedBox(
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _isSaving ? null : _savePurchase,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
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
                                  'save_invoice'.tr(),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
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

  // ============================================================
  // شريط الفلاتر والتوجيه (الصندوق، الفترة، مركز التكلفة)
  // ============================================================
  Widget _buildFilterBar(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
          width: 1,
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.start,
        children: [
          _buildFilterDropdown(
            value: _selectedCashBoxId,
            label: 'tr_local_742006'.tr(),
            icon: Icons.account_balance_wallet,
            items: [
              DropdownMenuItem<String>(
                value: null,
                child: Text('select_cashbox'.tr()),
              ),
              ..._cashBoxes.map(
                (b) => DropdownMenuItem<String>(
                  value: b.id,
                  child: Text(b.displayName),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _selectedCashBoxId = v),
          ),
          _buildFilterDropdown(
            value: _selectedPeriodId,
            label: 'filter_report_period'.tr(),
            icon: Icons.calendar_month,
            items: [
              DropdownMenuItem<String>(
                value: null,
                child: Text('select_period_hint'.tr()),
              ),
              ..._periods.map(
                (p) => DropdownMenuItem<String>(
                  value: p.id,
                  child: Text(p.periodName),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _selectedPeriodId = v),
          ),
          _buildFilterDropdown(
            value: _selectedCostCenterId,
            label: 'filter_cost_center'.tr(),
            icon: Icons.account_tree,
            items: [
              DropdownMenuItem<String>(
                value: null,
                child: Text('without_cost_center'.tr()),
              ),
              ..._costCenters.map(
                (c) => DropdownMenuItem<String>(
                  value: c.id,
                  child: Text(c.displayName),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _selectedCostCenterId = v),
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
  }) {
    return SizedBox(
      width: 180,
      child: DropdownButtonFormField<T>(
        initialValue: value,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(
            color: isDark ? Colors.grey[400] : null,
            fontSize: 12,
          ),
          prefixIcon: Icon(
            icon,
            color: isDark ? Colors.grey[400] : null,
            size: 18,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          filled: true,
          fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 4,
          ),
        ),
        dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
        style: TextStyle(
          color: isDark ? Colors.white : Colors.black87,
          fontSize: 12,
        ),
        items: items,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildSearchableProductDropdown(int i) {
    return _SearchablePurchaseProductDropdown(
      products: _products,
      selectedProductId: _items[i].productId,
      currencySymbol: _currencySymbol,
      isDark: isDark,
      onProductSelected: (productId) => _handleProductSelected(i, productId),
      onCreateNew: _addItem,
      convertPrice: _convertPrice,
    );
  }

  Widget _buildBranchDropdown() {
    return _buildDropdown<String?>(
      value: _selectedBranchId,
      label: '${'branch'.tr()} *',
      icon: Icons.store,
      items: [
        DropdownMenuItem<String?>(
          value: null,
          child: Text('select_branch'.tr()),
        ),
        ..._branches.map(
          (b) => DropdownMenuItem<String?>(
            value: b.id,
            child: Text(b.displayName),
          ),
        ),
      ],
      onChanged: (v) => setState(() => _selectedBranchId = v),
      validator: (v) => v == null ? 'required'.tr() : null,
    );
  }

  Widget _buildPartySearchField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: _partySearchController,
          focusNode: _partyFocusNode,
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
          decoration: InputDecoration(
            labelText: 'search_or_add_party'.tr(),
            hintText: 'type_to_search'.tr(),
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _selectedPartyId != null
                ? IconButton(
                    icon: const Icon(Icons.clear, color: Colors.red),
                    onPressed: () => setState(() {
                      _selectedPartyId = null;
                      _partySearchController.clear();
                      _filteredParties = [];
                      _showPartyDropdown = false;
                    }),
                  )
                : null,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            filled: true,
            fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
          ),
          validator: (v) =>
              _selectedPartyId == null ? 'select_party'.tr() : null,
          onChanged: (v) => setState(() {
            if (v.isEmpty) {
              _filteredParties = [];
              _showPartyDropdown = false;
            } else {
              _filteredParties = _parties
                  .where(
                    (p) =>
                        p.displayName.toLowerCase().contains(v.toLowerCase()) ||
                        p.code.toLowerCase().contains(v.toLowerCase()) ||
                        (p.phone?.toLowerCase().contains(v.toLowerCase()) ??
                            false),
                  )
                  .take(8)
                  .toList();
              _showPartyDropdown = true;
            }
          }),
          onTap: () {
            if (_partySearchController.text.isNotEmpty) {
              setState(() => _showPartyDropdown = true);
            }
          },
        ),
        if (_showPartyDropdown && _filteredParties.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: isDark ? ThemeHelper.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            constraints: const BoxConstraints(maxHeight: 300),
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: _filteredParties.length,
              itemBuilder: (context, index) {
                final party = _filteredParties[index];
                return ListTile(
                  leading: const CircleAvatar(
                    radius: 16,
                    child: Icon(Icons.business, size: 18),
                  ),
                  title: Text(
                    party.displayName,
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  subtitle: Text(
                    '${party.code} | ${party.rolesDisplayAr}',
                    style: const TextStyle(fontSize: 10),
                  ),
                  onTap: () {
                    setState(() {
                      _selectedPartyId = party.id;
                      _partySearchController.text = party.displayName;
                      _showPartyDropdown = false;
                    });
                    _partyFocusNode.unfocus();
                  },
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildDropdown<T>({
    required T? value,
    required String label,
    required IconData icon,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
    String? Function(T?)? validator,
  }) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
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

  Widget _tf({
    required TextEditingController c,
    required String l,
    required IconData i,
    String? sfx,
    TextInputType? kt,
    bool ro = false,
    VoidCallback? ot,
    String? Function(String?)? v,
    void Function(String)? oc,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: c,
      readOnly: ro,
      keyboardType: kt,
      maxLines: maxLines,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: l,
        prefixIcon: Icon(i),
        suffixText: sfx,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      onTap: ot,
      validator: v,
      onChanged: oc,
    );
  }

  Widget _sumRow(
    String l,
    String v, {
    bool isNeg = false,
    bool isBold = false,
    double fs = 14,
    Color? c,
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16),
                const SizedBox(width: 4),
              ],
              Text(
                l,
                style: TextStyle(
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  fontSize: fs,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ],
          ),
          Text(
            v,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: c ?? (isNeg ? Colors.red : null),
              fontSize: fs,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// قائمة منسدلة للبحث عن المنتجات
// ============================================================
class _SearchablePurchaseProductDropdown extends StatefulWidget {
  final List<ProductModel> products;
  final String? selectedProductId;
  final String currencySymbol;
  final bool isDark;
  final Function(String?) onProductSelected;
  final VoidCallback onCreateNew;
  final double Function(double) convertPrice;

  const _SearchablePurchaseProductDropdown({
    required this.products,
    this.selectedProductId,
    required this.currencySymbol,
    required this.isDark,
    required this.onProductSelected,
    required this.onCreateNew,
    required this.convertPrice,
  });

  @override
  State<_SearchablePurchaseProductDropdown> createState() =>
      _SearchablePurchaseProductDropdownState();
}

class _SearchablePurchaseProductDropdownState
    extends State<_SearchablePurchaseProductDropdown> {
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
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextFormField(
          controller: _searchController,
          style: TextStyle(
            color: widget.isDark ? Colors.white : Colors.black87,
            fontSize: 13,
          ),
          decoration: InputDecoration(
            labelText: 'product'.tr(),
            hintText: 'search_product'.tr(),
            prefixIcon: Icon(
              Icons.search,
              color: widget.isDark ? Colors.grey[400] : null,
            ),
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
                  icon: const Icon(
                    Icons.add_circle,
                    color: Colors.green,
                    size: 20,
                  ),
                  onPressed: widget.onCreateNew,
                  tooltip: 'add_product'.tr(),
                ),
              ],
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            filled: true,
            fillColor: widget.isDark ? const Color(0xFF2C2C2C) : Colors.white,
          ),
          onChanged: (v) => setState(() {
            if (v.isEmpty) {
              _filteredProducts = widget.products;
              _showDropdown = false;
            } else {
              _filteredProducts = widget.products
                  .where(
                    (p) =>
                        p.name.toLowerCase().contains(v.toLowerCase()) ||
                        p.code.toLowerCase().contains(v.toLowerCase()) ||
                        (p.barcode?.contains(v) ?? false),
                  )
                  .toList();
              _showDropdown = _filteredProducts.isNotEmpty;
            }
          }),
          onTap: () => setState(() {
            _filteredProducts = widget.products;
            _showDropdown = true;
          }),
        ),
        if (_showDropdown)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 250),
            decoration: BoxDecoration(
              color: widget.isDark ? ThemeHelper.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: widget.isDark ? Colors.grey[700]! : Colors.grey[300]!,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 8,
                ),
              ],
            ),
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: _filteredProducts.length,
              itemBuilder: (context, index) {
                final p = _filteredProducts[index];
                final isSelected = _selectedProduct?.id == p.id;
                final convertedPrice = widget.convertPrice(p.purchasePrice);
                return ListTile(
                  selected: isSelected,
                  title: Text(
                    p.displayName,
                    style: TextStyle(
                      fontSize: 13,
                      color: widget.isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  subtitle: Text(
                    '${convertedPrice.toStringAsFixed(2)} ${widget.currencySymbol}',
                  ),
                  onTap: () {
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
