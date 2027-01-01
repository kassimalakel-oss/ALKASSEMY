// lib/screens/purchase_returns/purchase_return_details_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/purchase_return_service.dart';
import '../../models/purchase_return_model.dart';
import '../../models/purchase_return_item_model.dart';
import '../../utils/theme_helper.dart';
import 'edit_purchase_return_screen.dart';

class PurchaseReturnDetailsScreen extends StatefulWidget {
  final String returnId;
  const PurchaseReturnDetailsScreen({super.key, required this.returnId});

  @override
  State<PurchaseReturnDetailsScreen> createState() =>
      _PurchaseReturnDetailsScreenState();
}

class _PurchaseReturnDetailsScreenState
    extends State<PurchaseReturnDetailsScreen> with WidgetsBindingObserver {
  PurchaseReturnModel? _purchaseReturn;
  List<PurchaseReturnItemModel> _items = [];
  bool _isLoading = true;
  String? _error;

  final PurchaseReturnService _purchaseReturnService = PurchaseReturnService();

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

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  // ✅ تنسيق التاريخ حسب اللغة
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

  String _getTitle() {
    return _purchaseReturn?.returnNumber ?? 'return_details'.tr();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final purchaseReturn = await _purchaseReturnService
          .getPurchaseReturnWithDetails(widget.returnId);
      final items =
          await _purchaseReturnService.getPurchaseReturnItems(widget.returnId);
      if (mounted) {
        setState(() {
          _purchaseReturn = purchaseReturn;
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
    if (_purchaseReturn == null) return;

    if (_purchaseReturn!.status == 'posted') {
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
        builder: (_) =>
            EditPurchaseReturnScreen(purchaseReturn: _purchaseReturn!),
      ),
    ).then((result) {
      if (result == true) {
        _loadData();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    const sc = ThemeHelper.secondaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(_getTitle()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        iconTheme: IconThemeData(color: Theme.of(context).colorScheme.onSurface),
        // عرض العملة في AppBar
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          if (_purchaseReturn != null && _purchaseReturn!.status != 'posted')
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: _navigateToEdit,
              tooltip: 'edit_return'.tr(),
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildError(pc)
              : _purchaseReturn == null
                  ? _buildNotFound(isDark)
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // ✅ بطاقة العملة الحالية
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
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(children: [
                                  Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.15),
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                      child: const Icon(Icons.currency_exchange,
                                          color: Colors.white, size: 20)),
                                  const SizedBox(width: 12),
                                  Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('base_currency'.tr(),
                                            style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 12)),
                                        Text(
                                            '${settings.currencyCode} (${settings.currencySymbol})',
                                            style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold)),
                                      ]),
                                ])),
                            // ✅ بطاقة المعلومات الأساسية
                            _buildInfoCard(isDark, pc),
                            const SizedBox(height: 16),
                            // ✅ بطاقة المنتجات
                            _buildItemsCard(settings, isDark),
                            const SizedBox(height: 16),
                            // ✅ بطاقة الملخص
                            _buildSummaryCard(settings, isDark),
                            if (_purchaseReturn!.reason != null &&
                                _purchaseReturn!.reason!.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              _buildReasonCard(isDark, pc),
                            ],
                            if (_purchaseReturn!.status != 'posted') ...[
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
                          ]),
                    ),
    );
  }

  Widget _buildError(Color pc) => Center(
      child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(_error!,
                style: const TextStyle(color: Colors.red),
                textAlign: TextAlign.center),
            const SizedBox(height: 24),
            ElevatedButton.icon(
                onPressed: _loadData,
                icon: const Icon(Icons.refresh),
                label: Text('retry'.tr()),
                style: ElevatedButton.styleFrom(
                    backgroundColor: pc, foregroundColor: Colors.white)),
          ])));

  Widget _buildNotFound(bool isDark) => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.undo,
            size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
        const SizedBox(height: 16),
        Text('return_not_found'.tr(),
            style: TextStyle(
                fontSize: 18, color: isDark ? Colors.white70 : Colors.black54)),
      ]));

  Widget _buildInfoCard(bool isDark, Color pc) => Card(
        elevation: isDark ? 3 : 4,
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                        color: _purchaseReturn!.statusColor
                            .withValues(alpha: isDark ? 0.3 : 0.1),
                        borderRadius: BorderRadius.circular(12)),
                    child: Icon(Icons.undo, color: pc, size: 28)),
                const SizedBox(width: 16),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(_purchaseReturn!.returnNumber,
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87)),
                      const SizedBox(height: 4),
                      Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                              color: _purchaseReturn!.statusColor
                                  .withValues(alpha: isDark ? 0.3 : 0.1),
                              borderRadius: BorderRadius.circular(12)),
                          child: Text(_purchaseReturn!.statusName,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: _purchaseReturn!.statusColor))),
                    ])),
              ]),
              Divider(
                  height: 32,
                  color: isDark ? Colors.grey[700] : Colors.grey[300]),
              // ✅ استخدام _formatDate
              _row('return_date'.tr(), _formatDate(_purchaseReturn!.returnDate),
                  isDark: isDark),
              // ✅ استخدام party.displayName
              _row('supplier'.tr(),
                  _purchaseReturn!.party?.displayName ?? 'not_specified'.tr(),
                  isDark: isDark),
              _row('warehouse'.tr(),
                  _purchaseReturn!.warehouse?.name ?? 'not_specified'.tr(),
                  isDark: isDark),
              _row(
                  'original_purchase_invoice'.tr(),
                  _purchaseReturn!.originalPurchase?.purchaseNumber ??
                      'not_specified'.tr(),
                  isDark: isDark),
            ])),
      );

  Widget _buildItemsCard(SettingsProvider s, bool isDark) => Card(
        elevation: isDark ? 3 : 4,
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('return_products'.tr(),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87)),
              const SizedBox(height: 16),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _items.length,
                itemBuilder: (_, i) {
                  final item = _items[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(children: [
                      Expanded(
                          flex: 3,
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    // ✅ استخدام displayName
                                    item.product?.displayName ??
                                        item.productName ??
                                        'no_product'.tr(),
                                    style: TextStyle(
                                        fontWeight: FontWeight.w500,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87)),
                                // ✅ استخدام s.formatMoney
                                Text(
                                    '${'quantity'.tr()}: ${item.displayQuantityLabel} × ${s.formatMoney(item.displayUnitPrice)}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? Colors.grey[400]
                                            : Colors.grey)),
                              ])),
                      // ✅ استخدام s.formatMoney
                      Text(s.formatMoney(item.total),
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87)),
                    ]),
                  );
                },
              ),
            ])),
      );

  Widget _buildSummaryCard(SettingsProvider s, bool isDark) => Card(
        elevation: isDark ? 3 : 4,
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('return_summary'.tr(),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87)),
              const SizedBox(height: 16),
              // ✅ استخدام s.formatMoney
              _sumRow('subtotal'.tr(), _purchaseReturn!.subtotal, s,
                  isDark: isDark),
              _sumRow('discount'.tr(), -_purchaseReturn!.discountAmount, s,
                  isNeg: true, isDark: isDark),
              _sumRow(
                  'total_after_discount'.tr(),
                  _purchaseReturn!.subtotal - _purchaseReturn!.discountAmount,
                  s,
                  isDark: isDark),
              _sumRow('tax'.tr(), _purchaseReturn!.taxAmount, s,
                  isDark: isDark),
              Divider(color: isDark ? Colors.grey[600] : Colors.grey[300]),
              _sumRow('total'.tr(), _purchaseReturn!.totalAmount, s,
                  isBold: true, isDark: isDark),
            ])),
      );

  Widget _buildReasonCard(bool isDark, Color pc) => Card(
        elevation: isDark ? 3 : 4,
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('return_reason'.tr(),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : pc)),
              const SizedBox(height: 8),
              Text(_purchaseReturn!.reason!,
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black87)),
            ])),
      );

  Widget _row(String l, String v, {required bool isDark}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 110,
            child: Text(l,
                style:
                    TextStyle(color: isDark ? Colors.grey[400] : Colors.grey))),
        const SizedBox(width: 8),
        Expanded(
            child: Text(v,
                style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white : Colors.black87))),
      ]));

  Widget _sumRow(String l, double a, SettingsProvider s,
          {bool isNeg = false, bool isBold = false, required bool isDark}) =>
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child:
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(l,
                style: TextStyle(
                    fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                    color: isDark ? Colors.white70 : Colors.black87)),
            // ✅ استخدام s.formatMoney
            Text(s.formatMoney(a),
                style: TextStyle(
                    fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                    color: isNeg
                        ? Colors.red
                        : (isDark ? Colors.white : Colors.black87))),
          ]));
}
