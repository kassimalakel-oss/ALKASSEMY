// lib/screens/settings/audit_logs_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/audit_log_service.dart';
import '../../models/audit_log_model.dart';
import '../../utils/theme_helper.dart';

class AuditLogsScreen extends StatefulWidget {
  const AuditLogsScreen({super.key});

  @override
  State<AuditLogsScreen> createState() => _AuditLogsScreenState();
}

class _AuditLogsScreenState extends State<AuditLogsScreen>
    with WidgetsBindingObserver {
  List<AuditLogModel> _logs = [];
  List<AuditLogModel> _filteredLogs = [];
  bool _isLoading = true;  String? _error;
  String _searchQuery = '';
  String _selectedAction = 'all';
  String _selectedTable = 'all';
  DateTime? _startDate;
  DateTime? _endDate;

  final AuditLogService _auditLogService = AuditLogService();

  final List<String> _tables = [
    'all',
    'companies',
    'user_profiles',
    'chart_of_accounts',
    'journal_entries',
    'products',
    'customers',
    'suppliers',
    'sales_invoices',
    'purchases',
    'payments'
  ];
  final List<String> _actions = [
    'all',
    AuditLogModel.actionInsert,
    AuditLogModel.actionUpdate,
    AuditLogModel.actionDelete,
    AuditLogModel.actionPost,
    AuditLogModel.actionCancel
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadLogs();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    // إعادة بناء الواجهة عند تغيير اللغة
    if (mounted) {    }
  }

  Future<void> _loadLogs() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId != null) {
        final logs = await _auditLogService.getAuditLogs(companyId);
        if (mounted) {
          setState(() {
            _logs = logs;
            _filteredLogs = logs;
            _isLoading = false;          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;        });
      }
    }
  }

  Future<void> _refreshData() async {    await _loadLogs();
  }

  void _applyFilters() {
    setState(() {
      _filteredLogs = _logs.where((log) {
        if (_selectedAction != 'all' && log.action != _selectedAction) {
          return false;
        }
        if (_selectedTable != 'all' && log.tableName != _selectedTable) {
          return false;
        }
        if (_startDate != null && log.changedAt.isBefore(_startDate!)) {
          return false;
        }
        if (_endDate != null && log.changedAt.isAfter(_endDate!)) {
          return false;
        }
        if (_searchQuery.isNotEmpty) {
          return log.tableName.contains(_searchQuery.toLowerCase()) ||
              log.actionName.contains(_searchQuery);
        }
        return true;
      }).toList();
    });
  }

  // دوال مساعدة للحصول على النصوص المترجمة
  String _getActionName(String action) {
    switch (action) {
      case AuditLogModel.actionInsert:
        return 'insert'.tr();
      case AuditLogModel.actionUpdate:
        return 'update'.tr();
      case AuditLogModel.actionDelete:
        return 'delete'.tr();
      case AuditLogModel.actionPost:
        return 'post'.tr();
      case AuditLogModel.actionCancel:
        return 'cancel'.tr();
      default:
        return action;
    }
  }

  IconData _getActionIcon(String action) {
    switch (action) {
      case AuditLogModel.actionInsert:
        return Icons.add_circle_outline;
      case AuditLogModel.actionUpdate:
        return Icons.edit_outlined;
      case AuditLogModel.actionDelete:
        return Icons.delete_outline;
      case AuditLogModel.actionPost:
        return Icons.check_circle_outline;
      case AuditLogModel.actionCancel:
        return Icons.cancel_outlined;
      default:
        return Icons.info_outline;
    }
  }

  Color _getActionColor(String action) =>
      Theme.of(context).colorScheme.onSurfaceVariant;

  void _showFilterDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = Theme.of(context).colorScheme.onSurfaceVariant;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Row(
            children: [
              Icon(Icons.filter_list, color: pc, size: 24),
              const SizedBox(width: 8),
              Text(
                'filter_audit_logs'.tr(),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDropdown(
                  value: _selectedAction,
                  label: 'action'.tr(),
                  items: _actions
                      .map((a) => DropdownMenuItem(
                            value: a,
                            child: Row(
                              children: [
                                if (a != 'all')
                                  Icon(
                                    _getActionIcon(a),
                                    size: 16,
                                    color: _getActionColor(a),
                                  ),
                                if (a != 'all') const SizedBox(width: 8),
                                Text(a == 'all'
                                    ? 'all'.tr()
                                    : _getActionName(a)),
                              ],
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    setDialogState(() => _selectedAction = v!);
                    _applyFilters();
                  },
                  isDark: isDark,
                ),
                const SizedBox(height: 12),
                _buildDropdown(
                  value: _selectedTable,
                  label: 'table'.tr(),
                  items: _tables
                      .map((t) => DropdownMenuItem(
                            value: t,
                            child: Text(t == 'all' ? 'all'.tr() : t),
                          ))
                      .toList(),
                  onChanged: (v) {
                    setDialogState(() => _selectedTable = v!);
                    _applyFilters();
                  },
                  isDark: isDark,
                ),
                const SizedBox(height: 12),
                _buildDateTile(
                  label: 'start_date'.tr(),
                  date: _startDate,
                  onPick: (d) {
                    setDialogState(() => _startDate = d);
                    _applyFilters();
                  },
                  isDark: isDark,
                  pc: pc,
                ),
                _buildDateTile(
                  label: 'end_date'.tr(),
                  date: _endDate,
                  onPick: (d) {
                    setDialogState(() => _endDate = d);
                    _applyFilters();
                  },
                  isDark: isDark,
                  pc: pc,
                ),
                if (_startDate != null || _endDate != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.date_range, size: 16, color: pc),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_formatDate(_startDate ?? DateTime.now())} - ${_formatDate(_endDate ?? DateTime.now())}',
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _selectedAction = 'all';
                  _selectedTable = 'all';
                  _startDate = null;
                  _endDate = null;
                  _searchQuery = '';
                  _applyFilters();
                });
                Navigator.pop(context);
              },
              icon: const Icon(Icons.clear_all, size: 18),
              label: Text(
                'clear_all'.tr(),
                style: TextStyle(color: isDark ? Colors.white70 : null),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () {
                _applyFilters();
                Navigator.pop(context);
              },
              icon: const Icon(Icons.check, size: 18),
              label: Text('apply'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: Theme.of(context).colorScheme.onSurface,
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDropdown({
    required String value,
    required String label,
    required List<DropdownMenuItem<String>> items,
    required Function(String?) onChanged,
    required bool isDark,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      dropdownColor: Theme.of(context).colorScheme.surface,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      items: items,
      onChanged: onChanged,
      isExpanded: true,
    );
  }

  Widget _buildDateTile({
    required String label,
    required DateTime? date,
    required Function(DateTime) onPick,
    required bool isDark,
    required Color pc,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        label,
        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      ),
      subtitle: Row(
        children: [
          Text(
            date != null ? _formatDate(date) : 'not_set'.tr(),
            style: TextStyle(
              color: date != null
                  ? (isDark ? Colors.white70 : Colors.black54)
                  : (isDark ? Colors.grey[500] : Colors.grey),
            ),
          ),
          if (date != null) ...[
            const SizedBox(width: 8),
            InkWell(
              onTap: () {
                onPick(DateTime.now()); // سيتم استبداله بالتاريخ الجديد
              },
              child: Icon(
                Icons.close,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
      trailing: IconButton(
        icon: Icon(
          Icons.calendar_today,
          color: date != null ? pc : (isDark ? Colors.grey[400] : null),
        ),
        onPressed: () async {
          final pickedDate = await showDatePicker(
            context: context,
            initialDate: date ?? DateTime.now(),
            firstDate: DateTime(2020),
            lastDate: DateTime.now(),
            builder: (context, child) => Theme(
              data: Theme.of(context).copyWith(
                colorScheme: ColorScheme.fromSeed(
                  seedColor: pc,
                  brightness: isDark ? Brightness.dark : Brightness.light,
                ),
              ),
              child: child!,
            ),
          );
          if (pickedDate != null) onPick(pickedDate);
        },
      ),
    );
  }

  void _showLogDetails(AuditLogModel log) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: log.actionColor.withValues(alpha: isDark ? 0.3 : 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(log.actionIcon, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'log_details'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDetailRow(
                icon: Icons.category_outlined,
                label: 'action'.tr(),
                value: log.actionName,
                isDark: isDark,
                valueColor: log.actionColor,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                icon: Icons.table_chart_outlined,
                label: 'table'.tr(),
                value: log.tableNameAr,
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                icon: Icons.tag_outlined,
                label: 'record_id'.tr(),
                value: log.documentLabel,
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                icon: Icons.access_time,
                label: 'changed_at'.tr(),
                value: log.formattedChangedAt,
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                icon: Icons.person_outline,
                label: 'changed_by'.tr(),
                value: log.actorName ?? log.changedBy ?? 'unknown'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                icon: Icons.badge_outlined,
                label: 'changed_by'.tr(),
                value: log.changedBy ?? 'unknown'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                icon: Icons.devices_outlined,
                label: 'device_id'.tr(),
                value: log.deviceId ?? 'unknown'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                icon: Icons.language,
                label: 'ip_address'.tr(),
                value: log.ipAddress ?? 'unknown'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                icon: Icons.phone_android_outlined,
                label: 'user_agent'.tr(),
                value: log.userAgent ?? 'unknown'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                icon: Icons.sync_alt,
                label: 'operation_id'.tr(),
                value: log.operationId ?? 'unknown'.tr(),
                isDark: isDark,
              ),
              if (log.oldData != null && log.oldData!.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 12),
                _buildDetailRow(
                  icon: Icons.history,
                  label: 'old_data'.tr(),
                  value: log.oldData.toString(),
                  isDark: isDark,
                  isJson: true,
                ),
              ],
              if (log.newData != null && log.newData!.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 12),
                _buildDetailRow(
                  icon: Icons.update,
                  label: 'new_data'.tr(),
                  value: log.newData.toString(),
                  isDark: isDark,
                  isJson: true,
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close, size: 18),
            label: Text(
              'close'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : null),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
    required bool isDark,
    Color? valueColor,
    bool isJson = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 80,
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: isJson
              ? Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    color: valueColor ?? Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
        ),
      ],
    );
  }

  String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    // هذا السطر مهم جداً - يجعل الواجهة تستمع لتغييرات اللغة
    final _ = context.locale;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('audit_logs'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.filter_list, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _showFilterDialog,
            tooltip: 'filter'.tr(),
          ),
          IconButton(
            icon: Icon(Icons.search, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: () => _showSearchDialog(isDark),
            tooltip: 'search'.tr(),
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _refreshData,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildError(pc)
              : _logs.isEmpty
                  ? _buildEmpty(isDark)
                  : _filteredLogs.isEmpty
                      ? _buildNoResults(isDark, pc)
                      : RefreshIndicator(
                          onRefresh: _refreshData,
                          color: pc,
                          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                          child: _buildLogsList(isDark),
                        ),
    );
  }

  Widget _buildError(Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              _error!,
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadLogs,
              icon: const Icon(Icons.refresh),
              label: Text('retry'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: Theme.of(context).colorScheme.onSurface,
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(bool dark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.history,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'no_audit_logs'.tr(),
              style: TextStyle(
                fontSize: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'no_audit_logs_message'.tr(),
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoResults(bool dark, Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off,
              size: 64,
              color: dark ? Colors.grey[400] : Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              'no_results_found'.tr(),
              style: TextStyle(
                fontSize: 18,
                color: dark ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'try_different_filters'.tr(),
              style: TextStyle(
                fontSize: 14,
                color: dark ? Colors.grey[500] : Colors.grey[600],
              ),
            ),
            const SizedBox(height: 24),
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _selectedAction = 'all';
                  _selectedTable = 'all';
                  _startDate = null;
                  _endDate = null;
                  _searchQuery = '';
                  _applyFilters();
                });
              },
              icon: const Icon(Icons.clear_all),
              label: Text('clear_filters'.tr()),
              style: TextButton.styleFrom(foregroundColor: pc),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogsList(bool dark) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _filteredLogs.length,
      itemBuilder: (_, i) {
        final log = _filteredLogs[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          elevation: dark ? 2 : 2,
          color: dark ? ThemeHelper.darkCard : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: InkWell(
            onTap: () => _showLogDetails(log),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 45,
                    height: 45,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      log.actionIcon,
                      color: log.actionColor,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          log.actionName,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: log.actionColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${log.tableNameAr} - ${log.documentLabel}',
                          style: TextStyle(
                            fontSize: 12,
                            color: dark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(Icons.person_outline, size: 12,
                                color: dark ? Colors.grey[500] : Colors.grey),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                log.actorName ?? log.changedBy ?? 'unknown'.tr(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11,
                                    color: dark ? Colors.grey[400] : Colors.grey),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.access_time,
                              size: 12,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              log.formattedChangedAt,
                              style: TextStyle(
                                fontSize: 11,
                                color: dark ? Colors.grey[400] : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.chevron_right,
                          color: dark ? Colors.grey[500] : Colors.grey,
                        ),
                        onPressed: () => _showLogDetails(log),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showSearchDialog(bool dark) {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Row(
            children: [
              Icon(Icons.search, color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(
                'search_audit_logs'.tr(),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
          content: TextField(
            autofocus: true,
            style: TextStyle(color: dark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              hintText: 'search_by_table_action'.tr(),
              hintStyle: TextStyle(
                color: dark ? Colors.grey[500] : Colors.grey,
              ),
              prefixIcon: Icon(
                Icons.search,
                color: dark ? Colors.grey[400] : null,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
            onChanged: (v) {
              _searchQuery = v;
              _applyFilters();
              setDialogState(() {});
            },
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                _searchQuery = '';
                _applyFilters();
                setDialogState(() {});
                Navigator.pop(context);
              },
              icon: const Icon(Icons.clear, size: 18),
              label: Text(
                'clear'.tr(),
                style: TextStyle(color: dark ? Colors.white70 : null),
              ),
            ),
            TextButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close, size: 18),
              label: Text(
                'close'.tr(),
                style: TextStyle(color: dark ? Colors.white70 : null),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
