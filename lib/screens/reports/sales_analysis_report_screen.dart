import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/sales_report_service.dart';
import '../../services/pdf/sales_detail_report_pdf_generator.dart';
import '../../services/pdf/warehouse_report_exporter.dart';
import '../../providers/settings_provider.dart';
import '../../utils/exchange_rate_math.dart';

class SalesAnalysisReportScreen extends StatefulWidget {
  const SalesAnalysisReportScreen({super.key});

  @override
  State<SalesAnalysisReportScreen> createState() =>
      _SalesAnalysisReportScreenState();
}

class _SalesAnalysisReportScreenState extends State<SalesAnalysisReportScreen> {
  final _service = SalesReportService();
  final _pdfGenerator = SalesDetailReportPdfGenerator();
  DateTime _start = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _end = DateTime.now();
  bool _loading = true;
  bool _exporting = false;
  String? _error;
  String? _companyId;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _sales = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final companyId = await context.read<AuthService>().getCurrentCompanyId();
      if (companyId == null) throw Exception('company_not_selected'.tr());
      final report = await _service.getSalesReport(
        companyId: companyId,
        startDate: _start,
        endDate: _end,
      );
      if (!mounted) return;
      setState(() {
        _companyId = companyId;
        _summary = Map<String, dynamic>.from(report['summary'] as Map? ?? {});
        _sales = List<Map<String, dynamic>>.from(report['sales'] as List? ?? []);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _chooseDates() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _start, end: _end),
      locale: context.locale,
    );
    if (picked != null) {
      setState(() {
        _start = picked.start;
        _end = picked.end;
      });
      await _load();
    }
  }

  double _baseTotal(String field) {
    return _sales.fold<double>(0, (sum, sale) {
      final amount = (sale[field] as num?)?.toDouble() ?? 0;
      final rate = (sale['exchange_rate'] as num?)?.toDouble() ?? 1;
      if (!rate.isFinite || rate <= 0) return sum;
      return sum + ExchangeRateMath.toBase(amount, rate);
    });
  }

  String _money(double value) =>
      context.read<SettingsProvider>().formatMoney(value);

  Future<void> _exportReport() async {
    if (_exporting || _companyId == null) return;
    setState(() => _exporting = true);
    try {
      final settings = context.read<SettingsProvider>();
      final ar = context.locale.languageCode == 'ar';
      final rows = _sales.map((sale) {
        final date = sale['date'] is DateTime
            ? DateFormat('yyyy-MM-dd').format(sale['date'] as DateTime)
            : (sale['date'] ?? '').toString();
        final currency = (sale['currency'] ?? 'YER').toString();
        return [
          date,
          (sale['reference_number'] ?? '').toString(),
          (sale['type'] == 'pos'
                  ? (ar ? 'نقطة بيع' : 'POS')
                  : (ar ? 'فاتورة' : 'Invoice')),
          currency,
          ((sale['total_amount'] as num?)?.toDouble() ?? 0)
              .toStringAsFixed(2),
          ((sale['paid_amount'] as num?)?.toDouble() ?? 0)
              .toStringAsFixed(2),
          ((sale['remaining_amount'] as num?)?.toDouble() ?? 0)
              .toStringAsFixed(2),
        ];
      }).toList();
      final bytes = await _pdfGenerator.generate(
        companyId: _companyId!,
        settingsProvider: settings,
        title: ar ? 'تحليل المبيعات' : 'Sales analysis',
        subtitle:
            '${DateFormat('yyyy-MM-dd').format(_start)} — ${DateFormat('yyyy-MM-dd').format(_end)}',
        headers: [
          ar ? 'التاريخ' : 'Date',
          ar ? 'المرجع' : 'Reference',
          ar ? 'النوع' : 'Type',
          ar ? 'العملة' : 'Currency',
          ar ? 'الإجمالي' : 'Total',
          ar ? 'المحصّل' : 'Collected',
          ar ? 'المتبقي' : 'Outstanding',
        ],
        rows: rows,
        summaryLines: [
          '${ar ? 'إجمالي المبيعات بالعملة الأساسية' : 'Sales total in base currency'}: ${_money(_baseTotal('total_amount'))}',
          '${ar ? 'المحصّل بالعملة الأساسية' : 'Collected in base currency'}: ${_money(_baseTotal('paid_amount'))}',
          '${ar ? 'المتبقي بالعملة الأساسية' : 'Outstanding in base currency'}: ${_money(_baseTotal('remaining_amount'))}',
          '${ar ? 'الخصومات بالعملة الأساسية' : 'Discounts in base currency'}: ${_money(_baseTotal('discount_amount'))}',
          '${ar ? 'الضرائب بالعملة الأساسية' : 'Tax in base currency'}: ${_money(_baseTotal('tax_amount'))}',
        ],
      );
      if (!mounted) return;
      await WarehouseReportExporter.showExportOptions(
        context: context,
        pdfBytes: bytes,
        filename:
            'sales_analysis_${DateTime.now().toIso8601String().substring(0, 10)}.pdf',
        companyId: _companyId,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'export_failed'.tr()}: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ar = context.locale.languageCode == 'ar';
    final monthly = <String, double>{};
    for (final sale in _sales) {
      final date = sale['date'] is DateTime
          ? sale['date'] as DateTime
          : DateTime.tryParse('${sale['date']}');
      if (date == null) continue;
      final key = DateFormat('yyyy-MM').format(date);
      final amount = (sale['base_amount'] as num?)?.toDouble() ??
          _baseTotalForSale(sale, 'total_amount');
      monthly[key] = (monthly[key] ?? 0) + amount;
    }
    final peak = monthly.values.fold<double>(0, (a, b) => a > b ? a : b);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(ar ? 'تحليل المبيعات' : 'Sales analysis'),
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
            tooltip: 'refresh'.tr(),
          ),
          IconButton(
            onPressed: _loading || _exporting ? null : _exportReport,
            icon: _exporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
            tooltip: ar ? 'طباعة ومشاركة PDF' : 'Print and share PDF',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline,
                          color: Colors.red, size: 40),
                      const SizedBox(height: 8),
                      Text(_error!),
                      TextButton(
                          onPressed: _load, child: Text('retry'.tr())),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _dateFilter(context, scheme, ar),
                      const SizedBox(height: 14),
                      _metricGrid(context, scheme, ar),
                      const SizedBox(height: 18),
                      _sectionTitle(
                          ar ? 'اتجاه المبيعات الشهري' : 'Monthly sales trend'),
                      const SizedBox(height: 10),
                      _monthlyChart(monthly, peak, scheme, ar),
                      const SizedBox(height: 18),
                      _sectionTitle(ar
                          ? 'توزيع المبيعات حسب العملة الأصلية'
                          : 'Sales by transaction currency'),
                      const SizedBox(height: 10),
                      _currencyBreakdown(scheme, ar),
                    ],
                  ),
                ),
    );
  }

  double _baseTotalForSale(Map<String, dynamic> sale, String field) {
    final amount = (sale[field] as num?)?.toDouble() ?? 0;
    final rate = (sale['exchange_rate'] as num?)?.toDouble() ?? 1;
    if (!rate.isFinite || rate <= 0) return 0;
    return ExchangeRateMath.toBase(amount, rate);
  }

  Widget _dateFilter(BuildContext context, ColorScheme scheme, bool ar) => Card(
        elevation: 0,
        color: scheme.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: scheme.outlineVariant)),
        child: ListTile(
          leading:
              Icon(Icons.calendar_month, color: scheme.onSurfaceVariant),
          title: Text(ar ? 'الفترة الزمنية' : 'Reporting period'),
          subtitle: Text(
              '${DateFormat('yyyy-MM-dd').format(_start)} — ${DateFormat('yyyy-MM-dd').format(_end)}'),
          trailing: Icon(Icons.tune, color: scheme.onSurfaceVariant),
          onTap: _chooseDates,
        ),
      );

  Widget _metricGrid(BuildContext context, ColorScheme scheme, bool ar) {
    final items = [
      (ar ? 'عدد العمليات' : 'Transactions', '${_summary['total_count'] ?? 0}', Icons.receipt_long),
      (ar ? 'إجمالي المبيعات (العملة الأساسية)' : 'Sales (base currency)', _money(_baseTotal('total_amount')), Icons.trending_up),
      (ar ? 'المبالغ المحصلة (العملة الأساسية)' : 'Collected (base currency)', _money(_baseTotal('paid_amount')), Icons.payments_outlined),
      (ar ? 'المتبقي (العملة الأساسية)' : 'Outstanding (base currency)', _money(_baseTotal('remaining_amount')), Icons.pending_actions),
      (ar ? 'الخصومات (العملة الأساسية)' : 'Discounts (base currency)', _money(_baseTotal('discount_amount')), Icons.percent),
      (ar ? 'الضرائب (العملة الأساسية)' : 'Tax (base currency)', _money(_baseTotal('tax_amount')), Icons.account_balance),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          mainAxisExtent: 112),
      itemBuilder: (context, index) {
        final item = items[index];
        return Card(
          elevation: 0,
          color: scheme.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: scheme.outlineVariant)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(item.$3, size: 19, color: scheme.onSurfaceVariant),
                  Text(item.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  Text(item.$1,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                ]),
          ),
        );
      },
    );
  }

  Widget _sectionTitle(String title) => Text(
        title,
        style: Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      );

  Widget _monthlyChart(
      Map<String, double> monthly, double peak, ColorScheme scheme, bool ar) {
    if (monthly.isEmpty) return _empty(scheme, ar);
    final entries = monthly.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return Card(
      elevation: 0,
      color: scheme.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: scheme.outlineVariant)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
            children: entries.map((entry) {
          final ratio = peak <= 0 ? 0.0 : entry.value / peak;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(children: [
              SizedBox(
                  width: 76,
                  child: Text(entry.key,
                      style: Theme.of(context).textTheme.bodySmall)),
              Expanded(
                  child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 12,
                    backgroundColor: scheme.surfaceContainerHighest,
                    color: scheme.primary),
              )),
              const SizedBox(width: 10),
              SizedBox(
                  width: 84,
                  child: Text(entry.value.toStringAsFixed(0),
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.labelSmall)),
            ]),
          );
        }).toList()),
      ),
    );
  }

  Widget _currencyBreakdown(ColorScheme scheme, bool ar) {
    final values =
        Map<String, dynamic>.from(_summary['currency_summary'] as Map? ?? {});
    if (values.isEmpty) return _empty(scheme, ar);
    return Card(
      elevation: 0,
      color: scheme.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: scheme.outlineVariant)),
      child: Column(
          children: values.entries.map((entry) {
        final detail = Map<String, dynamic>.from(entry.value as Map);
        return ListTile(
          dense: true,
          title: Text(entry.key),
          subtitle: Text(ar
              ? 'عدد العمليات: ${detail['count'] ?? 0}'
              : 'Transactions: ${detail['count'] ?? 0}'),
          trailing: Text(
              '${detail['formatted'] ?? detail['total'] ?? 0}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        );
      }).toList()),
    );
  }

  Widget _empty(ColorScheme scheme, bool ar) => Card(
        elevation: 0,
        color: scheme.surface,
        child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
                child: Text(
                    ar ? 'لا توجد بيانات للفترة المحددة' : 'No data for the selected period',
                    style: TextStyle(color: scheme.onSurfaceVariant))),
          ),
      );
}
