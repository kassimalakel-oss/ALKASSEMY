// lib/screens/employees/employee_details_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/employee_service.dart';
import '../../models/employee_model.dart';
import '../../models/employee_advance_model.dart';
import '../../utils/theme_helper.dart';
import 'edit_employee_screen.dart';
import 'employee_advances_screen.dart';
import '../dashboard/workspace_navigation_scope.dart';

class EmployeeDetailsScreen extends StatefulWidget {
  final EmployeeModel employee;

  const EmployeeDetailsScreen({super.key, required this.employee});

  @override
  State<EmployeeDetailsScreen> createState() => _EmployeeDetailsScreenState();
}

class _EmployeeDetailsScreenState extends State<EmployeeDetailsScreen>
    with WidgetsBindingObserver {
  final EmployeeService _employeeService = EmployeeService();
  late EmployeeModel _employee;
  bool _isLinking = false;
  bool _isProcessingPayroll = false;
  Map<String, double>? _salaryBreakdown;

  // السلف
  List<EmployeeAdvanceModel> _advances = [];
  double _totalAdvances = 0;
  bool _isLoadingAdvances = false;

  @override
  void initState() {
    super.initState();
    _employee = widget.employee;
    WidgetsBinding.instance.addObserver(this);
    _calculateSalaryBreakdown();
    _loadAdvances();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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

  void _calculateSalaryBreakdown() {
    final basicSalary = _employee.salary ?? 0;
    final allowances = _employee.allowances ?? 0;
    _salaryBreakdown = _employeeService.calculateEmployeeNetSalary(
      basicSalary: basicSalary,
      allowances: allowances,
    );
  }

  Future<void> _loadAdvances() async {
    if (_employee.id == null) return;
    setState(() => _isLoadingAdvances = true);
    try {
      final advancesData =
          await _employeeService.getEmployeeAdvances(_employee.id!);
      final total =
          await _employeeService.getEmployeeTotalAdvances(_employee.id!);
      if (mounted) {
        setState(() {
          _advances = advancesData
              .map((item) => EmployeeAdvanceModel.fromJson(item))
              .toList();
          _totalAdvances = total;
          _isLoadingAdvances = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingAdvances = false);
    }
  }

  Future<void> _refreshEmployeeAfterEdit() async {
    final employeeId = _employee.id;
    if (employeeId == null) return;
    try {
      final updated = await _employeeService.getEmployeeById(employeeId);
      if (updated != null && mounted) {
        setState(() => _employee = updated);
        _calculateSalaryBreakdown();
      }
    } catch (e) {
      debugPrint('Error refreshing employee details: $e');
    }
    await _loadAdvances();
  }

  String _getGenderText(String? gender) {
    switch (gender) {
      case 'male':
        return 'male'.tr();
      case 'female':
        return 'female'.tr();
      default:
        return 'other'.tr();
    }
  }

  String _getMaritalStatusText(String? status) {
    switch (status) {
      case 'single':
        return 'single'.tr();
      case 'married':
        return 'married'.tr();
      case 'divorced':
        return 'divorced'.tr();
      case 'widowed':
        return 'widowed'.tr();
      default:
        return '-';
    }
  }

  String _getEmploymentTypeText(String? type) {
    switch (type) {
      case 'full_time':
        return 'full_time'.tr();
      case 'part_time':
        return 'part_time'.tr();
      case 'contract':
        return 'contract'.tr();
      case 'intern':
        return 'intern'.tr();
      case 'temporary':
        return 'temporary'.tr();
      default:
        return '-';
    }
  }

  String _getInitials(EmployeeModel e) {
    final first = e.firstName.isNotEmpty ? e.firstName[0].toUpperCase() : '?';
    final last = e.lastName.isNotEmpty ? e.lastName[0].toUpperCase() : '';
    return '$first$last';
  }

  // ✅ تنسيق التاريخ حسب اللغة
  String _formatDate(DateTime? d) {
    if (d == null) return '-';
    final locale = context.locale;
    if (locale.languageCode == 'ar') {
      final months = [
        'tr_local_268db6'.tr(),
        'tr_local_00c75a'.tr(),
        'tr_local_1b4c6e'.tr(),
        'tr_local_be5752'.tr(),
        'tr_local_12b6fc'.tr(),
        'tr_local_168bed'.tr(),
        'tr_local_081d25'.tr(),
        'tr_local_ad5310'.tr(),
        'tr_local_827210'.tr(),
        'tr_local_be1964'.tr(),
        'tr_local_4f4173'.tr(),
        'tr_local_fcbc1f'.tr()
      ];
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _processPayroll() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = _settings;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('confirm_payroll_processing'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${'employee'.tr()}: ${_employee.fullName}',
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black87)),
            const SizedBox(height: 8),
            Text(
                '${'basic_salary_label'.tr()}: ${settings.formatMoney(_employee.salary ?? 0)}',
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black87)),
            if ((_employee.allowances ?? 0) > 0)
              Text(
                  '${'allowances_label'.tr()}: ${settings.formatMoney(_employee.allowances ?? 0)}',
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black87)),
            if (_totalAdvances > 0)
              Text(
                  '${'advance_deduction'.tr()}: ${settings.formatMoney(_totalAdvances)}',
                  style: const TextStyle(color: Colors.orange)),
            const SizedBox(height: 8),
            Text(
                '${'net_salary_label'.tr()}: ${settings.formatMoney((_salaryBreakdown?['net_salary'] ?? 0) - _totalAdvances)}',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 12),
            Text('confirm_payroll_question'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: ThemeHelper.primaryColor),
            child: Text('confirm'.tr()),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    if (!mounted) return;

    setState(() => _isProcessingPayroll = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      final userId = authService.currentUser?.id;

      if (companyId == null || userId == null) {
        throw Exception('user_data_incomplete'.tr());
      }

      final result = await _employeeService.processSingleEmployeePayroll(
        companyId: companyId,
        employeeId: _employee.id!,
        date: DateTime.now(),
        userId: userId,
      );

      if (!mounted) return;

      if (result['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text('payroll_processed'.tr(args: [_employee.fullName])),
            backgroundColor: Colors.green,
          ),
        );
        _loadAdvances();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '${'error'.tr()}: ${result['error'] ?? 'payroll_failed'.tr()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('${'error'.tr()}: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessingPayroll = false);
    }
  }

  void _showSalaryDetails() {
    if (_salaryBreakdown == null) return;
    final settings = _settings;
    final sb = _salaryBreakdown!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.55,
          maxChildSize: 0.85,
          minChildSize: 0.4,
          expand: false,
          builder: (context, scrollController) {
            return Container(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                          color: isDark ? Colors.grey[700] : Colors.grey[300],
                          borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                          color: pc.withValues(alpha: isDark ? 0.3 : 0.1),
                          borderRadius: BorderRadius.circular(12)),
                      child: Icon(Icons.receipt_long, color: pc, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text('salary_statement'.tr(),
                            style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : pc))),
                    IconButton(
                        icon: Icon(Icons.close,
                            color: isDark ? Colors.grey[400] : Colors.grey),
                        onPressed: () => Navigator.pop(context)),
                  ]),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: isDark ? Colors.grey[800] : Colors.grey[100],
                        borderRadius: BorderRadius.circular(12)),
                    child: Column(children: [
                      _salaryRow('employee'.tr(), _employee.fullName,
                          isHeader: true, isDark: isDark),
                      _salaryRow('code'.tr(), _employee.code,
                          isDark: isDark),
                      _salaryRow('month'.tr(),
                          '${DateTime.now().month}/${DateTime.now().year}',
                          isDark: isDark),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView(controller: scrollController, children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                            color: Colors.green
                                .withValues(alpha: isDark ? 0.2 : 0.05),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: Colors.green
                                    .withValues(alpha: isDark ? 0.4 : 0.2))),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('earnings'.tr(),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green,
                                      fontSize: 16)),
                              const Divider(),
                              _salaryRow('basic_salary_label'.tr(),
                                  settings.formatMoney(sb['basic_salary'] ?? 0),
                                  isDark: isDark),
                              _salaryRow('allowances_label'.tr(),
                                  settings.formatMoney(sb['allowances'] ?? 0),
                                  isDark: isDark),
                              if ((sb['bonus'] ?? 0) > 0)
                                _salaryRow('bonus_label'.tr(),
                                    settings.formatMoney(sb['bonus'] ?? 0),
                                    isDark: isDark),
                              const Divider(),
                              _salaryRow(
                                  'total_earnings'.tr(),
                                  settings
                                      .formatMoney(sb['total_earnings'] ?? 0),
                                  isBold: true,
                                  color: Colors.green,
                                  isDark: isDark),
                            ]),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                            color: Colors.red
                                .withValues(alpha: isDark ? 0.2 : 0.05),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: Colors.red
                                    .withValues(alpha: isDark ? 0.4 : 0.2))),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('deductions'.tr(),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.red,
                                      fontSize: 16)),
                              const Divider(),
                              _salaryRow(
                                  'social_insurance'.tr(),
                                  settings.formatMoney(
                                      sb['social_insurance_deduction'] ?? 0),
                                  isDark: isDark),
                              if (_totalAdvances > 0)
                                _salaryRow('advance_deduction'.tr(),
                                    settings.formatMoney(_totalAdvances),
                                    isDark: isDark, color: Colors.orange),
                              const Divider(),
                              _salaryRow(
                                  'total_deductions'.tr(),
                                  settings.formatMoney(
                                      (sb['total_deductions'] ?? 0) +
                                          _totalAdvances),
                                  isBold: true,
                                  color: Colors.red,
                                  isDark: isDark),
                            ]),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                            gradient: LinearGradient(
                                colors: [pc, ThemeHelper.secondaryColor]),
                            borderRadius: BorderRadius.circular(12)),
                        child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('net_salary_label'.tr(),
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold)),
                              Text(
                                  settings.formatMoney(
                                      (sb['net_salary'] ?? 0) - _totalAdvances),
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold)),
                            ]),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                            color: Colors.blue
                                .withValues(alpha: isDark ? 0.2 : 0.05),
                            borderRadius: BorderRadius.circular(8)),
                        child: Row(children: [
                          const Icon(Icons.info_outline,
                              color: Colors.blue, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text(
                                  'company_insurance_share'.tr(args: [
                                    settings.formatMoney(
                                        sb['company_social_insurance'] ?? 0)
                                  ]),
                                  style: TextStyle(
                                      color: Colors.blue.shade700,
                                      fontSize: 12))),
                        ]),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: _isProcessingPayroll
                          ? null
                          : () {
                              Navigator.pop(context);
                              _processPayroll();
                            },
                      icon: _isProcessingPayroll
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check_circle),
                      label: Text(_isProcessingPayroll
                          ? 'processing'.tr()
                          : 'register_salary_accrual'.tr()),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12))),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showAdvances() {
    final screen = EmployeeAdvancesScreen(employee: _employee);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'employees'.tr(), onClosed: () {
        if (mounted) _refreshEmployeeAfterEdit();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadAdvances());
  }

  Future<void> _linkToUser() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final emailController = TextEditingController();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('link_to_user_account'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('enter_user_email'.tr(),
              style:
                  TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          const SizedBox(height: 16),
          TextField(
            controller: emailController,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              labelText: 'email'.tr(),
              border: const OutlineInputBorder(),
              filled: true,
              fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
            ),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('cancel'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54))),
          ElevatedButton(
            onPressed: () async {
              final email = emailController.text.trim();
              if (email.isNotEmpty) {
                final user = await _employeeService.getUserByEmail(email);
                if (context.mounted) Navigator.pop(context, user);
              }
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: ThemeHelper.primaryColor),
            child: Text('search'.tr()),
          ),
        ],
      ),
    );

    if (result != null && result['id'] != null) {
      setState(() => _isLinking = true);
      final success = await _employeeService.linkEmployeeToUser(
          _employee.id!, result['id']);
      if (!mounted) return;
      setState(() => _isLinking = false);
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('employee_linked'.tr()),
            backgroundColor: Colors.green));
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(_employeeService.error ?? 'link_failed'.tr()),
            backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _unlinkUser() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('unlink_account'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Text('confirm_unlink'.tr(),
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('no'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54))),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('yes'.tr())),
        ],
      ),
    );
    if (confirm == true) {
      if (!mounted) return;
      final success =
          await _employeeService.unlinkEmployeeFromUser(_employee.id!);
      if (!mounted) return;
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('unlinked'.tr()), backgroundColor: Colors.orange));
        Navigator.pop(context, true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final e = _employee;
    final isDesktop = MediaQuery.of(context).size.width >= 900;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface),
          tooltip: 'back'.tr(),
          onPressed: () {
            final workspace = WorkspaceNavigationScope.maybeOf(context);
            if (workspace != null) {
              workspace.closeCurrentPage();
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: Text(e.fullName),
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
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'edit'.tr(),
            onPressed: () {
              final screen = EditEmployeeScreen(employee: e);
              final workspace = WorkspaceNavigationScope.maybeOf(context);
              if (workspace != null) {
                workspace.openPage(screen, 'employees'.tr(), onClosed: () {
                  if (mounted) _refreshEmployeeAfterEdit();
                });
                return;
              }
              Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
                  .then((_) {
                if (context.mounted) Navigator.pop(context, true);
              });
            },
          ),
        ],
      ),
      body: isDesktop
          ? _buildDesktopLayout(e, isDark, pc)
          : _buildMobileLayout(e, isDark, pc),
    );
  }

  // ============================================================
  // 🧩 دوال بناء الواجهة
  // ============================================================

  Widget _buildDesktopLayout(EmployeeModel e, bool isDark, Color pc) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 1, child: _buildProfileCard(e, isDark, pc)),
              const SizedBox(width: 24),
              Expanded(flex: 2, child: _buildLinkCard(e, isDark, pc)),
            ]),
            const SizedBox(height: 24),
            _buildAdvancesCard(e, isDark, pc),
            const SizedBox(height: 24),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: Column(children: [
                _buildBasicInfoCard(e, isDark, pc),
                const SizedBox(height: 24),
                _buildFinancialCard(e, isDark, pc),
                const SizedBox(height: 24),
                _buildJobCard(e, isDark, pc),
              ])),
              const SizedBox(width: 24),
              Expanded(
                  child: Column(children: [
                _buildIdentityCard(e, isDark, pc),
                const SizedBox(height: 24),
                _buildAddressCard(e, isDark, pc),
              ])),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _buildMobileLayout(EmployeeModel e, bool isDark, Color pc) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _buildProfileCard(e, isDark, pc),
        const SizedBox(height: 16),
        _buildLinkCard(e, isDark, pc),
        const SizedBox(height: 16),
        _buildAdvancesCard(e, isDark, pc),
        const SizedBox(height: 16),
        _buildBasicInfoCard(e, isDark, pc),
        const SizedBox(height: 16),
        _buildFinancialCard(e, isDark, pc),
        const SizedBox(height: 16),
        _buildJobCard(e, isDark, pc),
        const SizedBox(height: 16),
        _buildIdentityCard(e, isDark, pc),
        const SizedBox(height: 16),
        _buildAddressCard(e, isDark, pc),
        const SizedBox(height: 32),
      ]),
    );
  }

  Widget _buildProfileCard(EmployeeModel e, bool isDark, Color pc) {
    return Card(
      elevation: isDark ? 3 : 3,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.3 : 0.1),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          Container(
            width: 90,
            height: 90,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                    color: pc.withValues(alpha: isDark ? 0.5 : 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4))
              ],
            ),
            child: Center(
                child: Text(_getInitials(e),
                    style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurfaceVariant))),
          ),
          const SizedBox(height: 16),
          Text(e.fullName,
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface),
              textAlign: TextAlign.center),
          if (e.jobTitle != null) ...[
            const SizedBox(height: 4),
            Text(e.jobTitle!,
                style: TextStyle(
                    fontSize: 15,
                    color: isDark ? Colors.grey[400] : Colors.grey[600]),
                textAlign: TextAlign.center),
          ],
          if (e.department != null) ...[
            const SizedBox(height: 2),
            Text(e.department!,
                style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.grey[500] : Colors.grey[500]),
                textAlign: TextAlign.center),
          ],
          if (e.branchName != null && e.branchName!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.teal.withValues(alpha: isDark ? 0.3 : 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.store, size: 14, color: Colors.teal),
                const SizedBox(width: 4),
                Text(e.branchName!,
                    style: const TextStyle(fontSize: 12, color: Colors.teal)),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _badge(e.isActive ? 'active'.tr() : 'inactive'.tr(),
                    e.isActive ? Colors.green : Colors.red),
                if (e.party?.gender != null)
                  _badge(
                      _getGenderText(e.party?.gender),
                      e.party?.gender == 'male'
                          ? Colors.blue
                          : e.party?.gender == 'female'
                              ? Colors.pink
                              : Colors.grey),
                if (e.employmentType != null)
                  _badge(
                      _getEmploymentTypeText(e.employmentType), Colors.purple),
              ]),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _showSalaryDetails,
              icon: const Icon(Icons.receipt_long),
              label: Text('view_salary_statement'.tr()),
              style: OutlinedButton.styleFrom(
                  foregroundColor: pc,
                  side: BorderSide(color: pc),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildAdvancesCard(EmployeeModel e, bool isDark, Color pc) {
    final settings = _settings;
    return Card(
      elevation: isDark ? 3 : 3,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.3 : 0.1),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: isDark ? 0.3 : 0.1),
                    borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.money_off, color: Colors.orange)),
            const SizedBox(width: 12),
            Expanded(
              child: Text('employee_advances'.tr(),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : pc)),
            ),
            if (_totalAdvances > 0)
              Text(
                  // ✅ استخدام formatMoney
                  '${settings.formatMoney(_totalAdvances)} ${e.salaryCurrency ?? 'SAR'}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: Colors.orange)),
          ]),
          Divider(
              height: 24, color: isDark ? Colors.grey[700] : Colors.grey[300]),
          if (_isLoadingAdvances)
            const Center(
                child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator()))
          else if (_advances.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: isDark ? 0.2 : 0.05),
                  borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                const Icon(Icons.check_circle, color: Colors.green),
                const SizedBox(width: 8),
                Text('no_advances'.tr(),
                    style: const TextStyle(color: Colors.green)),
              ]),
            )
          else ...[
            ..._advances.take(3).map((adv) => Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color:
                          Colors.orange.withValues(alpha: isDark ? 0.1 : 0.03),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: Colors.orange
                              .withValues(alpha: isDark ? 0.2 : 0.1))),
                  child: Row(children: [
                    Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                            color:
                                adv.isFullyPaid ? Colors.green : Colors.orange,
                            borderRadius: BorderRadius.circular(6)),
                        child: Icon(
                            adv.isFullyPaid ? Icons.check : Icons.schedule,
                            color: Colors.white,
                            size: 16)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(adv.typeNameAr,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13)),
                          const SizedBox(height: 2),
                          Text(
                              // ✅ استخدام formatMoney
                              '${adv.statusNameAr} | ${settings.formatMoney(adv.remainingAmount)} ${e.salaryCurrency ?? 'SAR'}',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600])),
                        ])),
                  ]),
                )),
            if (_advances.length > 3)
              TextButton(
                onPressed: _showAdvances,
                child: Text('${'view_all'.tr()} (${_advances.length})'),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _showAdvances,
                icon: const Icon(Icons.add),
                label: Text('manage_advances'.tr()),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _buildLinkCard(EmployeeModel e, bool isDark, Color pc) {
    return Card(
      elevation: isDark ? 3 : 3,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.3 : 0.1),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: pc.withValues(alpha: isDark ? 0.3 : 0.1),
                    borderRadius: BorderRadius.circular(8)),
                child: Icon(Icons.link, color: pc)),
            const SizedBox(width: 12),
            Text('linked_account'.tr(),
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : pc)),
          ]),
          Divider(
              height: 24, color: isDark ? Colors.grey[700] : Colors.grey[300]),
          if (e.userId != null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: isDark ? 0.2 : 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color:
                          Colors.green.withValues(alpha: isDark ? 0.4 : 0.2))),
              child: Row(children: [
                Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: Colors.green,
                        borderRadius: BorderRadius.circular(8)),
                    child:
                        const Icon(Icons.check, color: Colors.white, size: 20)),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('linked_to_user'.tr(),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.green)),
                      const SizedBox(height: 4),
                      Text('${'user_id'.tr()}: ${e.userId}',
                          style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.grey[400]
                                  : Colors.grey[600])),
                    ])),
                TextButton.icon(
                    onPressed: _unlinkUser,
                    icon:
                        const Icon(Icons.link_off, color: Colors.red, size: 18),
                    label: Text('unlink'.tr(),
                        style: const TextStyle(color: Colors.red))),
              ]),
            )
          else
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: isDark ? 0.2 : 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color:
                          Colors.orange.withValues(alpha: isDark ? 0.4 : 0.2))),
              child: Column(children: [
                Row(children: [
                  Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                          color: Colors.orange,
                          borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.person_outline,
                          color: Colors.white, size: 20)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('not_linked'.tr(),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.orange)),
                        const SizedBox(height: 4),
                        Text('link_employee_hint'.tr(),
                            style: TextStyle(
                                fontSize: 12,
                                color:
                                    isDark ? Colors.grey[400] : Colors.grey)),
                      ])),
                ]),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isLinking ? null : _linkToUser,
                    icon: _isLinking
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.link),
                    label:
                        Text(_isLinking ? 'linking'.tr() : 'link_to_user'.tr()),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12))),
                  ),
                ),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _buildSectionCard(
      {required String title,
      required IconData icon,
      required List<Widget> children,
      required bool isDark,
      required Color pc}) {
    return Card(
      elevation: isDark ? 3 : 3,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.3 : 0.1),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: pc.withValues(alpha: isDark ? 0.3 : 0.1),
                    borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, color: pc, size: 20)),
            const SizedBox(width: 12),
            Text(title,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : pc)),
          ]),
          const SizedBox(height: 16),
          ...children,
        ]),
      ),
    );
  }

  Widget _buildInfoTile(String label, String value, IconData icon,
      {int maxLines = 1, bool isHighlighted = false, required bool isDark}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon,
            size: 18, color: isDark ? Colors.grey[500] : Colors.grey[500]),
        const SizedBox(width: 12),
        SizedBox(
            width: 120,
            child: Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.grey[400] : Colors.grey[700],
                    fontSize: 13))),
        Expanded(
            child: Text(value,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight:
                        isHighlighted ? FontWeight.bold : FontWeight.normal,
                    color: isHighlighted
                        ? ThemeHelper.primaryColor
                        : (isDark ? Colors.white : Colors.black87)),
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis)),
      ]),
    );
  }

  Widget _buildBasicInfoCard(EmployeeModel e, bool isDark, Color pc) {
    return _buildSectionCard(
        title: '${'basic_information'.tr()} 📋',
        icon: Icons.badge_outlined,
        isDark: isDark,
        pc: pc,
        children: [
          _buildInfoTile('employee_code'.tr(), e.code, Icons.numbers,
              isDark: isDark),
          _buildInfoTile('first_name'.tr(), e.firstName, Icons.person,
              isDark: isDark),
          _buildInfoTile('last_name'.tr(), e.lastName, Icons.person_outline,
              isDark: isDark),
          _buildInfoTile('email'.tr(), e.email, Icons.email_outlined,
              isDark: isDark),
          _buildInfoTile('phone'.tr(), e.phone, Icons.phone_outlined,
              isDark: isDark),
          _buildInfoTile('mobile'.tr(), e.mobile, Icons.phone_android_outlined,
              isDark: isDark),
        ]);
  }

  Widget _buildIdentityCard(EmployeeModel e, bool isDark, Color pc) {
    return _buildSectionCard(
        title: '${'identity'.tr()} 🆔',
        icon: Icons.badge_outlined,
        isDark: isDark,
        pc: pc,
        children: [
          _buildInfoTile(
              'national_id'.tr(), e.party?.nationalId ?? '-', Icons.credit_card,
              isDark: isDark),
          _buildInfoTile('passport_number'.tr(), e.party?.passportNumber ?? '-',
              Icons.flight,
              isDark: isDark),
          _buildInfoTile('birth_date'.tr(), _formatDate(e.party?.birthDate),
              Icons.cake_outlined,
              isDark: isDark),
          _buildInfoTile('nationality'.tr(), e.party?.nationality ?? '-',
              Icons.flag_outlined,
              isDark: isDark),
          _buildInfoTile('gender'.tr(), _getGenderText(e.party?.gender),
              Icons.people_outline,
              isDark: isDark),
          _buildInfoTile(
              'marital_status'.tr(),
              _getMaritalStatusText(e.party?.maritalStatus),
              Icons.favorite_outline,
              isDark: isDark),
        ]);
  }

  Widget _buildAddressCard(EmployeeModel e, bool isDark, Color pc) {
    return _buildSectionCard(
        title: '${'address'.tr()} 📍',
        icon: Icons.home_outlined,
        isDark: isDark,
        pc: pc,
        children: [
          _buildInfoTile('address'.tr(), e.address, Icons.home,
              maxLines: 2, isDark: isDark),
          _buildInfoTile('city'.tr(), e.city, Icons.location_city,
              isDark: isDark),
          _buildInfoTile('country'.tr(), e.country, Icons.public,
              isDark: isDark),
          _buildInfoTile(
              'postal_code'.tr(), e.party?.postalCode ?? '-', Icons.pin,
              isDark: isDark),
        ]);
  }

  Widget _buildJobCard(EmployeeModel e, bool isDark, Color pc) {
    return _buildSectionCard(
        title: '${'job'.tr()} 💼',
        icon: Icons.work_outline,
        isDark: isDark,
        pc: pc,
        children: [
          _buildInfoTile('job_title'.tr(), e.jobTitle ?? '-', Icons.work,
              isDark: isDark),
          _buildInfoTile('department'.tr(), e.department ?? '-', Icons.business,
              isDark: isDark),
          _buildInfoTile('employment_type'.tr(),
              _getEmploymentTypeText(e.employmentType), Icons.work_history,
              isDark: isDark),
          _buildInfoTile(
              'hire_date'.tr(), _formatDate(e.hireDate), Icons.calendar_today,
              isDark: isDark),
          if (e.branchName != null && e.branchName!.isNotEmpty)
            _buildInfoTile('branch'.tr(), e.branchName!, Icons.store,
                isDark: isDark),
        ]);
  }

  Widget _buildFinancialCard(EmployeeModel e, bool isDark, Color pc) {
    final settings = _settings;
    return _buildSectionCard(
        title: '${'salary'.tr()} 💰',
        icon: Icons.monetization_on_outlined,
        isDark: isDark,
        pc: pc,
        children: [
          _buildInfoTile(
              'basic_salary_label'.tr(),
              e.salary != null
                  ? '${settings.formatMoney(e.salary!)} ${e.salaryCurrency ?? 'SAR'}'
                  : '-',
              Icons.monetization_on,
              isHighlighted: true,
              isDark: isDark),
          if ((e.allowances ?? 0) > 0)
            _buildInfoTile(
                'allowances_label'.tr(),
                '${settings.formatMoney(e.allowances ?? 0)} ${e.salaryCurrency ?? 'SAR'}',
                Icons.card_giftcard,
                isDark: isDark),
          if (_salaryBreakdown != null) ...[
            const Divider(),
            _buildInfoTile(
                'net_salary_label'.tr(),
                '${settings.formatMoney((_salaryBreakdown!['net_salary'] ?? 0) - _totalAdvances)} ${e.salaryCurrency ?? 'SAR'}',
                Icons.payments,
                isHighlighted: true,
                isDark: isDark),
            _buildInfoTile(
                'insurance_deduction'.tr(),
                '${settings.formatMoney(_salaryBreakdown!['social_insurance_deduction'] ?? 0)} ${e.salaryCurrency ?? 'SAR'}',
                Icons.shield_outlined,
                isDark: isDark),
            if (_totalAdvances > 0)
              _buildInfoTile(
                  'advance_deduction'.tr(),
                  '${settings.formatMoney(_totalAdvances)} ${e.salaryCurrency ?? 'SAR'}',
                  Icons.money_off,
                  isDark: isDark),
          ],
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isProcessingPayroll ? null : _processPayroll,
              icon: _isProcessingPayroll
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_circle, size: 18),
              label: Text(_isProcessingPayroll
                  ? 'processing'.tr()
                  : 'register_salary_accrual'.tr()),
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade600,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8))),
            ),
          ),
          const SizedBox(height: 12),
          _buildInfoTile(
              'bank_name'.tr(), e.bankName ?? '-', Icons.account_balance,
              isDark: isDark),
          _buildInfoTile('account_number'.tr(), e.bankAccountNumber ?? '-',
              Icons.credit_card,
              isDark: isDark),
          _buildInfoTile(
              'iban'.tr(), e.bankIban ?? '-', Icons.format_list_numbered,
              isDark: isDark),
        ]);
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.3), width: 1)),
      child: Text(label,
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.bold, color: color)),
    );
  }

  Widget _salaryRow(String label, String value,
      {bool isHeader = false,
      bool isBold = false,
      Color? color,
      required bool isDark}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label,
            style: TextStyle(
                fontSize: isHeader ? 16 : 14,
                fontWeight: isHeader ? FontWeight.bold : FontWeight.normal,
                color: isHeader
                    ? (isDark ? Colors.white : ThemeHelper.primaryColor)
                    : (isDark ? Colors.grey[400] : Colors.grey[700]))),
        Text(value,
            style: TextStyle(
                fontSize: isHeader ? 16 : 14,
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                color: color ?? (isDark ? Colors.white : Colors.black87))),
      ]),
    );
  }
}
