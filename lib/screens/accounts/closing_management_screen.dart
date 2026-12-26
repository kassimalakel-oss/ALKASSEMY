// lib/screens/accounts/closing_management_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/closing_engine_service.dart';
import '../../services/period_service.dart';
import '../../models/fiscal_period_model.dart';
import '../../widgets/custom_app_bar.dart';
import '../../widgets/loading_widget.dart';
import '../../utils/theme_helper.dart';

class ClosingManagementScreen extends StatefulWidget {
  final String companyId;
  final String? userId;

  const ClosingManagementScreen({
    super.key,
    required this.companyId,
    this.userId,
  });

  @override
  State<ClosingManagementScreen> createState() =>
      _ClosingManagementScreenState();
}

class _ClosingManagementScreenState extends State<ClosingManagementScreen> {
  final PeriodService _periodService = PeriodService();
  final ClosingEngineService _closingService = ClosingEngineService();

  List<FiscalPeriodModel> _periods = [];
  bool _isLoading = true;
  bool _isClosing = false;
  String? _selectedPeriodId;

  @override
  void initState() {
    super.initState();
    _loadPeriods();
  }

  // ============================================================
  // 📥 تحميل الفترات
  // ============================================================

  Future<void> _loadPeriods() async {
    setState(() => _isLoading = true);
    try {
      final periods = await _periodService.getOpenPeriods(widget.companyId);
      setState(() {
        _periods = periods;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      _showSnackbar('${'error_loading_periods'.tr()}: $e', isError: true);
    }
  }

  // ============================================================
  // 🔒 تنفيذ الإقفال
  // ============================================================

  Future<void> _executeClosing() async {
    if (_selectedPeriodId == null) {
      _showSnackbar('please_select_period_to_close'.tr(), isError: true);
      return;
    }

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
                    'closing_operations'.tr(),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('1. ${'close_revenue_accounts'.tr()}'),
                  Text('2. ${'close_expense_accounts'.tr()}'),
                  Text('3. ${'calculate_net_profit_loss'.tr()}'),
                  Text('4. ${'transfer_retained_earnings'.tr()}'),
                  const SizedBox(height: 8),
                  Text(
                    'cannot_undo_warning'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.orange.shade300 : Colors.red,
                    ),
                  ),
                ],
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
            icon: const Icon(Icons.lock),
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

    setState(() => _isClosing = true);

    try {
      final result = await _closingService.executeFullClosing(
        companyId: widget.companyId,
        periodId: _selectedPeriodId!,
        executedBy: widget.userId ?? 'system',
        dryRun: false,
      );

      setState(() => _isClosing = false);

      if (result.success) {
        _showSnackbar(
          '✅ ${result.message}\n${'net_profit'.tr()}: ${result.netIncome?.toStringAsFixed(2) ?? 0}',
          isError: false,
        );
        _loadPeriods();
      } else {
        _showSnackbar('❌ ${result.errorMessage}', isError: true);
      }
    } catch (e) {
      setState(() => _isClosing = false);
      _showSnackbar('${'error_executing_closing'.tr()}: $e', isError: true);
    }
  }

  // ============================================================
  // 📊 محاكاة الإقفال
  // ============================================================

  Future<void> _previewClosing() async {
    if (_selectedPeriodId == null) {
      _showSnackbar('please_select_period_for_preview'.tr(), isError: true);
      return;
    }

    setState(() => _isClosing = true);

    try {
      final result = await _closingService.executeFullClosing(
        companyId: widget.companyId,
        periodId: _selectedPeriodId!,
        executedBy: 'system',
        dryRun: true,
      );

      setState(() => _isClosing = false);

      if (result.success) {
        _showPreviewDialog(result);
      } else {
        _showSnackbar('❌ ${result.errorMessage}', isError: true);
      }
    } catch (e) {
      setState(() => _isClosing = false);
      _showSnackbar('${'error_preview_closing'.tr()}: $e', isError: true);
    }
  }

