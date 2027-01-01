// lib/screens/sales/sales_invoice_details_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/currency_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/sales_service.dart';
import '../../services/branch_service.dart';
import '../../services/exchange_rate_service.dart';
import '../../models/sales_invoice_model.dart';
import '../../models/sales_invoice_item_model.dart';
import '../../models/branch_model.dart';
import '../../utils/theme_helper.dart';
import 'sales_print_screen.dart';
import 'edit_sales_invoice_screen.dart';
import '../../models/party_model.dart';
import '../dashboard/workspace_navigation_scope.dart';

class SalesInvoiceDetailsScreen extends StatefulWidget {
  final String invoiceId;
  final String? userId;
  final String? companyId;
  final String? branchId;

  const SalesInvoiceDetailsScreen({
    super.key,
    required this.invoiceId,
    this.userId,
    this.companyId,
    this.branchId,
  });

  @override
  State<SalesInvoiceDetailsScreen> createState() =>
      _SalesInvoiceDetailsScreenState();
}

class _SalesInvoiceDetailsScreenState extends State<SalesInvoiceDetailsScreen>
    with WidgetsBindingObserver {
  SalesInvoiceModel? _invoice;
  List<SalesInvoiceItemModel> _items = [];
  BranchModel? _branch;
  bool _isLoading = true;
  String? _error;

  // متغيرات العملة المحولة
  String _displayCurrency = 'YER';
  double _displayExchangeRate = 1.0;
  bool _isConverting = false;

  final SalesService _salesService = SalesService();
  final BranchService _branchService = BranchService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  // ============================================================
  // تحميل البيانات
  // ============================================================
  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final invoice =
          await _salesService.getSalesInvoiceWithDetails(widget.invoiceId);
      final items = await _salesService.getSalesInvoiceItems(widget.invoiceId);

      BranchModel? branch;
      if (invoice != null && invoice.branchId != null) {
        try {
          branch = await _branchService.getBranch(invoice.branchId!);
        } catch (e) {
          debugPrint('Error loading branch: $e');
        }
      }

      if (mounted) {
        setState(() {
          _invoice = invoice;
          _items = items;
          _branch = branch;
          if (_invoice != null) {
            _displayCurrency = _invoice!.currency;
            _displayExchangeRate = _invoice!.exchangeRate;
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ============================================================
  // دوال العملة
  // ============================================================
  Future<void> _switchDisplayCurrency(String currencyCode) async {
    if (_invoice == null || currencyCode == _displayCurrency) return;

    setState(() => _isConverting = true);
    try {
      final rate = await _exchangeRateService.getExchangeRateValue(
        fromCurrencyCode: 'USD',
        toCurrencyCode: currencyCode,
        companyId: widget.companyId,
      );

      if (!mounted) return;

      if (rate != null && rate > 0) {
        setState(() {
          _displayCurrency = currencyCode;
          _displayExchangeRate = rate;
          _isConverting = false;
        });
      } else {
        setState(() => _isConverting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('exchange_rate_not_found'.tr()),
            backgroundColor: Colors.orange,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isConverting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'error'.tr()}: ${e.toString()}'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  double _convertAmount(double amount) {
    if (_invoice == null) return amount;
    if (_displayCurrency == _invoice!.currency) return amount;
    if (_displayExchangeRate <= 0 || _invoice!.exchangeRate <= 0) return amount;

    final usdAmount = amount / _invoice!.exchangeRate;
    return usdAmount * _displayExchangeRate;
  }

  String get _displaySymbol =>
      SalesInvoiceModel.getCurrencySymbol(_displayCurrency);

  // ============================================================
  // دوال التنقل
  // ============================================================
  void _navigateToPrintScreen() {
    if (_invoice == null) return;
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => SalesPrintScreen(
                invoiceId: _invoice!.id!,
                userId: widget.userId,
                companyId: widget.companyId,
                branchId: widget.branchId)));
  }

  void _navigateToEditScreen() {
    if (_invoice == null ||
        !Provider.of<PermissionProvider>(context, listen: false)
            .hasPermission('sales.update')) {
      return;
    }
    final screen = EditSalesInvoiceScreen(invoiceId: _invoice!.id!);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'sales'.tr(), onClosed: () {
        if (mounted) _loadData();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadData());
  }

  String _getPartyLabel(PartyModel? party) {
    if (party == null) return 'unspecified'.tr();
    if (party.isCustomer) return 'customer'.tr();
    if (party.isSupplier) return 'supplier'.tr();
    if (party.isEmployee) return 'employee'.tr();
    return 'party'.tr();
  }

  SettingsProvider get _settings => context.settingsProvider;

  // ============================================================
  // بناء الواجهة الرئيسية
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final currencyProvider = context.watch<CurrencyProvider>();
    final baseCurrency = currencyProvider.baseCurrency;
    final baseCurrencySymbol = baseCurrency?.symbol ?? settings.currencySymbol;
    final baseCurrencyCode = baseCurrency?.code ?? settings.currencyCode;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    const sc = ThemeHelper.secondaryColor;
    final screenSize = MediaQuery.of(context).size;
    final isDesktop = screenSize.width > 1200;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _buildAppBar(pc, isDark),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildError(pc)
              : _invoice == null
                  ? _buildNotFound(isDark)
                  : _isConverting
                      ? _buildConvertingIndicator(pc)
                      : SingleChildScrollView(
                          padding: EdgeInsets.all(isDesktop ? 32 : 16),
                          child: isDesktop
                              ? _buildDesktopLayout(
                                  settings, baseCurrencyCode, baseCurrencySymbol, isDark, pc, sc)
                              : _buildMobileLayout(
                                  settings, baseCurrencyCode, baseCurrencySymbol, isDark, pc, sc),
                        ),
    );
  }

  // ============================================================
  // دوال بناء الواجهة
  // ============================================================
  AppBar _buildAppBar(Color pc, bool isDark) {
    final canEdit = context.watch<PermissionProvider>().hasPermission('sales.update');
    return AppBar(
      leading: IconButton(
        tooltip: 'back'.tr(),
        icon: const Icon(Icons.arrow_back),
        onPressed: () {
          final workspace = WorkspaceNavigationScope.maybeOf(context);
          if (workspace != null) {
            workspace.closeCurrentPage();
          } else {
            Navigator.pop(context);
          }
        },
      ),
      title: Text(_invoice?.invoiceNumber ?? 'invoice_details'.tr()),
      centerTitle: false,
      backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      elevation: 0,
      actions: [
        // قائمة اختيار العملة
        if (_invoice != null && !_isLoading)
          PopupMenuButton<String>(
            icon: Container(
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
                    _displaySymbol,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _displayCurrency,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.arrow_drop_down,
                    color: Colors.white,
                    size: 20,
                  ),
                ],
              ),
            ),
            color: Theme.of(context).cardColor,
            onSelected: _switchDisplayCurrency,
            itemBuilder: (context) {
              final currencies = [
                'YER',
                'USD',
                'SAR',
                'AED',
                'EGP',
                'EUR',
                'GBP',
                'KWD',
                'JPY'
              ];
              return currencies.map((code) {
                final isSelected = code == _displayCurrency;
                return PopupMenuItem<String>(
                  value: code,
                  child: Row(
                    children: [
                      Text(
                        SalesInvoiceModel.getCurrencySymbol(code),
                        style: TextStyle(
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        code,
                        style: TextStyle(
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      if (isSelected) ...[
                        const Spacer(),
                        const Icon(Icons.check,
                            color: Colors.green, size: 18),
                      ],
                    ],
                  ),
                );
              }).toList();
            },
          ),
        if (!_isLoading && _invoice != null) ...[
          if (canEdit) IconButton(
              icon: const Icon(Icons.edit, color: Colors.white),
              tooltip: 'edit'.tr(),
              onPressed: _navigateToEditScreen),
          IconButton(
              icon: const Icon(Icons.print, color: Colors.white),
              tooltip: 'print'.tr(),
              onPressed: _navigateToPrintScreen),
        ],
      ],
    );
  }

  Widget _buildConvertingIndicator(Color pc) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: pc),
          const SizedBox(height: 16),
          Text('converting_currency'.tr()),
        ],
      ),
    );
  }

  Widget _buildError(Color pc) => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.error_outline, size: 64, color: Colors.red),
        const SizedBox(height: 16),
        Text(_error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 16),
        ElevatedButton(
            onPressed: _loadData,
            style: ElevatedButton.styleFrom(backgroundColor: pc),
            child: Text('retry'.tr()))
      ]));

  Widget _buildNotFound(bool isDark) => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.receipt,
            size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
        const SizedBox(height: 16),
        Text('invoice_not_found'.tr(),
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54))
      ]));

  // ============================================================
  // تخطيط الموبايل
  // ============================================================
  Widget _buildMobileLayout(
    SettingsProvider settings,
    String baseCurrencyCode,
    String baseCurrencySymbol,
    bool isDark,
    Color pc,
    Color sc,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // بطاقة العملة
        _buildCurrencyHeader(
            settings, baseCurrencyCode, baseCurrencySymbol, isDark, pc, sc),
        const SizedBox(height: 16),
        
        // بطاقة المعلومات الأساسية
        _buildInfoCard(settings, isDark, pc),
        const SizedBox(height: 16),
        
        // بطاقة المنتجات
        _buildItemsCard(settings, isDark),
        const SizedBox(height: 16),
        
        // بطاقة الملخص
        _buildSummaryCard(settings, isDark),
        const SizedBox(height: 16),
        
        // أزرار الإجراءات
        _buildActionButtons(isDark, pc),
        const SizedBox(height: 16),
        
        // الملاحظات
        if (_invoice!.notes != null && _invoice!.notes!.isNotEmpty)
          _buildNotesCard(isDark),
      ],
    );
  }

  // ============================================================
  // تخطيط الديسكتوب
  // ============================================================
  Widget _buildDesktopLayout(
    SettingsProvider settings,
    String baseCurrencyCode,
    String baseCurrencySymbol,
    bool isDark,
    Color pc,
    Color sc,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // الصف العلوي: العملة + المعلومات الأساسية
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 4,
              child: _buildCurrencyHeader(
                  settings, baseCurrencyCode, baseCurrencySymbol, isDark, pc, sc),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 6,
              child: _buildInfoCard(settings, isDark, pc),
            ),
          ],
        ),
        const SizedBox(height: 20),
        
        // الصف السفلي: المنتجات + الملخص
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 6,
              child: _buildItemsCard(settings, isDark),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 4,
              child: Column(
                children: [
                  _buildSummaryCard(settings, isDark),
                  const SizedBox(height: 16),
                  _buildActionButtons(isDark, pc),
                  const SizedBox(height: 16),
                  if (_invoice!.notes != null && _invoice!.notes!.isNotEmpty)
                    _buildNotesCard(isDark),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ============================================================
  // بطاقة العملة
  // ============================================================
  Widget _buildCurrencyHeader(
    SettingsProvider settings,
    String baseCurrencyCode,
    String baseCurrencySymbol,
    bool isDark,
    Color pc,
    Color sc,
  ) {
    if (_invoice == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [pc.withValues(alpha: 0.9), sc.withValues(alpha: 0.9)]
              : [pc.withValues(alpha: 0.8), sc.withValues(alpha: 0.8)],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                    Row(
                      children: [
                        Text(
                          'display_currency'.tr(),
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$_displayCurrency ($_displaySymbol)',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${'invoice_currency'.tr()}: ${_invoice!.currency} (${_invoice!.currencySymbol})',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                    if (!_invoice!.isBaseCurrency)
                      Text(
                        '${'exchange_rate'.tr()}: 1 ${_invoice!.currency} = ${_invoice!.exchangeRate.toStringAsFixed(2)} $baseCurrencyCode',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                    if (_displayCurrency != _invoice!.currency)
                      Text(
                        '1 ${_invoice!.currency} = ${(_displayExchangeRate / _invoice!.exchangeRate).toStringAsFixed(4)} $_displayCurrency',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // بطاقة المعلومات الأساسية
  // ============================================================
  Widget _buildInfoCard(SettingsProvider settings, bool isDark, Color pc) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      color: Theme.of(context).cardColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: pc.withValues(alpha: isDark ? 0.3 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.receipt, color: pc, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _invoice!.invoiceNumber,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: _invoice!.statusColor
                                  .withValues(alpha: isDark ? 0.3 : 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _invoice!.statusName,
                              style: TextStyle(
                                fontSize: 12,
                                color: _invoice!.statusColor,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: _invoice!.paymentStatusColor
                                  .withValues(alpha: isDark ? 0.3 : 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _invoice!.paymentStatusName,
                              style: TextStyle(
                                fontSize: 12,
                                color: _invoice!.paymentStatusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Divider(
              height: 32,
              color: isDark ? Colors.grey[700] : Colors.grey[300],
            ),
            _infoRow('date'.tr(), _formatDate(_invoice!.date), isDark),
            _infoRow(_getPartyLabel(_invoice!.party),
                _invoice!.party?.displayName ?? 'unspecified'.tr(), isDark),
            if (_invoice!.party?.taxNumber != null &&
                _invoice!.party!.taxNumber!.isNotEmpty)
              _infoRow('tax_number'.tr(), _invoice!.party!.taxNumber!, isDark),
            _infoRow('warehouse'.tr(),
                _invoice!.warehouse?.name ?? 'unspecified'.tr(), isDark),
            _infoRow('branch'.tr(), _branch?.displayName ?? 'unspecified'.tr(),
                isDark),
            _infoRow('payment_method'.tr(), _invoice!.paymentMethodName, isDark),
            if (_invoice!.dueDate != null)
              _infoRow('due_date'.tr(), _formatDate(_invoice!.dueDate!), isDark),
            if (_invoice!.hasBonus)
              _infoRow('bonus'.tr(), _invoice!.formattedBonus, isDark),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // بطاقة المنتجات
  // ============================================================
  Widget _buildItemsCard(SettingsProvider settings, bool isDark) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      color: Theme.of(context).cardColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.shopping_cart, color: ThemeHelper.primaryColor, size: 20),
                const SizedBox(width: 8),
                Text(
                  'products'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.currency_exchange, size: 12, 
                          color: isDark ? Colors.grey[400] : Colors.grey[600]),
                      const SizedBox(width: 4),
                      Text(
                        _displayCurrency,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            if (_items.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    'no_items'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _items.length,
                itemBuilder: (_, i) {
                  final item = _items[i];
                  final convertedPrice = _convertAmount(item.displayUnitPrice);
                  final convertedTotal = _convertAmount(item.total);
                  final symbol = _displaySymbol;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey[800] : Colors.grey[50],
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark ? Colors.grey[700]! : Colors.grey[200]!,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.product?.displayName ??
                                    item.productName ??
                                    'no_product'.tr(),
                                style: TextStyle(
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(Icons.production_quantity_limits,
                                      size: 12, color: isDark ? Colors.grey[400] : Colors.grey),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${item.displayQuantityLabel} × ${convertedPrice.toStringAsFixed(2)} $symbol',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark ? Colors.grey[400] : Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                              if (item.discountPercent > 0)
                                Row(
                                  children: [
                                    const Icon(Icons.discount,
                                        size: 12, color: Colors.orange),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${'discount'.tr()}: ${item.discountPercent.toStringAsFixed(0)}%',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.orange,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        Text(
                          '${convertedTotal.toStringAsFixed(2)} $symbol',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // بطاقة الملخص
  // ============================================================
  Widget _buildSummaryCard(SettingsProvider settings, bool isDark) {
    final convertedSubtotal = _convertAmount(_invoice!.subtotal);
    final convertedDiscount = _convertAmount(_invoice!.discountAmount);
    final convertedBonus = _convertAmount(_invoice!.bonusAmount);
    final convertedTax = _convertAmount(_invoice!.taxAmount);
    final convertedTotal = _convertAmount(_invoice!.totalAmount);
    final convertedPaid = _convertAmount(_invoice!.paidAmount);
    final convertedRemaining = _convertAmount(_invoice!.remainingAmount);
    final symbol = _displaySymbol;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      color: Theme.of(context).cardColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.calculate, color: ThemeHelper.primaryColor, size: 20),
                const SizedBox(width: 8),
                Text(
                  'invoice_summary'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.currency_exchange, size: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600]),
                      const SizedBox(width: 4),
                      Text(
                        _displayCurrency,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            _summaryRow('subtotal'.tr(), convertedSubtotal, symbol, isDark),
            if (convertedDiscount > 0)
              _summaryRow('discount'.tr(), -convertedDiscount, symbol, isDark,
                  isNegative: true),
            if (_invoice!.hasBonus && convertedBonus > 0)
              _summaryRow('bonus'.tr(), -convertedBonus, symbol, isDark,
                  isNegative: true),
            _summaryRow('tax'.tr(), convertedTax, symbol, isDark),
            
            Divider(
              height: 24,
              color: isDark ? Colors.grey[700] : Colors.grey[300],
            ),
            
            _summaryRow('total'.tr(), convertedTotal, symbol, isDark,
                isBold: true, fontSize: 18, color: ThemeHelper.primaryColor),
            
            if (_displayCurrency != _invoice!.currency)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _summaryRow(
                  'base_amount'.tr(),
                  _invoice!.baseAmount,
                  'YER',
                  isDark,
                  fontSize: 12,
                  color: Colors.grey,
                ),
              ),
            
            Divider(
              height: 24,
              color: isDark ? Colors.grey[700] : Colors.grey[300],
            ),
            
            _summaryRow('paid_amount'.tr(), convertedPaid, symbol, isDark,
                color: Colors.green),
            _summaryRow('remaining_amount'.tr(), convertedRemaining, symbol, isDark,
                isBold: true,
                color: convertedRemaining > 0 ? Colors.red : Colors.green),
            
            const SizedBox(height: 12),
            
            // حالة الدفع
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _invoice!.paymentStatusColor
                    .withValues(alpha: isDark ? 0.3 : 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _invoice!.paymentStatus == 'paid'
                        ? Icons.check_circle
                        : _invoice!.paymentStatus == 'partial'
                            ? Icons.warning
                            : Icons.error,
                    color: _invoice!.paymentStatusColor,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _invoice!.paymentStatus == 'paid'
                        ? 'fully_paid'.tr()
                        : _invoice!.paymentStatus == 'partial'
                            ? 'partially_paid'.tr()
                            : 'unpaid'.tr(),
                    style: TextStyle(
                      color: _invoice!.paymentStatusColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, double amount, String symbol, bool isDark,
      {bool isNegative = false, bool isBold = false, double fontSize = 14, Color? color}) {
    final formatted = isNegative
        ? '-${amount.abs().toStringAsFixed(2)} $symbol'
        : '${amount.toStringAsFixed(2)} $symbol';
        
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontSize: fontSize,
              color: isDark ? Colors.grey[300] : Colors.grey[700],
            ),
          ),
          Text(
            formatted,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontSize: fontSize,
              color: color ?? (isNegative ? Colors.red : (isDark ? Colors.white : Colors.black87)),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // بطاقة الملاحظات
  // ============================================================
  Widget _buildNotesCard(bool isDark) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      color: Theme.of(context).cardColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.note, color: Colors.orange, size: 20),
                const SizedBox(width: 8),
                Text(
                  'notes'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            Text(
              _invoice!.notes!,
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // أزرار الإجراءات
  // ============================================================
  Widget _buildActionButtons(bool isDark, Color pc) {
    final canEdit = context.watch<PermissionProvider>().hasPermission('sales.update');
    return Row(
      children: [
        if (canEdit) Expanded(
          child: ElevatedButton.icon(
            onPressed: _navigateToEditScreen,
            icon: const Icon(Icons.edit),
            label: Text('edit_invoice'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: isDark ? 2 : 4,
            ),
          ),
        ),
        if (canEdit) const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: _navigateToPrintScreen,
            icon: const Icon(Icons.print),
            label: Text('print_invoice'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: pc,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: isDark ? 2 : 4,
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // دوال مساعدة
  // ============================================================
  Widget _infoRow(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[600],
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : Colors.black87,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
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
}