// lib/screens/employees/employees_list_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../services/employee_service.dart';
import '../../providers/permission_provider.dart';
import '../../models/employee_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'add_employee_screen.dart';
import 'employee_details_screen.dart';
import '../notifications/notifications_screen.dart';

class EmployeesListScreen extends StatefulWidget {
  const EmployeesListScreen({super.key});

  @override
  State<EmployeesListScreen> createState() => _EmployeesListScreenState();
}

class _EmployeesListScreenState extends State<EmployeesListScreen>
    with WidgetsBindingObserver {
  final EmployeeService _employeeService = EmployeeService();
  List<EmployeeModel> _employees = [];
  List<EmployeeModel> _filteredEmployees = [];
  bool _isLoading = true;

  // البحث والفلترة
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _filterDepartment;
  String? _filterEmploymentType;
  String? _filterBranch;
  bool? _filterActive;

  // 🆕 قوائم الفلترة
  List<String> _branches = [];

  // 🆕 ذاكرة تخزين مؤقت لإجمالي السلف
  final Map<String, double> _advancesCache = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);    _loadEmployees();
    _searchController.addListener(() {
      setState(() => _searchQuery = _searchController.text);
      _applyFilters();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    _advancesCache.clear();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  Future<void> _loadEmployees() async {
    if (!mounted) return;

    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final employees = await _employeeService.getEmployees(companyId);
        if (mounted) {
          setState(() {
            _employees = employees;
            _extractFilterLists();
            _applyFilters();
            _isLoading = false;
          });
          _loadAdvancesInBackground();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _navigateToAddEmployee() {
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(const AddEmployeeScreen(), 'employees'.tr(),
          onClosed: () {
        if (mounted) _loadEmployees();
      });
      return;
    }
    Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AddEmployeeScreen()))
        .then((_) => _loadEmployees());
  }

  void _navigateToEmployeeDetails(EmployeeModel employee) {
    final screen = EmployeeDetailsScreen(employee: employee);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'employees'.tr(),
          onClosed: () {
        if (mounted) _loadEmployees();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadEmployees());
  }

  void _extractFilterLists() {
    _branches = _employees
        .map((e) => e.branchName)
        .where((b) => b != null && b.isNotEmpty)
        .toSet()
        .cast<String>()
        .toList();
    _branches.sort();
  }

  Future<void> _loadAdvancesInBackground() async {
    for (var employee in _employees) {
      if (employee.id == null) continue;
      try {
        final total =
            await _employeeService.getEmployeeTotalAdvances(employee.id!);
        if (mounted && total > 0) {
          setState(() {
            _advancesCache[employee.id!] = total;
          });
        }
      } catch (_) {}
    }
  }

  void _applyFilters() {
    var result = _employees;

    if (_searchQuery.isNotEmpty) {
      result = result
          .where((e) =>
              e.fullName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              e.code.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              e.email.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              e.phone.contains(_searchQuery) ||
              (e.department
                      ?.toLowerCase()
                      .contains(_searchQuery.toLowerCase()) ??
                  false) ||
              (e.branchName
                      ?.toLowerCase()
                      .contains(_searchQuery.toLowerCase()) ??
                  false))
          .toList();
    }

    if (_filterDepartment != null) {
      result = result.where((e) => e.department == _filterDepartment).toList();
    }

    if (_filterEmploymentType != null) {
      result = result
          .where((e) => e.employmentType == _filterEmploymentType)
          .toList();
    }

    if (_filterBranch != null) {
      result = result.where((e) => e.branchName == _filterBranch).toList();
    }

    if (_filterActive != null) {
      result = result.where((e) => e.isActive == _filterActive).toList();
    }

    setState(() => _filteredEmployees = result);
  }

  List<String> get _departments {
    final departments = _employees
        .map((e) => e.department)
        .where((d) => d != null && d.isNotEmpty)
        .toSet()
        .cast<String>()
        .toList();
    departments.sort();
    return departments;
  }

  int get _activeCount => _employees.where((e) => e.isActive).length;
  int get _inactiveCount => _employees.where((e) => !e.isActive).length;
  int get _withAdvancesCount =>
      _advancesCache.values.where((v) => v > 0).length;
  int get _branchesCount => _branches.length;
  String _getStatusText(bool isActive) {
    return isActive ? 'active'.tr() : 'inactive'.tr();
  }

  String _getInitials(EmployeeModel employee) {
    final first = employee.firstName.isNotEmpty
        ? employee.firstName[0].toUpperCase()
        : '?';
    final last =
        employee.lastName.isNotEmpty ? employee.lastName[0].toUpperCase() : '';
    return '$first$last';
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDesktop = MediaQuery.of(context).size.width >= 900;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final inWorkspace = WorkspaceNavigationScope.maybeOf(context) != null;
    final permissionProvider = context.watch<PermissionProvider>();

    final canView = permissionProvider.hasPermission('employees.view') ||
        permissionProvider.isAdmin;
    final canCreate = permissionProvider.hasPermission('employees.create') ||
        permissionProvider.isAdmin;

    if (!canView) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('employees'.tr()),
          centerTitle: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 64,
                  color: isDark ? Colors.grey[400] : Colors.grey,
                ),
                const SizedBox(height: 16),
                Text(
                  'permission_denied_page'.tr(),
                  style: TextStyle(
                    fontSize: 18,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'contact_admin'.tr(),
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.grey[500] : Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: !inWorkspace ? AppBar(
        title: Text('employees'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        // ✅ عرض العملة في AppBar
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          Consumer<NotificationService>(
            builder: (context, notificationService, _) {
              return Stack(
                children: [
                  IconButton(
                    icon: Icon(
                      notificationService.unreadCount > 0
                          ? Icons.notifications_active
                          : Icons.notifications_outlined,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NotificationsScreen(),
                        ),
                      ).then((_) => notificationService.getUnreadCount());
                    },
                    tooltip: notificationService.unreadCount > 0
                        ? '${'you_have'.tr()} ${notificationService.unreadCount} ${'notifications'.tr()}'
                        : 'notifications'.tr(),
                  ),
                  if (notificationService.unreadCount > 0)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        constraints:
                            const BoxConstraints(minWidth: 18, minHeight: 18),
                        child: Text(
                          notificationService.unreadCount > 99
                              ? '99+'
                              : notificationService.unreadCount.toString(),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          IconButton(
            icon: Icon(Icons.filter_list, color: Theme.of(context).colorScheme.onSurfaceVariant),
            tooltip: 'filter'.tr(),
            onPressed: _showFilterSheet,
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
            tooltip: 'refresh'.tr(),
            onPressed: _loadEmployees,
          ),
          const SizedBox(width: 8),
        ],
      ) : null,
      body: Column(children: [
        if (inWorkspace)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 4),
            child: Row(children: [
              Expanded(child: Text('employees'.tr(),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
              IconButton(tooltip: 'filter'.tr(), onPressed: _showFilterSheet,
                  icon: const Icon(Icons.filter_list)),
              IconButton(tooltip: 'refresh'.tr(), onPressed: _loadEmployees,
                  icon: const Icon(Icons.refresh)),
              if (canCreate)
                IconButton(tooltip: 'add_employee'.tr(), onPressed: _navigateToAddEmployee,
                    icon: Icon(Icons.add, color: pc)),
            ]),
          ),
        Expanded(child: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : Column(
              children: [
                _buildQuickStatsBar(isDark, pc),
                _buildSearchAndStatsBar(isDesktop, isDark, pc),
                Expanded(
                  child: _filteredEmployees.isEmpty
                      ? _buildEmptyState(canCreate, isDark, pc)
                      : _buildEmployeesList(isDesktop, canView, isDark),
                ),
              ],
            )),
      ]),
      floatingActionButton: canCreate && !inWorkspace
          ? FloatingActionButton.extended(
              onPressed: _navigateToAddEmployee,
              backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
              icon: const Icon(Icons.add),
              label: Text('add_employee'.tr()),
            )
          : null,
    );
  }

  // ============================================================
  // 🆕 شريط إحصائيات سريعة
  // ============================================================
  Widget _buildQuickStatsBar(bool isDark, Color pc) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem(Icons.people_outline, '${_employees.length}',
              'total_employees'.tr(), Theme.of(context).colorScheme.onSurfaceVariant),
          _buildStatItem(Icons.check_circle_outline, '$_activeCount',
              'active'.tr(), Theme.of(context).colorScheme.onSurfaceVariant),
          _buildStatItem(Icons.store_outlined, '$_branchesCount',
              'branches'.tr(), Theme.of(context).colorScheme.onSurfaceVariant),
          _buildStatItem(Icons.money_off, '$_withAdvancesCount',
              'has_advances'.tr(), Theme.of(context).colorScheme.onSurfaceVariant),
        ],
      ),
    );
  }

  Widget _buildStatItem(
      IconData icon, String value, String label, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: color.withValues(alpha: 0.8),
            fontSize: 11,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  // ============================================================
  // 📊 شريط البحث والإحصائيات
  // ============================================================
  Widget _buildSearchAndStatsBar(bool isDesktop, bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              hintText: 'search_employee_hint'.tr(),
              hintStyle: TextStyle(
                color: isDark ? Colors.grey[500] : Colors.grey[400],
              ),
              prefixIcon:
                  Icon(Icons.search, color: isDark ? Colors.grey[400] : pc),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.clear,
                          color: isDark ? Colors.grey[400] : Colors.grey),
                      onPressed: () => _searchController.clear(),
                    )
                  : null,
              filled: true,
              fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.grey[100],
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: pc, width: 1.5),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildStatChip('all'.tr(), _employees.length, Colors.blue),
              const SizedBox(width: 8),
              _buildStatChip('active'.tr(), _activeCount, Colors.green),
              const SizedBox(width: 8),
              _buildStatChip('inactive'.tr(), _inactiveCount, Colors.red),
              const Spacer(),
              if (_filterActive != null ||
                  _filterDepartment != null ||
                  _filterEmploymentType != null ||
                  _filterBranch != null)
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _filterActive = null;
                      _filterDepartment = null;
                      _filterEmploymentType = null;
                      _filterBranch = null;
                      _applyFilters();
                    });
                  },
                  icon: const Icon(Icons.clear_all, size: 18),
                  label: Text('clear_filters'.tr(),
                      style: const TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                ),
              Text(
                'employees_count'
                    .tr(args: [_filteredEmployees.length.toString()]),
                style: TextStyle(
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                    fontSize: 13),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatChip(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
                fontSize: 12, color: color, fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 📋 قائمة الموظفين
  // ============================================================
  Widget _buildEmployeesList(bool isDesktop, bool canView, bool isDark) {
    return RefreshIndicator(
      onRefresh: _loadEmployees,
      color: ThemeHelper.primaryColor,
      backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
      child: isDesktop
          ? _buildDesktopGrid(canView, isDark)
          : _buildMobileList(canView, isDark),
    );
  }

  Widget _buildMobileList(bool canView, bool isDark) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _filteredEmployees.length,
      itemBuilder: (context, index) =>
          _buildEmployeeCard(_filteredEmployees[index], canView, isDark),
    );
  }

  Widget _buildDesktopGrid(bool canView, bool isDark) {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 400,
        childAspectRatio: 2.2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: _filteredEmployees.length,
      itemBuilder: (context, index) =>
          _buildEmployeeCard(_filteredEmployees[index], canView, isDark),
    );
  }

  // ============================================================
  // 🃏 بطاقة الموظف
  // ============================================================
  Widget _buildEmployeeCard(EmployeeModel employee, bool canView, bool isDark) {
    final settings = _settings;
    final pc = ThemeHelper.primaryColor;
    final hasAdvance = _advancesCache.containsKey(employee.id) &&
        _advancesCache[employee.id]! > 0;
    final advanceAmount = _advancesCache[employee.id];

    return Card(
      elevation: isDark ? 3 : 2,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: canView
            ? () => _navigateToEmployeeDetails(employee)
            : null,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Hero(
                    tag: 'employee_${employee.id}',
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          _getInitials(employee),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          employee.fullName,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          employee.code,
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                  _buildStatusBadge(employee.isActive),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (employee.jobTitle != null)
                    _buildInfoChip(
                        Icons.work_outline, employee.jobTitle!, Colors.blue),
                  if (employee.department != null)
                    _buildInfoChip(Icons.business_outlined,
                        employee.department!, Colors.purple),
                  if (employee.branchName != null &&
                      employee.branchName!.isNotEmpty)
                    _buildInfoChip(
                        Icons.store, employee.branchName!, Colors.teal),
                ],
              ),
              if (employee.email.isNotEmpty || employee.phone.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(Icons.email_outlined,
                              size: 14,
                              color: isDark
                                  ? Colors.grey[500]
                                  : Colors.grey[400]),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              employee.email,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ...[
                    const SizedBox(width: 8),
                    Row(
                      children: [
                        Icon(Icons.phone_outlined,
                            size: 14,
                            color:
                                isDark ? Colors.grey[500] : Colors.grey[400]),
                        const SizedBox(width: 4),
                        Text(
                          employee.phone,
                          style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.grey[400]
                                  : Colors.grey[600]),
                        ),
                      ],
                    ),
                  ],
                  ],
                ),
              ],
              // 🆕 مؤشر السلف المستحقة
              if (hasAdvance && advanceAmount != null) ...[
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                    border:
                        Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.money_off,
                          size: 14, color: Colors.orange),
                      const SizedBox(width: 4),
                      // ✅ استخدام formatMoney
                      Text(
                        '${'has_advance'.tr()}: ${settings.formatMoney(advanceAmount)} ${employee.salaryCurrency ?? 'SAR'}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.orange[700],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (employee.userId != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.link, size: 14, color: Colors.green),
                    const SizedBox(width: 4),
                    Text(
                      'linked_to_account'.tr(),
                      style: TextStyle(fontSize: 11, color: Colors.green[700]),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoChip(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
                fontSize: 11, color: color, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(bool isActive) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isActive ? Colors.green.shade50 : Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive ? Colors.green.shade200 : Colors.red.shade200,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isActive ? Colors.green : Colors.red,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            _getStatusText(isActive),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isActive ? Colors.green[700] : Colors.red[700],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 🏜️ حالة فارغة
  // ============================================================
  Widget _buildEmptyState(bool canCreate, bool isDark, Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[800] : Colors.grey[100],
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.people_outline,
                size: 64,
                color: isDark ? Colors.grey[500] : Colors.grey[400],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _employees.isEmpty
                  ? 'no_employees'.tr()
                  : 'no_results_found'.tr(),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : pc,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _employees.isEmpty
                  ? 'add_first_employee'.tr()
                  : 'try_different_search'.tr(),
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            if (_employees.isEmpty && canCreate)
              ElevatedButton.icon(
                onPressed: _navigateToAddEmployee,
                icon: const Icon(Icons.add),
                label: Text('add_employee'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              )
            else if (_employees.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _searchController.clear();
                    _filterActive = null;
                    _filterDepartment = null;
                    _filterEmploymentType = null;
                    _filterBranch = null;
                    _applyFilters();
                  });
                },
                icon: const Icon(Icons.clear_all),
                label: Text('clear_filters'.tr()),
                style: OutlinedButton.styleFrom(
                  foregroundColor: pc,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 🔍 فلترة
  // ============================================================
  void _showFilterSheet() {
    // Keep edits local until Apply; dismissing the sheet must not silently
    // change the active employee filters.
    String? draftDepartment = _filterDepartment;
    String? draftEmploymentType = _filterEmploymentType;
    String? draftBranch = _filterBranch;
    bool? draftActive = _filterActive;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return DraggableScrollableSheet(
            initialChildSize: 0.7,
            maxChildSize: 0.9,
            minChildSize: 0.5,
            expand: false,
            builder: (context, scrollController) {
              return SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'filter_employees'.tr(),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : pc,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: Icon(Icons.close,
                              color: isDark ? Colors.grey[400] : Colors.grey),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    Divider(
                        color: isDark ? Colors.grey[700] : Colors.grey[300]),
                    const SizedBox(height: 16),

                    // 🆕 فلتر الفرع
                    Text('branch'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String?>(
                      initialValue: draftBranch,
                      decoration: InputDecoration(
                        hintText: 'all_branches'.tr(),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        filled: true,
                        fillColor:
                            isDark ? const Color(0xFF2C2C2C) : Colors.white,
                      ),
                      dropdownColor:
                          isDark ? ThemeHelper.darkCard : Colors.white,
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87),
                      items: [
                        DropdownMenuItem(
                            value: null, child: Text('all_branches'.tr())),
                        ..._branches.map(
                            (b) => DropdownMenuItem(value: b, child: Text(b))),
                      ],
                      onChanged: (v) => setModalState(() => draftBranch = v),
                    ),
                    const SizedBox(height: 16),

                    // فلتر القسم
                    Text('department'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String?>(
                      initialValue: draftDepartment,
                      decoration: InputDecoration(
                        hintText: 'all_departments'.tr(),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        filled: true,
                        fillColor:
                            isDark ? const Color(0xFF2C2C2C) : Colors.white,
                      ),
                      dropdownColor:
                          isDark ? ThemeHelper.darkCard : Colors.white,
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87),
                      items: [
                        DropdownMenuItem(
                            value: null, child: Text('all_departments'.tr())),
                        ..._departments.map(
                            (d) => DropdownMenuItem(value: d, child: Text(d))),
                      ],
                      onChanged: (v) =>
                          setModalState(() => draftDepartment = v),
                    ),
                    const SizedBox(height: 16),

                    // فلتر نوع التوظيف
                    Text('employment_type'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String?>(
                      initialValue: draftEmploymentType,
                      decoration: InputDecoration(
                        hintText: 'all_types'.tr(),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        filled: true,
                        fillColor:
                            isDark ? const Color(0xFF2C2C2C) : Colors.white,
                      ),
                      dropdownColor:
                          isDark ? ThemeHelper.darkCard : Colors.white,
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87),
                      items: [
                        DropdownMenuItem(
                            value: null, child: Text('all_types'.tr())),
                        DropdownMenuItem(
                            value: 'full_time', child: Text('full_time'.tr())),
                        DropdownMenuItem(
                            value: 'part_time', child: Text('part_time'.tr())),
                        DropdownMenuItem(
                            value: 'contract', child: Text('contract'.tr())),
                        DropdownMenuItem(
                            value: 'intern', child: Text('intern'.tr())),
                        DropdownMenuItem(
                            value: 'temporary', child: Text('temporary'.tr())),
                      ],
                      onChanged: (v) =>
                          setModalState(() => draftEmploymentType = v),
                    ),
                    const SizedBox(height: 16),

                    // فلتر الحالة
                    Text('status'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<bool?>(
                      initialValue: draftActive,
                      decoration: InputDecoration(
                        hintText: 'all'.tr(),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        filled: true,
                        fillColor:
                            isDark ? const Color(0xFF2C2C2C) : Colors.white,
                      ),
                      dropdownColor:
                          isDark ? ThemeHelper.darkCard : Colors.white,
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87),
                      items: [
                        DropdownMenuItem(value: null, child: Text('all'.tr())),
                        DropdownMenuItem(
                            value: true, child: Text('active'.tr())),
                        DropdownMenuItem(
                            value: false, child: Text('inactive'.tr())),
                      ],
                      onChanged: (v) => setModalState(() => draftActive = v),
                    ),
                    const SizedBox(height: 24),

                    // أزرار
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              setModalState(() {
                                draftDepartment = null;
                                draftEmploymentType = null;
                                draftActive = null;
                                draftBranch = null;
                              });
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text('clear_all'.tr()),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: () {
                              setState(() {
                                _filterDepartment = draftDepartment;
                                _filterEmploymentType = draftEmploymentType;
                                _filterActive = draftActive;
                                _filterBranch = draftBranch;
                              });
                              _applyFilters();
                              Navigator.pop(context);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text('apply'.tr(),
                                style: const TextStyle(fontSize: 16)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
