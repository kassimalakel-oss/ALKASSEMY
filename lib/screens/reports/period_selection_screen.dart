// lib/screens/reports/period_selection_screen.dart
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
import '../../config/supabase_config.dart';
import '../../models/fiscal_period_model.dart';
import '../../services/period_service.dart';
import '../accounts/period_management_screen.dart';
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
  String? _companyId;
  List<FiscalPeriodModel> _fiscalPeriods = [];
  FiscalPeriodModel? _selectedFiscalPeriod;
  bool _loadingFiscalPeriods = true;

  @override
  void initState() {
    super.initState();
    _startDate = widget.initialStartDate;
    _endDate = widget.initialEndDate;
    _loadFiscalPeriods();
  }

  Future<void> _loadFiscalPeriods() async {
    try {
      final client = SupabaseConfig.client;
      final userId = client.auth.currentUser?.id;
      if (userId == null) return;
      final profile = await client
          .from('user_profiles')
          .select('company_id')
          .eq('id', userId)
          .maybeSingle();
      final companyId = profile?['company_id']?.toString();
      if (companyId == null || companyId.isEmpty) return;
      final periods = await PeriodService().getPeriods(companyId);
      if (!mounted) return;
      setState(() {
        _companyId = companyId;
        _fiscalPeriods = periods
          ..sort((a, b) => b.startDate.compareTo(a.startDate));
        for (final period in _fiscalPeriods) {
          if (!widget.initialStartDate.isBefore(period.startDate) &&
              !widget.initialEndDate.isAfter(period.endDate)) {
            _selectedFiscalPeriod = period;
            break;
          }
        }
        _loadingFiscalPeriods = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingFiscalPeriods = false);
    }
  }

  Future<void> _openPeriodManagement() async {
    final userId = SupabaseConfig.client.auth.currentUser?.id;
    final companyId = _companyId;
    if (userId == null || companyId == null || companyId.isEmpty) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PeriodManagementScreen(
          companyId: companyId,
          userId: userId,
        ),
      ),
    );
    await _loadFiscalPeriods();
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
        _selectedFiscalPeriod = null;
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
        _selectedFiscalPeriod = null;
        _endDate = picked;
      });
    }
  }

  void _setPeriod(String period) {
    final now = DateTime.now();
    setState(() {
      _selectedFiscalPeriod = null;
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
            _buildFiscalPeriodSelector(),
            const SizedBox(height: 24),
            _buildQuickPeriods(),
            const SizedBox(height: 24),
            _buildCustomPeriodSelector(),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                if (_selectedFiscalPeriod == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('اختر فترة مالية مسجلة قبل فتح التقرير.'),
                    ),
                  );
                  return;
                }
                Navigator.pop(context, {
                  'startDate': _selectedFiscalPeriod!.startDate,
                  'endDate': _selectedFiscalPeriod!.endDate,
                  'periodId': _selectedFiscalPeriod!.id,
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

  Widget _buildFiscalPeriodSelector() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('period_management'.tr(),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (_loadingFiscalPeriods)
              const LinearProgressIndicator()
            else if (_fiscalPeriods.isEmpty)
              Text('periods_tab'.tr()),
            if (_fiscalPeriods.isNotEmpty)
              DropdownButtonFormField<FiscalPeriodModel>(
                value: _selectedFiscalPeriod,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'filter_choose_period'.tr(),
                  border: const OutlineInputBorder(),
                ),
                items: _fiscalPeriods.map((period) {
                  return DropdownMenuItem<FiscalPeriodModel>(
                    value: period,
                    child: Text(
                      '${period.periodName} — ${period.dateRangeText}'
                      '${period.isClosed ? ' (مغلقة)' : ''}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (period) {
                  if (period == null) return;
                  setState(() {
                    _selectedFiscalPeriod = period;
                    _startDate = period.startDate;
                    _endDate = period.endDate;
                    _selectedPeriodType = 'custom';
                  });
                },
              ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: _openPeriodManagement,
                icon: const Icon(Icons.calendar_month),
                label: Text('period_management'.tr()),
              ),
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
