// lib/screens/purchases/edit_purchase_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/currency_provider.dart';
import '../../services/auth_service.dart';
import '../../services/purchase_service.dart';
import '../../services/party_service.dart';
import '../../services/warehouse_service.dart';
import '../../services/product_service.dart';
import '../../services/tax_service.dart';
import '../../services/branch_service.dart';
import '../../services/barcode_service.dart';
import '../../services/exchange_rate_service.dart';
import '../../models/party_model.dart';
import '../../models/warehouse_model.dart';
import '../../models/product_model.dart';
import '../../models/branch_model.dart';
import '../../models/purchase_item_model.dart';
import '../../models/tax_setting_model.dart';
import '../../models/purchase_model.dart';
import '../../models/product_uom_model.dart';
import '../../services/product_uom_service.dart';
import '../products/barcode_scanner_screen.dart';
import '../dashboard/workspace_navigation_scope.dart';

class EditPurchaseScreen extends StatefulWidget {
  final PurchaseModel purchase;
  const EditPurchaseScreen({super.key, required this.purchase});

  @override
  State<EditPurchaseScreen> createState() => _EditPurchaseScreenState();
}

class _EditPurchaseScreenState extends State<EditPurchaseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _notesController = TextEditingController();
  final _dateController = TextEditingController();
  final _dueDateController = TextEditingController();
  final _paidAmountController = TextEditingController();
  final TextEditingController _barcodeSearchController =
      TextEditingController();

  DateTime _selectedDate = DateTime.now();
  DateTime? _dueDate;
  String? _selectedPartyId;
  String? _selectedBranchId;
  String? _selectedWarehouseId;
  String _paymentMethod = 'credit';
  double _paidAmount = 0;
  String _paymentStatus = 'unpaid';
  double _discountPercent = 0;
  double _taxRate = 0;
  String? _selectedTaxId;

  String _selectedCurrency = 'USD';
  double _exchangeRate = 1.0;
  double _bonusPercent = 0;
  double _bonusAmount = 0;
  String _bonusType = 'percent';
  String? _baseCurrencyCode = 'YER';

  List<TaxSettingModel> _taxSettings = [];
  List<PurchaseItemModel> _items = [];
  List<PartyModel> _parties = [];
  List<WarehouseModel> _warehouses = [];
  List<ProductModel> _products = [];
  List<BranchModel> _branches = [];
  bool _isLoading = true;
  bool _isLoadingItems = false;
  bool _isSaving = false;
  String? _error;

  final List<TextEditingController> _quantityControllers = [];
  final List<TextEditingController> _priceControllers = [];
  // ✅ جديد: متحكمات تاريخ الانتهاء
  final List<TextEditingController> _expiryDateControllers = [];
  // ✅ جديد: قائمة تواريخ الانتهاء الفعلية
  final List<DateTime?> _expiryDates = [];
  // ✅ جديد: مفاتيح FocusNode
  final List<FocusNode> _expiryDateFocusNodes = [];

  final PurchaseService _purchaseService = PurchaseService();
  final PartyService _partyService = PartyService();
  final WarehouseService _warehouseService = WarehouseService();
  final ProductService _productService = ProductService();
  final TaxService _taxService = TaxService();
  final BranchService _branchService = BranchService();
  final BarcodeService _barcodeService = BarcodeService();
  final ProductUomService _productUomService = ProductUomService();
  final Map<String, Future<List<ProductUomModel>>> _productUomFutures = {};
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  List<Map<String, dynamic>> _currencies = [];

  @override
  void initState() {
    super.initState();
    _buildCurrencyList();
    _initializeData();
    _loadData();
    _loadPurchaseItems();
  }

  @override
  void dispose() {
    _notesController.dispose();
    _dateController.dispose();
    _dueDateController.dispose();
    _paidAmountController.dispose();
    _barcodeSearchController.dispose();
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
      {'code': 'SAR', 'name': 'tr_local_69582c'.tr(), 'symbol': '_pdf_fragment_0129'.tr()},
      {'code': 'YER', 'name': 'tr_local_c52e48'.tr(), 'symbol': '﷼'},
      {'code': 'AED', 'name': 'tr_local_e8b3c7'.tr(), 'symbol': 'tr_local_9f8d2c'.tr()},
      {'code': 'EGP', 'name': 'tr_local_214423'.tr(), 'symbol': 'tr_local_3c1111'.tr()},
      {'code': 'EUR', 'name': 'tr_local_a3e54b'.tr(), 'symbol': '€'},
      {'code': 'GBP', 'name': 'tr_local_cd7b59'.tr(), 'symbol': '£'},
      {'code': 'KWD', 'name': 'tr_local_6fa9aa'.tr(), 'symbol': 'tr_local_e560a3'.tr()},
      {'code': 'JPY', 'name': 'tr_local_320fa7'.tr(), 'symbol': '¥'},
    ];
  }

  void _initializeData() {
    final p = widget.purchase;
    _selectedDate = p.date;
    _dateController.text = _formatDate(_selectedDate);
    _dueDate = p.dueDate;
    if (_dueDate != null) _dueDateController.text = _formatDate(_dueDate!);
    _selectedPartyId = p.partyId;
    _selectedBranchId = p.branchId;
    _selectedWarehouseId = p.warehouseId;
    _paymentMethod = p.paymentMethod;

    // Preserve the invoice's persisted payment allocation during revision.
    // The payment amount is read-only in this screen; changing it here would
    // desynchronize the invoice from its existing vouchers/allocations.
    _paidAmount = p.paidAmount;
    _paidAmountController.text = p.paidAmount.toString();
    _paymentStatus = p.paymentStatus;

    _discountPercent = p.discountPercent;
    _taxRate = p.taxRate;
    _selectedTaxId = null;
    _selectedCurrency = p.currency;
    _exchangeRate = p.exchangeRate;
    _bonusPercent = p.bonusPercent;
    _bonusAmount = p.bonusAmount;
    _bonusType = p.bonusAmount > 0 ? 'fixed' : 'percent';
    _notesController.text = p.notes ?? '';
  }

  Future<void> _loadPurchaseItems() async {
    if (widget.purchase.id == null) return;
    setState(() => _isLoadingItems = true);
    try {
      final items =
          await _purchaseService.getPurchaseItems(widget.purchase.id!);
      if (!mounted) return;
      setState(() {
        _items = items;
        for (var item in _items) {
          _quantityControllers
              .add(TextEditingController(text: (item.selectedQuantity ?? item.quantity).toString()));
          _priceControllers
              .add(TextEditingController(text: (item.unitPrice * (item.unitFactorToBase ?? 1)).toString()));
          // ✅ جديد: تحميل تاريخ الانتهاء
          final expiry = item.expiryDate;
          _expiryDateControllers.add(TextEditingController(
              text: expiry != null ? _formatDate(expiry) : ''));
          _expiryDates.add(expiry);
          _expiryDateFocusNodes.add(FocusNode());
        }
        _isLoadingItems = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingItems = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final currencyProvider =
          Provider.of<CurrencyProvider>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;
      if (companyId == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      await currencyProvider.initialize(companyId: companyId);
      _baseCurrencyCode = currencyProvider.baseCurrency?.code ?? 'YER';

      final results = await Future.wait([
        _branchService.getBranches(companyId),
        _partyService.getPartiesForPurchases(companyId),
        _warehouseService.getWarehouses(companyId),
        _productService.getProducts(companyId),
        _taxService.getActiveTaxSettings(companyId),
      ]);
      if (!mounted) return;

      setState(() {
        _branches = results[0] as List<BranchModel>;
        _parties = results[1] as List<PartyModel>;
        _warehouses = results[2] as List<WarehouseModel>;
        _products = results[3] as List<ProductModel>;
        _taxSettings = results[4] as List<TaxSettingModel>;

        if (_branches.isNotEmpty && _selectedBranchId == null) {
          _selectedBranchId = _branches.first.id;
        }

        if (_taxSettings.isNotEmpty && _selectedTaxId == null) {
          final d = _taxSettings.firstWhere(
            (t) => t.isDefault,
            orElse: () => _taxSettings.first,
          );
          _selectedTaxId = d.id;
          _taxRate = d.rate;
        }

        _isLoading = false;
      });

      await _loadExchangeRate(_selectedCurrency);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _loadExchangeRate(String currencyCode) async {
    final companyId = widget.purchase.companyId;
    if (companyId == null || companyId.isEmpty) return;
    try {
      if (currencyCode == (_baseCurrencyCode ?? 'YER')) {
        if (mounted) setState(() => _exchangeRate = 1.0);
        return;
      }
      final rate = await _exchangeRateService.getExchangeRateValue(
        fromCurrencyCode: _baseCurrencyCode ?? 'YER',
        toCurrencyCode: currencyCode,
        companyId: companyId,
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

  Future<void> _updateAllProductPrices() async {
    for (int i = 0; i < _items.length; i++) {
      final item = _items[i];
      if (item.productId == null) continue;
      try {
        final product = _products.firstWhere((p) => p.id == item.productId);
        final units = await _getProductUoms(item.productId!);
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
        if (!mounted || i >= _items.length || _items[i].productId != item.productId) continue;
        _priceControllers[i].text = selectedPrice.toStringAsFixed(4);
        _updateItem(i, unitPrice: selectedPrice);
      } catch (_) {}
    }
  }

  double _convertPrice(double priceInBaseCurrency) {
    if (_isBaseCurrency || _exchangeRate <= 0) {
      return priceInBaseCurrency;
    }
    return priceInBaseCurrency * _exchangeRate;
  }

  Future<List<ProductUomModel>> _getProductUoms(String productId) {
    final companyId = widget.purchase.companyId;
    if (companyId == null || companyId.isEmpty) return Future.value(const []);
    return _productUomFutures.putIfAbsent(
      productId,
      () => _productUomService.getProductUoms(
        companyId: companyId,
        productId: productId,
        activeOnly: true,
      ),
    );
  }

  void _changeItemUnit(int index, ProductUomModel unit) {
    if (index < 0 || index >= _items.length || unit.factorToBase <= 0) return;
    final old = _items[index];
    final factor = unit.factorToBase;
    final selectedQuantity = old.quantity / factor;
    final selectedPrice = unit.purchasePrice != null
        ? _convertPrice(unit.purchasePrice!)
        : old.unitPrice * factor;
    final basePrice = selectedPrice / factor;
    setState(() {
      _items[index] = PurchaseItemModel(
        id: old.id,
        purchaseId: old.purchaseId,
        productId: old.productId,
        productName: old.productName,
        quantity: old.quantity,
        unitPrice: basePrice,
        discountPercent: old.discountPercent,
        discountAmount: old.discountAmount,
        taxRate: old.taxRate,
        taxAmount: old.taxAmount,
        total: old.total,
        createdAt: old.createdAt,
        expiryDate: old.expiryDate,
        product: old.product,
        selectedUnitId: unit.id,
        selectedUnitName: unit.name,
        selectedQuantity: selectedQuantity,
        unitFactorToBase: factor,
      );
      _quantityControllers[index].text = selectedQuantity.toStringAsFixed(4);
      _priceControllers[index].text = selectedPrice.toStringAsFixed(4);
      _updatePaymentStatus();
    });
  }

  Future<void> _searchAndAddByBarcode(String barcode) async {
    final cleanBarcode = barcode.trim().replaceAll(RegExp(r'\\s+'), '');
    final companyId = widget.purchase.companyId;
    if (cleanBarcode.isEmpty || companyId == null || companyId.isEmpty) return;

    try {
      final barcodeProduct = await _barcodeService.findByBarcode(
        companyId: companyId,
        barcode: cleanBarcode,
      );
      if (!mounted) return;

      ProductUomModel? selectedUnit;
      ProductModel? matchedProduct;
      if (barcodeProduct != null) {
        for (final candidate in _products) {
          if (candidate.id == barcodeProduct.productId) {
            matchedProduct = candidate;
            break;
          }
        }
      } else {
        selectedUnit = await _productUomService.findByBarcode(
          companyId: companyId,
          barcode: cleanBarcode,
        );
        if (!mounted) return;
        if (selectedUnit != null) {
          for (final candidate in _products) {
            if (candidate.id == selectedUnit.productId) {
              matchedProduct = candidate;
              break;
            }
          }
        }
      }

      if (matchedProduct == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('barcode_not_found'.tr()),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final factor = selectedUnit?.factorToBase ?? 1.0;
      final selectedPrice = _convertPrice(
        selectedUnit?.purchasePrice ?? (matchedProduct.purchasePrice * factor),
      );
      final basePrice = selectedPrice / factor;
      final expiry = matchedProduct.expiryDate;
      setState(() {
        _items.add(PurchaseItemModel(
          purchaseId: widget.purchase.id ?? '',
          productId: matchedProduct!.id,
          productName: matchedProduct.displayName,
          quantity: factor,
          unitPrice: basePrice,
          discountPercent: 0,
          taxRate: _taxRate,
          createdAt: DateTime.now(),
          expiryDate: expiry,
          selectedUnitId: selectedUnit?.id,
          selectedUnitName: selectedUnit?.name,
          selectedQuantity: selectedUnit == null ? null : 1,
          unitFactorToBase: selectedUnit == null ? null : factor,
        ));
        _quantityControllers.add(TextEditingController(text: '1'));
        _priceControllers.add(
          TextEditingController(text: selectedPrice.toStringAsFixed(4)),
        );
        _expiryDateControllers.add(TextEditingController(
          text: expiry != null ? _formatDate(expiry) : '',
        ));
        _expiryDates.add(expiry);
        _expiryDateFocusNodes.add(FocusNode());
        _barcodeSearchController.clear();
        _updatePaymentStatus();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'product_added'.tr()}: ${matchedProduct.displayName}'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: Colors.red,
        ),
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
      await _searchAndAddByBarcode(result);
    }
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

  // ✅ الإصلاح 2: احترام paymentMethod
  void _updatePaymentStatus() {
    if (_paymentMethod == 'credit') {
      _paymentStatus = _paidAmount <= 0
          ? 'unpaid'
          : (_paidAmount >= _totalAmount ? 'paid' : 'partial');
    } else {
      _paymentStatus = _paidAmount >= _totalAmount ? 'paid' : 'partial';
    }
  }


  Future<void> _searchAndAddByBarcode(String barcode) async {
    if (barcode.isEmpty) return;

    final cleanBarcode = barcode.trim().replaceAll(RegExp(r'\s+'), '');

    final companyId = widget.purchase.companyId;
    if (companyId == null || companyId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('lbl_لا_يمكن_البحث_معرف_الشركة_غير_متوفر'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final product = await _barcodeService.findByBarcode(
        companyId: companyId, barcode: cleanBarcode);

    if (!mounted) return;

    if (product == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('barcode_not_found'.tr()),
          backgroundColor: Colors.red));
      return;
    }

    final existingProduct = _products.firstWhere(
        (p) => p.id == product.productId,
        orElse: () => ProductModel(
            id: product.productId,
            code: product.productCode,
            name: product.productName,
            purchasePrice: 0,
            companyId: companyId,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now()));

    final convertedPrice = _convertPrice(existingProduct.purchasePrice);

    setState(() {
      _items.add(PurchaseItemModel(
        purchaseId: widget.purchase.id ?? '',
        productId: product.productId,
        productName: product.productName,
        quantity: 1,
        unitPrice: convertedPrice,
        discountPercent: 0,
        taxRate: _taxRate,
        createdAt: DateTime.now(),
        expiryDate: existingProduct.expiryDate,
      ));
      _quantityControllers.add(TextEditingController(text: '1'));
      _priceControllers
          .add(TextEditingController(text: convertedPrice.toString()));
      // ✅ جديد
      final expiry = existingProduct.expiryDate;
      _expiryDateControllers.add(TextEditingController(
          text: expiry != null ? _formatDate(expiry) : ''));
      _expiryDates.add(expiry);
      _expiryDateFocusNodes.add(FocusNode());
      _barcodeSearchController.clear();
      _updatePaymentStatus();
    });

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${'product_added'.tr()}: ${product.productName}'),
        backgroundColor: Colors.green));
  }

  Future<void> _openBarcodeScanner() async {
    final result = await Navigator.push<String>(context,
        MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()));
    if (result != null && result.isNotEmpty && mounted) {
      _barcodeSearchController.text = result;
      _searchAndAddByBarcode(result);
    }
  }

  double get _subtotal =>
      _items.fold(0, (s, i) => s + i.quantity * i.unitPrice);

  double get _discountAmount => _subtotal * (_discountPercent / 100);

  double get _afterDiscount => _subtotal - _discountAmount;

  double get _calculatedBonusAmount {
    if (_bonusType == 'fixed') return _bonusAmount;
    return _afterDiscount * (_bonusPercent / 100);
  }

  double get _afterBonus => _afterDiscount - _calculatedBonusAmount;

  double get _calculatedTaxAmount => _afterBonus * (_taxRate / 100);

  double get _totalAmount => _afterBonus + _calculatedTaxAmount;

  double get _remainingAmount => _totalAmount - _paidAmount;

  double get _baseTotalAmount {
    if (_selectedCurrency == 'USD' || _exchangeRate <= 0) return _totalAmount;
    return _totalAmount / _exchangeRate;
  }

  bool get isDark => Theme.of(context).brightness == Brightness.dark;

  String get _currencySymbol =>
      PurchaseModel.getCurrencySymbol(_selectedCurrency);

  bool get _isBaseCurrency => _selectedCurrency == (_baseCurrencyCode ?? 'YER');

  @override
  Widget build(BuildContext context) {
    final currencyProvider = context.watch<CurrencyProvider>();
    final baseCurrency = currencyProvider.baseCurrency;
    final baseSymbol = baseCurrency?.symbol ?? '﷼';
    final baseCode = baseCurrency?.code ?? 'YER';

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('edit_purchase_invoice'.tr()),
        centerTitle: true,
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 4),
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
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: _isLoading || _isLoadingItems
          ? const Center(child: CircularProgressIndicator(color: Colors.blue))
          : ResponsivePageContent(child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildCurrencyInfoCard(baseCode, baseSymbol),
                    const SizedBox(height: 16),
                    _buildBasicInfoCard(),
                    const SizedBox(height: 16),
                    _buildPaymentCard(),
                    const SizedBox(height: 16),
                    _buildBonusCard(),
                    const SizedBox(height: 16),
                    _buildProductsSection(),
                    const SizedBox(height: 16),
                    _buildDiscountAndTaxRow(),
                    const SizedBox(height: 16),
                    _buildSummaryCard(),
                    const SizedBox(height: 16),
                    _buildNotesField(),
                    const SizedBox(height: 24),
                    if (_error != null) _buildErrorWidget(),
                    _buildSaveButton(),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            )),
    );
  }

  Widget _buildCurrencyInfoCard(String baseCode, String baseSymbol) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  Colors.blue.withValues(alpha: 0.9),
                  Colors.purple.withValues(alpha: 0.9)
                ]
              : [
                  Colors.blue.withValues(alpha: 0.8),
                  Colors.purple.withValues(alpha: 0.8)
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
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (!_isBaseCurrency)
                  Text(
                    '1 $_selectedCurrency = ${(1 / _exchangeRate).toStringAsFixed(4)} $baseCode',
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBasicInfoCard() {
    return Card(
      color: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              'purchase_revision_fixed_fields_note'.tr(),
              style: TextStyle(
                color: isDark ? Colors.amber[200] : Colors.brown[700],
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _dateController,
              label: '${'date'.tr()} *',
              icon: Icons.calendar_today,
              readOnly: true,
              onTap: _selectDate,
              validator: (v) => v == null || v.isEmpty ? 'required'.tr() : null,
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
                      if (v.length >= 8) _searchAndAddByBarcode(v);
                    },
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
            _buildPartyDropdown(),
            const SizedBox(height: 16),
            _buildWarehouseDropdown(),
            const SizedBox(height: 16),
            _buildBranchDropdown(),
            const SizedBox(height: 16),
            _buildCurrencyDropdown(),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentCard() {
    return Card(
      color: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'payment_method'.tr(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return Colors.blue;
                  }
                  return isDark ? Colors.grey[800] : Colors.grey[200];
                }),
                foregroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return Colors.white;
                  }
                  return isDark ? Colors.white70 : Colors.black87;
                }),
              ),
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
              onSelectionChanged: null,
            ),
            const SizedBox(height: 16),
            if (_paymentMethod == 'credit')
              _buildTextField(
                controller: _dueDateController,
                label: '${'due_date'.tr()} *',
                icon: Icons.event,
                readOnly: true,
                onTap: _selectDueDate,
              )
            else
              _buildTextField(
                controller: _paidAmountController,
                label: 'paid_amount'.tr(),
                icon: Icons.payments,
                readOnly: true,
                suffixText: _currencySymbol,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (v) => setState(() {
                  _paidAmount = double.tryParse(v) ?? 0;
                  _updatePaymentStatus();
                }),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBonusCard() {
    return Card(
      color: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.card_giftcard, color: Colors.blue),
                const SizedBox(width: 8),
                Text(
                  'bonus'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            RadioGroup<String>(
              groupValue: _bonusType,
              onChanged: (v) => setState(() => _bonusType = v!),
              child: Row(
              children: [
                Expanded(
                  child: RadioListTile<String>(
                    title: Text('bonus_percent'.tr()),
                    value: 'percent',
                    dense: true,
                    activeColor: Colors.blue,
                  ),
                ),
                Expanded(
                  child: RadioListTile<String>(
                    title: Text('bonus_fixed'.tr()),
                    value: 'fixed',
                    dense: true,
                    activeColor: Colors.blue,
                  ),
                ),
              ],
            ),
            ),
            const SizedBox(height: 8),
            _buildTextField(
              controller: TextEditingController(
                text: _bonusType == 'percent'
                    ? _bonusPercent.toString()
                    : _bonusAmount.toString(),
              ),
              label: _bonusType == 'percent'
                  ? 'bonus_percent'.tr()
                  : 'bonus_amount'.tr(),
              icon: Icons.card_giftcard,
              suffixText: _bonusType == 'percent' ? '%' : _currencySymbol,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (v) => setState(() {
                final val = double.tryParse(v) ?? 0;
                if (_bonusType == 'percent') {
                  _bonusPercent = val;
                } else {
                  _bonusAmount = val;
                }
                _updatePaymentStatus();
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'products'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const Spacer(),
            IconButton(
              icon: const Icon(Icons.add_circle, color: Colors.green),
              onPressed: _addItem,
              tooltip: 'add_product'.tr(),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _barcodeSearchController,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: 'barcode'.tr(),
                  prefixIcon: const Icon(Icons.qr_code_scanner),
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: _searchAndAddByBarcode,
              ),
            ),
            IconButton(
              tooltip: 'search'.tr(),
              icon: const Icon(Icons.search),
              onPressed: () => _searchAndAddByBarcode(_barcodeSearchController.text),
            ),
            IconButton(
              tooltip: 'scan_barcode'.tr(),
              icon: const Icon(Icons.camera_alt),
              onPressed: _openBarcodeScanner,
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_items.isEmpty)
          Card(
            color: isDark ? const Color(0xFF2C2C2C) : Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text('press_plus_to_add'.tr())),
            ),
          )
        else
          ...List.generate(
            _items.length,
            (i) => _buildProductItemCard(i),
          ),
      ],
    );
  }

  Widget _buildProductItemCard(int i) {
    return Card(
      color: _getProductCardColor(i, isDark),
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: _buildProductDropdown(i)),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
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
                  if (units.isEmpty) return const SizedBox.shrink();
                  ProductUomModel? baseUnit;
                  for (final unit in units) {
                    if (unit.isBase) { baseUnit = unit; break; }
                  }
                  final selectedId = _items[i].selectedUnitId ?? baseUnit?.id;
                  return DropdownButtonFormField<String>(
                    key: ValueKey(_items[i].productId),
                    initialValue: units.any((u) => u.id == selectedId) ? selectedId : null,
                    decoration: InputDecoration(
                      labelText: 'uom_selected_unit'.tr(),
                      border: const OutlineInputBorder(),
                    ),
                    items: units.where((unit) => unit.id != null).map((unit) =>
                      DropdownMenuItem<String>(
                        value: unit.id!,
                        child: Text('${unit.name} · ×${unit.factorToBase}'),
                      ),
                    ).toList(),
                    onChanged: (id) {
                      for (final unit in units) {
                        if (unit.id == id) { _changeItemUnit(i, unit); break; }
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
                  child: _buildTextField(
                    controller: _quantityControllers[i],
                    label: 'quantity'.tr(),
                    icon: Icons.production_quantity_limits,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (v) {
                      _updateItem(
                        i,
                        quantity: double.tryParse(v) ?? 0,
                      );
                      _updatePaymentStatus();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _buildTextField(
                    controller: _priceControllers[i],
                    label: 'purchase_price'.tr(),
                    icon: Icons.sell,
                    suffixText: _currencySymbol,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (v) {
                      _updateItem(
                        i,
                        unitPrice: double.tryParse(v) ?? 0,
                      );
                      _updatePaymentStatus();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // ✅ جديد: حقل تاريخ انتهاء الصلاحية
            _buildTextField(
              controller: _expiryDateControllers[i],
              label: 'expiry_date'.tr(),
              icon: Icons.event_available,
              readOnly: true,
              onTap: () => _selectExpiryDate(i),
              suffixText: _expiryDates[i] != null &&
                      _expiryDates[i]!.isBefore(DateTime.now())
                  ? 'expired'.tr()
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiscountAndTaxRow() {
    return Row(
      children: [
        Expanded(
          child: _buildTextField(
            controller: TextEditingController(
              text: _discountPercent.toString(),
            ),
            label: 'discount_percent'.tr(),
            icon: Icons.discount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (v) {
              setState(
                () => _discountPercent = double.tryParse(v) ?? 0,
              );
              _updatePaymentStatus();
            },
          ),
        ),
        const SizedBox(width: 16),
        _buildTaxDropdown(),
      ],
    );
  }

  Widget _buildSummaryCard() {
    return Card(
      color: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _buildSummaryRow(
              'subtotal'.tr(),
              '${_subtotal.toStringAsFixed(2)} $_currencySymbol',
            ),
            _buildSummaryRow(
              'discount'.tr(),
              '- ${_discountAmount.toStringAsFixed(2)} $_currencySymbol',
              isNeg: true,
            ),
            _buildSummaryRow(
              'after_discount'.tr(),
              '${_afterDiscount.toStringAsFixed(2)} $_currencySymbol',
            ),
            if (_calculatedBonusAmount > 0)
              _buildSummaryRow(
                'bonus'.tr(),
                '- ${_calculatedBonusAmount.toStringAsFixed(2)} $_currencySymbol',
                isNeg: true,
                icon: Icons.card_giftcard,
              ),
            if (_calculatedBonusAmount > 0)
              _buildSummaryRow(
                'after_bonus'.tr(),
                '${_afterBonus.toStringAsFixed(2)} $_currencySymbol',
              ),
            _buildSummaryRow(
              '${'tax'.tr()} ${_taxRate.toStringAsFixed(2)}%',
              '${_calculatedTaxAmount.toStringAsFixed(2)} $_currencySymbol',
            ),
            Divider(color: isDark ? Colors.grey[600] : Colors.grey[300]),
            _buildSummaryRow(
              'total'.tr(),
              '${_totalAmount.toStringAsFixed(2)} $_currencySymbol',
              isBold: true,
              fontSize: 18,
            ),
            if (!_isBaseCurrency && _exchangeRate > 0)
              _buildSummaryRow(
                'base_amount'.tr(),
                '${_baseTotalAmount.toStringAsFixed(2)} $_baseCurrencyCode',
                fontSize: 12,
                color: Colors.grey,
              ),
            if (_paidAmount > 0) ...[
              const SizedBox(height: 4),
              _buildSummaryRow(
                'paid_amount'.tr(),
                '${_paidAmount.toStringAsFixed(2)} $_currencySymbol',
                color: Colors.green,
              ),
              _buildSummaryRow(
                'remaining_amount'.tr(),
                '${_remainingAmount.toStringAsFixed(2)} $_currencySymbol',
                color: Colors.red,
                isBold: true,
              ),
            ],
            const SizedBox(height: 8),
            _buildPaymentStatusBadge(),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentStatusBadge() {
    Color color;
    String text;

    if (_paymentStatus == 'paid') {
      color = Colors.green;
      text = 'fully_paid'.tr();
    } else if (_paymentStatus == 'partial') {
      color = Colors.orange;
      text = 'partially_paid'.tr();
    } else {
      color = Colors.red;
      text = 'unpaid'.tr();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.3 : 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildNotesField() {
    return _buildTextField(
      controller: _notesController,
      label: 'notes'.tr(),
      icon: Icons.note,
    );
  }

  Widget _buildErrorWidget() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: isDark ? 0.3 : 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _error!,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveButton() {
    return SizedBox(
      height: 50,
      child: ElevatedButton(
        onPressed: _isSaving ? null : _savePurchase,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.blue,
          foregroundColor: Colors.white,
          disabledBackgroundColor: Colors.blue.withValues(alpha: 0.6),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                  const Icon(Icons.save, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'save_changes'.tr(),
                    style: const TextStyle(
                      fontSize: 18,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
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
    String? suffixText,
    TextInputType? keyboardType,
    bool readOnly = false,
    VoidCallback? onTap,
    String? Function(String?)? validator,
    void Function(String)? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      keyboardType: keyboardType,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: isDark ? Colors.grey[400] : null),
        prefixIcon: Icon(icon, color: isDark ? Colors.grey[400] : null),
        suffixText: suffixText,
        suffixStyle: TextStyle(
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.blue, width: 2),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
        isDense: true,
      ),
      onTap: onTap,
      validator: validator,
      onChanged: onChanged,
    );
  }

  Widget _buildDropdown<T>({
    required T? value,
    required String label,
    required IconData icon,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
    String? Function(T?)? validator,
    bool enabled = true,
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
      dropdownColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      items: items,
      onChanged: enabled ? onChanged : null,
      validator: validator,
    );
  }

  Widget _buildBranchDropdown() {
    if (_branches.isEmpty) return const SizedBox.shrink();
    return _buildDropdown<String?>(
      value: _selectedBranchId,
      label: 'branch'.tr(),
      icon: Icons.store,
      items: _branches
          .map((b) => DropdownMenuItem<String?>(
                value: b.id,
                child: Text(b.displayName),
              ))
          .toList(),
      onChanged: (v) => setState(() => _selectedBranchId = v),
      enabled: false,
      validator: (v) => v == null ? 'required'.tr() : null,
    );
  }

  Widget _buildPartyDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildDropdown<String?>(
          value: _selectedPartyId,
          label: 'select_party'.tr(),
          icon: Icons.people,
          items: _buildPartyItems(),
          onChanged: (v) => setState(() => _selectedPartyId = v),
          enabled: false,
          validator: (v) => v == null ? 'required'.tr() : null,
        ),
        if (_selectedPartyId != null) ...[
          const SizedBox(height: 8),
          _buildSelectedPartyInfo(),
        ],
      ],
    );
  }

  List<DropdownMenuItem<String?>> _buildPartyItems() {
    final items = <DropdownMenuItem<String?>>[
      DropdownMenuItem<String?>(
        value: null,
        child: Text('select_party'.tr()),
      ),
    ];

    for (var p in _parties) {
      final color = _getPartyColor(p);
      items.add(
        DropdownMenuItem<String?>(
          value: p.id,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 130,
                child: Text(
                  p.displayName,
                  style: const TextStyle(fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              if (p.isMultiRole)
                Container(
                  margin: const EdgeInsets.only(left: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.purple.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'multi_role'.tr(),
                    style: const TextStyle(fontSize: 7, color: Colors.purple),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return items;
  }

  Widget _buildSelectedPartyInfo() {
    if (_selectedPartyId == null || _parties.isEmpty) {
      return const SizedBox.shrink();
    }

    PartyModel? party;
    try {
      party = _parties.firstWhere((p) => p.id == _selectedPartyId);
    } catch (_) {
      return const SizedBox.shrink();
    }

    final color = _getPartyColor(party);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: color,
            child: Text(
              party.firstName.isNotEmpty
                  ? party.firstName[0].toUpperCase()
                  : '?',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  party.displayName,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 12,
                  ),
                ),
                Text(
                  '${party.code} | ${party.rolesDisplayAr}',
                  style: TextStyle(
                    fontSize: 10,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: party.roles.map((r) => _buildRoleBadge(r)).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _getPartyColor(PartyModel p) {
    if (p.isMultiRole) return Colors.purple;
    if (p.isCustomer) return Colors.blue;
    if (p.isSupplier) return Colors.orange;
    if (p.isEmployee) return Colors.teal;
    return Colors.grey;
  }

  Widget _buildRoleBadge(String role) {
    IconData icon;
    Color color;
    String labelKey;

    switch (role) {
      case 'customer':
        icon = Icons.person;
        color = Colors.blue;
        labelKey = 'customer';
        break;
      case 'supplier':
        icon = Icons.business;
        color = Colors.orange;
        labelKey = 'supplier';
        break;
      case 'employee':
        icon = Icons.badge;
        color = Colors.teal;
        labelKey = 'employee';
        break;
      default:
        icon = Icons.help;
        color = Colors.grey;
        labelKey = role;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 9, color: color),
          const SizedBox(width: 2),
          Text(
            labelKey.tr(),
            style: TextStyle(
              fontSize: 8,
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWarehouseDropdown() {
    final items = <DropdownMenuItem<String?>>[
      DropdownMenuItem<String?>(
        value: null,
        child: Text('select_warehouse'.tr()),
      ),
    ];

    for (var w in _warehouses) {
      items.add(
        DropdownMenuItem<String?>(
          value: w.id,
          child: Text(w.name),
        ),
      );
    }

    return _buildDropdown<String?>(
      value: _selectedWarehouseId,
      label: 'warehouse'.tr(),
      icon: Icons.warehouse,
      items: items,
      onChanged: (v) => setState(() => _selectedWarehouseId = v),
      enabled: false,
      validator: (v) => v == null ? 'required'.tr() : null,
    );
  }

  Widget _buildCurrencyDropdown() {
    return _buildDropdown<String>(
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
      enabled: false,
      validator: (v) => v == null ? 'required'.tr() : null,
    );
  }

  Widget _buildProductDropdown(int i) {
    final items = <DropdownMenuItem<String?>>[
      DropdownMenuItem<String?>(
        value: null,
        child: Text('select_product'.tr()),
      ),
    ];

    for (var p in _products) {
      final convertedPrice = _convertPrice(p.purchasePrice);
      items.add(
        DropdownMenuItem<String?>(
          value: p.id,
          child: Text(
            '${p.name} - ${convertedPrice.toStringAsFixed(2)} $_currencySymbol',
          ),
        ),
      );
    }

    return _buildDropdown<String?>(
      value: _items[i].productId,
      label: 'product'.tr(),
      icon: Icons.inventory,
      items: items,
      onChanged: (v) {
        _updateItem(i, productId: v);
        _updatePaymentStatus();
      },
    );
  }

  Widget _buildTaxDropdown() {
    return Expanded(
      child: _buildDropdown<String?>(
        value: _selectedTaxId,
        label: 'tax'.tr(),
        icon: Icons.receipt,
        items: _taxSettings
            .map((t) => DropdownMenuItem<String?>(
                  value: t.id,
                  child: Text('${t.name} (${t.rate}%)'),
                ))
            .toList(),
        onChanged: (v) => setState(() {
          _selectedTaxId = v;
          if (v != null) {
            _taxRate = _taxSettings.firstWhere((t) => t.id == v).rate;
            for (int j = 0; j < _items.length; j++) {
              _updateItem(j, taxRate: _taxRate);
            }
          }
          _updatePaymentStatus();
        }),
      ),
    );
  }

  Widget _buildSummaryRow(
    String label,
    String value, {
    bool isNeg = false,
    bool isBold = false,
    double fontSize = 14,
    Color? color,
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 16,
                  color: isDark ? Colors.grey[400] : Colors.black54,
                ),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  fontSize: fontSize,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ],
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: color ??
                  (isNeg ? Colors.red : (isDark ? Colors.white : null)),
              fontSize: fontSize,
            ),
          ),
        ],
      ),
    );
  }

  void _addItem() {
    setState(() {
      _items.add(
        PurchaseItemModel(
          purchaseId: widget.purchase.id ?? '',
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
      _updatePaymentStatus();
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
      _updatePaymentStatus();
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
      String? pid = old.productId;
      String? pn = old.productName;
      double up = old.unitPrice;
      double qty = old.quantity;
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
        expiry = p.expiryDate ?? expiry;
        _priceControllers[i].text = up.toStringAsFixed(2);
        _quantityControllers[i].text = selectedQty.toStringAsFixed(0);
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

      if (expiryDate != null) {
        expiry = expiryDate;
        _expiryDateControllers[i].text = _formatDate(expiryDate);
        _expiryDates[i] = expiryDate;
      }

      _items[i] = PurchaseItemModel(
        id: old.id,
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
        product: old.product,
        selectedUnitId: selectedUnitId,
        selectedUnitName: selectedUnitName,
        selectedQuantity: selectedUnitId == null ? null : selectedQty,
        unitFactorToBase: selectedUnitId == null ? null : factor,
      );
    });
  }

  Future<void> _selectDate() async {
    final p = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      locale: context.locale,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.blue,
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
    final p = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? _selectedDate.add(const Duration(days: 30)),
      firstDate: _selectedDate,
      lastDate: DateTime(2030),
      locale: context.locale,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.blue,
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
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.blue,
            brightness: isDark ? Brightness.dark : Brightness.light,
          ),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      _updateItem(index, expiryDate: picked);
    }
  }

  // ✅ جديد: لون البطاقة حسب حالة الصلاحية
  Color? _getProductCardColor(int i, bool isDark) {
    final expiry = _expiryDates[i];
    if (expiry == null) return isDark ? const Color(0xFF2C2C2C) : Colors.white;

    final daysLeft = expiry.difference(DateTime.now()).inDays;
    if (daysLeft < 0) {
      return isDark ? Colors.red.withValues(alpha: 0.2) : Colors.red.shade50;
    } else if (daysLeft < 30) {
      return isDark ? Colors.orange.withValues(alpha: 0.2) : Colors.orange.shade50;
    }
    return isDark ? const Color(0xFF2C2C2C) : Colors.white;
  }

  Future<void> _savePurchase() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedBranchId == null) {
      _showError('no_branch_selected'.tr());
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
    if (_paymentMethod == 'credit' && _dueDate == null) {
      _showError('select_due_date'.tr());
      return;
    }

    for (var item in _items) {
      if (item.productId == null) {
        _showError('select_product_all_lines'.tr());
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
      final companyId = widget.purchase.companyId ?? await authService.getCurrentCompanyId();
      if (companyId == null || companyId.isEmpty) throw Exception('company_required'.tr());

      // ✅ الإصلاح 3: استخدم _syncPaymentValues بدل _updatePaymentStatus
      _updatePaymentStatus();

      final purchase = await _purchaseService.updatePurchase(
        purchaseId: widget.purchase.id!,
        expectedVersion: widget.purchase.documentVersion,
        companyId: companyId,
        purchaseNumber: widget.purchase.purchaseNumber,
        periodId: widget.purchase.periodId,
        cashBoxId: widget.purchase.cashBoxId,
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
      );

      if (!mounted) return;

      if (purchase != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text('purchase_updated'.tr(args: [purchase.purchaseNumber])),
            backgroundColor: Colors.green,
          ),
        );
        if (mounted) {
          final workspace = WorkspaceNavigationScope.maybeOf(context);
          if (workspace != null) {
            workspace.closeCurrentPage();
          } else {
            Navigator.pop(context, true);
          }
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('purchase_update_queued'.tr()),
            backgroundColor: Colors.orange,
          ),
        );
        final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showError(String message) {
    setState(() => _error = message);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.orange,
      ),
    );
  }
}
