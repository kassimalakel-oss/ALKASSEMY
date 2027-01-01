// lib/screens/dashboard/widgets/recent_activities_list.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/filter_provider.dart';
import '../../../services/auth_service.dart';
import '../../../services/accounting_service.dart';
import '../../../models/journal_entry_model.dart';
import '../../../utils/theme_helper.dart';
import 'package:alqasemysoft/screens/journal/journal_entry_details_screen.dart';
import 'package:alqasemysoft/screens/dashboard/workspace_navigation_scope.dart';

class RecentActivitiesList extends StatefulWidget {
  final String? periodId;
  final String? cashBoxId;
  final String? branchId;
  final String? costCenterId;
  final int limit;

  const RecentActivitiesList({
    super.key,
    this.periodId,
    this.cashBoxId,
    this.branchId,
    this.costCenterId,
    this.limit = 10,
  });

  @override
  State<RecentActivitiesList> createState() => _RecentActivitiesListState();
}

class _RecentActivitiesListState extends State<RecentActivitiesList> {
  List<CompleteJournalEntry> _entries = [];
  bool _isLoading = true;
  String? _error;
  int _retryCount = 0;
  String? _companyId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadEntries();
    });
    _startAutoRefresh();
  }

  @override
  void didUpdateWidget(RecentActivitiesList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.periodId != widget.periodId ||
        oldWidget.cashBoxId != widget.cashBoxId ||
        oldWidget.branchId != widget.branchId ||
        oldWidget.costCenterId != widget.costCenterId ||
        oldWidget.limit != widget.limit) {
      _loadEntries();
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadEntries() async {
    if (!mounted) return;

    debugPrint('🔄 RecentActivitiesList: بدء تحميل البيانات...');

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final accounting = Provider.of<AccountingService>(context, listen: false);
      final filterProvider =
          Provider.of<FilterProvider>(context, listen: false);

      final companyId = await authService.getCurrentCompanyId();
      _companyId = companyId;

      debugPrint('  companyId (from AuthService): $companyId');

      if (companyId == null || companyId.isEmpty) {
        debugPrint('  ❌ companyId فارغ - لم يتم تسجيل الدخول أو اختيار شركة');
        if (mounted) {
          setState(() {
            _error = 'company_not_selected'.tr();
            _isLoading = false;
          });
        }
        return;
      }

      final periodId = widget.periodId ?? filterProvider.selectedPeriod?.id;
      final cashBoxId = widget.cashBoxId ?? filterProvider.selectedCashBox?.id;
      final branchId = widget.branchId ?? filterProvider.selectedBranch?.id;
      final costCenterId =
          widget.costCenterId ?? filterProvider.selectedCostCenter?.id;

      debugPrint(
          '📊 Filters: period=$periodId, cashBox=$cashBoxId, branch=$branchId, costCenter=$costCenterId');

      List<JournalEntryModel> entries = await accounting.getJournalEntries(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        limit: widget.limit,
      );

      // Keep the selected period/cashbox/branch/cost-center scope intact.
      final completeEntries = <CompleteJournalEntry>[];
      for (var entry in entries) {
        if (entry.id != null) {
          final details = await accounting.getJournalDetails(entry.id!, companyId: companyId);
          completeEntries
              .add(CompleteJournalEntry(entry: entry, details: details));
        }
      }

      debugPrint('  ✅ تم جلب ${completeEntries.length} قيد كامل');

      if (mounted) {
        setState(() {
          _entries = completeEntries;
          _isLoading = false;
          _error = null;
          _retryCount = 0;
        });
      }
    } catch (e) {
      debugPrint('  ❌ خطأ: $e');
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _startAutoRefresh() {
    Future.delayed(const Duration(minutes: 2), () {
      if (mounted && _retryCount < 10) {
        _retryCount++;
        _loadEntries();
        _startAutoRefresh();
      }
    });
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 5) return 'now'.tr();
    if (diff.inMinutes < 60) {
      return 'minutes_ago'.tr(args: [diff.inMinutes.toString()]);
    }
    if (diff.inHours < 24) {
      return 'hours_ago'.tr(args: [diff.inHours.toString()]);
    }
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  IconData _getEntryIcon(String? description) {
    final desc = description?.toLowerCase() ?? '';
    if (desc.contains('_pdf_dynamic_label_0158'.tr()) ||
        desc.contains('tr_local_035b54'.tr()) ||
        desc.contains('sales')) {
      return Icons.trending_up;
    }
    if (desc.contains('_pdf_dynamic_label_0253'.tr()) ||
        desc.contains('_pdf_fragment_0173'.tr()) ||
        desc.contains('purchase')) {
      return Icons.shopping_cart;
    }
    if (desc.contains('tr_local_c19626'.tr()) || desc.contains('receipt')) {
      return Icons.download_done;
    }
    if (desc.contains('tr_local_d58f46'.tr()) || desc.contains('payment')) return Icons.upload;
    if (desc.contains('_pdf_dynamic_label_0321'.tr()) || desc.contains('return')) return Icons.undo;
    return Icons.receipt;
  }

  Color _getEntryColor(String? description) {
    final desc = description?.toLowerCase() ?? '';
    if (desc.contains('_pdf_dynamic_label_0158'.tr()) || desc.contains('sales')) return Colors.green;
    if (desc.contains('_pdf_dynamic_label_0253'.tr()) || desc.contains('purchase')) {
      return Colors.orange;
    }
    if (desc.contains('tr_local_c19626'.tr()) || desc.contains('receipt')) return Colors.blue;
    if (desc.contains('tr_local_d58f46'.tr()) || desc.contains('payment')) return Colors.red;
    if (desc.contains('_pdf_dynamic_label_0321'.tr()) || desc.contains('return')) return Colors.purple;
    return Colors.blue;
  }

  String _getFiltersSummary() {
    final List<String> filters = [];
    if (widget.periodId != null) filters.add('tr_local_733855'.tr());
    if (widget.cashBoxId != null) filters.add('tr_local_c2b3e5'.tr());
    if (widget.branchId != null) filters.add('tr_local_a0d2db'.tr());
    if (widget.costCenterId != null) filters.add('tr_local_065a9a'.tr());
    return filters.isEmpty ? '' : ' (${filters.join(', ')})';
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [
          Container(
              width: 4,
              height: 20,
              decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  borderRadius: const BorderRadius.all(Radius.circular(2)))),
          const SizedBox(width: 10),
          Text(
            'recent_activities'.tr() + _getFiltersSummary(),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const Spacer(),
          if (!_isLoading)
            InkWell(
              onTap: _loadEntries,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.refresh,
                    size: 18, color: isDark ? Colors.grey[400] : Colors.grey),
              ),
            ),
        ]),
        const SizedBox(height: 6),
        // ✅ استخدام Expanded مع ListView لجعلها قابلة للتمرير
        _error != null
            ? Container(
                padding: const EdgeInsets.all(20),
                decoration: _box(isDark, primaryColor),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.error_outline,
                        size: 48, color: Colors.red),
                    const SizedBox(height: 12),
                    Text(_error!,
                        style: const TextStyle(color: Colors.red, fontSize: 13),
                        textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                        onPressed: _loadEntries,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text('retry'.tr()),
                        style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white)),
                  ]),
                ),
              )
            : _isLoading
                ? Container(
                    padding: const EdgeInsets.all(30),
                    decoration: _box(isDark, primaryColor),
                    child: Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        CircularProgressIndicator(color: primaryColor),
                        const SizedBox(height: 12),
                        Text('loading_data'.tr(),
                            style: TextStyle(
                                color: isDark ? Colors.grey[400] : Colors.grey,
                                fontSize: 12)),
                      ]),
                    ),
                  )
                : _entries.isEmpty
                    ? Container(
                        padding: const EdgeInsets.all(30),
                        decoration: _box(isDark, primaryColor),
                        child: Center(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.history,
                                size: 40,
                                color: isDark
                                    ? Colors.grey[600]
                                    : Colors.grey.withValues(alpha: 0.5)),
                            const SizedBox(height: 12),
                            Text('no_recent_entries'.tr(),
                                style: TextStyle(
                                    color:
                                        isDark ? Colors.grey[400] : Colors.grey,
                                    fontSize: 14)),
                            const SizedBox(height: 4),
                            Text('start_transactions_to_see_activity'.tr(),
                                style: TextStyle(
                                    color: isDark
                                        ? Colors.grey[600]
                                        : Colors.grey.shade500,
                                    fontSize: 11)),
                          ]),
                        ),
                      )
                    : Container(
                        decoration: _box(isDark, primaryColor),
                        // ✅ استخدام shrinkWrap: true مع AlwaysScrollableScrollPhysics
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          shrinkWrap: true, // ✅ تغيير إلى true
                          physics:
                              const AlwaysScrollableScrollPhysics(), // ✅ جعلها قابلة للتمرير
                          itemCount: _entries.length,
                          separatorBuilder: (_, __) => Divider(
                              indent: 60,
                              endIndent: 20,
                              color: isDark
                                  ? Colors.grey[700]
                                  : Colors.grey.withValues(alpha: 0.2)),
                          itemBuilder: (context, index) {
                            final completeEntry = _entries[index];
                            final entry = completeEntry.entry;
                            final iconColor = Theme.of(context).colorScheme.onSurfaceVariant;

                            final displayTotalDebit =
                                settings.convertToDisplayCurrency(
                                    completeEntry.totalDebit);

                            return ListTile(
                              dense: true, // ✅ جعلها مدمجة لتوفير مساحة
                              visualDensity: VisualDensity.compact,
                              onTap: entry.id == null ? null : () {
                                final details = JournalEntryDetailsScreen(
                                  entryId: entry.id!,
                                  companyId: _companyId,
                                );
                                final workspace = WorkspaceNavigationScope.maybeOf(context);
                                if (workspace != null) {
                                  workspace.openPage(details, 'journal_entries'.tr());
                                } else {
                                  Navigator.push(context, MaterialPageRoute(builder: (_) => details));
                                }
                              },
                              leading: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                      color: iconColor.withValues(
                                          alpha: isDark ? 0.2 : 0.1),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: Icon(_getEntryIcon(entry.description),
                                      color: iconColor, size: 16)),
                              title: Text(
                                  entry.description.isNotEmpty
                                      ? entry.description
                                      : 'entry_number'.tr(args: [
                                          entry.displayNumber
                                        ]),
                                  style: TextStyle(
                                      fontWeight: FontWeight.w500,
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                              subtitle: Row(
                                children: [
                                  Text(
                                      '${entry.displayNumber} • ${_formatDate(entry.date)}',
                                      style: TextStyle(
                                          fontSize: 10,
                                          color: isDark
                                              ? Colors.grey[400]
                                              : Colors.grey)),
                                  const SizedBox(width: 6),
                                  if (completeEntry.totalDebit > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4, vertical: 1),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.green.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        settings.formatMoney(displayTotalDebit),
                                        style: const TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w500,
                                          color: Colors.green,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              trailing: entry.isPosted
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                          color: Colors.green.withValues(
                                              alpha: isDark ? 0.3 : 0.1),
                                          borderRadius:
                                              BorderRadius.circular(6)),
                                      child: Text('posted'.tr(),
                                          style: const TextStyle(
                                              fontSize: 9,
                                              color: Colors.green)))
                                  : Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                          color: Colors.orange.withValues(
                                              alpha: isDark ? 0.3 : 0.1),
                                          borderRadius:
                                              BorderRadius.circular(6)),
                                      child: Text('pending'.tr(),
                                          style: const TextStyle(
                                              fontSize: 9,
                                              color: Colors.orange))),
                            );
                          },
                        ),
                      ),
      ],
    );
  }

  BoxDecoration _box(bool isDark, Color primaryColor) {
    return BoxDecoration(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      borderRadius: BorderRadius.circular(12),
      boxShadow: [
        BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2))
      ],
    );
  }
}
