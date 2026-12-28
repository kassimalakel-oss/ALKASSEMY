import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../config/supabase_config.dart';
import '../../services/auth_service.dart';
import '../../providers/settings_provider.dart';
import '../../utils/responsive_helper.dart';

class SalesReturnReportScreen extends StatefulWidget {
  const SalesReturnReportScreen({super.key});
  @override
  State<SalesReturnReportScreen> createState() =>
      _SalesReturnReportScreenState();
}

class _SalesReturnReportScreenState extends State<SalesReturnReportScreen> {
  DateTime _start = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _end = DateTime.now();
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final auth = Provider.of<AuthService>(context, listen: false);
      final companyId = await auth.getCurrentCompanyId();
      if (companyId == null || companyId.isEmpty) {
        throw StateError('لم يتم تحديد الشركة الحالية');
      }
      final from = _date(_start), to = _date(_end);
      final result = await Future.wait([
        SupabaseConfig.client
            .from('sales_returns')
            .select(
                'id,return_number,return_date,total_amount,currency,exchange_rate,status,original_invoice_id')
            .eq('company_id', companyId)
            .gte('return_date', from)
            .lte('return_date', to)
            .neq('status', 'cancelled')
            .order('return_date', ascending: false),
        SupabaseConfig.client
            .from('pos_returns')
            .select(
                'id,return_number,created_at,total_amount,currency_code,exchange_rate,status,is_posted,original_transaction_id')
            .eq('company_id', companyId)
            .gte('created_at', '${from}T00:00:00')
            .lte('created_at', '${to}T23:59:59.999')
            .neq('status', 'cancelled')
            .order('created_at', ascending: false),
      ]);
      final rows = <Map<String, dynamic>>[];
      for (final raw in result[0]) {
        final r = Map<String, dynamic>.from(raw);
        final amount = (r['total_amount'] as num?)?.toDouble() ?? 0;
        final rate = (r['exchange_rate'] as num?)?.toDouble() ?? 1;
        rows.add({
          'kind': 'invoice',
          'source': 'report_sales_return_source'.tr(),
          'number': r['return_number'] ?? '-',
          'date': r['return_date']?.toString() ?? '',
          'reference': r['original_invoice_id'] ?? '-',
          'base': rate > 0 ? amount / rate : amount,
          'currency': r['currency'] ?? 'YER',
          'status': r['status'] ?? '-',
          'posted': r['status'] == 'completed',
        });
      }
      for (final raw in result[1]) {
        final r = Map<String, dynamic>.from(raw);
        final amount = (r['total_amount'] as num?)?.toDouble() ?? 0;
        final rate = (r['exchange_rate'] as num?)?.toDouble() ?? 1;
        rows.add({
          'kind': 'pos',
          'source': 'report_sales_return_pos_source'.tr(),
          'number': r['return_number'] ?? '-',
          'date': r['created_at']?.toString() ?? '',
          'reference': r['original_transaction_id'] ?? '-',
          'base': rate > 0 ? amount / rate : amount,
          'currency': r['currency_code'] ?? 'YER',
          'status': r['status'] ?? '-',
          'posted': r['is_posted'] == true,
        });
      }
      rows.sort((a, b) => b['date'].toString().compareTo(a['date'].toString()));
      if (mounted) setState(() => _rows = rows);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectRange() async {
    final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime.now().add(const Duration(days: 365)),
        initialDateRange: DateTimeRange(start: _start, end: _end));
    if (range != null) {
      setState(() {
        _start = range.start;
        _end = range.end;
      });
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) =>
      Consumer<SettingsProvider>(builder: (context, settings, _) {
        final total =
            _rows.fold<double>(0, (s, r) => s + (r['base'] as num).toDouble());
        final invoiceCount = _rows.where((r) => r['kind'] == 'invoice').length;
        return Scaffold(
          appBar: AppBar(title: Text('report_sales_returns'.tr()), actions: [
            IconButton(
                onPressed: _selectRange, icon: const Icon(Icons.date_range)),
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
          ]),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Padding(
                          padding: const EdgeInsets.all(20),
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            ElevatedButton(
                                onPressed: _load, child: Text('retry'.tr())),
                          ])))
                  : SingleChildScrollView(
                      padding: ResponsiveHelper.getScreenPadding(context),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Card(
                                child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                              '${_date(_start)} — ${_date(_end)}'),
                                          const SizedBox(height: 8),
                                          Text(
                                              '${'report_sales_return_total'.tr()}: ${settings.formatMoney(total)}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleLarge),
                                          Text(
                                            '${'report_sales_return_invoice_count'.tr()}: $invoiceCount | '
                                            '${'report_sales_return_pos_count'.tr()}: ${_rows.length - invoiceCount}',
                                          ),
                                        ]))),
                            const SizedBox(height: 12),
                            if (_rows.isEmpty)
                              Card(
                                  child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Center(
                                          child: Text(
                                              'report_sales_return_empty'
                                                  .tr()))))
                            else
                              Card(
                                  child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: DataTable(
                                          columns: [
                                            DataColumn(
                                                label: Text(
                                                    'report_sales_return_source'
                                                        .tr())),
                                            DataColumn(
                                                label: Text(
                                                    'report_sales_return_number'
                                                        .tr())),
                                            DataColumn(
                                                label: Text(
                                                    'report_sales_return_date'
                                                        .tr())),
                                            DataColumn(
                                                label: Text(
                                                    'report_sales_return_reference'
                                                        .tr())),
                                            DataColumn(
                                                label: Text(
                                                    'report_sales_return_amount'
                                                        .tr())),
                                            DataColumn(
                                                label: Text(
                                                    'report_sales_return_currency'
                                                        .tr())),
                                            DataColumn(
                                                label: Text(
                                                    'report_sales_return_status'
                                                        .tr())),
                                          ],
                                          rows: _rows
                                              .map((r) => DataRow(cells: [
                                                    DataCell(Text(r['source']
                                                        .toString())),
                                                    DataCell(Text(r['number']
                                                        .toString())),
                                                    DataCell(Text(r['date']
                                                        .toString()
                                                        .split('T')
                                                        .first)),
                                                    DataCell(Text(r['reference']
                                                        .toString())),
                                                    DataCell(Text(
                                                        settings.formatMoney(
                                                            (r['base'] as num)
                                                                .toDouble()))),
                                                    DataCell(Text(r['currency']
                                                        .toString())),
                                                    DataCell(Text(r[
                                                                'posted'] ==
                                                            true
                                                        ? 'report_sales_return_posted'
                                                            .tr()
                                                        : r['status']
                                                            .toString())),
                                                  ]))
                                              .toList()))),
                          ])),
        );
      });
}
