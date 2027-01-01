// lib/screens/employees/employee_advances_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/employee_service.dart';
import '../../services/auth_service.dart';
import '../../providers/settings_provider.dart';
import '../../models/employee_model.dart';
import '../../models/employee_advance_model.dart';
import '../../utils/theme_helper.dart';

class EmployeeAdvancesScreen extends StatefulWidget {
  final EmployeeModel employee;

  const EmployeeAdvancesScreen({super.key, required this.employee});

  @override
  State<EmployeeAdvancesScreen> createState() => _EmployeeAdvancesScreenState();
}

class _EmployeeAdvancesScreenState extends State<EmployeeAdvancesScreen> {
  final EmployeeService _employeeService = EmployeeService();

  List<EmployeeAdvanceModel> _advances = [];
  double _totalRemaining = 0;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAdvances();
  }

  Future<void> _loadAdvances() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final advances =
          await _employeeService.getEmployeeAdvances(widget.employee.id!);
      final total =
          await _employeeService.getEmployeeTotalAdvances(widget.employee.id!);

      if (mounted) {
        setState(() {
          _advances = advances.map((a) {
            return EmployeeAdvanceModel.fromJson(a);
          }).toList();
          _totalRemaining = total;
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

  /// 🆕 الحصول على رمز العملة من إعدادات النظام
  String _getCurrencySymbol() {
    try {
      final settings = context.read<SettingsProvider>();
      return settings.currencySymbol;
    } catch (_) {
      return '\$'; // افتراضي
    }
  }

  /// 🆕 تنسيق المبلغ مع العملة
  String _formatAmount(double amount) {
    try {
      final settings = context.read<SettingsProvider>();
      return settings.formatMoney(amount);
    } catch (_) {
      return '${amount.toStringAsFixed(2)} ${widget.employee.salaryCurrency ?? '\$'}';
    }
  }

  // ============================================================
  // 🆕 إنشاء سلفة جديدة
  // ============================================================
  Future<void> _showAddAdvanceSheet() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final currencySymbol = _getCurrencySymbol();

    final amountController = TextEditingController();
    final installmentsController = TextEditingController(text: '1');
    final descriptionController = TextEditingController();
    String selectedType = 'advance';

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return DraggableScrollableSheet(
            initialChildSize: 0.7,
            maxChildSize: 0.9,
            minChildSize: 0.5,
            expand: false,
            builder: (context, scrollController) {
              final parsedAmount = double.tryParse(amountController.text) ?? 0;
              final parsedInstallments =
                  int.tryParse(installmentsController.text) ?? 1;
              final installmentValue = parsedInstallments > 0
                  ? parsedAmount / parsedInstallments
                  : 0.0;

              return SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // مقبض
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.grey[700] : Colors.grey[300],
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // العنوان
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.orange
                                .withValues(alpha: isDark ? 0.3 : 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.money_off,
                              color: Colors.orange, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'new_advance'.tr(),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : pc,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close,
                              color: isDark ? Colors.grey[400] : Colors.grey),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // نوع السلفة
                    Text('advance_type'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color:
                            isDark ? const Color(0xFF2C2C2C) : Colors.grey[100],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () =>
                                  setModalState(() => selectedType = 'advance'),
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: selectedType == 'advance'
                                      ? Colors.orange
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  children: [
                                    Icon(Icons.payments,
                                        color: selectedType == 'advance'
                                            ? Colors.white
                                            : Colors.orange),
                                    const SizedBox(height: 4),
                                    Text('cash_advance'.tr(),
                                        style: TextStyle(
                                            color: selectedType == 'advance'
                                                ? Colors.white
                                                : (isDark
                                                    ? Colors.white70
                                                    : Colors.black54),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setModalState(
                                  () => selectedType = 'purchase'),
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: selectedType == 'purchase'
                                      ? Colors.blue
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  children: [
                                    Icon(Icons.shopping_cart,
                                        color: selectedType == 'purchase'
                                            ? Colors.white
                                            : Colors.blue),
                                    const SizedBox(height: 4),
                                    Text('purchase_on_credit'.tr(),
                                        style: TextStyle(
                                            color: selectedType == 'purchase'
                                                ? Colors.white
                                                : (isDark
                                                    ? Colors.white70
                                                    : Colors.black54),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // المبلغ
                    Text('amount'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: amountController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87),
                      onChanged: (_) => setModalState(() {}),
                      decoration: InputDecoration(
                        hintText: 'enter_amount'.tr(),
                        prefixIcon: Icon(Icons.monetization_on,
                            color: isDark ? Colors.grey[400] : pc),
                        suffixText: currencySymbol,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        filled: true,
                        fillColor:
                            isDark ? const Color(0xFF2C2C2C) : Colors.white,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // عدد الأقساط
                    Text('installments_count'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('installments_hint'.tr(),
                        style: TextStyle(
                            fontSize: 11,
                            color:
                                isDark ? Colors.grey[500] : Colors.grey[600])),
                    const SizedBox(height: 8),
                    TextField(
                      controller: installmentsController,
                      keyboardType: TextInputType.number,
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87),
                      onChanged: (_) => setModalState(() {}),
                      decoration: InputDecoration(
                        hintText: '1',
                        prefixIcon: Icon(Icons.repeat,
                            color: isDark ? Colors.grey[400] : pc),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        filled: true,
                        fillColor:
                            isDark ? const Color(0xFF2C2C2C) : Colors.white,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // الوصف
                    Text('description'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: descriptionController,
                      maxLines: 3,
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87),
                      decoration: InputDecoration(
                        hintText: 'advance_description_hint'.tr(),
                        prefixIcon: Icon(Icons.description,
                            color: isDark ? Colors.grey[400] : pc),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        filled: true,
                        fillColor:
                            isDark ? const Color(0xFF2C2C2C) : Colors.white,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // معلومات مساعدة
                    if (amountController.text.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blue
                              .withValues(alpha: isDark ? 0.2 : 0.05),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('summary'.tr(),
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blue)),
                            const SizedBox(height: 8),
                            _buildSummaryRow('total_amount'.tr(),
                                '$currencySymbol ${parsedAmount.toStringAsFixed(2)}'),
                            if (parsedInstallments > 1) ...[
                              _buildSummaryRow('installment_amount'.tr(),
                                  '$currencySymbol ${installmentValue.toStringAsFixed(2)} / ${'month'.tr()}'),
                              _buildSummaryRow('duration'.tr(),
                                  '$parsedInstallments ${'months'.tr()}'),
                            ],
                            const SizedBox(height: 8),
                            Text('max_deduction_note'.tr(),
                                style: TextStyle(
                                    fontSize: 11, color: Colors.orange[700])),
                          ],
                        ),
                      ),

                    const SizedBox(height: 24),

                    // أزرار
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text('cancel'.tr()),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              final amount =
                                  double.tryParse(amountController.text);
                              if (amount == null || amount <= 0) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('enter_valid_amount'.tr()),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                                return;
                              }
                              Navigator.pop(context, {
                                'type': selectedType,
                                'amount': amount,
                                'installments': parsedInstallments,
                                'description':
                                    descriptionController.text.trim().isEmpty
                                        ? null
                                        : descriptionController.text.trim(),
                              });
                            },
                            icon: const Icon(Icons.check),
                            label: Text('create_advance'.tr(),
                                style: const TextStyle(fontSize: 16)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.orange,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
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

    if (result != null && mounted) {
      await _createAdvance(result);
    }
  }

  Future<void> _createAdvance(Map<String, dynamic> data) async {
    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      final userId = authService.currentUser?.id;

      if (companyId == null || userId == null) {
        throw Exception('user_data_incomplete'.tr());
      }

      final result = await _employeeService.createEmployeeAdvance(
        companyId: companyId,
        employeeId: widget.employee.id!,
        type: data['type'],
        amount: data['amount'],
        createdBy: userId,
        description: data['description'],
        installmentsCount: data['installments'],
      );

      if (mounted) {
        if (result['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('advance_created'.tr()),
              backgroundColor: Colors.green,
            ),
          );
          _loadAdvances();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result['error'] ?? 'advance_failed'.tr()),
              backgroundColor: Colors.red,
            ),
          );
          setState(() => _isLoading = false);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  // ============================================================
  // ✅ موافقة على سلفة
  // ============================================================
  Future<void> _approveAdvance(EmployeeAdvanceModel advance) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('approve_advance'.tr()),
        content:
            Text('confirm_approve_advance'.tr(args: [advance.formattedAmount])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            child: Text('approve'.tr()),
          ),
        ],
      ),
    );

    if (confirm == true && advance.id != null && mounted) {
      final authService = Provider.of<AuthService>(context, listen: false);
      final userId = authService.currentUser?.id ?? '';
      final success =
          await _employeeService.approveAdvance(advance.id!, userId);

      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('advance_approved'.tr()),
                backgroundColor: Colors.green),
          );
          _loadAdvances();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('approve_failed'.tr()),
                backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  // ============================================================
  // ❌ رفض سلفة
  // ============================================================
  Future<void> _rejectAdvance(EmployeeAdvanceModel advance) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('reject_advance'.tr()),
        content:
            Text('confirm_reject_advance'.tr(args: [advance.formattedAmount])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text('reject'.tr()),
          ),
        ],
      ),
    );

    if (confirm == true && advance.id != null && mounted) {
      final authService = Provider.of<AuthService>(context, listen: false);
      final userId = authService.currentUser?.id ?? '';
      final success = await _employeeService.rejectAdvance(advance.id!, userId);

      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('advance_rejected'.tr()),
                backgroundColor: Colors.orange),
          );
          _loadAdvances();
        }
      }
    }
  }

  // ============================================================
  // 📋 عرض تفاصيل السلفة
  // ============================================================
  void _showAdvanceDetails(EmployeeAdvanceModel advance) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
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
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _getStatusColor(advance.status)
                            .withValues(alpha: isDark ? 0.3 : 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(_getStatusIcon(advance.status),
                          color: _getStatusColor(advance.status), size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        advance.typeNameAr,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color:
                              isDark ? Colors.white : ThemeHelper.primaryColor,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close,
                          color: isDark ? Colors.grey[400] : Colors.grey),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ]),
                  const SizedBox(height: 20),
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      children: [
                        _buildDetailCard(
                            'advance_info'.tr(),
                            [
                              _buildDetailRow(
                                  'status'.tr(),
                                  advance.statusNameAr,
                                  _getStatusColor(advance.status)),
                              _buildDetailRow('total_amount'.tr(),
                                  _formatAmount(advance.amount)),
                              _buildDetailRow('remaining_amount'.tr(),
                                  _formatAmount(advance.remainingAmount)),
                              _buildDetailRow('paid_amount'.tr(),
                                  _formatAmount(advance.paidAmount)),
                              _buildDetailRow('paid_percentage'.tr(),
                                  '${advance.paidPercentage.toStringAsFixed(1)}%'),
                            ],
                            isDark),
                        if (advance.installmentsCount != null &&
                            advance.installmentsCount! > 1) ...[
                          const SizedBox(height: 12),
                          _buildDetailCard(
                              'installments_info'.tr(),
                              [
                                _buildDetailRow('installments_count'.tr(),
                                    '${advance.installmentsCount} ${'installments'.tr()}'),
                                _buildDetailRow(
                                    'installment_amount'.tr(),
                                    advance.installmentAmount != null
                                        ? _formatAmount(
                                            advance.installmentAmount!)
                                        : '-'),
                                if (advance.dueDate != null)
                                  _buildDetailRow('next_due_date'.tr(),
                                      _formatDate(advance.dueDate!)),
                              ],
                              isDark),
                        ],
                        if (advance.description != null &&
                            advance.description!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _buildDetailCard(
                              'description'.tr(),
                              [
                                Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Text(advance.description!,
                                      style: TextStyle(
                                          color: isDark
                                              ? Colors.white70
                                              : Colors.black87)),
                                ),
                              ],
                              isDark),
                        ],
                        if (advance.installments != null &&
                            advance.installments!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _buildDetailCard(
                              'installments'.tr(),
                              [
                                ...advance.installments!.map((inst) => ListTile(
                                      dense: true,
                                      leading: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: inst.isPaid
                                              ? Colors.green
                                              : (inst.isOverdue
                                                  ? Colors.red
                                                  : Colors.grey),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Icon(
                                          inst.isPaid
                                              ? Icons.check
                                              : (inst.isOverdue
                                                  ? Icons.warning
                                                  : Icons.schedule),
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                      ),
                                      title: Text(
                                          '${'installment'.tr()} #${inst.installmentNumber}'),
                                      subtitle: Text(inst.formattedDueDate),
                                      trailing: Text(
                                        _formatAmount(inst.amount),
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: inst.isPaid
                                              ? Colors.green
                                              : (inst.isOverdue
                                                  ? Colors.red
                                                  : null),
                                        ),
                                      ),
                                    )),
                              ],
                              isDark),
                        ],
                      ],
                    ),
                  ),
                  // أزرار الإجراءات
                  if (advance.isPending) ...[
                    const SizedBox(height: 16),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            _rejectAdvance(advance);
                          },
                          icon: const Icon(Icons.close, color: Colors.red),
                          label: Text('reject'.tr(),
                              style: const TextStyle(color: Colors.red)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.red),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            _approveAdvance(advance);
                          },
                          icon: const Icon(Icons.check, color: Colors.white),
                          label: Text('approve'.tr(),
                              style: const TextStyle(color: Colors.white)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ]),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ============================================================
  // 🎨 دوال مساعدة للعرض
  // ============================================================
  Color _getStatusColor(String status) {
    switch (status) {
      case 'approved':
        return Colors.blue;
      case 'partially_paid':
        return Colors.orange;
      case 'paid':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'approved':
        return Icons.check_circle;
      case 'partially_paid':
        return Icons.hourglass_top;
      case 'paid':
        return Icons.check_circle_outline;
      case 'rejected':
        return Icons.cancel;
      default:
        return Icons.schedule;
    }
  }

  String _formatDate(DateTime d) {
    final locale = context.locale.languageCode;
    if (locale == 'ar') {
      return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }
    return '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
  }

  Widget _buildDetailCard(String title, List<Widget> children, bool isDark) {
    return Card(
      color: isDark ? const Color(0xFF2C2C2C) : Colors.grey[50],
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isDark ? Colors.white : Colors.black87)),
            const Divider(),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, [Color? valueColor]) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: valueColor ?? Colors.black87)),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.blue)),
          Text(value,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.employee;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('employee_advances'.tr()),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddAdvanceSheet,
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text('new_advance'.tr()),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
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
                        onPressed: _loadAdvances,
                        child: Text('retry'.tr()),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    // ملخص السلف
                    Container(
                      margin: const EdgeInsets.all(16),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            _totalRemaining > 0 ? Colors.orange : Colors.green,
                            (_totalRemaining > 0 ? Colors.orange : Colors.green)
                                .withValues(alpha: 0.7),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surface,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              _totalRemaining > 0
                                  ? Icons.money_off
                                  : Icons.check_circle,
                              color: Colors.white,
                              size: 32,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  e.fullName,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _totalRemaining > 0
                                      ? 'total_remaining_advances'.tr()
                                      : 'no_pending_advances'.tr(),
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            _formatAmount(_totalRemaining),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // قائمة السلف
                    Expanded(
                      child: _advances.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.receipt_long,
                                      size: 64,
                                      color: isDark
                                          ? Colors.grey[600]
                                          : Colors.grey[400]),
                                  const SizedBox(height: 16),
                                  Text('no_advances'.tr(),
                                      style: TextStyle(
                                          fontSize: 16,
                                          color: isDark
                                              ? Colors.grey[400]
                                              : Colors.grey[600])),
                                  const SizedBox(height: 8),
                                  Text('create_first_advance'.tr(),
                                      style: TextStyle(
                                          fontSize: 13,
                                          color: isDark
                                              ? Colors.grey[500]
                                              : Colors.grey[500])),
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: _advances.length,
                              itemBuilder: (context, index) {
                                final advance = _advances[index];
                                return _buildAdvanceCard(advance, isDark);
                              },
                            ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildAdvanceCard(EmployeeAdvanceModel advance, bool isDark) {
    final statusColor = _getStatusColor(advance.status);
    final statusIcon = _getStatusIcon(advance.status);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: () => _showAdvanceDetails(advance),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(statusIcon, color: statusColor, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          advance.typeNameAr,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          advance.statusNameAr,
                          style: TextStyle(fontSize: 12, color: statusColor),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _formatAmount(advance.amount),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      if (advance.remainingAmount > 0 && !advance.isFullyPaid)
                        Text(
                          '${'remaining'.tr()}: ${_formatAmount(advance.remainingAmount)}',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.orange[700],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              // شريط التقدم
              if (advance.amount > 0 && advance.paidAmount > 0) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: advance.paidAmount / advance.amount,
                    backgroundColor:
                        isDark ? Colors.grey[800] : Colors.grey[200],
                    valueColor: AlwaysStoppedAnimation<Color>(
                      advance.isFullyPaid ? Colors.green : Colors.orange,
                    ),
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${advance.paidPercentage.toStringAsFixed(0)}% ${'paid'.tr()}',
                  style: TextStyle(
                      fontSize: 10,
                      color: isDark ? Colors.grey[500] : Colors.grey[600]),
                ),
              ],
              // أزرار الإجراءات للسلف المعلقة
              if (advance.isPending) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: () => _rejectAdvance(advance),
                      icon:
                          const Icon(Icons.close, size: 16, color: Colors.red),
                      label: Text('reject'.tr(),
                          style:
                              const TextStyle(color: Colors.red, fontSize: 12)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: () => _approveAdvance(advance),
                      icon: const Icon(Icons.check,
                          size: 16, color: Colors.white),
                      label: Text('approve'.tr(),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                      ),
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
}
