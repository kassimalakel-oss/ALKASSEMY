import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/financial_report_service.dart';
import '../../utils/responsive_helper.dart';
import 'period_selection_screen.dart';

class RetainedEarningsScreen extends StatefulWidget {
  const RetainedEarningsScreen({super.key});
  @override
  State<RetainedEarningsScreen> createState() => _RetainedEarningsScreenState();
}
class _RetainedEarningsScreenState extends State<RetainedEarningsScreen> {
  DateTime _start = DateTime(DateTime.now().year, 1, 1);
  DateTime _end = DateTime.now();
  Map<String, double> _data = {};
  bool _loading = true;
  String? _error;
  final _service = FinancialReportService();

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final auth = Provider.of<AuthService>(context, listen: false);
      final companyId = await auth.getCurrentCompanyId();
      if (companyId == null || companyId.isEmpty) throw StateError('لم يتم تحديد الشركة الحالية');
      final data = await _service.getRetainedEarningsStatement(
        companyId: companyId, startDate: _start, endDate: _end);
      if (mounted) setState(() => _data = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectPeriod() async {
    final result = await Navigator.push(context, MaterialPageRoute(
      builder: (_) => PeriodSelectionScreen(initialStartDate: _start, initialEndDate: _end)));
    if (result is Map<String, DateTime> && result['startDate'] != null && result['endDate'] != null) {
      setState(() { _start = result['startDate']!; _end = result['endDate']!; });
      await _load();
    }
  }

  String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Widget _row(String label, double value, SettingsProvider settings,
      {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal))),
        Text(settings.formatMoney(value.abs()),
          style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: color ?? Theme.of(context).colorScheme.onSurface)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Consumer<SettingsProvider>(builder: (context, settings, _) {
    return Scaffold(
      appBar: AppBar(title: Text('lbl_قائمة_الأرباح_المحتجزة'.tr()), actions: [
        IconButton(onPressed: _selectPeriod, icon: const Icon(Icons.date_range)),
        IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
      ]),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Padding(
            padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 12),
              ElevatedButton(onPressed: _load, child: Text('retry'.tr())),
            ])))
        : SingleChildScrollView(padding: ResponsiveHelper.getScreenPadding(context),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Card(color: Theme.of(context).colorScheme.surfaceContainerLow, child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
                Text('lbl_قائمة_الأرباح_المحتجزة'.tr(), style: Theme.of(context).textTheme.titleLarge),
                Text('${_date(_start)} — ${_date(_end)}'),
              ]))),
              const SizedBox(height: 12),
              Card(color: Theme.of(context).colorScheme.surfaceContainerLow, child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
                if ((_data['has_retained_earnings_account'] ?? 1) == 0) Text('report_retained_missing_account'.tr(), style: TextStyle(color: Theme.of(context).colorScheme.tertiary)),
                if ((_data['retained_account_nature_invalid'] ?? 0) == 1) Text('report_retained_nature_invalid'.tr(), style: TextStyle(color: Theme.of(context).colorScheme.tertiary)),
                _row('report_retained_opening'.tr(), _data['opening_retained_earnings'] ?? 0, settings, bold: true),
                const Divider(),
                _row('report_retained_net_income'.tr(), _data['net_income'] ?? 0, settings,
                  color: (_data['net_income'] ?? 0) >= 0 ? Colors.green : Colors.red),
                _row('report_retained_distributions'.tr(), _data['distributions'] ?? 0, settings),
                const Divider(),
                _row('report_retained_calculated_closing'.tr(), _data['calculated_closing_retained_earnings'] ?? 0, settings, bold: true),
                _row('report_retained_ledger_closing'.tr(), _data['ledger_closing_retained_earnings'] ?? 0, settings, bold: true),
                const Divider(),
                _row('report_retained_reconciliation_difference'.tr(), _data['reconciliation_difference'] ?? 0, settings, bold: true,
                  color: ((_data['reconciliation_difference'] ?? 0).abs() < 0.01) ? Colors.green : Colors.red),
              ]))),
            ])),
    );
  });
}
