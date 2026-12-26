// lib/screens/reports/purchase_report_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/purchase_provider.dart';
import '../../providers/party_provider.dart';
import '../../services/auth_service.dart';
import '../../services/purchase_report_service.dart';
import '../../services/party_service.dart';
import '../../services/pdf/purchase_report_pdf_generator.dart';
import '../../services/pdf/warehouse_report_exporter.dart';
import '../../models/party_model.dart';
import '../../utils/theme_helper.dart';

class PurchaseReportScreen extends StatefulWidget {
  const PurchaseReportScreen({super.key});

  @override
  State<PurchaseReportScreen> createState() => _PurchaseReportScreenState();
}

class _PurchaseReportScreenState extends State<PurchaseReportScreen>
    with WidgetsBindingObserver {
  final PurchaseReportService _reportService = PurchaseReportService();
  final PurchaseReportPdfGenerator _pdfGenerator = PurchaseReportPdfGenerator();
  final PartyService _partyService = PartyService();

  List<Map<String, dynamic>> _purchases = [];
  Map<String, dynamic> _summary = {};
  List<PartyModel> _parties = [];
  String? _selectedPartyId;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _isLoading = true;
  bool _isPrinting = false;
  String? _error;

  String? _displayCurrencyCode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
    _endDate = DateTime.now();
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

  // ✅ تعديل: استخدام Provider.of مع listen: false مباشرة
  SettingsProvider get _settings =>
      Provider.of<SettingsProvider>(context, listen: false);

  String _formatDate(DateTime? d) {
    if (d == null) return '';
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

  String get _displayCurrency {
    return _displayCurrencyCode ?? _settings.currencyCode;
  }

  String _getPaymentStatusText(String status) {
    switch (status) {
      case 'paid':
        return 'paid'.tr();
      case 'partial':
        return 'partially_paid'.tr();
      default:
        return 'unpaid'.tr();
    }
  }

  Color _getPaymentStatusColor(String status) {
    switch (status) {
      case 'paid':
        return Colors.green;
      case 'partial':
        return Colors.orange;
      default:
        return Colors.red;
    }
  }

  void _toggleCurrency() {
    setState(() {
      if (_displayCurrencyCode == null) {
        _displayCurrencyCode = 'USD';
      } else if (_displayCurrencyCode == 'USD') {
        _displayCurrencyCode = 'SAR';
      } else if (_displayCurrencyCode == 'SAR') {
        _displayCurrencyCode = 'AED';
      } else if (_displayCurrencyCode == 'AED') {
        _displayCurrencyCode = null;
      } else {
        _displayCurrencyCode = null;
      }
    });
  }

  // ✅ دالة محسنة باستخدام الـ Providers
  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final partyProvider = Provider.of<PartyProvider>(context, listen: false);
      final purchaseProvider = Provider.of<PurchaseProvider>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;

      if (companyId == null) {
        setState(() {
          _error = 'company_not_selected'.tr();
          _isLoading = false;
        });
        return;
      }

      if (!partyProvider.hasSuppliers) {
        await partyProvider.loadSuppliers(
          companyId: companyId,
          forceRefresh: true,
        );
      }
      _parties = partyProvider.suppliers;

      if (!purchaseProvider.hasPurchases) {
        await purchaseProvider.loadPurchases(
          companyId: companyId,
          forceRefresh: true,
        );
      }

      // ✅ معالجة البيانات من الذاكرة المؤقتة
      var purchases = purchaseProvider.purchases;

      // فلترة المشتريات حسب التاريخ والجهة
      var filteredPurchases = purchases.where((p) {
        if (_startDate != null && p.date.isBefore(_startDate!)) return false;
        if (_endDate != null && p.date.isAfter(_endDate!)) return false;
        if (_selectedPartyId != null && p.partyId != _selectedPartyId) {
          return false;
        }
        return true;
      }).toList();

      // ✅ بناء البيانات
      final purchasesData = filteredPurchases.map((p) {
        return {
          'purchase_number': p.purchaseNumber,
          'date': p.date,
          'party_name': p.party?.displayName ?? p.partyId ?? 'not_specified'.tr(),
          'total_amount': p.totalAmount,
          'paid_amount': p.paidAmount,
          'remaining_amount': p.remainingAmount,
          'tax_amount': p.taxAmount,
          'discount_amount': p.discountAmount,
          'payment_status': p.paymentStatus,
          'payment_status_name': _getPaymentStatusText(p.paymentStatus),
          'status': p.status,
          'status_name': p.status,
          'currency': p.currency,
        };
      }).toList();

      // ✅ حساب الملخص
      double totalAmount = 0;
      double totalPaid = 0;
      double totalRemaining = 0;
      int paidCount = 0;
      int unpaidCount = 0;

      for (var p in purchasesData) {
        totalAmount += (p['total_amount'] as num?)?.toDouble() ?? 0;
        totalPaid += (p['paid_amount'] as num?)?.toDouble() ?? 0;
        totalRemaining += (p['remaining_amount'] as num?)?.toDouble() ?? 0;
        final status = p['payment_status'] as String? ?? '';
        if (status == 'paid') paidCount++;
        if (status == 'unpaid') unpaidCount++;
      }

      if (mounted) {
        setState(() {
          _purchases = purchasesData;
          _summary = {
            'total_count': purchasesData.length,
            'paid_count': paidCount,
            'unpaid_count': unpaidCount,
            'total_amount': totalAmount,
            'total_paid': totalPaid,
            'total_remaining': totalRemaining,
            'currency_code': _displayCurrency,
          };
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('❌ Provider method failed, trying direct: $e');
      await _loadDataDirect();
    }
  }

  // ✅ طريقة مباشرة (Fallback)
  Future<void> _loadDataDirect() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId != null) {
        final parties = await _partyService.getSuppliers(companyId);
        final report = await _reportService.getPurchaseReport(
          companyId: companyId,
          startDate: _startDate,
          endDate: _endDate,
          partyId: _selectedPartyId,
          targetCurrencyCode: _displayCurrency,
        );

        if (mounted) {
          setState(() {
            _parties = parties;
            _purchases = (report['purchases'] as List?)?.map((p) {
                  final purchase = p as dynamic;
                  return {
                    'purchase_number': purchase.purchaseNumber,
                    'date': purchase.date,
                    'party_name': purchase.party?.displayName ?? '',
                    'total_amount': purchase.totalAmount,
                    'paid_amount': purchase.paidAmount,
                    'remaining_amount': purchase.remainingAmount,
                    'tax_amount': purchase.taxAmount,
                    'discount_amount': purchase.discountAmount,
                    'payment_status': purchase.paymentStatus,
                    'payment_status_name': purchase.paymentStatusName,
                    'status': purchase.status,
                    'status_name': purchase.statusName,
                    'currency': purchase.currency ?? 'YER',
                  };
                }).toList() ??
                [];
            _summary = (report['summary'] as Map<String, dynamic>?) ?? {};
            _summary['currency_code'] = _displayCurrency;
            _isLoading = false;
          });
        }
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

  // ✅ دالة التحديث
  Future<void> _refreshData() async {
    await _loadData();
  }

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: DateTimeRange(
          start: _startDate ?? DateTime.now(), end: _endDate ?? DateTime.now()),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      locale: context.locale,
    );
    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
      _loadData();
    }
  }

  Future<void> _printReport() async {
    setState(() => _isPrinting = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final sp = _settings;
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;

      _pdfGenerator.initContext(
        userId: authService.currentUser?.id,
        companyId: companyId,
      );

      final pdfBytes = await _pdfGenerator.generatePurchaseReport(
        purchases: _purchases,
        summary: _summary,
        settingsProvider: sp,
        subtitle: _selectedPartyId != null
            ? _parties.firstWhere((p) => p.id == _selectedPartyId).displayName
            : '${_formatDate(_startDate)} - ${_formatDate(_endDate)}',
      );

      if (!mounted) return;
      setState(() => _isPrinting = false);

      final filename =
          'purchase_report_${DateTime.now().toString().substring(0, 10)}.pdf';
      await WarehouseReportExporter.showExportOptions(
        context: context,
        pdfBytes: pdfBytes,
        filename: filename,
        userId: authService.currentUser?.id,
        companyId: companyId,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isPrinting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'error'.tr()}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final pc = ThemeHelper.primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // ✅ مراقبة التغييرات في Providers
    final purchaseProvider = context.watch<PurchaseProvider>();
    final partyProvider = context.watch<PartyProvider>();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('purchase_report'.tr()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.currency_exchange, color: Colors.white),
            onPressed: _toggleCurrency,
            tooltip: 'change_currency'.tr(),
          ),
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _displayCurrency,
                style: const TextStyle(fontSize: 11, color: Colors.white),
              ),
            ),
          if (_purchases.isNotEmpty) ...[
            IconButton(
              icon: _isPrinting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.share, color: Colors.white),
              onPressed: _isPrinting ? null : _printReport,
              tooltip: 'share'.tr(),
            ),
            IconButton(
              icon: _isPrinting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.print, color: Colors.white),
              onPressed: _isPrinting ? null : _printReport,
              tooltip: 'print'.tr(),
            ),
          ],
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _refreshData,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: _isLoading ||
              purchaseProvider.isLoadingPurchases ||
              partyProvider.isLoadingSuppliers
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildErrorWidget(pc)
              : RefreshIndicator(
                  onRefresh: _refreshData,
                  color: pc,
                  backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
                  child: Column(
                    children: [
                      _buildSummaryCards(settings, isDark),
                      const SizedBox(height: 8),
                      _buildFilters(isDark),
                      const SizedBox(height: 8),
                      Expanded(
                        child: _purchases.isEmpty
                            ? _buildEmptyState(isDark)
                            : _buildPurchasesTable(settings, isDark),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
    );
  }

  Widget _buildErrorWidget(Color pc) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(_error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _refreshData,
            style: ElevatedButton.styleFrom(backgroundColor: pc),
            child: Text('retry'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.shopping_cart,
            size: 64,
            color: isDark ? Colors.grey[600] : Colors.grey[400],
          ),
          const SizedBox(height: 16),
          Text(
            'no_data_available'.tr(),
            style: TextStyle(
              fontSize: 16,
              color: isDark ? Colors.grey[500] : Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Card(
              elevation: 1,
              color: isDark ? ThemeHelper.darkCard : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedPartyId,
                  decoration: InputDecoration(
                    labelText: 'supplier'.tr(),
                    prefixIcon: const Icon(Icons.business),
                    border: InputBorder.none,
                    labelStyle: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text('all_suppliers'.tr()),
                    ),
                    ..._parties.map((p) => DropdownMenuItem(
                          value: p.id,
                          child: Text(p.displayName),
                        )),
                  ],
                  onChanged: (v) {
                    setState(() => _selectedPartyId = v);
                    _loadData();
                  },
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Card(
            elevation: 1,
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: InkWell(
              onTap: _selectDateRange,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_month, color: Color(0xFF1A237E)),
                    const SizedBox(width: 8),
                    Text(
                      '${_formatDate(_startDate)} - ${_formatDate(_endDate)}',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCards(SettingsProvider settings, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _summaryCard(
            'total_invoices'.tr(),
            '${_summary['total_count'] ?? 0}',
            Icons.receipt,
            Colors.blue,
            isDark,
          ),
          _summaryCard(
            'paid'.tr(),
            '${_summary['paid_count'] ?? 0}',
            Icons.check_circle,
            Colors.green,
            isDark,
          ),
          _summaryCard(
            'unpaid'.tr(),
            '${_summary['unpaid_count'] ?? 0}',
            Icons.warning,
            Colors.red,
            isDark,
          ),
          _summaryCard(
            'total_purchases'.tr(),
            settings.formatMoney(
                (_summary['total_amount'] as num?)?.toDouble() ?? 0),
            Icons.shopping_cart,
            Colors.blue,
            isDark,
          ),
          _summaryCard(
            'paid_amount'.tr(),
            settings
                .formatMoney((_summary['total_paid'] as num?)?.toDouble() ?? 0),
            Icons.payments,
            Colors.green,
            isDark,
          ),
          _summaryCard(
            'remaining_amount'.tr(),
            settings.formatMoney(
                (_summary['total_remaining'] as num?)?.toDouble() ?? 0),
            Icons.pending,
            Colors.red,
            isDark,
          ),
          _summaryCard(
            'currency'.tr(),
            _displayCurrency,
            Icons.currency_exchange,
            Colors.purple,
            isDark,
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(
      String title, String value, IconData icon, Color color, bool isDark) {
    return Container(
      width: 155,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.3 : 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: TextStyle(
              fontSize: 10,
              color: color.withValues(alpha: isDark ? 0.8 : 0.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPurchasesTable(SettingsProvider settings, bool isDark) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      elevation: 2,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SingleChildScrollView(
            child: DataTable(
              columnSpacing: 18,
              headingRowColor: WidgetStateProperty.all(
                isDark ? Colors.grey[800] : Colors.grey[50],
              ),
              headingTextStyle: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: isDark ? Colors.white : const Color(0xFF1A237E),
              ),
              dataTextStyle: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
              columns: [
                DataColumn(label: Text('invoice_number'.tr())),
                DataColumn(label: Text('date'.tr())),
                DataColumn(label: Text('supplier'.tr())),
                DataColumn(
                  label: Row(
                    children: [
                      Text('total'.tr()),
                      const SizedBox(width: 4),
                      Text(
                        '($_displayCurrency)',
                        style: TextStyle(
                          fontSize: 10,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                  numeric: true,
                ),
                DataColumn(
                  label: Row(
                    children: [
                      Text('paid_amount'.tr()),
                      const SizedBox(width: 4),
                      Text(
                        '($_displayCurrency)',
                        style: TextStyle(
                          fontSize: 10,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                  numeric: true,
                ),
                DataColumn(
                  label: Row(
                    children: [
                      Text('remaining_amount'.tr()),
                      const SizedBox(width: 4),
                      Text(
                        '($_displayCurrency)',
                        style: TextStyle(
                          fontSize: 10,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                  numeric: true,
                ),
                DataColumn(label: Text('status'.tr())),
              ],
              rows: _purchases.map((p) {
                final status = p['payment_status'] as String? ?? '';
                final statusColor = _getPaymentStatusColor(status);
                final statusName = _getPaymentStatusText(status);

                final totalAmount =
                    (p['total_amount'] as num?)?.toDouble() ?? 0;
                final paidAmount = (p['paid_amount'] as num?)?.toDouble() ?? 0;
                final remainingAmount =
                    (p['remaining_amount'] as num?)?.toDouble() ?? 0;
                final remainingColor =
                    remainingAmount > 0 ? Colors.red : Colors.green;

                return DataRow(
                  cells: [
                    DataCell(
                      Text(
                        p['purchase_number'] as String? ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                    DataCell(Text(_formatDate(p['date'] as DateTime?))),
                    DataCell(Text(p['party_name'] as String? ?? '')),
                    DataCell(
                      Text(
                        settings.formatMoney(totalAmount),
                        style: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        settings.formatMoney(paidAmount),
                        style: const TextStyle(color: Colors.green),
                      ),
                    ),
                    DataCell(
                      Text(
                        settings.formatMoney(remainingAmount),
                        style: TextStyle(color: remainingColor),
                      ),
                    ),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: isDark ? 0.2 : 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statusName,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}
