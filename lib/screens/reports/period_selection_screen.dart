// lib/screens/reports/period_selection_screen.dart
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class PeriodSelectionScreen extends StatefulWidget {
  final DateTime initialStartDate;
  final DateTime initialEndDate;

  const PeriodSelectionScreen({
    super.key,
    required this.initialStartDate,
    required this.initialEndDate,
  });

  @override
  State<PeriodSelectionScreen> createState() => _PeriodSelectionScreenState();
}

class _PeriodSelectionScreenState extends State<PeriodSelectionScreen> {
  late DateTime _startDate;
  late DateTime _endDate;
  String _selectedPeriodType = 'custom';

  @override
  void initState() {
    super.initState();
    _startDate = widget.initialStartDate;
    _endDate = widget.initialEndDate;
  }

  Future<void> _selectStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      locale: const Locale('ar', 'SA'),
    );
    if (picked != null) {
      setState(() {
        _startDate = picked;
        if (_startDate.isAfter(_endDate)) {
          _endDate = _startDate;
        }
      });
    }
  }

  Future<void> _selectEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate,
      firstDate: _startDate,
      lastDate: DateTime.now(),
      locale: const Locale('ar', 'SA'),
    );
    if (picked != null) {
      setState(() {
        _endDate = picked;
      });
    }
  }

  void _setPeriod(String period) {
    final now = DateTime.now();
    setState(() {
      _selectedPeriodType = period;
      switch (period) {
        case 'today':
          _startDate = now;
          _endDate = now;
          break;
        case 'yesterday':
          _startDate = now.subtract(const Duration(days: 1));
          _endDate = now.subtract(const Duration(days: 1));
          break;
        case 'this_week':
          _startDate = now.subtract(Duration(days: now.weekday - 1));
          _endDate = now;
          break;
        case 'this_month':
          _startDate = DateTime(now.year, now.month, 1);
          _endDate = now;
          break;
        case 'this_quarter':
          final quarter = ((now.month - 1) ~/ 3) + 1;
          final startMonth = (quarter - 1) * 3 + 1;
          _startDate = DateTime(now.year, startMonth, 1);
          _endDate = now;
          break;
        case 'this_year':
          _startDate = DateTime(now.year, 1, 1);
          _endDate = now;
          break;
        case 'last_month':
          final lastMonth = now.month == 1 ? 12 : now.month - 1;
          final lastMonthYear = now.month == 1 ? now.year - 1 : now.year;
          _startDate = DateTime(lastMonthYear, lastMonth, 1);
          _endDate = DateTime(lastMonthYear, lastMonth + 1, 0);
          break;
        case 'last_year':
          _startDate = DateTime(now.year - 1, 1, 1);
          _endDate = DateTime(now.year - 1, 12, 31);
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('filter_choose_period'.tr()),
        centerTitle: true,
        backgroundColor: const Color(0xFF1A237E),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildQuickPeriods(),
            const SizedBox(height: 24),
            _buildCustomPeriodSelector(),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context, {
                  'startDate': _startDate,
                  'endDate': _endDate,
                });
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1A237E),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: Text('tr_local_abe315'.tr()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickPeriods() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'tr_local_3c8206'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildPeriodChip('tr_local_577022'.tr(), 'today'),
                _buildPeriodChip('tr_local_9341df'.tr(), 'yesterday'),
                _buildPeriodChip('tr_local_643818'.tr(), 'this_week'),
                _buildPeriodChip('tr_local_1523c8'.tr(), 'this_month'),
                _buildPeriodChip('tr_local_c78d67'.tr(), 'this_quarter'),
                _buildPeriodChip('tr_local_0712d1'.tr(), 'this_year'),
                _buildPeriodChip('tr_local_4de0e2'.tr(), 'last_month'),
                _buildPeriodChip('tr_local_0eebe8'.tr(), 'last_year'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPeriodChip(String label, String value) {
    return FilterChip(
      label: Text(label),
      selected: _selectedPeriodType == value,
      onSelected: (_) => _setPeriod(value),
      selectedColor: const Color(0xFF1A237E).withValues(alpha: 0.1),
      checkmarkColor: const Color(0xFF1A237E),
    );
  }

  Widget _buildCustomPeriodSelector() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'tr_local_6e0e62'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            ListTile(
              title: Text('tr_local_2c73fe'.tr()),
              subtitle: Text(_formatDate(_startDate)),
              trailing: const Icon(Icons.calendar_today),
              onTap: _selectStartDate,
            ),
            const Divider(),
            ListTile(
              title: Text('tr_local_d051a6'.tr()),
              subtitle: Text(_formatDate(_endDate)),
              trailing: const Icon(Icons.calendar_today),
              onTap: _selectEndDate,
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }
}