  void _showPreviewDialog(ClosingResult result) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final netIncome = result.netIncome ?? 0;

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
              Text(
                '${'net_profit'.tr()}: ${netIncome.toStringAsFixed(2)}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: netIncome >= 0 ? Colors.green : Colors.red,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'closing_operations'.tr(),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              ...?result.operations?.map((op) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle,
                            color:
                                isDark ? Colors.green.shade300 : Colors.green,
                            size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(op.description,
                              style: TextStyle(
                                color: isDark ? Colors.white70 : Colors.black54,
                              )),
                        ),
                      ],
                    ),
                  )),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color:
                      isDark ? Colors.green.withValues(alpha: 0.2) : Colors.green[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green),
                ),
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

  // ============================================================
  // 🍞 Snackbar
  // ============================================================

  void _showSnackbar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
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
        title: 'closing_management'.tr(),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadPeriods,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? LoadingWidget(message: 'loading_data'.tr())
          : Column(
              children: [
                // ✅ اختيار الفترة
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Card(
                    elevation: 4,
                    color: isDark ? ThemeHelper.darkCard : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'select_period_for_closing'.tr(),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            decoration: InputDecoration(
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              hintText: 'select_period_hint'.tr(),
                              hintStyle: TextStyle(
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[600],
                              ),
                              prefixIcon: const Icon(Icons.calendar_month),
                              filled: true,
                              fillColor: isDark
                                  ? const Color(0xFF2C2C2C)
                                  : Colors.grey[50],
                              labelStyle: TextStyle(
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[600],
                              ),
                            ),
                            dropdownColor:
                                isDark ? ThemeHelper.darkCard : Colors.white,
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                            initialValue: _selectedPeriodId,
                            items: _periods.map((p) {
                              return DropdownMenuItem<String>(
                                value: p.id,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.periodName,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                    Text(
                                      p.dateRangeText,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? Colors.grey[400]
                                            : Colors.grey[600],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                            onChanged: (value) =>
                                setState(() => _selectedPeriodId = value),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed:
                                      _isClosing ? null : _previewClosing,
                                  icon: const Icon(Icons.visibility),
                                  label: Text('preview_closing'.tr()),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    foregroundColor:
                                        isDark ? Colors.white70 : null,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed:
                                      _isClosing ? null : _executeClosing,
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
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // 📊 قائمة الفترات
                Expanded(
                  child: _periods.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.check_circle,
                                size: 64,
                                color: isDark
                                    ? Colors.grey[600]
                                    : Colors.grey[400],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'no_open_periods'.tr(),
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'no_open_periods_message'.tr(),
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.grey[500]
                                      : Colors.grey[500],
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _periods.length,
                          itemBuilder: (context, index) {
                            final period = _periods[index];
                            final isSelected = _selectedPeriodId == period.id;
                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              color:
                                  isDark ? ThemeHelper.darkCard : Colors.white,
                              elevation: isSelected ? 4 : 1,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: isSelected
                                    ? BorderSide(
                                        color: primaryColor,
                                        width: 2,
                                      )
                                    : BorderSide.none,
                              ),
                              child: ListTile(
                                leading: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: period.isClosed
                                        ? (isDark
                                            ? Colors.grey[700]
                                            : Colors.grey[200])
                                        : (isDark
                                            ? Colors.green.withValues(alpha: 0.2)
                                            : Colors.green[100]),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    period.isClosed
                                        ? Icons.lock
                                        : Icons.lock_open,
                                    color: period.isClosed
                                        ? Colors.grey
                                        : Colors.green,
                                    size: 20,
                                  ),
                                ),
                                title: Text(
                                  period.periodName,
                                  style: TextStyle(
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color:
                                        isDark ? Colors.white : Colors.black87,
                                  ),
                                ),
                                subtitle: Text(
                                  period.dateRangeText,
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey[600],
                                    fontSize: 12,
                                  ),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Chip(
                                      label: Text(
                                        period.isClosed
                                            ? 'closed'.tr()
                                            : 'open'.tr(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                        ),
                                      ),
                                      backgroundColor: period.isClosed
                                          ? Colors.grey
                                          : Colors.green,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                  ],
                                ),
                                onTap: () => setState(
                                    () => _selectedPeriodId = period.id),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
