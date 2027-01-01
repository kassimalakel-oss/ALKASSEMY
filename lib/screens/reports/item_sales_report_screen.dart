import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/sales_detail_report_service.dart';
import '../../providers/settings_provider.dart';

class ItemSalesReportScreen extends StatefulWidget {
  const ItemSalesReportScreen({super.key});

  @override
  State<ItemSalesReportScreen> createState() => _ItemSalesReportScreenState();
}

class _ItemSalesReportScreenState extends State<ItemSalesReportScreen> {
  final _service = SalesDetailReportService();
  DateTime _start = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _end = DateTime.now();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final companyId = await context.read<AuthService>().getCurrentCompanyId();
      if (companyId == null) throw Exception('company_not_selected'.tr());
      final rows = await _service.getItemSales(companyId: companyId, startDate: _start, endDate: _end);
      if (!mounted) return;
      setState(() { _items = rows; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _chooseDates() async {
    final picked = await showDateRangePicker(
      context: context, firstDate: DateTime(2020), lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _start, end: _end), locale: context.locale,
    );
    if (picked != null) {
      setState(() { _start = picked.start; _end = picked.end; });
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ar = context.locale.languageCode == 'ar';
    final settings = context.watch<SettingsProvider>();
    final totalQuantity = _items.fold<double>(0, (sum, row) => sum + ((row['quantity'] as num?)?.toDouble() ?? 0));
    final currencies = <String, double>{};
    for (final row in _items) {
      final code = (row['currency'] ?? 'YER').toString();
      currencies[code] = (currencies[code] ?? 0) + ((row['sales_total'] as num?)?.toDouble() ?? 0);
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(ar ? 'مبيعات الأصناف' : 'Item sales'),
        backgroundColor: scheme.surface, foregroundColor: scheme.onSurface, elevation: 0,
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'refresh'.tr())],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 40),
                  const SizedBox(height: 8), Text(_error!),
                  TextButton(onPressed: _load, child: Text('retry'.tr())),
                ]))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Card(
                      elevation: 0, color: scheme.surface,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: scheme.outlineVariant)),
                      child: ListTile(
                        leading: Icon(Icons.calendar_month, color: scheme.onSurfaceVariant),
                        title: Text(ar ? 'الفترة الزمنية' : 'Reporting period'),
                        subtitle: Text('${DateFormat('yyyy-MM-dd').format(_start)} — ${DateFormat('yyyy-MM-dd').format(_end)}'),
                        trailing: Icon(Icons.tune, color: scheme.onSurfaceVariant),
                        onTap: _chooseDates,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: _metric(context, ar ? 'عدد الأصناف' : 'Items', '${_items.length}', Icons.inventory_2)),
                      const SizedBox(width: 10),
                      Expanded(child: _metric(context, ar ? 'إجمالي الكمية' : 'Total quantity', totalQuantity.toStringAsFixed(2), Icons.scale_outlined)),
                    ]),
                    const SizedBox(height: 14),
                    if (_items.isEmpty)
                      Card(elevation: 0, color: scheme.surface, child: Padding(padding: const EdgeInsets.all(28), child: Center(child: Text(ar ? 'لا توجد بيانات للفترة المحددة' : 'No data for the selected period'))))
                    else
                      Card(
                        elevation: 0, color: scheme.surface,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: scheme.outlineVariant)),
                        clipBehavior: Clip.antiAlias,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            headingRowColor: WidgetStatePropertyAll(scheme.surfaceContainerHighest),
                            headingTextStyle: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
                            dataTextStyle: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurface),
                            columns: [
                              DataColumn(label: Text(ar ? 'الصنف' : 'Item')),
                              DataColumn(label: Text(ar ? 'الكمية' : 'Quantity'), numeric: true),
                              DataColumn(label: Text(ar ? 'الخصم' : 'Discount'), numeric: true),
                              DataColumn(label: Text(ar ? 'عدد الفواتير' : 'Invoices'), numeric: true),
                              DataColumn(label: Text(ar ? 'العملة' : 'Currency')),
                              DataColumn(label: Text(ar ? 'صافي المبيعات' : 'Net sales'), numeric: true),
                            ],
                            rows: _items.map((row) => DataRow(cells: [
                              DataCell(SizedBox(width: 170, child: Text('${row['product_name']}', maxLines: 2, overflow: TextOverflow.ellipsis))),
                              DataCell(Text('${(row['quantity'] as num).toStringAsFixed(2)} ${row['unit_name'] ?? ''}')),
                              DataCell(Text(settings.formatMoney((row['discount_total'] as num?)?.toDouble() ?? 0))),
                              DataCell(Text('${row['invoice_count'] ?? 0}')),
                              DataCell(Text('${row['currency'] ?? 'YER'}')),
                              DataCell(Text(settings.formatMoney((row['sales_total'] as num?)?.toDouble() ?? 0), style: const TextStyle(fontWeight: FontWeight.w700))),
                            ])).toList(),
                          ),
                        ),
                      ),
                    if (currencies.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(ar ? 'الإجمالي حسب العملة' : 'Totals by currency', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      ...currencies.entries.map((entry) => Card(
                        elevation: 0, color: scheme.surface,
                        child: ListTile(dense: true, title: Text(entry.key), trailing: Text(entry.value.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.w700))),
                      )),
                    ],
                  ]),
                ),
    );
  }

  Widget _metric(BuildContext context, String label, String value, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0, color: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: scheme.outlineVariant)),
      child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: scheme.onSurfaceVariant, size: 19),
        const SizedBox(height: 8),
        Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
      ])),
    );
  }
}
