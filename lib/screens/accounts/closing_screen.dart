// lib/screens/accounts/closing_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/accounting_service.dart';
import '../../services/period_service.dart';
import '../../models/fiscal_period_model.dart';
import '../../widgets/custom_app_bar.dart';
import '../../widgets/loading_widget.dart';
import '../../widgets/empty_state_widget.dart';
import '../../utils/theme_helper.dart';

// ============================================================
// 🎯 الشاشة الرئيسية
// ============================================================

class ClosingScreen extends StatefulWidget {
  final String companyId;
  final String? userId;

  const ClosingScreen({
    super.key,
    required this.companyId,
    this.userId,
  });

  @override
  State<ClosingScreen> createState() => _ClosingScreenState();
}

class _ClosingScreenState extends State<ClosingScreen>
    with SingleTickerProviderStateMixin {
  final AccountingService _accountingService = AccountingService();
  final PeriodService _periodService = PeriodService();

  List<FiscalPeriodModel> _openPeriods = [];
  List<FiscalPeriodModel> _closedPeriods = [];
  FiscalPeriodModel? _selectedPeriod;
  bool _isLoading = true;
  bool _isClosing = false;
  // نتائج الإقفال
  Map<String, dynamic>? _closingResult;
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
      _openPeriods = await _periodService.getOpenPeriods(widget.companyId);
      _closedPeriods = await _periodService.getClosedPeriods(widget.companyId);

      if (_openPeriods.isNotEmpty && _selectedPeriod == null) {
        _selectedPeriod = _openPeriods.first;
      }
    } catch (e) {
      _showSnackbar('${'error_loading_data'.tr()}: $e', isError: true);
    }

    setState(() => _isLoading = false);
  }

  // ============================================================
  // 🔒 تنفيذ الإقفال
  // ============================================================

  Future<void> _executeClosing({bool dryRun = false}) async {
    if (_selectedPeriod == null) {
      _showSnackbar('please_select_period_to_close'.tr(), isError: true);
      return;
    }

    setState(() {
      _isClosing = true;      _closingResult = null;    });

    try {
      final result = await _accountingService.closeFiscalPeriod(
        periodId: _selectedPeriod!.id!,
        companyId: widget.companyId,
        closedBy: widget.userId ?? 'system',
        autoCreateNext: true,
      );

      setState(() {
        _closingResult = result;
        _isClosing = false;
      });

      if (result['success']) {
        _showSnackbar('✅ ${result['message']}', isError: false);
        await _loadData();
      } else {
        _showSnackbar('❌ ${result['error']}', isError: true);
      }
    } catch (e) {
      setState(() => _isClosing = false);
      _showSnackbar('${'error_executing_closing'.tr()}: $e', isError: true);
    }
  }

  // ============================================================
  // 📊 محاكاة الإقفال (Preview)
  // ============================================================

  Future<void> _previewClosing() async {
    if (_selectedPeriod == null) {
      _showSnackbar('please_select_period_for_preview'.tr(), isError: true);
      return;
    }

    setState(() {
      _isLoading = true;    });

    try {
      final summary = await _periodService.getPeriodSummary(
        companyId: widget.companyId,
        periodId: _selectedPeriod!.id!,
      );

      setState(() {
        _closingResult = {
          'success': true,
          'preview': true,
          'period': _selectedPeriod,
          'summary': summary['summary'],
          'netIncome': summary['summary']?['netIncome'] ?? 0,
        };
        _isLoading = false;      });

      _showPreviewDialog();
    } catch (e) {
      setState(() => _isLoading = false);
      _showSnackbar('${'error_preview_closing'.tr()}: $e', isError: true);
    }
  }

  void _showPreviewDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final summary = _closingResult?['summary'] ?? {};
    final netIncome = (summary['netIncome'] ?? 0).toDouble();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('closing_preview'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color:
                      isDark ? Colors.blue.withValues(alpha: 0.2) : Colors.blue[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'fiscal_period'.tr(),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    Text(
                      _selectedPeriod?.periodName ?? '',
                      style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                    Text(
                      '${_selectedPeriod?.startDate.toLocal()} - ${_selectedPeriod?.endDate.toLocal()}',
                      style: TextStyle(
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'closing_preview_summary'.tr(),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              _buildSummaryRow(
                  'total_revenue'.tr(),
                  summary['totalRevenue']?.toStringAsFixed(2) ?? '0.00',
                  isDark),
              _buildSummaryRow(
                  'total_expenses'.tr(),
                  summary['totalExpenses']?.toStringAsFixed(2) ?? '0.00',
                  isDark),
              const Divider(),
              _buildSummaryRow(
                'net_profit_loss'.tr(),
                netIncome.toStringAsFixed(2),
                isDark,
                isHighlight: true,
                isNegative: netIncome < 0,
              ),
              const Divider(),
              _buildSummaryRow('entries_count'.tr(),
                  summary['entriesCount']?.toString() ?? '0', isDark),
              _buildSummaryRow('invoices_count'.tr(),
                  summary['invoicesCount']?.toString() ?? '0', isDark),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color:
                      isDark ? Colors.green.withValues(alpha: 0.2) : Colors.green[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info,
                        color: isDark ? Colors.green.shade300 : Colors.green),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'preview_only_message'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.green.shade300 : Colors.green,
                        ),
                      ),
                    ),
                  ],
                ),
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
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _showClosingConfirmation();
            },
            icon: const Icon(Icons.lock, size: 16),
            label: Text('execute_closing'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, bool isDark,
      {bool isHighlight = false, bool isNegative = false}) {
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
  // ⚠️ تأكيد الإقفال
  // ============================================================

  Future<void> _showClosingConfirmation() async {
    if (_selectedPeriod == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('confirm_financial_closing'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('confirm_closing_period'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
            const SizedBox(height: 16),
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
                    '📅 ${_selectedPeriod!.periodName}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  Text(
                    '${_selectedPeriod!.startDate.toLocal()} - ${_selectedPeriod!.endDate.toLocal()}',
                    style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'closing_operations_title'.tr(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            _buildClosingOperationItem('close_revenue_accounts'.tr(), isDark),
            _buildClosingOperationItem('close_expense_accounts'.tr(), isDark),
            _buildClosingOperationItem(
                'calculate_net_profit_loss'.tr(), isDark),
            _buildClosingOperationItem(
                'transfer_retained_earnings'.tr(), isDark),
            const SizedBox(height: 16),
            Text(
              'cannot_undo_warning'.tr(),
              style: TextStyle(
                color: isDark ? Colors.orange.shade300 : Colors.red,
                fontWeight: FontWeight.bold,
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

    if (confirm == true) {
      await _executeClosing(dryRun: false);
    }
  }

  Widget _buildClosingOperationItem(String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          const Icon(Icons.check, color: Colors.green, size: 16),
          const SizedBox(width: 8),
          Text(
            text,
            style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black54,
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

    return Scaffold(
      backgroundColor: isDark ? ThemeHelper.darkBackground : Colors.grey[50],
      appBar: CustomAppBar(
        title: 'closing_periods'.tr(),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
            tooltip: 'refresh'.tr(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          tabs: [
            Tab(
                text: 'open_periods_tab'.tr(),
                icon: const Icon(Icons.lock_open)),
            Tab(text: 'closed_periods_tab'.tr(), icon: const Icon(Icons.lock)),
          ],
        ),
      ),
      body: _isLoading
          ? LoadingWidget(message: 'loading_data'.tr())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildOpenPeriodsTab(),
                _buildClosedPeriodsTab(),
              ],
            ),
    );
  }

  // ============================================================
  // 📋 تبويب الفترات المفتوحة
  // ============================================================

  Widget _buildOpenPeriodsTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_openPeriods.isEmpty) {
      return EmptyStateWidget(
        icon: Icons.check_circle,
        title: 'no_open_periods'.tr(),
        description: 'no_open_periods_message'.tr(),
      );
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? ThemeHelper.darkCard : Colors.blue[50],
            border: Border(
              bottom: BorderSide(
                color: isDark ? Colors.grey[700]! : Colors.grey[200]!,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'select_period_for_closing'.tr(),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<FiscalPeriodModel>(
                initialValue: _selectedPeriod,
                dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                ),
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                ),
                items: _openPeriods.map((period) {
                  return DropdownMenuItem(
                    value: period,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          period.periodName,
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        Text(
                          period.dateRangeText,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (value) {
                  setState(() {
                    _selectedPeriod = value;
                    _closingResult = null;
                  });
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isClosing ? null : _previewClosing,
                      icon: const Icon(Icons.visibility),
                      label: Text('preview_closing'.tr()),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        foregroundColor: isDark ? Colors.white70 : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isClosing ? null : _showClosingConfirmation,
                      icon: _isClosing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.lock),
                      label: _isClosing
                          ? Text('closing_in_progress'.tr())
                          : Text('execute_closing'.tr()),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: _openPeriods.length,
            itemBuilder: (context, index) {
              final period = _openPeriods[index];
              final isSelected = _selectedPeriod?.id == period.id;
              return _buildPeriodCard(period, isSelected, isOpen: true);
            },
          ),
        ),
      ],
    );
  }

  // ============================================================
  // 📋 تبويب الفترات المغلقة
  // ============================================================

  Widget _buildClosedPeriodsTab() {
    if (_closedPeriods.isEmpty) {
      return EmptyStateWidget(
        icon: Icons.lock_open,
        title: 'no_closed_periods'.tr(),
        description: 'no_closed_periods_message'.tr(),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: _closedPeriods.length,
      itemBuilder: (context, index) {
        final period = _closedPeriods[index];
        return _buildPeriodCard(period, false, isOpen: false);
      },
    );
  }

  // ============================================================
  // 🃏 بطاقة الفترة
  // ============================================================

  Widget _buildPeriodCard(
    FiscalPeriodModel period,
    bool isSelected, {
    required bool isOpen,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      elevation: isSelected ? 4 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isSelected
            ? BorderSide(color: ThemeHelper.primaryColor, width: 2)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: isOpen
            ? () {
                setState(() {
                  _selectedPeriod = period;
                  _closingResult = null;
                });
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isOpen
                          ? (isDark
                              ? Colors.green.withValues(alpha: 0.2)
                              : Colors.green[100])
                          : (isDark ? Colors.grey[700] : Colors.grey[200]),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isOpen ? Icons.lock_open : Icons.lock,
                      color: isOpen ? Colors.green : Colors.grey,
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
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: isOpen
                          ? (isDark
                              ? Colors.green.withValues(alpha: 0.2)
                              : Colors.green[100])
                          : (isDark ? Colors.grey[700] : Colors.grey[200]),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      isOpen ? 'open'.tr() : 'closed'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isOpen ? Colors.green : Colors.grey,
                      ),
                    ),
                  ),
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
              if (!isOpen) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey[700] : Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.info,
                          size: 14,
                          color: isDark ? Colors.grey[400] : Colors.grey),
                      const SizedBox(width: 4),
                      Text(
                        'closed_at'.tr(args: [
                          period.closedAt?.toLocal().toString() ??
                              'unknown'.tr()
                        ]),
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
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
