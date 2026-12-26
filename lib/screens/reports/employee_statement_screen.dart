// lib/screens/reports/employee_statement_screen.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:printing/printing.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/employee_service.dart';
import '../../services/auth_service.dart';
import '../../services/pdf/employee_statement_pdf_generator.dart';
import '../../providers/settings_provider.dart';
import '../../models/employee_model.dart';
import '../../utils/theme_helper.dart';

class EmployeeStatementScreen extends StatefulWidget {
  final String? initialEmployeeId;

  const EmployeeStatementScreen({super.key, this.initialEmployeeId});

  @override
  State<EmployeeStatementScreen> createState() =>
      _EmployeeStatementScreenState();
}

class _EmployeeStatementScreenState extends State<EmployeeStatementScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final EmployeeService _employeeService = EmployeeService();
  final EmployeeStatementPdfGenerator _pdfGenerator =
      EmployeeStatementPdfGenerator();

  List<EmployeeModel> _employees = [];
  EmployeeModel? _selectedEmployee;
  String? _selectedEmployeeId;

  List<Map<String, dynamic>> _payrollHistory = [];
  List<Map<String, dynamic>> _advances = [];
  List<Map<String, dynamic>> _installments = [];
  List<Map<String, dynamic>> _deductions = [];
  Map<String, dynamic>? _statement;

  bool _isLoadingEmployees = true;
  bool _isLoadingStatement = false;
  bool _isPrinting = false;
  String? _error;
  Uint8List? _pdfBytes;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadEmployees();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    setState(() {
      _isLoadingEmployees = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId == null) throw Exception('company_not_found'.tr());

      final employees =
          await _employeeService.getEmployees(companyId, activeOnly: false);

      if (mounted) {
        setState(() {
          _employees = employees;
          _isLoadingEmployees = false;

          if (widget.initialEmployeeId != null) {
            _selectedEmployeeId = widget.initialEmployeeId;
            _selectedEmployee = employees.firstWhere(
              (e) => e.id == widget.initialEmployeeId,
              orElse: () => employees.first,
            );
            _loadStatement();
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoadingEmployees = false;
        });
      }
    }
  }

  Future<void> _loadStatement() async {
    if (_selectedEmployeeId == null) return;

    setState(() {
      _isLoadingStatement = true;
      _pdfBytes = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId == null) return;

      List<Map<String, dynamic>> payrollHistory = [];
      try {
        payrollHistory = await _employeeService
            .getEmployeePayrollHistory(_selectedEmployeeId!);
      } catch (_) {}

      List<Map<String, dynamic>> advances = [];
      try {
        advances =
            await _employeeService.getEmployeeAdvances(_selectedEmployeeId!);
      } catch (_) {}

      List<Map<String, dynamic>> installments = [];
      try {
        installments = await _employeeService
            .getEmployeeInstallments(_selectedEmployeeId!);
      } catch (_) {}

      List<Map<String, dynamic>> deductions = [];
      try {
        deductions = await _employeeService
            .getEmployeeDeductionsList(_selectedEmployeeId!);
      } catch (_) {}

      Map<String, dynamic>? statement;
      try {
        statement = await _employeeService.getEmployeeAccountStatement(
          employeeId: _selectedEmployeeId!,
        );
      } catch (_) {}

      if (mounted) {
        setState(() {
          _payrollHistory = payrollHistory;
          _advances = advances;
          _installments = installments;
          _deductions = deductions;
          _statement = statement;
          _isLoadingStatement = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingStatement = false);
    }
  }

  // ============================================================
  // 🖨️ دوال الطباعة الموحدة
  // ============================================================

  Future<Uint8List> _generatePdf() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final authService = Provider.of<AuthService>(context, listen: false);

    _pdfGenerator.initContext(
      userId: authService.currentUser?.id,
      companyId: await authService.getCurrentCompanyId(),
      branchId: authService.currentBranchId,
    );

    return await _pdfGenerator.generateEmployeeStatement(
      employee: _selectedEmployee!,
      payrollHistory: _payrollHistory,
      advances: _advances,
      installments: _installments,
      deductions: _deductions,
      statement: _statement,
      settingsProvider: settings,
    );
  }

  String get _fileName {
    final code = _selectedEmployee?.code ?? 'employee';
    final now = DateTime.now();
    final dateStr =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    return '${'employee_statement'.tr()}_${code}_$dateStr.pdf';
  }

  Future<void> _showPrintPreview() async {
    if (_selectedEmployee == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('no_data_to_print'.tr()),
              backgroundColor: Colors.orange),
        );
      }
      return;
    }

    setState(() => _isPrinting = true);

    try {
      _pdfBytes ??= await _generatePdf();

      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => _PrintPreviewScreen(
            pdfBytes: _pdfBytes!,
            fileName: _fileName,
            onPrint: () async {
              final freshPdf = await _generatePdf();
              await Printing.layoutPdf(onLayout: (format) async => freshPdf);
            },
            onShare: () async {
              final freshPdf = await _generatePdf();
              await Printing.sharePdf(bytes: freshPdf, filename: _fileName);
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('${'print_error'.tr()}: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _printDirectly() async {
    if (_selectedEmployee == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('no_data_to_print'.tr())),
        );
      }
      return;
    }

    setState(() => _isPrinting = true);

    try {
      final pdfBytes = await _generatePdf();
      if (!mounted) return;
      await Printing.layoutPdf(onLayout: (format) async => pdfBytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('${'print_error'.tr()}: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _sharePdf() async {
    if (_selectedEmployee == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('no_data_to_print'.tr())),
        );
      }
      return;
    }

    setState(() => _isPrinting = true);

    try {
      final pdfBytes = await _generatePdf();
      if (!mounted) return;
      await Printing.sharePdf(bytes: pdfBytes, filename: _fileName);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('${'print_error'.tr()}: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  double get _totalSalaries => _payrollHistory.fold(
      0, (sum, p) => sum + ((p['net_salary'] ?? 0) as num).toDouble());
  double get _totalAdvances => _advances.fold(
      0, (sum, a) => sum + ((a['amount'] ?? 0) as num).toDouble());
  double get _totalRemainingAdvances => _advances.fold(
      0, (sum, a) => sum + ((a['remaining_amount'] ?? 0) as num).toDouble());
  int get _pendingInstallments =>
      _installments.where((i) => i['status'] == 'pending').length;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final settings = context.watch<SettingsProvider>();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('employee_statement'.tr()),
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        bottom: _selectedEmployee != null
            ? TabBar(
                controller: _tabController,
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                tabs: [
                  Tab(
                      icon: const Icon(Icons.person, size: 18),
                      text: 'summary'.tr()),
                  Tab(
                      icon: const Icon(Icons.payments, size: 18),
                      text: 'payroll'.tr()),
                  Tab(
                      icon: const Icon(Icons.receipt, size: 18),
                      text: 'advances'.tr()),
                  Tab(
                      icon: const Icon(Icons.account_balance, size: 18),
                      text: 'account'.tr()),
                ],
              )
            : null,
        actions: [
          // ✅ قائمة طباعة موحدة
          if (_selectedEmployee != null)
            PopupMenuButton<String>(
              icon: _isPrinting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.print, color: Colors.white),
              tooltip: 'print'.tr(),
              onSelected: (value) {
                switch (value) {
                  case 'preview':
                    _showPrintPreview();
                    break;
                  case 'direct_print':
                    _printDirectly();
                    break;
                  case 'share':
                    _sharePdf();
                    break;
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                    value: 'preview',
                    child: ListTile(
                        leading: const Icon(Icons.preview),
                        title: Text('print_preview'.tr()),
                        subtitle: Text('preview_before_print'.tr()),
                        contentPadding: EdgeInsets.zero)),
                PopupMenuItem(
                    value: 'direct_print',
                    child: ListTile(
                        leading: const Icon(Icons.print),
                        title: Text('direct_print'.tr()),
                        subtitle: Text('print_directly'.tr()),
                        contentPadding: EdgeInsets.zero)),
                PopupMenuItem(
                    value: 'share',
                    child: ListTile(
                        leading: const Icon(Icons.share),
                        title: Text('share_pdf'.tr()),
                        subtitle: Text('share_as_pdf'.tr()),
                        contentPadding: EdgeInsets.zero)),
              ],
            ),
          IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: _loadEmployees,
              tooltip: 'refresh'.tr()),
        ],
      ),
      body: _isLoadingEmployees
          ? Center(child: CircularProgressIndicator(color: pc))
          : Column(children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
              _buildEmployeeSelector(isDark, pc),
              const Divider(height: 1),
              Expanded(
                child: _selectedEmployee == null
                    ? Center(
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                            Icon(Icons.people_outline,
                                size: 64,
                                color: isDark
                                    ? Colors.grey[600]
                                    : Colors.grey[400]),
                            const SizedBox(height: 16),
                            Text('select_employee_to_view'.tr(),
                                style: TextStyle(
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey[600])),
                          ]))
                    : _isLoadingStatement
                        ? Center(child: CircularProgressIndicator(color: pc))
                        : TabBarView(controller: _tabController, children: [
                            _buildSummaryTab(isDark, pc, settings),
                            _buildPayrollTab(isDark, settings),
                            _buildAdvancesTab(isDark, pc, settings),
                            _buildAccountTab(isDark, settings),
                          ]),
              ),
            ]),
    );
  }

  Widget _buildEmployeeSelector(bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.all(12),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      child: DropdownButtonFormField<String>(
        initialValue: _selectedEmployeeId,
        decoration: InputDecoration(
          labelText: 'select_employee'.tr(),
          prefixIcon: const Icon(Icons.person_search),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          filled: true,
          fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.grey.shade50,
        ),
        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
        items: _employees
            .map((e) => DropdownMenuItem(
                value: e.id,
                child: Text('${e.code} - ${e.fullName}',
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87))))
            .toList(),
        onChanged: (v) {
          setState(() {
            _selectedEmployeeId = v;
            _selectedEmployee = _employees.firstWhere((e) => e.id == v);
            _payrollHistory = [];
            _advances = [];
            _installments = [];
            _deductions = [];
            _statement = null;
            _pdfBytes = null;
          });
          _loadStatement();
        },
      ),
    );
  }

  Widget _buildSummaryTab(bool isDark, Color pc, SettingsProvider settings) {
    final emp = _selectedEmployee!;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        _buildEmployeeCard(emp, isDark, pc, settings),
        const SizedBox(height: 16),
        _buildStatsGrid(isDark, settings),
        const SizedBox(height: 16),
        if (_payrollHistory.isNotEmpty) _buildLastPayrolls(isDark, settings),
        const SizedBox(height: 16),
        if (_advances.isNotEmpty) _buildLastAdvances(isDark, settings),
      ]),
    );
  }

  Widget _buildEmployeeCard(
      EmployeeModel emp, bool isDark, Color pc, SettingsProvider settings) {
    return Card(
      elevation: isDark ? 3 : 2,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          Row(children: [
            CircleAvatar(
                radius: 30,
                backgroundColor: pc,
                child: Text(
                    emp.firstName.isNotEmpty
                        ? emp.firstName[0].toUpperCase()
                        : '?',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold))),
            const SizedBox(width: 16),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(emp.fullName,
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87)),
                  const SizedBox(height: 4),
                  Text('${emp.code} | ${emp.jobTitle ?? 'no_job_title'.tr()}',
                      style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.grey[400] : Colors.grey[600])),
                  const SizedBox(height: 2),
                  Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                          color: emp.isActiveEmployee
                              ? Colors.green.withValues(alpha: 0.1)
                              : Colors.red.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12)),
                      child: Text(emp.employmentStatus,
                          style: TextStyle(
                              fontSize: 11,
                              color: emp.isActiveEmployee
                                  ? Colors.green
                                  : Colors.red))),
                ])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(settings.formatMoney(emp.totalSalary),
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.green.shade700)),
              Text('monthly_salary'.tr(),
                  style: TextStyle(
                      fontSize: 10,
                      color: isDark ? Colors.grey[400] : Colors.grey[600])),
            ]),
          ]),
          Row(children: [
            _buildInfoChip(
              Icons.calendar_today,
              '${emp.hireDate.year}/${emp.hireDate.month.toString().padLeft(2, '0')}/${emp.hireDate.day.toString().padLeft(2, '0')}',
              isDark,
            ),
            const SizedBox(width: 8),
            _buildInfoChip(Icons.business, emp.displayBranch, isDark),
            const SizedBox(width: 8),
            _buildInfoChip(Icons.badge, emp.employmentTypeAr, isDark),
          ]),
        ]),
      ),
    );
  }

  Widget _buildInfoChip(IconData icon, String text, bool isDark) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
            color: isDark ? Colors.grey[800] : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon,
              size: 14, color: isDark ? Colors.grey[400] : Colors.grey[600]),
          const SizedBox(width: 4),
          Flexible(
              child: Text(text,
                  style: TextStyle(
                      fontSize: 10,
                      color: isDark ? Colors.grey[300] : Colors.grey[700]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }

  Widget _buildStatsGrid(bool isDark, SettingsProvider settings) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.6,
      children: [
        _buildStatCard(
            'total_salaries'.tr(),
            settings.formatMoney(_totalSalaries),
            Icons.payments,
            Colors.blue,
            isDark),
        _buildStatCard(
            'total_advances'.tr(),
            settings.formatMoney(_totalAdvances),
            Icons.receipt,
            Colors.orange,
            isDark),
        _buildStatCard(
            'remaining_advances'.tr(),
            settings.formatMoney(_totalRemainingAdvances),
            Icons.pending,
            Colors.red,
            isDark),
        _buildStatCard('pending_installments'.tr(), '$_pendingInstallments',
            Icons.schedule, Colors.purple, isDark),
      ],
    );
  }

  Widget _buildStatCard(
      String label, String value, IconData icon, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.15 : 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3))),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 8),
            Text(value,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87)),
            Text(label,
                style: TextStyle(
                    fontSize: 10,
                    color: isDark ? Colors.grey[400] : Colors.grey[600])),
          ]),
    );
  }

  Widget _buildLastPayrolls(bool isDark, SettingsProvider settings) {
    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.history, color: Colors.blue, size: 20),
            const SizedBox(width: 8),
            Text('last_payrolls'.tr(),
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87))
          ]),
          const SizedBox(height: 12),
          ..._payrollHistory.take(3).map((p) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                    backgroundColor: Colors.blue.withValues(alpha: 0.1),
                    child: const Icon(Icons.payment,
                        color: Colors.blue, size: 18)),
                title: Text(p['payroll_number'] ?? '',
                    style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white : Colors.black87)),
                subtitle: Text(p['period_start'] ?? '',
                    style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.grey[400] : Colors.grey[600])),
                trailing: Text(
                    settings.formatMoney((p['net_salary'] ?? 0).toDouble()),
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade700)),
              )),
        ]),
      ),
    );
  }

  Widget _buildLastAdvances(bool isDark, SettingsProvider settings) {
    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.receipt, color: Colors.orange, size: 20),
            const SizedBox(width: 8),
            Text('last_advances'.tr(),
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87))
          ]),
          const SizedBox(height: 12),
          ..._advances.take(3).map((a) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                    backgroundColor: Colors.orange.withValues(alpha: 0.1),
                    child: const Icon(Icons.money,
                        color: Colors.orange, size: 18)),
                title: Text(a['type'] == 'advance' ? 'lbl_سلفة'.tr() : 'lbl_مشتريات'.tr(),
                    style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white : Colors.black87)),
                subtitle: Text(
                    '${'remaining'.tr()}: ${settings.formatMoney((a['remaining_amount'] ?? 0).toDouble())}',
                    style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.grey[400] : Colors.grey[600])),
                trailing: Text(
                    settings.formatMoney((a['amount'] ?? 0).toDouble()),
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade700)),
              )),
        ]),
      ),
    );
  }

  Widget _buildPayrollTab(bool isDark, SettingsProvider settings) {
    if (_payrollHistory.isEmpty) {
      return Center(
          child: Text('no_payroll_history'.tr(),
              style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600])));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _payrollHistory.length,
      itemBuilder: (context, index) {
        final p = _payrollHistory[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: ExpansionTile(
            leading: CircleAvatar(
                backgroundColor: Colors.blue.withValues(alpha: 0.1),
                child: const Icon(Icons.payment, color: Colors.blue, size: 18)),
            title: Text(p['payroll_number'] ?? '',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87)),
            subtitle: Text('${p['period_start']} → ${p['period_end']}',
                style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.grey[400] : Colors.grey[600])),
            trailing: Text(
                settings.formatMoney((p['net_salary'] ?? 0).toDouble()),
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Colors.green.shade700)),
            children: [
              Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    _payrollDetailRow(
                        'basic_salary'.tr(),
                        settings
                            .formatMoney((p['basic_salary'] ?? 0).toDouble()),
                        isDark),
                    _payrollDetailRow(
                        'allowances'.tr(),
                        settings.formatMoney((p['allowances'] ?? 0).toDouble()),
                        isDark),
                    _payrollDetailRow(
                        'bonus'.tr(),
                        settings.formatMoney((p['bonus'] ?? 0).toDouble()),
                        isDark),
                    _payrollDetailRow(
                        'deductions'.tr(),
                        '- ${settings.formatMoney((p['deductions'] ?? 0).toDouble())}',
                        isDark,
                        isRed: true),
                    _payrollDetailRow(
                        'advance_deductions'.tr(),
                        '- ${settings.formatMoney((p['advance_deductions'] ?? 0).toDouble())}',
                        isDark,
                        isRed: true),
                    _payrollDetailRow(
                        'social_insurance'.tr(),
                        '- ${settings.formatMoney((p['social_insurance_employee'] ?? 0).toDouble())}',
                        isDark,
                        isRed: true),
                    const Divider(),
                    _payrollDetailRow(
                        'net_salary'.tr(),
                        settings.formatMoney((p['net_salary'] ?? 0).toDouble()),
                        isDark,
                        isBold: true),
                  ]))
            ],
          ),
        );
      },
    );
  }

  Widget _payrollDetailRow(String label, String value, bool isDark,
      {bool isRed = false, bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label,
            style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[400] : Colors.grey[600])),
        Text(value,
            style: TextStyle(
                fontSize: 12,
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                color: isRed
                    ? Colors.red
                    : (isDark ? Colors.white : Colors.black87))),
      ]),
    );
  }

  Widget _buildAdvancesTab(bool isDark, Color pc, SettingsProvider settings) {
    if (_advances.isEmpty) {
      return Center(
          child: Text('no_advances'.tr(),
              style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600])));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _advances.length,
      itemBuilder: (context, index) {
        final a = _advances[index];
        final advanceInstallments =
            _installments.where((i) => i['advance_id'] == a['id']).toList();
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: ExpansionTile(
            leading: CircleAvatar(
                backgroundColor:
                    _getAdvanceStatusColor(a['status']).withValues(alpha: 0.1),
                child: Icon(Icons.receipt,
                    color: _getAdvanceStatusColor(a['status']), size: 18)),
            title: Text(
                a['type'] == 'advance'
                    ? '_pdf_fragment_0135'.tr()
                    : a['type'] == 'purchase'
                        ? '_pdf_fragment_0173'.tr()
                        : 'tr_local_35b0c8'.tr(),
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87)),
            subtitle:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  '${'amount'.tr()}: ${settings.formatMoney((a['amount'] ?? 0).toDouble())}',
                  style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.grey[400] : Colors.grey[600])),
              Row(children: [
                _buildStatusBadge(a['status']),
                if (a['installments_count'] != null) ...[
                  const SizedBox(width: 8),
                  Text('${a['installments_count']} ${'installments'.tr()}',
                      style: TextStyle(
                          fontSize: 10,
                          color: isDark ? Colors.grey[500] : Colors.grey[500]))
                ]
              ]),
            ]),
            trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                      settings
                          .formatMoney((a['remaining_amount'] ?? 0).toDouble()),
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.red.shade700)),
                  Text('remaining'.tr(),
                      style: TextStyle(
                          fontSize: 9,
                          color: isDark ? Colors.grey[500] : Colors.grey[500])),
                ]),
            children: [
              if (advanceInstallments.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('installments'.tr(),
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      isDark ? Colors.white : Colors.black87)),
                          const SizedBox(height: 8),
                          ...advanceInstallments.map((inst) => ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                    inst['status'] == 'paid'
                                        ? Icons.check_circle
                                        : Icons.schedule,
                                    color: inst['status'] == 'paid'
                                        ? Colors.green
                                        : Colors.orange,
                                    size: 18),
                                title: Text(
                                    '${'installment'.tr()} ${inst['installment_number']}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black87)),
                                subtitle: Text(
                                    inst['due_date']
                                            ?.toString()
                                            .substring(0, 10) ??
                                        '',
                                    style: TextStyle(
                                        fontSize: 10,
                                        color: isDark
                                            ? Colors.grey[500]
                                            : Colors.grey[500])),
                                trailing: Text(
                                    settings.formatMoney(
                                        (inst['amount'] ?? 0).toDouble()),
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: inst['status'] == 'paid'
                                            ? Colors.green
                                            : Colors.orange)),
                              )),
                        ])),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAccountTab(bool isDark, SettingsProvider settings) {
    if (_deductions.isEmpty && _statement == null) {
      return Center(
          child: Text('no_account_data'.tr(),
              style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600])));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        if (_deductions.isNotEmpty)
          Card(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.remove_circle,
                            color: Colors.red, size: 20),
                        const SizedBox(width: 8),
                        Text('deductions'.tr(),
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87))
                      ]),
                      const SizedBox(height: 12),
                      ..._deductions.map((d) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                                backgroundColor:
                                    Colors.red.withValues(alpha: 0.1),
                                child: const Icon(Icons.remove,
                                    color: Colors.red, size: 16)),
                            title: Text(d['name'] ?? '',
                                style: TextStyle(
                                    fontSize: 13,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87)),
                            subtitle: Text(
                                '${d['type'] == 'fixed' ? 'lbl_مبلغ_ثابت'.tr() : 'lbl_نسبة'.tr()} | ${d['is_active'] == true ? 'lbl_نشط'.tr() : 'lbl_غير_نشط'.tr()}',
                                style: TextStyle(
                                    fontSize: 10,
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey[600])),
                            trailing: Text(
                                '- ${settings.formatMoney((d['amount'] ?? 0).toDouble())}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.red)),
                          )),
                    ])),
          ),
        const SizedBox(height: 16),
        if (_statement != null)
          Card(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.account_balance,
                            color: Colors.blue, size: 20),
                        const SizedBox(width: 8),
                        Text('account_summary'.tr(),
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87))
                      ]),
                      const SizedBox(height: 12),
                      _payrollDetailRow('salary_account'.tr(),
                          _statement!['salary_account'] ?? '---', isDark),
                      _payrollDetailRow('advance_account'.tr(),
                          _statement!['advance_account'] ?? '---', isDark),
                      _payrollDetailRow('payable_account'.tr(),
                          _statement!['payable_account'] ?? '---', isDark),
                    ])),
          ),
      ]),
    );
  }

  Widget _buildStatusBadge(String? status) {
    Color color;
    String text;
    switch (status) {
      case 'approved':
        color = Colors.green;
        text = '_pdf_fragment_0174'.tr();
        break;
      case 'pending':
        color = Colors.orange;
        text = '_pdf_fragment_0175'.tr();
        break;
      case 'paid':
        color = Colors.blue;
        text = '_pdf_fragment_0171'.tr();
        break;
      case 'partially_paid':
        color = Colors.purple;
        text = '_pdf_fragment_0172'.tr();
        break;
      case 'rejected':
        color = Colors.red;
        text = '_pdf_fragment_0169'.tr();
        break;
      default:
        color = Colors.grey;
        text = status ?? '---';
    }
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8)),
        child: Text(text,
            style: TextStyle(
                fontSize: 9, color: color, fontWeight: FontWeight.bold)));
  }

  Color _getAdvanceStatusColor(String? status) {
    switch (status) {
      case 'approved':
        return Colors.green;
      case 'pending':
        return Colors.orange;
      case 'paid':
        return Colors.blue;
      case 'partially_paid':
        return Colors.purple;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}

// شاشة معاينة الطباعة
class _PrintPreviewScreen extends StatelessWidget {
  final Uint8List pdfBytes;
  final String fileName;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  const _PrintPreviewScreen(
      {required this.pdfBytes,
      required this.fileName,
      required this.onPrint,
      required this.onShare});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    return Scaffold(
      appBar: AppBar(
          title: Text('print_preview'.tr()),
          backgroundColor: pc,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
                icon: const Icon(Icons.share),
                onPressed: onShare,
                tooltip: 'share_pdf'.tr()),
            IconButton(
                icon: const Icon(Icons.print),
                onPressed: onPrint,
                tooltip: 'print'.tr()),
          ]),
      body: PdfPreview(
          build: (format) => pdfBytes,
          pdfFileName: fileName,
          canChangeOrientation: true,
          canChangePageFormat: true,
          canDebug: false,
          scrollViewDecoration: BoxDecoration(
              color: isDark ? Colors.grey[900] : Colors.grey[300])),
    );
  }
}
