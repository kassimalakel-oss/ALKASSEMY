// lib/screens/accounting/period_management_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/period_service.dart';
import '../../services/accounting_service.dart';
import '../../models/fiscal_period_model.dart';
import '../../widgets/custom_app_bar.dart';
import '../../widgets/loading_widget.dart';
import '../../widgets/empty_state_widget.dart';
import '../../utils/theme_helper.dart';

// ============================================================
// 🎯 الشاشة الرئيسية
// ============================================================

class PeriodManagementScreen extends StatefulWidget {
  final String companyId;
  final String? userId;

  const PeriodManagementScreen({
    super.key,
    required this.companyId,
    this.userId,
  });

  @override
  State<PeriodManagementScreen> createState() => _PeriodManagementScreenState();
}

class _PeriodManagementScreenState extends State<PeriodManagementScreen>
    with SingleTickerProviderStateMixin {
  final PeriodService _periodService = PeriodService();
  final AccountingService _accountingService = AccountingService();

  List<FiscalPeriodModel> _periods = [];
  List<FiscalPeriodModel> _filteredPeriods = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _filterType = 'all'; // 'all', 'open', 'closed'
  String? _selectedYear;
  List<int> _availableYears = [];

  // Tab controller
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ============================================================
  // 📥 تحميل البيانات
  // ============================================================

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      _periods = await _periodService.getPeriods(widget.companyId);
      _availableYears =
          await _periodService.getAvailableYears(widget.companyId);
      _applyFilters();

      if (_availableYears.isNotEmpty && _selectedYear == null) {
        _selectedYear = _availableYears.first.toString();
      }
    } catch (e) {
      _showSnackbar('${'error_loading_data'.tr()}: $e', isError: true);
    }

    setState(() => _isLoading = false);
  }

  // ============================================================
  // 🔍 الفلترة والبحث
  // ============================================================

  void _applyFilters() {
    setState(() {
      _filteredPeriods = _periods.where((period) {
        if (_filterType == 'open' && period.isClosed) return false;
        if (_filterType == 'closed' && !period.isClosed) return false;

        if (_selectedYear != null && _selectedYear!.isNotEmpty) {
          final year = int.tryParse(_selectedYear!);
          if (year != null && period.year != year) return false;
        }

        if (_searchQuery.isNotEmpty) {
          final query = _searchQuery.toLowerCase();
          final matchesName = period.periodName.toLowerCase().contains(query);
          final matchesNumber = period.periodNumber.toString().contains(query);
          final matchesYear = period.year.toString().contains(query);
          if (!matchesName && !matchesNumber && !matchesYear) return false;
        }

        return true;
      }).toList();

      _filteredPeriods.sort((a, b) {
        if (a.year != b.year) return b.year.compareTo(a.year);
        return b.periodNumber.compareTo(a.periodNumber);
      });
    });
  }

  // ============================================================
  // 📅 إنشاء فترات السنة
  // ============================================================

  Future<void> _generateYearPeriods() async {
    final year = await _showYearPickerDialog();
    if (year == null) return;

    setState(() => _isLoading = true);

    try {
      final periods = await _periodService.generateYearPeriods(
        companyId: widget.companyId,
        year: year,
      );

      if (periods.isNotEmpty) {
        _showSnackbar(
            '${'periods_created_success'.tr()} ${periods.length} ${'for_year'.tr()} $year');
        await _loadData();
      } else {
        _showSnackbar('no_new_periods'.tr(), isError: false);
      }
    } catch (e) {
      _showSnackbar('${'error_creating_periods'.tr()}: $e', isError: true);
    }

    setState(() => _isLoading = false);
  }

  Future<int?> _showYearPickerDialog() async {
    final currentYear = DateTime.now().year;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('generate_year_periods'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('enter_fiscal_year'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey),
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: currentYear,
                  dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  items: List.generate(10, (index) {
                    final year = currentYear - 5 + index;
                    return DropdownMenuItem(
                      value: year,
                      child: Text(year.toString()),
                    );
                  }),
                  onChanged: (value) {
                    Navigator.pop(context, value);
                  },
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: Text('cancel'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 🔒 إغلاق فترة
  // ============================================================

  Future<void> _closePeriod(FiscalPeriodModel period) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final canClose = await _periodService.canClosePeriod(
      companyId: widget.companyId,
      periodId: period.id!,
    );

    if (!mounted) return;

    if (!canClose['canClose']) {
      _showSnackbar('${'cannot_close_period'.tr()}: ${canClose['reason']}',
          isError: true);
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('confirm_close_period'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('confirm_close_period_message'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color:
                    isDark ? Colors.amber.withValues(alpha: 0.2) : Colors.amber[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    period.periodName,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  Text(
                    '${period.startDate.toLocal()} - ${period.endDate.toLocal()}',
                    style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black54),
                  ),
                  Text(
                    '${'period_number'.tr()}: ${period.periodNumber}',
                    style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black54),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'close_period_warning'.tr(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.orange.shade300 : Colors.red,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'close_period_warning_details'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
                fontSize: 12,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.lock, size: 16),
            label: Text('confirm_close'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isLoading = true);

    try {
      final result = await _accountingService.closeFiscalPeriod(
        periodId: period.id!,
        companyId: widget.companyId,
        closedBy: widget.userId ?? 'system',
        autoCreateNext: true,
      );

      if (result['success']) {
        _showSnackbar('✅ ${result['message']}', isError: false);
        await _loadData();
      } else {
        _showSnackbar('❌ ${result['error']}', isError: true);
      }
    } catch (e) {
      _showSnackbar('${'error_closing_period'.tr()}: $e', isError: true);
    }

    setState(() => _isLoading = false);
  }

  // ============================================================
  // 🔓 إعادة فتح فترة
  // ============================================================

  Future<void> _reopenPeriod(FiscalPeriodModel period) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('confirm_reopen_period'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('confirm_reopen_period_message'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color:
                    isDark ? Colors.green.withValues(alpha: 0.2) : Colors.green[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    period.periodName,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  Text(
                    '${period.startDate.toLocal()} - ${period.endDate.toLocal()}',
                    style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black54),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'reopen_period_warning'.tr(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.orange.shade300 : Colors.orange,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'reopen_period_warning_details'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
                fontSize: 12,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.lock_open, size: 16),
            label: Text('confirm_reopen'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isLoading = true);

    try {
      final result = await _periodService.reopenPeriod(
        period.id!,
        widget.userId ?? 'system',
      );

      if (result) {
        _showSnackbar('period_reopened_success'.tr());
        await _loadData();
      } else {
        _showSnackbar('period_reopen_failed'.tr(), isError: true);
      }
    } catch (e) {
      _showSnackbar('${'error_reopening_period'.tr()}: $e', isError: true);
    }

    setState(() => _isLoading = false);
  }

  // ============================================================
  // 📊 عرض ملخص الفترة
  // ============================================================

  Future<void> _showPeriodSummary(FiscalPeriodModel period) async {
    setState(() => _isLoading = true);

    try {
      final result = await _periodService.getPeriodSummary(
        companyId: widget.companyId,
        periodId: period.id!,
      );

      setState(() => _isLoading = false);

      if (result['success']) {
        _showSummaryDialog(period, result['summary']);
      } else {
        _showSnackbar('❌ ${result['error']}', isError: true);
      }
    } catch (e) {
      setState(() => _isLoading = false);
      _showSnackbar('${'error_getting_summary'.tr()}: $e', isError: true);
    }
  }

  void _showSummaryDialog(FiscalPeriodModel period, dynamic summary) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('${'period_summary'.tr()} ${period.periodName}',
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSummaryRow('period_label'.tr(), period.periodName, isDark),
              _buildSummaryRow('date_range'.tr(), period.dateRangeText, isDark),
              _buildSummaryRow(
                'status'.tr(),
                period.isClosed ? 'closed'.tr() : 'open'.tr(),
                isDark,
              ),
              const Divider(),
              _buildSummaryRow(
                'total_revenue'.tr(),
                summary?['totalRevenue']?.toStringAsFixed(2) ?? '0.00',
                isDark,
              ),
              _buildSummaryRow(
                'total_expenses'.tr(),
                summary?['totalExpenses']?.toStringAsFixed(2) ?? '0.00',
                isDark,
              ),
              _buildSummaryRow(
                'net_profit_loss'.tr(),
                summary?['netIncome']?.toStringAsFixed(2) ?? '0.00',
                isDark,
                isHighlight: true,
              ),
              const Divider(),
              _buildSummaryRow(
                'entries_count'.tr(),
                summary?['entriesCount']?.toString() ?? '0',
                isDark,
              ),
              _buildSummaryRow(
                'invoices_count'.tr(),
                summary?['invoicesCount']?.toString() ?? '0',
                isDark,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('close'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, bool isDark,
      {bool isHighlight = false}) {
    final isNegative = value.startsWith('-');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: isHighlight ? FontWeight.bold : FontWeight.normal,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: isHighlight ? FontWeight.bold : FontWeight.normal,
              color: isHighlight
                  ? (isNegative ? Colors.red : Colors.green)
                  : (isDark ? Colors.white : Colors.black87),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 🎨 بناء الواجهة
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: isDark ? ThemeHelper.darkBackground : Colors.grey[50],
      appBar: CustomAppBar(
        title: 'period_management'.tr(),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
            tooltip: 'refresh'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: _generateYearPeriods,
            tooltip: 'generate_periods'.tr(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          tabs: [
            Tab(
                text: 'periods_tab'.tr(),
                icon: const Icon(Icons.calendar_month)),
            Tab(text: 'statistics_tab'.tr(), icon: const Icon(Icons.bar_chart)),
          ],
        ),
      ),
      body: _isLoading
          ? LoadingWidget(message: 'loading_data'.tr())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildPeriodsTab(),
                _buildStatisticsTab(),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _generateYearPeriods,
        icon: const Icon(Icons.add),
        label: Text('generate_periods'.tr()),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
    );
  }

  // ============================================================
  // 📅 تبويب الفترات
  // ============================================================

  Widget _buildPeriodsTab() {
    

    return Column(
      children: [
        _buildFilterBar(),
        Expanded(
          child: _filteredPeriods.isEmpty
              ? EmptyStateWidget(
                  icon: Icons.calendar_month,
                  title: 'no_periods'.tr(),
                  description: 'no_periods_description'.tr(),
                  buttonText: 'generate_periods'.tr(),
                  onPressed: _generateYearPeriods,
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(8),
                  itemCount: _filteredPeriods.length,
                  itemBuilder: (context, index) {
                    final period = _filteredPeriods[index];
                    return _buildPeriodCard(period);
                  },
                ),
        ),
      ],
    );
  }

  // ============================================================
  // 🔍 شريط الفلترة والبحث
  // ============================================================

  Widget _buildFilterBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.grey[50],
        border: Border(
          bottom:
              BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[200]!),
        ),
      ),
      child: Column(
        children: [
          TextField(
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              hintText: 'search_periods'.tr(),
              hintStyle: TextStyle(
                color: isDark ? Colors.grey[500] : Colors.grey[400],
              ),
              prefixIcon: Icon(Icons.search,
                  color: isDark ? Colors.grey[400] : Colors.grey[600]),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
              filled: true,
              fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            onChanged: (value) {
              setState(() {
                _searchQuery = value;
                _applyFilters();
              });
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _filterType,
                  dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  items: [
                    DropdownMenuItem(
                        value: 'all', child: Text('all_periods'.tr())),
                    DropdownMenuItem(
                        value: 'open', child: Text('open_periods'.tr())),
                    DropdownMenuItem(
                        value: 'closed', child: Text('closed_periods'.tr())),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _filterType = value!;
                      _applyFilters();
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedYear,
                  dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text('all_years'.tr()),
                    ),
                    ..._availableYears.map((year) {
                      return DropdownMenuItem(
                        value: year.toString(),
                        child: Text('$year'),
                      );
                    }),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedYear = value!;
                      _applyFilters();
                    });
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 🃏 بطاقة الفترة
  // ============================================================

  Widget _buildPeriodCard(FiscalPeriodModel period) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isClosed = period.isClosed;
    final isCurrent = period.containsDate(DateTime.now());

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      elevation: isCurrent ? 4 : 1,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isCurrent
            ? BorderSide(color: ThemeHelper.primaryColor, width: 2)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showPeriodSummary(period),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: isClosed
                                ? (isDark ? Colors.grey[700] : Colors.grey[200])
                                : (isDark
                                    ? Colors.blue.withValues(alpha: 0.2)
                                    : Colors.blue[100]),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isClosed ? Icons.lock : Icons.calendar_month,
                            color: isClosed ? Colors.grey : Colors.blue,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                period.periodName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              Text(
                                '#${period.periodNumber} - ${period.periodType ?? 'monthly_period'.tr()}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: isClosed
                          ? (isDark
                              ? Colors.red.withValues(alpha: 0.2)
                              : Colors.red[100])
                          : (isDark
                              ? Colors.green.withValues(alpha: 0.2)
                              : Colors.green[100]),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      isClosed ? 'closed'.tr() : 'open'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isClosed ? Colors.red : Colors.green,
                      ),
                    ),
                  ),
                  if (isCurrent) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.blue.withValues(alpha: 0.2)
                            : Colors.blue[100],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'current_period'.tr(),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.date_range,
                      size: 16,
                      color: isDark ? Colors.grey[400] : Colors.grey[600]),
                  const SizedBox(width: 4),
                  Text(
                    period.dateRangeText,
                    style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Icon(Icons.timer,
                      size: 16,
                      color: isDark ? Colors.grey[400] : Colors.grey[600]),
                  const SizedBox(width: 4),
                  Text(
                    '${period.daysCount} ${'days'.tr()}',
                    style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () => _showPeriodSummary(period),
                    icon: Icon(Icons.info_outline,
                        size: 16,
                        color: isDark ? Colors.grey[400] : Colors.grey[600]),
                    label: Text('details'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        )),
                  ),
                  if (!isClosed)
                    ElevatedButton.icon(
                      onPressed: () => _closePeriod(period),
                      icon: const Icon(Icons.lock, size: 16),
                      label: Text('close'.tr()),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                      ),
                    ),
                  if (isClosed)
                    TextButton.icon(
                      onPressed: () => _reopenPeriod(period),
                      icon: Icon(Icons.lock_open,
                          size: 16,
                          color:
                              isDark ? Colors.orange.shade300 : Colors.orange),
                      label: Text('reopen'.tr(),
                          style: TextStyle(
                            color:
                                isDark ? Colors.orange.shade300 : Colors.orange,
                          )),
                    ),
                ],
              ),
              if (!isClosed)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'progress'.tr(),
                            style: TextStyle(
                              fontSize: 12,
                              color:
                                  isDark ? Colors.grey[400] : Colors.grey[600],
                            ),
                          ),
                          Text(
                            '${((DateTime.now().difference(period.startDate).inDays / period.daysCount) * 100).toStringAsFixed(0)}%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: (DateTime.now()
                                    .difference(period.startDate)
                                    .inDays /
                                period.daysCount)
                            .clamp(0.0, 1.0),
                        backgroundColor:
                            isDark ? Colors.grey[700] : Colors.grey[200],
                        color: Colors.blue,
                        minHeight: 4,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 📊 تبويب الإحصائيات
  // ============================================================

  Widget _buildStatisticsTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return FutureBuilder<Map<String, dynamic>>(
      future: _periodService.getPeriodStatistics(widget.companyId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return LoadingWidget(message: 'loading_statistics'.tr());
        }

        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline,
                    size: 64,
                    color: isDark ? Colors.grey[400] : Colors.red[300]),
                const SizedBox(height: 16),
                Text('error_loading_statistics'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    )),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _loadData,
                  child: Text('retry'.tr()),
                ),
              ],
            ),
          );
        }

        final stats = snapshot.data ?? {};
        final totalPeriods = stats['totalPeriods'] ?? 0;
        final openPeriods = stats['openPeriods'] ?? 0;
        final closedPeriods = stats['closedPeriods'] ?? 0;
        final monthlyPeriods = stats['monthlyPeriods'] ?? 0;
        final quarterlyPeriods = stats['quarterlyPeriods'] ?? 0;
        final yearlyPeriods = stats['yearlyPeriods'] ?? 0;
        final availableYears = stats['availableYears'] ?? [];
        final currentPeriod = stats['currentPeriod'] as FiscalPeriodModel?;
        final firstPeriod = stats['firstPeriod'] as FiscalPeriodModel?;
        final lastPeriod = stats['lastPeriod'] as FiscalPeriodModel?;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      title: 'total_periods'.tr(),
                      value: totalPeriods.toString(),
                      icon: Icons.calendar_month,
                      color: Colors.blue,
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStatCard(
                      title: 'open_periods'.tr(),
                      value: openPeriods.toString(),
                      icon: Icons.lock_open,
                      color: Colors.green,
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStatCard(
                      title: 'closed_periods'.tr(),
                      value: closedPeriods.toString(),
                      icon: Icons.lock,
                      color: Colors.red,
                      isDark: isDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      title: 'monthly_periods'.tr(),
                      value: monthlyPeriods.toString(),
                      icon: Icons.view_day,
                      color: Colors.purple,
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStatCard(
                      title: 'quarterly_periods'.tr(),
                      value: quarterlyPeriods.toString(),
                      icon: Icons.view_quilt,
                      color: Colors.orange,
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStatCard(
                      title: 'yearly_periods'.tr(),
                      value: yearlyPeriods.toString(),
                      icon: Icons.calendar_today,
                      color: Colors.teal,
                      isDark: isDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (currentPeriod != null)
                Card(
                  color: isDark ? ThemeHelper.darkCard : Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'current_period'.tr(),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                currentPeriod.periodName,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.green.withValues(alpha: 0.2)
                                    : Colors.green[100],
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'open'.tr(),
                                style: const TextStyle(
                                  color: Colors.green,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${currentPeriod.startDate.toLocal()} - ${currentPeriod.endDate.toLocal()}',
                          style: TextStyle(
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              if (availableYears.isNotEmpty)
                Card(
                  color: isDark ? ThemeHelper.darkCard : Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'available_years'.tr(),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: availableYears.map<Widget>((year) {
                            return Chip(
                              label: Text(year.toString(),
                                  style: TextStyle(
                                    color:
                                        isDark ? Colors.white : Colors.black87,
                                  )),
                              backgroundColor:
                                  isDark ? Colors.grey[700] : Colors.grey[200],
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              if (firstPeriod != null || lastPeriod != null)
                Card(
                  color: isDark ? ThemeHelper.darkCard : Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        if (firstPeriod != null)
                          Row(
                            children: [
                              Icon(Icons.arrow_back,
                                  size: 16,
                                  color:
                                      isDark ? Colors.grey[400] : Colors.grey),
                              const SizedBox(width: 8),
                              Text(
                                'oldest_period'.tr(),
                                style: TextStyle(
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${firstPeriod.periodName} (${firstPeriod.dateRangeText})',
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 8),
                        if (lastPeriod != null)
                          Row(
                            children: [
                              Icon(Icons.arrow_forward,
                                  size: 16,
                                  color:
                                      isDark ? Colors.grey[400] : Colors.grey),
                              const SizedBox(width: 8),
                              Text(
                                'newest_period'.tr(),
                                style: TextStyle(
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${lastPeriod.periodName} (${lastPeriod.dateRangeText})',
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required bool isDark,
  }) {
    return Card(
      elevation: 2,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 🍞 Snackbar
  // ============================================================

  void _showSnackbar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }
}
