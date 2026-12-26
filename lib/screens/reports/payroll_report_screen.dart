// lib/screens/reports/payroll_report_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/employee_service.dart';
import '../../services/auth_service.dart';
import '../../providers/settings_provider.dart';
import '../../models/employee_model.dart';
import '../../utils/theme_helper.dart';

class PayrollReportScreen extends StatefulWidget {
  const PayrollReportScreen({super.key});

  @override
  State<PayrollReportScreen> createState() => _PayrollReportScreenState();
}

class _PayrollReportScreenState extends State<PayrollReportScreen> {
  final EmployeeService _employeeService = EmployeeService();

  List<EmployeeModel> _employees = [];
  double _totalBasicSalaries = 0;
  double _totalAllowances = 0;
  double _totalBonus = 0;
  double _totalSocialInsurance = 0;
  double _totalAdvanceDeductions = 0;
  double _totalNetSalaries = 0;
  bool _isLoading = true;
  String? _error;
  DateTime _selectedDate = DateTime.now();
  double _bonusPercent = 0;
  double _socialInsurancePercent = 11;

  @override
  void initState() {
    super.initState();
    _loadPayrollData();
  }

  // ============================================================
  // 📊 تحميل بيانات الرواتب (من الموظفين مباشرة)
  // ============================================================
  Future<void> _loadPayrollData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId == null) throw Exception('company_not_found'.tr());

      final employees =
          await _employeeService.getEmployees(companyId, activeOnly: true);

      double totalBasic = 0, totalAllowances = 0, totalBonus = 0;
      double totalSocial = 0;
      double totalAdvances = 0, totalNet = 0;

      for (var employee in employees) {
        final basicSalary = employee.salary ?? 0;
        final allowances = employee.allowances ?? 0;
        final bonus = basicSalary * (_bonusPercent / 100);

        // التأمينات: حصة الموظف 40% وحصة الشركة 60%
        final socialEmployee =
            basicSalary * (_socialInsurancePercent / 100) * 0.4;
        final socialCompany =
            basicSalary * (_socialInsurancePercent / 100) * 0.6;

        // جلب خصومات شهرية
        double monthlyDeductions = 0;
        try {
          monthlyDeductions =
              await _employeeService.getEmployeeMonthlyDeductions(employee.id!);
        } catch (_) {}

        // جلب أقساط السلف
        double advanceDeduction = 0;
        try {
          advanceDeduction = await _employeeService
              .getEmployeeUnpaidInstallments(employee.id!);
        } catch (_) {}

        final totalEarnings = basicSalary + allowances + bonus;
        final totalDeduct =
            socialEmployee + monthlyDeductions + advanceDeduction;
        final netSalary = totalEarnings - totalDeduct;

        totalBasic += basicSalary;
        totalAllowances += allowances;
        totalBonus += bonus;
        totalSocial += socialEmployee + socialCompany;
        totalAdvances += advanceDeduction;
        totalNet += netSalary;
      }

      if (mounted) {
        setState(() {
          _employees = employees;
          _totalBasicSalaries = totalBasic;
          _totalAllowances = totalAllowances;
          _totalBonus = totalBonus;
          _totalSocialInsurance = totalSocial;
          _totalAdvanceDeductions = totalAdvances;
          _totalNetSalaries = totalNet;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // 💾 معالجة وتخزين كشف الرواتب
  // ============================================================
  Future<void> _processPayroll() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final settings = context.read<SettingsProvider>();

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
            Text('${'employee_count'.tr()}: ${_employees.length}',
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black87)),
            const SizedBox(height: 8),
            Text(
                '${'total_basic_salaries'.tr()}: ${settings.formatMoney(_totalBasicSalaries)}',
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black87)),
            Text(
                '${'total_allowances'.tr()}: ${settings.formatMoney(_totalAllowances + _totalBonus)}',
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black87)),
            Text(
                '${'total_social_insurance'.tr()}: ${settings.formatMoney(_totalSocialInsurance)}',
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black87)),
            if (_totalAdvanceDeductions > 0)
              Text(
                  '${'total_advance_deductions'.tr()}: ${settings.formatMoney(_totalAdvanceDeductions)}',
                  style: const TextStyle(color: Colors.orange)),
            const Divider(),
            Text(
                '${'net_payable'.tr()}: ${settings.formatMoney(_totalNetSalaries)}',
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
              child: Text('cancel'.tr())),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: pc),
            child: Text('confirm'.tr()),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      final userId = authService.currentUser?.id;
      final branchId = authService.currentBranchId;

      if (companyId == null || userId == null) {
        throw Exception('user_data_incomplete'.tr());
      }

      // ✅ استدعاء خدمة تخزين كشف الرواتب
      final result = await _employeeService.createPayrollRecord(
        companyId: companyId,
        branchId: branchId,
        periodStart: DateTime(_selectedDate.year, _selectedDate.month, 1),
        periodEnd: DateTime(_selectedDate.year, _selectedDate.month + 1, 0),
        employees: _employees,
        bonusPercent: _bonusPercent,
        socialInsurancePercent: _socialInsurancePercent,
        createdBy: userId,
      );

      if (mounted) {
        if (result['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                  '${'payroll_created_successfully'.tr()}: ${result['payroll_number']}'),
              backgroundColor: Colors.green,
            ),
          );
          _loadPayrollData();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(result['error'] ?? 'payroll_failed'.tr()),
                backgroundColor: Colors.red),
          );
          setState(() => _isLoading = false);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('${'error'.tr()}: $e'),
              backgroundColor: Colors.red),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  // ============================================================
  // 📅 اختيار التاريخ
  // ============================================================
  Future<void> _pickDate() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      locale: context.locale,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.fromSeed(
              seedColor: pc,
              brightness: isDark ? Brightness.dark : Brightness.light),
        ),
        child: child!,
      ),
    );
    if (date != null) setState(() => _selectedDate = date);
  }

  // ============================================================
  // ⚙️ إعدادات الرواتب
  // ============================================================
  void _showSettingsSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('payroll_settings'.tr(),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : pc)),
              const SizedBox(height: 16),
              Text('bonus_percent'.tr(),
                  style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.grey[400] : Colors.grey[600])),
              Slider(
                  value: _bonusPercent,
                  min: 0,
                  max: 50,
                  divisions: 50,
                  label: '${_bonusPercent.toStringAsFixed(0)}%',
                  activeColor: pc,
                  onChanged: (v) => setModalState(() => _bonusPercent = v)),
              Text('social_insurance_percent'.tr(),
                  style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.grey[400] : Colors.grey[600])),
              Slider(
                  value: _socialInsurancePercent,
                  min: 0,
                  max: 25,
                  divisions: 50,
                  label: '${_socialInsurancePercent.toStringAsFixed(1)}%',
                  activeColor: pc,
                  onChanged: (v) =>
                      setModalState(() => _socialInsurancePercent = v)),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _loadPayrollData();
                  },
                  style: ElevatedButton.styleFrom(
                      backgroundColor: pc,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12))),
                  child: Text('apply'.tr()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime d) {
    final locale = context.locale.languageCode;
    if (locale == 'ar') {
      return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }
    return '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
  }

  // ============================================================
  // 🏗️ واجهة المستخدم
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final settings = context.watch<SettingsProvider>();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('payroll_report'.tr()),
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
              icon: const Icon(Icons.settings, color: Colors.white),
              tooltip: 'payroll_settings'.tr(),
              onPressed: _showSettingsSheet),
          IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              tooltip: 'refresh'.tr(),
              onPressed: _loadPayrollData),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? Center(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                      const Icon(Icons.error_outline,
                          size: 64, color: Colors.red),
                      const SizedBox(height: 16),
                      Text(_error!, style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 16),
                      ElevatedButton(
                          onPressed: _loadPayrollData,
                          child: Text('retry'.tr())),
                    ]))
              : Column(children: [
                  _buildHeaderSummary(isDark, pc, settings),
                  Expanded(
                    child: _employees.isEmpty
                        ? Center(
                            child: Text('no_employees'.tr(),
                                style: TextStyle(
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey[600])))
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: _employees.length + 1,
                            itemBuilder: (context, index) {
                              if (index == _employees.length) {
                                return _buildTotalSummary(isDark, settings);
                              }
                              return _buildEmployeeRow(
                                  _employees[index], isDark, settings);
                            },
                          ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: isDark ? ThemeHelper.darkCard : Colors.white,
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black
                                  .withValues(alpha: isDark ? 0.2 : 0.05),
                              blurRadius: 10,
                              offset: const Offset(0, -5)),
                        ]),
                    child: SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: _isLoading ? null : _processPayroll,
                        icon: _isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.check_circle, size: 22),
                        label: Text(
                            _isLoading
                                ? 'processing'.tr()
                                : 'save_payroll'.tr(),
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade600,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            elevation: 4),
                      ),
                    ),
                  ),
                ]),
    );
  }

  Widget _buildHeaderSummary(bool isDark, Color pc, SettingsProvider settings) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
            colors: [pc, ThemeHelper.secondaryColor],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: pc.withValues(alpha: 0.3),
              blurRadius: 8,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('📊', style: TextStyle(fontSize: 28)),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('payroll_summary'.tr(),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(
                '${'month'.tr()}: ${_selectedDate.month}/${_selectedDate.year}',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8), fontSize: 13)),
          ]),
        ]),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _buildSummaryItem('employees'.tr(), '${_employees.length}',
              Icons.people, Colors.white),
          _buildSummaryItem(
              'total_salaries'.tr(),
              settings.formatMoney(_totalBasicSalaries),
              Icons.monetization_on,
              Colors.white),
          _buildSummaryItem(
              'net_payable'.tr(),
              settings.formatMoney(_totalNetSalaries),
              Icons.payments,
              Colors.greenAccent),
        ]),
        const SizedBox(height: 12),
        InkWell(
          onTap: _pickDate,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.calendar_today, color: Colors.white, size: 16),
              const SizedBox(width: 8),
              Text(_formatDate(_selectedDate),
                  style: const TextStyle(color: Colors.white, fontSize: 13)),
              const SizedBox(width: 4),
              const Icon(Icons.arrow_drop_down, color: Colors.white, size: 18),
            ]),
          ),
        ),
        if (_bonusPercent > 0) ...[
          const SizedBox(height: 8),
          Text(
              '${'bonus_percent'.tr()}: ${_bonusPercent.toStringAsFixed(0)}% | ${'social_insurance_percent'.tr()}: ${_socialInsurancePercent.toStringAsFixed(1)}%',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7), fontSize: 11)),
        ],
      ]),
    );
  }

  Widget _buildSummaryItem(
      String label, String value, IconData icon, Color color) {
    return Column(children: [
      Icon(icon, color: color, size: 24),
      const SizedBox(height: 6),
      Text(value,
          style: TextStyle(
              color: color, fontWeight: FontWeight.bold, fontSize: 16)),
      Text(label,
          style: TextStyle(color: color.withValues(alpha: 0.8), fontSize: 11)),
    ]);
  }

  Widget _buildEmployeeRow(
      EmployeeModel employee, bool isDark, SettingsProvider settings) {
    final basicSalary = employee.salary ?? 0;
    final allowances = employee.allowances ?? 0;
    final bonus = basicSalary * (_bonusPercent / 100);
    final socialInsurance = basicSalary * (_socialInsurancePercent / 100) * 0.4;
    final netSalary = basicSalary + allowances + bonus - socialInsurance;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: ThemeHelper.primaryColor,
          child: Text(
              employee.firstName.isNotEmpty
                  ? employee.firstName[0].toUpperCase()
                  : '?',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold)),
        ),
        title: Text(employee.fullName,
            style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: isDark ? Colors.white : Colors.black87)),
        subtitle: Row(children: [
          Text(employee.code,
              style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey[400] : Colors.grey[600])),
          if (employee.branchName != null) ...[
            const SizedBox(width: 8),
            Icon(Icons.store,
                size: 12, color: isDark ? Colors.grey[500] : Colors.grey[500]),
            const SizedBox(width: 2),
            Text(employee.branchName!,
                style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.grey[500] : Colors.grey[600])),
          ],
        ]),
        trailing: Text(settings.formatMoney(netSalary),
            style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: Colors.green.shade700)),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(children: [
              _buildDetailRow('basic_salary_label'.tr(),
                  settings.formatMoney(basicSalary), isDark),
              if (allowances > 0)
                _buildDetailRow('allowances_label'.tr(),
                    settings.formatMoney(allowances), isDark),
              if (bonus > 0)
                _buildDetailRow(
                    'bonus_label'.tr(), settings.formatMoney(bonus), isDark),
              _buildDetailRow('social_insurance'.tr(),
                  '- ${settings.formatMoney(socialInsurance)}', isDark,
                  isRed: true),
              const Divider(),
              _buildDetailRow('net_salary_label'.tr(),
                  settings.formatMoney(netSalary), isDark,
                  isBold: true),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, bool isDark,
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

  Widget _buildTotalSummary(bool isDark, SettingsProvider settings) {
    return Container(
      margin: const EdgeInsets.only(top: 16, bottom: 32),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: ThemeHelper.primaryColor.withValues(alpha: 0.5), width: 2),
      ),
      child: Column(children: [
        Text('📊 ${'final_summary'.tr()}',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: ThemeHelper.primaryColor)),
        const SizedBox(height: 16),
        _buildTotalRow('total_employees'.tr(), '${_employees.length}', isDark),
        _buildTotalRow('total_basic_salaries'.tr(),
            settings.formatMoney(_totalBasicSalaries), isDark),
        _buildTotalRow('total_allowances_bonus'.tr(),
            settings.formatMoney(_totalAllowances + _totalBonus), isDark),
        _buildTotalRow('total_social_insurance'.tr(),
            settings.formatMoney(_totalSocialInsurance), isDark,
            isRed: true),
        if (_totalAdvanceDeductions > 0)
          _buildTotalRow('total_advance_deductions'.tr(),
              settings.formatMoney(_totalAdvanceDeductions), isDark,
              isRed: true),
        const Divider(height: 24),
        _buildTotalRow(
            'net_payable'.tr(), settings.formatMoney(_totalNetSalaries), isDark,
            isBold: true, isLarge: true),
      ]),
    );
  }

  Widget _buildTotalRow(String label, String value, bool isDark,
      {bool isRed = false, bool isBold = false, bool isLarge = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label,
            style: TextStyle(
                fontSize: isLarge ? 16 : 13,
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                color: isDark ? Colors.grey[400] : Colors.grey[600])),
        Text(value,
            style: TextStyle(
                fontSize: isLarge ? 18 : 14,
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                color: isRed
                    ? Colors.red
                    : (isDark ? Colors.white : Colors.black87))),
      ]),
    );
  }
}
