// lib/widgets/reports/period_selector_widget.dart
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class PeriodSelectorWidget extends StatefulWidget {
  final DateTime startDate;
  final DateTime endDate;
  final Function(DateTime, DateTime) onPeriodChanged;

  const PeriodSelectorWidget({
    super.key,
    required this.startDate,
    required this.endDate,
    required this.onPeriodChanged,
  });

  @override
  State<PeriodSelectorWidget> createState() => _PeriodSelectorWidgetState();
}

class _PeriodSelectorWidgetState extends State<PeriodSelectorWidget> {
  String _selectedPeriodType = 'custom';

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(Icons.calendar_today, color: Color(0xFF1A237E)),
                const SizedBox(width: 8),
                Text(
                  'filter_report_period'.tr(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                _buildPeriodChip('tr_local_577022'.tr(), 'today'),
                const SizedBox(width: 8),
                _buildPeriodChip('tr_local_1523c8'.tr(), 'this_month'),
                const SizedBox(width: 8),
                _buildPeriodChip('tr_local_c78d67'.tr(), 'this_quarter'),
                const SizedBox(width: 8),
                _buildPeriodChip('tr_local_0712d1'.tr(), 'this_year'),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildDateButton(
                    label: '_pdf_fragment_0002'.tr(),
                    date: widget.startDate,
                    onTap: () => _selectStartDate(),
                  ),
                ),
                const SizedBox(width: 12),
                const Icon(Icons.arrow_forward, color: Colors.grey),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildDateButton(
                    label: 'to'.tr(),
                    date: widget.endDate,
                    onTap: () => _selectEndDate(),
                  ),
                ),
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

  Widget _buildDateButton({
    required String label,
    required DateTime date,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today, size: 16, color: Colors.grey[600]),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                ),
                Text(
                  _formatDate(date),
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _setPeriod(String period) {
    final now = DateTime.now();
    DateTime startDate;
    DateTime endDate;

    setState(() {
      _selectedPeriodType = period;
    });

    switch (period) {
      case 'today':
        startDate = now;
        endDate = now;
        break;
      case 'this_month':
        startDate = DateTime(now.year, now.month, 1);
        endDate = now;
        break;
      case 'this_quarter':
        final quarter = ((now.month - 1) ~/ 3) + 1;
        final startMonth = (quarter - 1) * 3 + 1;
        startDate = DateTime(now.year, startMonth, 1);
        endDate = now;
        break;
      case 'this_year':
        startDate = DateTime(now.year, 1, 1);
        endDate = now;
        break;
      default:
        return;
    }

    widget.onPeriodChanged(startDate, endDate);
  }

  Future<void> _selectStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.startDate,
      firstDate: DateTime(2020),
      lastDate: widget.endDate,
      locale: const Locale('ar', 'SA'),
    );

    if (picked != null && picked != widget.startDate) {
      widget.onPeriodChanged(picked, widget.endDate);
    }
  }

  Future<void> _selectEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.endDate,
      firstDate: widget.startDate,
      lastDate: DateTime.now(),
      locale: const Locale('ar', 'SA'),
    );

    if (picked != null && picked != widget.endDate) {
      widget.onPeriodChanged(widget.startDate, picked);
    }
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }
}
