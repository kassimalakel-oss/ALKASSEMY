// lib/screens/reports/sales_report_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/sales_provider.dart';
import '../../providers/party_provider.dart';
import '../../services/auth_service.dart';
import '../../services/sales_report_service.dart';
import '../../services/party_service.dart';
import '../../services/pdf/sales_report_pdf_generator.dart';
import '../../services/pdf/warehouse_report_exporter.dart';
import '../../models/party_model.dart';
import '../../utils/theme_helper.dart';
import 'package:material_ui/material_ui.dart' as flutter;

class SalesReportScreen extends StatefulWidget {
  const SalesReportScreen({super.key});

  @override
  State<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends State<SalesReportScreen>
    with WidgetsBindingObserver {
  final SalesReportService _reportService = SalesReportService();
  final SalesReportPdfGenerator _pdfGenerator = SalesReportPdfGenerator();
  final PartyService _partyService = PartyService(); // ✅ إضافة _partyService

  List<Map<String, dynamic>> _sales = [];
  Map<String, dynamic> _summary = {};
  List<PartyModel> _parties = [];
  String? _selectedPartyId;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _isLoading = true;
  bool _isPrinting = false;
  String? _error;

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

  SettingsProvider get _settings => context.settingsProvider;

  String _formatDateForDisplay(DateTime? d) {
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
    return DateFormat('yyyy-MM-dd').format(d);
  }

  String _formatDate(DateTime? d) {
    if (d == null) return '';
    return DateFormat('yyyy-MM-dd').format(d);
  }

  String _getPaymentStatusText(String status) {
    switch (status) {
      case 'paid':
        return 'paid_status'.tr();
      case 'partial':
        return 'partially_paid_status'.tr();
      default:
        return 'unpaid_status'.tr();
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

  // ✅ دالة محسنة باستخدام الـ Providers
  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final partyProvider = Provider.of<PartyProvider>(context, listen: false);
      final salesProvider = Provider.of<SalesProvider>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;

      if (companyId == null) {
        setState(() {
          _error = 'company_not_selected'.tr();
          _isLoading = false;
        });
        return;
      }

      // ✅ 1. استخدام PartyProvider للحصول على العملاء

      if (!partyProvider.hasCustomers) {
        await partyProvider.loadCustomers(
          companyId: companyId,
          forceRefresh: true,
        );
      }
      _parties = partyProvider.customers;

      // ✅ 2. استخدام SalesProvider للحصول على فواتير المبيعات

      // تحميل فواتير المبيعات إذا لم تكن موجودة
      if (!salesProvider.hasInvoices) {
        await salesProvider.loadSalesInvoices(
          companyId: companyId,
          forceRefresh: true,
        );
      }

      // ✅ 3. معالجة البيانات من الذاكرة المؤقتة
      final invoices = salesProvider.invoices;

      // فلترة الفواتير حسب التاريخ والجهة
      var filteredInvoices = invoices.where((inv) {
        // فلترة حسب التاريخ
        if (_startDate != null && inv.date.isBefore(_startDate!)) return false;
        if (_endDate != null && inv.date.isAfter(_endDate!)) return false;
        // فلترة حسب الجهة
        if (_selectedPartyId != null && inv.partyId != _selectedPartyId) {
          return false;
        }
        return true;
      }).toList();

      // ✅ 4. بناء البيانات (استخدام displayName من party)
      final salesData = filteredInvoices.map((inv) {
        return {
          'type': 'invoice',
          'invoice_number': inv.invoiceNumber,
          'date': inv.date,
          'party_name': inv.party?.displayName ?? inv.partyId ?? 'not_specified'.tr(),
          'total_amount': inv.totalAmount,
          'paid_amount': inv.paidAmount,
          'remaining_amount': inv.remainingAmount,
          'tax_amount': inv.taxAmount,
          'discount_amount': inv.discountAmount,
          'payment_status': inv.paymentStatus,
          'payment_status_name': _getPaymentStatusText(inv.paymentStatus),
          'status': inv.status,
          'status_name': inv.status,
        };
      }).toList();

      // ✅ 5. حساب الملخص
      double totalAmount = 0;
      double totalPaid = 0;
      double totalRemaining = 0;
      int paidCount = 0;
      int unpaidCount = 0;

      for (var s in salesData) {
        totalAmount += (s['total_amount'] as num?)?.toDouble() ?? 0;
        totalPaid += (s['paid_amount'] as num?)?.toDouble() ?? 0;
        totalRemaining += (s['remaining_amount'] as num?)?.toDouble() ?? 0;
        final status = s['payment_status'] as String? ?? '';
        if (status == 'paid') paidCount++;
        if (status == 'unpaid') unpaidCount++;
      }

      if (mounted) {
        setState(() {
          _sales = salesData;
          _summary = {
            'total_count': salesData.length,
            'paid_count': paidCount,
            'unpaid_count': unpaidCount,
            'total_amount': totalAmount,
            'total_paid': totalPaid,
            'total_remaining': totalRemaining,
          };
          _isLoading = false;
        });
      }
    } catch (e) {
      // ✅ Fallback: الطريقة المباشرة في حال فشل Provider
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
        final parties = await _partyService.getCustomers(companyId);
        final report = await _reportService.getSalesReport(
          companyId: companyId,
          startDate: _startDate,
          endDate: _endDate,
          partyId: _selectedPartyId,
        );

        if (mounted) {
          setState(() {
            _parties = parties;
            _sales = (report['sales'] as List?)?.map((s) {
                  final sale = s as Map<String, dynamic>;
                  return {
                    'type': sale['type'] ?? 'invoice',
                    'invoice_number': sale['reference_number'] ??
                        sale['invoice_number'] ??
                        '',
                    'date': sale['date'],
                    'party_name': sale['party_name'] ?? '',
                    'total_amount': sale['total_amount'],
                    'paid_amount': sale['paid_amount'],
                    'remaining_amount': sale['remaining_amount'],
                    'tax_amount': sale['tax_amount'],
                    'discount_amount': sale['discount_amount'],
                    'payment_status': sale['payment_status'],
                    'payment_status_name': sale['payment_status_name'],
                    'status': sale['status'],
                    'status_name': sale['status_name'],
                  };
                }).toList() ??
                [];
            _summary = (report['summary'] as Map<String, dynamic>?) ?? {};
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
      final sp = _settings;
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;

      _pdfGenerator.initContext(
        userId: authService.currentUser?.id,
        companyId: companyId,
      );

      final pdfBytes = await _pdfGenerator.generateSalesReport(
        sales: _sales,
        summary: _summary,
        settingsProvider: sp,
        subtitle: _selectedPartyId != null
            ? _parties.firstWhere((p) => p.id == _selectedPartyId).displayName
            : '${_formatDate(_startDate)} - ${_formatDate(_endDate)}',
      );

      if (!mounted) return;
      setState(() => _isPrinting = false);
      final filename =
          'sales_report_${DateTime.now().toString().substring(0, 10)}.pdf';
      await WarehouseReportExporter.showExportOptions(
        context: context,
        pdfBytes: pdfBytes,
        filename: filename,
        userId: authService.currentUser?.id,
        companyId: companyId,
      );
    } catch (e) {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  // ✅ دالة التحديث
  Future<void> _refreshData() async {
    await _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final pc = ThemeHelper.primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isArabic = context.locale.languageCode == 'ar';

    // ✅ مراقبة التغييرات في Providers
    final salesProvider = context.watch<SalesProvider>();
    final partyProvider = context.watch<PartyProvider>();

    final textDirection =
        isArabic ? flutter.TextDirection.rtl : flutter.TextDirection.ltr;

    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('sales_report'.tr()),
          centerTitle: true,
          backgroundColor: pc,
          foregroundColor: Colors.white,
          actions: [
            if (settings.currencyCode.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(right: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${settings.currencyCode} (${settings.currencySymbol})',
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
            if (_sales.isNotEmpty) ...[
              IconButton(
                icon: _isPrinting
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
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
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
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
                salesProvider.isLoadingInvoices ||
                partyProvider.isLoadingCustomers
            ? Center(
                child: CircularProgressIndicator(color: pc),
              )
            : _error != null
                ? _buildErrorWidget(pc, isDark)
                : RefreshIndicator(
                    onRefresh: _refreshData,
                    color: pc,
                    backgroundColor:
                        isDark ? ThemeHelper.darkCard : Colors.white,
                    child: Column(
                      children: [
                        _buildSummaryCards(settings, isDark),
                        const SizedBox(height: 8),
                        _buildFilters(isDark),
                        const SizedBox(height: 8),
                        Expanded(
                          child: _sales.isEmpty
                              ? _buildEmptyState(isDark)
                              : _buildSalesTable(settings, isDark),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _buildErrorWidget(Color pc, bool isDark) {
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
            Icons.sell,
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
                    labelText: 'party'.tr(),
                    prefixIcon: const Icon(Icons.people),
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
                      child: Text('all_parties'.tr()),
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
                      '${_formatDateForDisplay(_startDate)} - ${_formatDateForDisplay(_endDate)}',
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
        alignment: WrapAlignment.center,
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
            'total_sales'.tr(),
            settings.formatMoney(
                (_summary['total_amount'] as num?)?.toDouble() ?? 0),
            Icons.trending_up,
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

  Widget _buildSalesTable(SettingsProvider settings, bool isDark) {
    final columns = [
      DataColumn(label: Text('type'.tr())),
      DataColumn(label: Text('invoice_number'.tr())),
      DataColumn(label: Text('date'.tr())),
      DataColumn(label: Text('party'.tr())),
      DataColumn(label: Text('total'.tr()), numeric: true),
      DataColumn(label: Text('paid_amount'.tr()), numeric: true),
      DataColumn(label: Text('remaining_amount'.tr()), numeric: true),
      DataColumn(label: Text('status'.tr())),
    ];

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
              columns: columns,
              rows: _sales.map((s) {
                final status = s['payment_status'] as String? ?? '';
                final statusColor = _getPaymentStatusColor(status);
                final statusName = _getPaymentStatusText(status);
                final totalAmount =
                    (s['total_amount'] as num?)?.toDouble() ?? 0;
                final paidAmount = (s['paid_amount'] as num?)?.toDouble() ?? 0;
                final remainingAmount =
                    (s['remaining_amount'] as num?)?.toDouble() ?? 0;
                final remainingColor =
                    remainingAmount > 0 ? Colors.red : Colors.green;
                final type = s['type'] as String? ?? 'invoice';
                final isPos = type == 'pos';

                return DataRow(
                  cells: [
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isPos ? Icons.shopping_cart : Icons.receipt,
                            size: 14,
                            color: isPos ? Colors.orange : Colors.blue,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isPos ? 'pos_point'.tr() : '_pdf_fragment_0151'.tr(),
                            style: TextStyle(
                              fontSize: 10,
                              color: isPos ? Colors.orange : Colors.blue,
                            ),
                          ),
                        ],
                      ),
                    ),
                    DataCell(
                      Text(
                        s['invoice_number'] as String? ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                    DataCell(
                      Text(_formatDateForDisplay(s['date'] as DateTime?)),
                    ),
                    DataCell(Text(s['party_name'] as String? ?? '')),
                    DataCell(
                      Text(
                        settings.formatMoney(totalAmount),
                        textAlign: TextAlign.end,
                      ),
                    ),
                    DataCell(
                      Text(
                        settings.formatMoney(paidAmount),
                        style: const TextStyle(color: Colors.green),
                        textAlign: TextAlign.end,
                      ),
                    ),
                    DataCell(
                      Text(
                        settings.formatMoney(remainingAmount),
                        style: TextStyle(color: remainingColor),
                        textAlign: TextAlign.end,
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
