// lib/screens/sales/edit_sales_invoice_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/permission_provider.dart';
import '../../providers/currency_provider.dart';
import '../../services/auth_service.dart';
import '../../services/sales_service.dart';
import '../../services/party_service.dart';
import '../../services/warehouse_service.dart';
import '../../services/product_service.dart';
import '../../services/barcode_service.dart';
import '../../services/tax_service.dart';
import '../../services/branch_service.dart';
import '../../services/exchange_rate_service.dart';
import '../../models/party_model.dart';
import '../../models/warehouse_model.dart';
import '../../models/product_model.dart';
import '../../models/branch_model.dart';
import '../../models/sales_invoice_model.dart';
import '../../models/sales_invoice_item_model.dart';
import '../../models/product_uom_model.dart';
import '../../services/product_uom_service.dart';
import '../../models/tax_setting_model.dart';
import '../../utils/theme_helper.dart';
import '../products/barcode_scanner_screen.dart';
import '../dashboard/workspace_navigation_scope.dart';

class EditSalesInvoiceScreen extends StatefulWidget {
  final String invoiceId;
  const EditSalesInvoiceScreen({super.key, required this.invoiceId});

  @override
  State<EditSalesInvoiceScreen> createState() => _EditSalesInvoiceScreenState();
}

class _EditSalesInvoiceScreenState extends State<EditSalesInvoiceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _notesController = TextEditingController();
  final _dateController = TextEditingController();
  final _dueDateController = TextEditingController();
  final _paidAmountController = TextEditingController();
  final _barcodeSearchController = TextEditingController();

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
  List<Map<String, dynamic>> _currencies = [];

  List<TaxSettingModel> _taxSettings = [];
  final List<SalesInvoiceItemModel> _items = [];
  List<PartyModel> _parties = [];
  List<WarehouseModel> _warehouses = [];
  List<ProductModel> _products = [];
  List<BranchModel> _branches = [];
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  SalesInvoiceModel? _originalInvoice;
  String? _companyId;

  final List<TextEditingController> _quantityControllers = [];
  final List<TextEditingController> _priceControllers = [];
  final List<TextEditingController> _discountControllers = [];

  final SalesService _salesService = SalesService();
  final PartyService _partyService = PartyService();
  final WarehouseService _warehouseService = WarehouseService();
  final ProductService _productService = ProductService();
  final TaxService _taxService = TaxService();
  final BranchService _branchService = BranchService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();
  final ProductUomService _productUomService = ProductUomService();
  final BarcodeService _barcodeService = BarcodeService();
  final Map<String, Future<List<ProductUomModel>>> _productUomFutures = {};

  String get _currencySymbol =>
      SalesInvoiceModel.getCurrencySymbol(_selectedCurrency);
  bool get _isBaseCurrency => _selectedCurrency == (_baseCurrencyCode ?? 'YER');

  String? _baseCurrencyCode;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final currencyProvider =
          Provider.of<CurrencyProvider>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;
      if (_companyId != null) {
        await currencyProvider.initialize(companyId: _companyId);
        _baseCurrencyCode = currencyProvider.baseCurrency?.code ?? 'YER';
      }

      if (_companyId != null) {
        final results = await Future.wait([
          _partyService.getPartiesForSales(_companyId!),
          _warehouseService.getWarehouses(_companyId!),
          _productService.getProducts(_companyId!),
          _taxService.getActiveTaxSettings(_companyId!),
          _salesService.getSalesInvoiceWithDetails(widget.invoiceId),
          _salesService.getSalesInvoiceItems(widget.invoiceId),
          _branchService.getBranches(_companyId!),
        ]);

        if (mounted) {
          setState(() {
            _parties = results[0] as List<PartyModel>;
            _warehouses = results[1] as List<WarehouseModel>;
            _products = results[2] as List<ProductModel>;
            _taxSettings = results[3] as List<TaxSettingModel>;
            _originalInvoice = results[4] as SalesInvoiceModel;
            final items = results[5] as List<SalesInvoiceItemModel>;
            _branches = results[6] as List<BranchModel>;

            _selectedPartyId = _originalInvoice!.partyId;
            _selectedBranchId = _originalInvoice!.branchId;
            _selectedWarehouseId = _originalInvoice!.warehouseId;
            _selectedDate = _originalInvoice!.date;
            _dueDate = _originalInvoice!.dueDate;
            _paymentMethod = _originalInvoice!.paymentMethod;

            // ✅ الإصلاح 3: تصفير paidAmount عند credit
            if (_paymentMethod == 'credit') {
              _paidAmount = 0;
              _paymentStatus = 'unpaid';
            } else {
              _paidAmount = _originalInvoice!.paidAmount;
              _paymentStatus = _originalInvoice!.paymentStatus;
            }

            _discountPercent = _originalInvoice!.discountPercent;
            _taxRate = _originalInvoice!.taxRate;
            _selectedCurrency = _originalInvoice!.currency;
            _exchangeRate = _originalInvoice!.exchangeRate;
            _bonusPercent = _originalInvoice!.bonusPercent;
            _bonusAmount = _originalInvoice!.bonusAmount;
            _bonusType =
                _originalInvoice!.bonusAmount > 0 ? 'fixed' : 'percent';

            _notesController.text = _originalInvoice!.notes ?? '';
            _dateController.text = _fmt(_selectedDate);
            if (_dueDate != null) _dueDateController.text = _fmt(_dueDate!);
            _paidAmountController.text = _paidAmount.toString();

            _currencies = _buildCurrencyList();

            if (_taxSettings.isNotEmpty) {
              final d = _taxSettings.firstWhere((t) => t.isDefault,
                  orElse: () => _taxSettings.first);
              _selectedTaxId = d.id;
            }

            for (var item in items) {
              final qtyController =
                  TextEditingController(text: (item.selectedQuantity ?? item.quantity).toStringAsFixed(4));
              final priceController = TextEditingController(
                  text: (item.unitPrice * (item.unitFactorToBase ?? 1)).toStringAsFixed(4));
              final discController = TextEditingController(
                  text: item.discountPercent.toStringAsFixed(0));
              _items.add(item);
              _quantityControllers.add(qtyController);
              _priceControllers.add(priceController);
              _discountControllers.add(discController);
            }
          });
        }
      }
    } catch (e) {
      debugPrint('Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> _buildCurrencyList() {
    final currencies = <Map<String, dynamic>>[];
    final supported = [
      'USD',
      'SAR',
      'YER',
      'AED',
      'EGP',
      'EUR',
      'GBP',
      'KWD',
      'JPY'
    ];
    final names = {
      'USD': 'tr_local_8f18ae'.tr(),
      'SAR': 'tr_local_69582c'.tr(),
      'YER': 'tr_local_c52e48'.tr(),
      'AED': 'tr_local_e8b3c7'.tr(),
      'EGP': 'tr_local_214423'.tr(),
      'EUR': 'tr_local_a3e54b'.tr(),
      'GBP': 'tr_local_cd7b59'.tr(),
      'KWD': 'tr_local_6fa9aa'.tr(),
      'JPY': 'tr_local_320fa7'.tr(),
    };
    for (final code in supported) {
      currencies.add({
        'code': code,
        'name': names[code] ?? code,
        'symbol': SalesInvoiceModel.getCurrencySymbol(code),
      });
    }
    return currencies;
  }

  Future<double> _getExchangeRateForCurrency(String currencyCode) async {
    try {
      if (currencyCode == (_baseCurrencyCode ?? 'YER')) return 1.0;
      if (_companyId == null) return 1.0;

      final rate = await _exchangeRateService.getExchangeRateValue(
        fromCurrencyCode: _baseCurrencyCode ?? 'YER',
        toCurrencyCode: currencyCode,
        companyId: _companyId,
      );
      return rate ?? 1.0;
    } catch (e) {
      debugPrint('❌ Error getting exchange rate: $e');
      return 1.0;
    }
  }

  // ============================================================
  // دوال الـ UI
  // ============================================================
  Widget _buildBranchDropdown() {
    if (_branches.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DropdownButtonFormField<String?>(
      initialValue: _selectedBranchId,
      decoration: InputDecoration(
        labelText: 'branch'.tr(),
        prefixIcon: Icon(Icons.store, color: isDark ? Colors.grey[400] : null),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      items: _branches
          .map((b) => DropdownMenuItem<String?>(
                value: b.id,
                child: Text(b.displayName),
              ))
          .toList(),
      onChanged: (value) => setState(() => _selectedBranchId = value),
      validator: (value) => value == null ? 'required'.tr() : null,
    );
  }

  Widget _buildPartyDropdown() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildDropdown<String?>(
          value: _selectedPartyId,
          label: 'select_party'.tr(),
          icon: Icons.people,
          items: _buildPartyItems(),
          onChanged: (v) => setState(() => _selectedPartyId = v),
          validator: (v) => v == null ? 'required'.tr() : null,
          dark: isDark,
        ),
        if (_selectedPartyId != null) ...[
          const SizedBox(height: 8),
          _buildSelectedPartyInfo()
        ],
      ],
    );
  }

  Widget _buildSelectedPartyInfo() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
          border: Border.all(color: color.withValues(alpha: 0.3))),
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
                      fontSize: 11))),
          const SizedBox(width: 8),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(party.displayName,
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                      fontSize: 12)),
              Text('${party.code} | ${party.rolesDisplayAr}',
                  style: TextStyle(
                      fontSize: 10,
                      color: isDark ? Colors.grey[400] : Colors.grey[600])),
              const SizedBox(height: 4),
              Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children:
                      party.roles.map((r) => _buildRoleBadge(r)).toList()),
            ]),
          ),
        ],
      ),
    );
  }

  List<DropdownMenuItem<String?>> _buildPartyItems() {
    final items = <DropdownMenuItem<String?>>[];
    items.add(DropdownMenuItem<String?>(
      value: null,
      child: Text('select_party'.tr()),
    ));
    for (var p in _parties) {
      final color = _getPartyColor(p);
      items.add(DropdownMenuItem<String?>(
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
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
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
      ));
    }
    return items;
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
            border: Border.all(color: color.withValues(alpha: 0.3))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 9, color: color),
          const SizedBox(width: 2),
          Text(labelKey.tr(),
              style: TextStyle(
                  fontSize: 8, color: color, fontWeight: FontWeight.bold))
        ]));
  }

  Future<void> _onCurrencyChanged(String? code) async {
    if (code == null || code == _selectedCurrency) return;

    setState(() => _isLoading = true);
    try {
      final rate = await _getExchangeRateForCurrency(code);
      if (mounted) {
        setState(() {
          _selectedCurrency = code;
          _exchangeRate = rate;
          _isLoading = false;
        });
        _updateProductPrices();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _updateProductPrices() async {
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
        final selectedPrice = selectedUnit?.sellingPrice != null
            ? _convertPrice(selectedUnit!.sellingPrice!)
            : _convertPrice(product.sellingPrice) * factor;
        if (!mounted || i >= _items.length || _items[i].productId != item.productId) continue;
        _priceControllers[i].text = selectedPrice.toStringAsFixed(4);
        _updateItem(i, unitPrice: selectedPrice);
      } catch (_) {}
    }
  }

  double _convertPrice(double priceInBaseCurrency) {
    if (_isBaseCurrency || _exchangeRate <= 0) return priceInBaseCurrency;
    return priceInBaseCurrency * _exchangeRate;
  }

  Future<List<ProductUomModel>> _getProductUoms(String productId) {
    final companyId = _companyId;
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
    final selectedPrice = unit.sellingPrice != null
        ? _convertPrice(unit.sellingPrice!)
        : old.unitPrice * factor;
    final basePrice = selectedPrice / factor;
    setState(() {
      _items[index] = SalesInvoiceItemModel(
        id: old.id,
        invoiceId: old.invoiceId,
        productId: old.productId,
        productName: old.productName,
        quantity: old.quantity,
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
        product: old.product,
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

  Future<void> _searchAndAddByBarcode(String barcode) async {
    final cleanBarcode = barcode.trim().replaceAll(RegExp(r'\s+'), '');
    final companyId = _companyId;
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
        matchedProduct ??= ProductModel(
          id: barcodeProduct.productId,
          code: barcodeProduct.productCode,
          name: barcodeProduct.productName,
          sellingPrice: barcodeProduct.sellingPrice ?? 0,
          companyId: companyId,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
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
          if (matchedProduct == null) {
            final refreshedProducts = await _productService.getProducts(companyId);
            if (!mounted) return;
            for (final candidate in refreshedProducts) {
              if (candidate.id == selectedUnit.productId) {
                matchedProduct = candidate;
                break;
              }
            }
          }
        }
      }

      final product = matchedProduct;
      if (product == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('barcode_not_found'.tr()),
          backgroundColor: Colors.red,
        ));
        return;
      }

      final factor = selectedUnit?.factorToBase ?? 1.0;
      final selectedPrice = _convertPrice(
        selectedUnit?.sellingPrice ?? (product.sellingPrice * factor),
      );
      setState(() {
        _items.add(SalesInvoiceItemModel(
          invoiceId: widget.invoiceId,
          productId: product.id,
          productName: product.displayName,
          quantity: factor,
          unitPrice: selectedPrice / factor,
          discountPercent: 0,
          taxRate: _taxRate,
          createdAt: DateTime.now(),
          expiryDate: product.expiryDate,
          selectedUnitId: selectedUnit?.id,
          selectedUnitName: selectedUnit?.name,
          selectedQuantity: selectedUnit == null ? null : 1,
          unitFactorToBase: selectedUnit == null ? null : factor,
        ));
        _quantityControllers.add(TextEditingController(text: '1'));
        _priceControllers.add(
          TextEditingController(text: selectedPrice.toStringAsFixed(4)),
        );
        _discountControllers.add(TextEditingController(text: '0'));
        _barcodeSearchController.clear();
        _syncPaymentValues();
      });

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${'product_added'.tr()}: ${product.displayName}'),
        backgroundColor: Colors.green,
      ));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error.toString()),
          backgroundColor: Colors.red,
        ));
      }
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

  void _addItem() {
    final qtyController = TextEditingController(text: '1');
    final priceController = TextEditingController(text: '0');
    final discController = TextEditingController(text: '0');
    setState(() {
      _items.add(SalesInvoiceItemModel(
          invoiceId: widget.invoiceId,
          productId: null,
          productName: null,
          quantity: 1,
          unitPrice: 0,
          discountPercent: 0,
          taxRate: _taxRate,
          createdAt: DateTime.now()));
      _quantityControllers.add(qtyController);
      _priceControllers.add(priceController);
      _discountControllers.add(discController);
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

  void _updateItem(int i,
      {String? productId,
      double? quantity,
      double? unitPrice,
      double? discountPercent,
      double? taxRate}) {
    setState(() {
      final old = _items[i];
      String? pid = old.productId, pn = old.productName;
      String? itemId = old.id;
      double up = old.unitPrice, qty = old.quantity;
      double factor = old.unitFactorToBase ?? 1;
      double selectedQty = old.selectedQuantity ?? old.quantity;
      String? selectedUnitId = old.selectedUnitId;
      String? selectedUnitName = old.selectedUnitName;
      DateTime? expiry = old.expiryDate;
      double? costPerUnitBase = old.costPerUnitBase;
      String? costCurrencyCode = old.costCurrencyCode;

      if (productId != null) {
        final p = _products.firstWhere((x) => x.id == productId);
        if (old.productId != productId) {
          itemId = null;
          costPerUnitBase = null;
          costCurrencyCode = null;
        }
        pid = productId;
        pn = p.displayName;
        up = _convertPrice(p.sellingPrice);
        qty = old.quantity;
        factor = 1;
        selectedQty = qty;
        selectedUnitId = null;
        selectedUnitName = null;
        expiry = p.expiryDate;
        _priceControllers[i].text = up.toStringAsFixed(2);
        _quantityControllers[i].text = selectedQty.toStringAsFixed(0);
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
        _discountControllers[i].text = discountPercent.toStringAsFixed(0);
      }
      _items[i] = SalesInvoiceItemModel(
        id: itemId,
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
        costPerUnitBase: costPerUnitBase,
        costCurrencyCode: costCurrencyCode,
        createdAt: old.createdAt,
        expiryDate: expiry,
        product: old.product,
        selectedUnitId: selectedUnitId,
        selectedUnitName: selectedUnitName,
        selectedQuantity: selectedUnitId == null ? null : selectedQty,
        unitFactorToBase: selectedUnitId == null ? null : factor,
      );
      _syncPaymentValues();
    });
  }

  // ============================================================
  // دوال الحساب
  // ============================================================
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
    if (_isBaseCurrency || _exchangeRate <= 0) return _totalAmount;
    return _totalAmount / _exchangeRate;
  }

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
  // حفظ الفاتورة
  // ============================================================
  Future<void> _updateInvoice() async {
    if (!_formKey.currentState!.validate()) return;
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);

    if (!permissionProvider.hasPermission('sales.update')) {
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

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId == null) throw Exception('company_required'.tr());

      // ✅ الإصلاح 5: استخدم _syncPaymentValues
      _syncPaymentValues();

      final result = await _salesService.updateSalesInvoice(
        invoiceId: widget.invoiceId,
        expectedVersion: _originalInvoice!.documentVersion,
        baseCurrencyCode: _originalInvoice!.baseCurrencyCode,
        costCenterId: _originalInvoice!.costCenterId,
        invoiceNumber: _originalInvoice!.invoiceNumber,
        periodId: _originalInvoice!.periodId,
        cashBoxId: _originalInvoice!.cashBoxId,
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

      if (result != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(result.status == 'pending'
                ? 'sales_invoice_update_queued'.tr()
                : 'invoice_updated'.tr(args: [result.invoiceNumber])),
            backgroundColor: Colors.green));
        final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
      } else {
        setState(() => _error = 'invoice_update_failed'.tr());
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('permission_denied_sales_edit'.tr()),
        backgroundColor: Colors.red));
  }

  void _showError(String msg) {
    setState(() => _error = msg);
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.orange));
  }

  // ============================================================
  // دوال مساعدة
  // ============================================================
  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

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
        _dateController.text = _fmt(p);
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
                    brightness: isDark ? Brightness.dark : Brightness.light)),
            child: child!));
    if (p != null) {
      setState(() {
        _dueDate = p;
        _dueDateController.text = _fmt(p);
      });
    }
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
    for (var c in _discountControllers) {
      c.dispose();
    }
    super.dispose();
  }

  bool get isDark => Theme.of(context).brightness == Brightness.dark;

  // ============================================================
  // دوال الـ UI العامة
  // ============================================================
  Widget _tf(
      {required TextEditingController c,
      required String l,
      required IconData i,
      String? sfx,
      TextInputType? kt,
      bool ro = false,
      VoidCallback? ot,
      String? Function(String?)? v,
      void Function(String)? oc,
      required bool dark,
      required Color pc}) {
    return TextFormField(
        controller: c,
        readOnly: ro,
        keyboardType: kt,
        style: TextStyle(color: dark ? Colors.white : Colors.black87),
        decoration: InputDecoration(
            labelText: l,
            labelStyle: TextStyle(color: dark ? Colors.grey[400] : null),
            prefixIcon: Icon(i, color: dark ? Colors.grey[400] : null),
            suffixText: sfx,
            suffixStyle:
                TextStyle(color: dark ? Colors.grey[400] : Colors.grey[600]),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                    color: dark ? Colors.grey[700]! : Colors.grey[300]!)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: pc, width: 2)),
            filled: true,
            fillColor: dark ? const Color(0xFF2C2C2C) : Colors.white,
            isDense: true),
        onTap: ot,
        validator: v,
        onChanged: oc);
  }

  Widget _buildDropdown<T>(
      {required T? value,
      required String label,
      required IconData icon,
      required List<DropdownMenuItem<T>> items,
      required void Function(T?) onChanged,
      String? Function(T?)? validator,
      required bool dark}) {
    return DropdownButtonFormField<T>(
        initialValue: value,
        decoration: InputDecoration(
            labelText: label,
            labelStyle: TextStyle(color: dark ? Colors.grey[400] : null),
            prefixIcon: Icon(icon, color: dark ? Colors.grey[400] : null),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                    color: dark ? Colors.grey[700]! : Colors.grey[300]!)),
            filled: true,
            fillColor: dark ? const Color(0xFF2C2C2C) : Colors.white,
            isDense: true),
        dropdownColor: dark ? ThemeHelper.darkCard : Colors.white,
        style: TextStyle(color: dark ? Colors.white : Colors.black87),
        items: items,
        onChanged: onChanged,
        validator: validator);
  }

  Widget _sumRow(String l, String v,
      {bool isNeg = false,
      bool isBold = false,
      double fs = 14,
      Color? c,
      IconData? icon,
      bool isDark = false}) {
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child:
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Row(children: [
            if (icon != null) ...[
              Icon(icon,
                  size: 16, color: isDark ? Colors.grey[400] : Colors.black54),
              const SizedBox(width: 4)
            ],
            Text(l,
                style: TextStyle(
                    fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                    fontSize: fs,
                    color: isDark ? Colors.white70 : Colors.black87))
          ]),
          Text(v,
              style: TextStyle(
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  color: c ??
                      (isNeg ? Colors.red : (isDark ? Colors.white : null)),
                  fontSize: fs)),
        ]));
  }

  // ============================================================
  // بناء الـ UI الرئيسي
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;

    final canEdit = permissionProvider.hasPermission('sales.update');

    if (!canEdit) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
            title: Text('edit_sales_invoice'.tr()),
            centerTitle: true,
            backgroundColor: Theme.of(context).colorScheme.surface,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0),
        body: Center(
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.lock_outline,
              size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
          const SizedBox(height: 16),
          Text('permission_denied_sales_edit'.tr(),
              style:
                  TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          const SizedBox(height: 8),
          Text('permission_denied_message'.tr(),
              style: TextStyle(
                  color: isDark ? Colors.grey[500] : Colors.grey[600])),
        ])),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
          title: Text('edit_sales_invoice'.tr()),
          centerTitle: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : ResponsivePageContent(child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                  key: _formKey,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 16),
                            decoration: BoxDecoration(
                                gradient: LinearGradient(
                                    colors: isDark
                                        ? [
                                            primaryColor.withValues(alpha: 0.9),
                                            secondaryColor.withValues(
                                                alpha: 0.9)
                                          ]
                                        : [
                                            primaryColor.withValues(alpha: 0.8),
                                            secondaryColor.withValues(
                                                alpha: 0.8)
                                          ]),
                                borderRadius: BorderRadius.circular(12)),
                            child: Row(children: [
                              Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: const Icon(Icons.currency_exchange,
                                      color: Colors.white, size: 20)),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(
                                        '$_selectedCurrency ($_currencySymbol)',
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold)),
                                    if (!_isBaseCurrency && _exchangeRate > 0)
                                      Text(
                                          '1 $_selectedCurrency = ${(1 / _exchangeRate).toStringAsFixed(4)} ${_baseCurrencyCode ?? 'YER'}',
                                          style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11)),
                                  ])),
                            ])),
                        Card(
                            color: isDark ? ThemeHelper.darkCard : Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(children: [
                                  _tf(
                                      c: _dateController,
                                      l: '${'date'.tr()} *',
                                      i: Icons.calendar_today,
                                      ro: true,
                                      ot: _selectDate,
                                      v: (v) => v == null || v.isEmpty
                                          ? 'required'.tr()
                                          : null,
                                      dark: isDark,
                                      pc: primaryColor),
                                  const SizedBox(height: 16),
                                  _buildPartyDropdown(),
                                  const SizedBox(height: 16),
                                  _buildDropdown<String?>(
                                      value: _selectedWarehouseId,
                                      label: '${'warehouse'.tr()} *',
                                      icon: Icons.warehouse,
                                      items: [
                                        DropdownMenuItem<String?>(
                                            value: null,
                                            child:
                                                Text('select_warehouse'.tr())),
                                        ..._warehouses.map((w) =>
                                            DropdownMenuItem<String?>(
                                                value: w.id,
                                                child: Text(w.name)))
                                      ],
                                      onChanged: (v) => setState(
                                          () => _selectedWarehouseId = v),
                                      validator: (v) =>
                                          v == null ? 'required'.tr() : null,
                                      dark: isDark),
                                  const SizedBox(height: 16),
                                  _buildBranchDropdown(),
                                  const SizedBox(height: 16),
                                  _buildDropdown<String>(
                                      value: _selectedCurrency,
                                      label: '${'currency'.tr()} *',
                                      icon: Icons.currency_exchange,
                                      items: _currencies
                                          .map((c) => DropdownMenuItem<String>(
                                              value: c['code'] as String,
                                              child: Text(
                                                  '${c['name']} (${c['code']})')))
                                          .toList(),
                                      onChanged: _onCurrencyChanged,
                                      validator: (v) =>
                                          v == null ? 'required'.tr() : null,
                                      dark: isDark),
                                ]))),
                        const SizedBox(height: 16),
                        Card(
                            color: isDark ? ThemeHelper.darkCard : Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                                          style: ButtonStyle(
                                              backgroundColor: WidgetStateProperty.resolveWith(
                                                  (states) => states.contains(
                                                          WidgetState.selected)
                                                      ? primaryColor
                                                      : (isDark
                                                          ? Colors.grey[800]
                                                          : Colors.grey[200])),
                                              foregroundColor:
                                                  WidgetStateProperty.resolveWith(
                                                      (states) => states.contains(
                                                              WidgetState
                                                                  .selected)
                                                          ? Colors.white
                                                          : (isDark
                                                              ? Colors.white70
                                                              : Colors
                                                                  .black87))),
                                          segments: [
                                            ButtonSegment(
                                                value: 'cash',
                                                label: Text('cash'.tr()),
                                                icon: const Icon(Icons.money)),
                                            ButtonSegment(
                                                value: 'credit',
                                                label: Text('credit'.tr()),
                                                icon: const Icon(
                                                    Icons.calendar_month)),
                                            ButtonSegment(
                                                value: 'bank',
                                                label:
                                                    Text('bank_transfer'.tr()),
                                                icon: const Icon(
                                                    Icons.account_balance)),
                                            ButtonSegment(
                                                value: 'check',
                                                label: Text('check'.tr()),
                                                icon: const Icon(Icons.receipt))
                                          ],
                                          selected: {_paymentMethod},
                                          onSelectionChanged: (v) => setState(() {
                                                _paymentMethod = v.first;
                                                _syncPaymentValues(); // ✅
                                              })),
                                      const SizedBox(height: 16),
                                      if (_paymentMethod == 'credit')
                                        _tf(
                                            c: _dueDateController,
                                            l: '${'due_date'.tr()} *',
                                            i: Icons.event,
                                            ro: true,
                                            ot: _selectDueDate,
                                            dark: isDark,
                                            pc: primaryColor)
                                      else
                                        _tf(
                                            c: _paidAmountController,
                                            l: 'paid_amount'.tr(),
                                            i: Icons.payments,
                                            sfx: _currencySymbol,
                                            kt: const TextInputType
                                                    .numberWithOptions(
                                                decimal: true),
                                            oc: (v) => setState(() {
                                                  _paidAmount =
                                                      double.tryParse(v) ?? 0;
                                                  _updatePaymentStatus();
                                                }),
                                            dark: isDark,
                                            pc: primaryColor),
                                    ]))),
                        const SizedBox(height: 16),
                        Card(
                            color: isDark ? ThemeHelper.darkCard : Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(children: [
                                        Icon(Icons.card_giftcard,
                                            color: primaryColor),
                                        const SizedBox(width: 8),
                                        Text('bonus'.tr(),
                                            style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                                color: isDark
                                                    ? Colors.white
                                                    : Colors.black87))
                                      ]),
                                      const SizedBox(height: 12),
                                      RadioGroup<String>(
                                        groupValue: _bonusType,
                                        onChanged: (v) => setState(() => _bonusType = v!),
                                        child: Row(children: [
                                        Expanded(
                                            child: RadioListTile<String>(
                                                title:
                                                    Text('bonus_percent'.tr()),
                                                value: 'percent',
                                                dense: true,
                                                activeColor: primaryColor)),
                                        Expanded(
                                            child: RadioListTile<String>(
                                                title: Text('bonus_fixed'.tr()),
                                                value: 'fixed',
                                                dense: true,
                                                activeColor: primaryColor))
                                      ]),
                                      ),
                                      const SizedBox(height: 8),
                                      _tf(
                                          c: TextEditingController(
                                              text: _bonusType == 'percent'
                                                  ? _bonusPercent.toString()
                                                  : _bonusAmount.toString()),
                                          l: _bonusType == 'percent'
                                              ? 'bonus_percent'.tr()
                                              : 'bonus_amount'.tr(),
                                          i: Icons.card_giftcard,
                                          sfx: _bonusType == 'percent'
                                              ? '%'
                                              : _currencySymbol,
                                          kt: const TextInputType
                                              .numberWithOptions(decimal: true),
                                          oc: (v) => setState(() {
                                                final val =
                                                    double.tryParse(v) ?? 0;
                                                if (_bonusType == 'percent') {
                                                  _bonusPercent = val;
                                                } else {
                                                  _bonusAmount = val;
                                                }
                                                _syncPaymentValues();
                                              }),
                                          dark: isDark,
                                          pc: primaryColor),
                                    ]))),
                        const SizedBox(height: 16),
                        Row(children: [
                          Text('products'.tr(),
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      isDark ? Colors.white : Colors.black87)),
                          const Spacer(),
                          IconButton(
                              icon: const Icon(Icons.add_circle,
                                  color: Colors.green),
                              onPressed: _addItem,
                              tooltip: 'add_product'.tr())
                        ]),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _barcodeSearchController,
                                textInputAction: TextInputAction.search,
                                decoration: InputDecoration(
                                  labelText: 'barcode_search'.tr(),
                                  prefixIcon: const Icon(Icons.qr_code),
                                  border: const OutlineInputBorder(),
                                ),
                                onSubmitted: _searchAndAddByBarcode,
                              ),
                            ),
                            IconButton(
                              tooltip: 'scan_barcode'.tr(),
                              icon: const Icon(Icons.qr_code_scanner),
                              onPressed: _openBarcodeScanner,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_items.isEmpty)
                          Card(
                              color:
                                  isDark ? ThemeHelper.darkCard : Colors.white,
                              child: Padding(
                                  padding: const EdgeInsets.all(32),
                                  child: Center(
                                      child: Text('press_plus_to_add'.tr()))))
                        else
                          ...List.generate(
                              _items.length,
                              (i) => Card(
                                  color: isDark
                                      ? ThemeHelper.darkCard
                                      : Colors.white,
                                  margin: const EdgeInsets.only(bottom: 8),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                  child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(children: [
                                        Row(children: [
                                          Expanded(
                                              child: _buildDropdown<String?>(
                                                  value: _items[i].productId,
                                                  label: 'product'.tr(),
                                                  icon: Icons.inventory,
                                                  items: [
                                                    DropdownMenuItem<String?>(
                                                        value: null,
                                                        child: Text(
                                                            'select_product'
                                                                .tr())),
                                                    ..._products.map((p) =>
                                                        DropdownMenuItem<
                                                                String?>(
                                                            value: p.id,
                                                            child: Text(
                                                                '${p.name} - ${_convertPrice(p.sellingPrice).toStringAsFixed(2)} $_currencySymbol')))
                                                  ],
                                                  onChanged: (v) => _updateItem(
                                                      i,
                                                      productId: v),
                                                  dark: isDark)),
                                          const SizedBox(width: 8),
                                          IconButton(
                                              icon: const Icon(Icons.delete,
                                                  color: Colors.red),
                                              onPressed: () => _removeItem(i))
                                        ]),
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
                                        Row(children: [
                                          Expanded(
                                              flex: 1,
                                              child: _tf(
                                                  c: _quantityControllers[i],
                                                  l: 'quantity'.tr(),
                                                  i: Icons
                                                      .production_quantity_limits,
                                                  kt: const TextInputType
                                                          .numberWithOptions(
                                                      decimal: true),
                                                  oc: (v) => _updateItem(i,
                                                      quantity:
                                                          double.tryParse(v) ??
                                                              0),
                                                  dark: isDark,
                                                  pc: primaryColor)),
                                          const SizedBox(width: 8),
                                          Expanded(
                                              flex: 2,
                                              child: _tf(
                                                  c: _priceControllers[i],
                                                  l: 'selling_price'.tr(),
                                                  i: Icons.sell,
                                                  sfx: _currencySymbol,
                                                  kt: const TextInputType
                                                          .numberWithOptions(
                                                      decimal: true),
                                                  oc: (v) => _updateItem(i,
                                                      unitPrice:
                                                          double.tryParse(v) ??
                                                              0),
                                                  dark: isDark,
                                                  pc: primaryColor))
                                        ]),
                                      ])))),
                        const SizedBox(height: 16),
                        Row(children: [
                          Expanded(
                              child: _tf(
                                  c: TextEditingController(
                                      text: _discountPercent.toString()),
                                  l: 'discount_percent'.tr(),
                                  i: Icons.discount,
                                  kt: const TextInputType.numberWithOptions(
                                      decimal: true),
                                  oc: (v) => setState(() {
                                        _discountPercent =
                                            double.tryParse(v) ?? 0;
                                        _syncPaymentValues();
                                      }),
                                  dark: isDark,
                                  pc: primaryColor)),
                          const SizedBox(width: 16),
                          _buildDropdown<String>(
                              value: _selectedTaxId,
                              label: 'tax'.tr(),
                              icon: Icons.receipt,
                              items: _taxSettings
                                  .map((t) => DropdownMenuItem<String>(
                                      value: t.id,
                                      child: Text('${t.name} (${t.rate}%)')))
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
                              dark: isDark)
                        ]),
                        const SizedBox(height: 16),
                        Card(
                            color: isDark ? ThemeHelper.darkCard : Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(children: [
                                  _sumRow('subtotal'.tr(),
                                      '${_subtotal.toStringAsFixed(2)} $_currencySymbol',
                                      isDark: isDark),
                                  _sumRow('discount'.tr(),
                                      '- ${_discountAmount.toStringAsFixed(2)} $_currencySymbol',
                                      isNeg: true, isDark: isDark),
                                  _sumRow('after_discount'.tr(),
                                      '${_afterDiscount.toStringAsFixed(2)} $_currencySymbol',
                                      isDark: isDark),
                                  if (_calculatedBonusAmount > 0)
                                    _sumRow('bonus'.tr(),
                                        '- ${_calculatedBonusAmount.toStringAsFixed(2)} $_currencySymbol',
                                        isNeg: true,
                                        isDark: isDark,
                                        icon: Icons.card_giftcard),
                                  if (_calculatedBonusAmount > 0)
                                    _sumRow('after_bonus'.tr(),
                                        '${_afterBonus.toStringAsFixed(2)} $_currencySymbol',
                                        isDark: isDark),
                                  _sumRow(
                                      '${'tax'.tr()} ${_taxRate.toStringAsFixed(2)}%',
                                      '${_calculatedTaxAmount.toStringAsFixed(2)} $_currencySymbol',
                                      isDark: isDark),
                                  Divider(
                                      color: isDark
                                          ? Colors.grey[600]
                                          : Colors.grey[300]),
                                  _sumRow('total'.tr(),
                                      '${_totalAmount.toStringAsFixed(2)} $_currencySymbol',
                                      isBold: true, fs: 18, isDark: isDark),
                                  if (!_isBaseCurrency && _exchangeRate > 0)
                                    _sumRow('base_amount'.tr(),
                                        '${_baseTotalAmount.toStringAsFixed(2)} ${_baseCurrencyCode ?? 'YER'}',
                                        isDark: isDark, fs: 12, c: Colors.grey),
                                  if (_paidAmount > 0) ...[
                                    const SizedBox(height: 4),
                                    _sumRow('paid_amount'.tr(),
                                        '${_paidAmount.toStringAsFixed(2)} $_currencySymbol',
                                        c: Colors.green, isDark: isDark),
                                    _sumRow('remaining_amount'.tr(),
                                        '${_remainingAmount.toStringAsFixed(2)} $_currencySymbol',
                                        c: Colors.red,
                                        isBold: true,
                                        isDark: isDark)
                                  ],
                                  const SizedBox(height: 8),
                                  Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 6),
                                      decoration: BoxDecoration(
                                          color: _paymentStatus == 'paid'
                                              ? Colors.green.withValues(
                                                  alpha: isDark ? 0.3 : 0.1)
                                              : _paymentStatus == 'partial'
                                                  ? Colors.orange.withValues(
                                                      alpha: isDark ? 0.3 : 0.1)
                                                  : Colors.red.withValues(
                                                      alpha:
                                                          isDark ? 0.3 : 0.1),
                                          borderRadius:
                                              BorderRadius.circular(20)),
                                      child: Text(
                                          _paymentStatus == 'paid'
                                              ? 'fully_paid'.tr()
                                              : _paymentStatus == 'partial'
                                                  ? 'partially_paid'.tr()
                                                  : 'unpaid'.tr(),
                                          style: TextStyle(
                                              color: _paymentStatus == 'paid'
                                                  ? Colors.green
                                                  : _paymentStatus == 'partial'
                                                      ? Colors.orange
                                                      : Colors.red,
                                              fontWeight: FontWeight.bold))),
                                ]))),
                        const SizedBox(height: 16),
                        _tf(
                            c: _notesController,
                            l: 'notes'.tr(),
                            i: Icons.note,
                            dark: isDark,
                            pc: primaryColor),
                        const SizedBox(height: 24),
                        if (_error != null)
                          Container(
                              margin: const EdgeInsets.only(bottom: 16),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                  color: Colors.red
                                      .withValues(alpha: isDark ? 0.3 : 0.1),
                                  borderRadius: BorderRadius.circular(8)),
                              child: Row(children: [
                                const Icon(Icons.error_outline,
                                    color: Colors.red, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: Text(_error!,
                                        style:
                                            const TextStyle(color: Colors.red)))
                              ])),
                        SizedBox(
                            height: 50,
                            child: ElevatedButton(
                                onPressed: _isSaving ? null : _updateInvoice,
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryColor,
                                    foregroundColor: Colors.white,
                                    disabledBackgroundColor:
                                        primaryColor.withValues(alpha: 0.6),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    elevation: isDark ? 2 : 4),
                                child: _isSaving
                                    ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2))
                                    : Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                            const Icon(Icons.save,
                                                color: Colors.white, size: 20),
                                            const SizedBox(width: 8),
                                            Text('save_changes'.tr(),
                                                style: const TextStyle(
                                                    fontSize: 18,
                                                    color: Colors.white,
                                                    fontWeight:
                                                        FontWeight.bold))
                                          ]))),
                        const SizedBox(height: 20),
                      ])))),
    );
  }
}
