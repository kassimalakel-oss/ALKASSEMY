// lib/screens/sales_returns/sales_return_details_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/sales_return_service.dart';
import '../../models/sales_return_model.dart';
import '../../models/sales_return_item_model.dart';
import '../../utils/theme_helper.dart';
import 'edit_sales_return_screen.dart';

class SalesReturnDetailsScreen extends StatefulWidget {
  final String returnId;
  const SalesReturnDetailsScreen({super.key, required this.returnId});

  @override
  State<SalesReturnDetailsScreen> createState() =>
      _SalesReturnDetailsScreenState();
}

class _SalesReturnDetailsScreenState extends State<SalesReturnDetailsScreen>
    with WidgetsBindingObserver {
  SalesReturnModel? _salesReturn;
  List<SalesReturnItemModel> _items = [];
  bool _isLoading = true;
  String? _error;

  final SalesReturnService _salesReturnService = SalesReturnService();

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
    if (mounted) setState(() {});
  }

  String _formatDate(DateTime d) {
    final locale = context.locale.languageCode;
    if (locale == 'ar') {
      return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }
    return '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
  }

  String _getTitle() {
    return _salesReturn?.returnNumber ?? 'return_details'.tr();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final salesReturn =
          await _salesReturnService.getSalesReturnWithDetails(widget.returnId);
      final items =
          await _salesReturnService.getSalesReturnItems(widget.returnId);
      if (mounted) {
        setState(() {
          _salesReturn = salesReturn;
          _items = items;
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

  void _navigateToEdit() {
    if (_salesReturn == null) return;
    if (_salesReturn!.status == 'posted') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('cannot_edit_posted_return'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditSalesReturnScreen(salesReturn: _salesReturn!),
      ),
    ).then((result) {
      if (result == true) _loadData();
    });
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    const sc = ThemeHelper.secondaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(_getTitle()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (_salesReturn != null && _salesReturn!.status != 'posted')
            IconButton(
              icon: const Icon(Icons.edit, color: Colors.white),
              onPressed: _navigateToEdit,
              tooltip: 'edit_return'.tr(),
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildError(pc)
              : _salesReturn == null
                  ? _buildNotFound(isDark)
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildCurrencyHeader(isDark, pc, sc),
                          _buildInfoCard(isDark, pc),
                          const SizedBox(height: 16),
                          _buildItemsCard(settings, isDark),
                          const SizedBox(height: 16),
                          _buildSummaryCard(settings, isDark),
                          if (_salesReturn!.reason != null &&
                              _salesReturn!.reason!.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _buildReasonCard(isDark, pc),
                          ],
                          if (_salesReturn!.status != 'posted') ...[
                            const SizedBox(height: 24),
                            ElevatedButton.icon(
                              onPressed: _navigateToEdit,
                              icon: const Icon(Icons.edit),
                              label: Text('edit_return'.tr()),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: pc,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: isDark ? 2 : 4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
    );
  }

  Widget _buildCurrencyHeader(bool isDark, Color pc, Color sc) {
    if (_salesReturn == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [pc.withValues(alpha: 0.9), sc.withValues(alpha: 0.9)]
              : [pc.withValues(alpha: 0.8), sc.withValues(alpha: 0.8)],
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
                  _salesReturn!.isBaseCurrency
                      ? 'base_currency'.tr()
                      : 'invoice_currency'.tr(),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                Text(
                  '${_salesReturn!.currency} (${_salesReturn!.currencySymbol})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (!_salesReturn!.isBaseCurrency)
                  Text(
                    '${'exchange_rate'.tr()}: 1 ${_salesReturn!.currency} = ${_salesReturn!.exchangeRate.toStringAsFixed(2)} YER',
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(Color pc) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                _error!,
                style: const TextStyle(color: Colors.red),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _loadData,
                icon: const Icon(Icons.refresh),
                label: Text('retry'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildNotFound(bool isDark) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.undo,
                size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
            const SizedBox(height: 16),
            Text(
              'return_not_found'.tr(),
              style: TextStyle(
                fontSize: 18,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ],
        ),
      );

  Widget _buildInfoCard(bool isDark, Color pc) => Card(
        elevation: isDark ? 3 : 4,
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
                      color: _salesReturn!.statusColor
                          .withValues(alpha: isDark ? 0.3 : 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.undo, color: pc, size: 28),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _salesReturn!.returnNumber,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: _salesReturn!.statusColor
                                .withValues(alpha: isDark ? 0.3 : 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _salesReturn!.statusName,
                            style: TextStyle(
                              fontSize: 12,
                              color: _salesReturn!.statusColor,
                            ),
                          ),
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
              _row('return_date'.tr(), _formatDate(_salesReturn!.returnDate),
                  isDark: isDark),
              // ✅ إصلاح: استخدام party بدلاً من customer
              _row('customer'.tr(),
                  _salesReturn!.party?.displayName ?? 'not_specified'.tr(),
                  isDark: isDark),
              _row('warehouse'.tr(),
                  _salesReturn!.warehouse?.name ?? 'not_specified'.tr(),
                  isDark: isDark),
              _row(
                  'original_invoice'.tr(),
                  _salesReturn!.originalInvoice?.invoiceNumber ??
                      'not_specified'.tr(),
                  isDark: isDark),
              if (_salesReturn!.hasBonus)
                _row('bonus'.tr(), _salesReturn!.formattedBonus,
                    isDark: isDark),
            ],
          ),
        ),
      );

  Widget _buildItemsCard(SettingsProvider s, bool isDark) => Card(
        elevation: isDark ? 3 : 4,
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'return_products'.tr(),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 16),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _items.length,
                itemBuilder: (_, i) {
                  final item = _items[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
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
                              Text(
                                '${'quantity'.tr()}: ${item.quantity.toStringAsFixed(0)} × ${item.unitPrice.toStringAsFixed(2)} ${_salesReturn!.currencySymbol}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color:
                                      isDark ? Colors.grey[400] : Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${item.total.toStringAsFixed(2)} ${_salesReturn!.currencySymbol}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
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

  Widget _buildSummaryCard(SettingsProvider s, bool isDark) => Card(
        elevation: isDark ? 3 : 4,
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'return_summary'.tr(),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 16),
              _sumRow('subtotal'.tr(), _salesReturn!.subtotal, isDark: isDark),
              _sumRow('discount'.tr(), -_salesReturn!.discountAmount,
                  isNeg: true, isDark: isDark),
              if (_salesReturn!.hasBonus)
                _sumRow('bonus'.tr(), -_salesReturn!.bonusAmount,
                    isNeg: true, isDark: isDark),
              _sumRow('after_discount'.tr(), _salesReturn!.afterDiscount,
                  isDark: isDark),
              if (_salesReturn!.hasBonus)
                _sumRow('after_bonus'.tr(), _salesReturn!.afterBonus,
                    isDark: isDark),
              _sumRow('tax'.tr(), _salesReturn!.taxAmount, isDark: isDark),
              Divider(color: isDark ? Colors.grey[600] : Colors.grey[300]),
              _sumRow('total'.tr(), _salesReturn!.totalAmount,
                  isBold: true, isDark: isDark),
              if (!_salesReturn!.isBaseCurrency)
                _sumRow('base_amount'.tr(), _salesReturn!.baseAmount,
                    isDark: isDark, fs: 12, c: Colors.grey),
            ],
          ),
        ),
      );

  Widget _buildReasonCard(bool isDark, Color pc) => Card(
        elevation: isDark ? 3 : 4,
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'return_reason'.tr(),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : pc,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _salesReturn!.reason!,
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ],
          ),
        ),
      );

  Widget _row(String l, String v, {required bool isDark}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 100,
              child: Text(
                l,
                style:
                    TextStyle(color: isDark ? Colors.grey[400] : Colors.grey),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                v,
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _sumRow(
    String l,
    double a, {
    bool isNeg = false,
    bool isBold = false,
    double fs = 14,
    Color? c,
    bool isDark = false,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              l,
              style: TextStyle(
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                fontSize: fs,
                color: c ?? (isDark ? Colors.white70 : Colors.black87),
              ),
            ),
            Text(
              '${isNeg ? '-' : ''}${a.abs().toStringAsFixed(2)} ${_salesReturn!.currencySymbol}',
              style: TextStyle(
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                fontSize: fs,
                color: c ??
                    (isNeg
                        ? Colors.red
                        : (isDark ? Colors.white : Colors.black87)),
              ),
            ),
          ],
        ),
      );
}
