// lib/screens/cost_centers/cost_center_form_screen.dart
// ============================================================
// 📊 شاشة إضافة/تعديل مركز التكلفة
// ============================================================

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../models/cost_center_model.dart';
import '../../services/cost_center_service.dart';
import '../../services/auth_service.dart';
import '../../services/period_service.dart';
import '../../services/branch_service.dart';
import '../../utils/theme_helper.dart';

class CostCenterFormScreen extends StatefulWidget {
  final CostCenterModel? costCenter;
  final VoidCallback? onSaved;

  const CostCenterFormScreen({
    super.key,
    this.costCenter,
    this.onSaved,
  });

  @override
  State<CostCenterFormScreen> createState() => _CostCenterFormScreenState();
}

class _CostCenterFormScreenState extends State<CostCenterFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final CostCenterService _costCenterService = CostCenterService();
  final PeriodService _periodService = PeriodService();
  final BranchService _branchService = BranchService();

  bool _isLoading = false;
  String? _companyId;
  List<CostCenterModel> _parentCostCenters = [];
  List<dynamic> _branches = [];
  List<dynamic> _periods = [];
  String? _selectedParentId;
  String? _selectedBranchId;
  String? _selectedPeriodId;
  String? _selectedType;

  // ✅ Controllers
  final _codeController = TextEditingController();
  final _nameController = TextEditingController();
  final _nameArController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _budgetController = TextEditingController();
  final _spentAmountController = TextEditingController();

  final List<String> _costCenterTypes = [
    'operational',
    'project',
    'department',
    'service',
  ];

  @override
  void initState() {
    super.initState();
    _loadData();

    if (widget.costCenter != null) {
      _fillForm();
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _nameArController.dispose();
    _descriptionController.dispose();
    _budgetController.dispose();
    _spentAmountController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();

      if (_companyId == null) return;

      // جلب مراكز التكلفة الأب
      _parentCostCenters = await _costCenterService.getCostCenters(
        _companyId!,
        includeInactive: true,
      );

      // جلب الفروع
      _branches = await _branchService.getBranches(_companyId!);

      // جلب الفترات
      _periods = await _periodService.getPeriods(_companyId!);

      // إزالة المركز الحالي من قائمة الآباء (لتجنب self-reference)
      if (widget.costCenter != null) {
        _parentCostCenters.removeWhere(
          (c) => c.id == widget.costCenter!.id,
        );
      }
    } catch (e) {
      debugPrint('❌ Error loading data: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _fillForm() {
    final center = widget.costCenter!;
    _codeController.text = center.code;
    _nameController.text = center.name;
    _nameArController.text = center.nameAr ?? '';
    _descriptionController.text = center.description ?? '';
    _selectedParentId = center.parentCostCenterId;
    _selectedBranchId = center.branchId;
    _selectedPeriodId = center.periodId;
    _selectedType = center.costCenterType;
    _budgetController.text = center.budget.toStringAsFixed(2);
    _spentAmountController.text = center.spentAmount.toStringAsFixed(2);
  }

  Future<void> _saveCostCenter() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final isEdit = widget.costCenter != null;

      if (isEdit) {
        // ✅ إصلاح: استخدام updateCostCenter بالشكل الصحيح
        final updateData = {
          'code': _codeController.text.trim(),
          'name': _nameController.text.trim(),
          'name_ar': _nameArController.text.trim().isNotEmpty
              ? _nameArController.text.trim()
              : null,
          'description': _descriptionController.text.trim().isNotEmpty
              ? _descriptionController.text.trim()
              : null,
          'parent_cost_center_id': _selectedParentId,
          'branch_id': _selectedBranchId,
          'cost_center_type': _selectedType,
          'budget': double.tryParse(_budgetController.text) ?? 0,
          'spent_amount': double.tryParse(_spentAmountController.text) ?? 0,
          'period_id': _selectedPeriodId,
          'updated_at': DateTime.now().toIso8601String(),
        };

        final success = await _costCenterService.updateCostCenter(
          widget.costCenter!.id!,
          updateData,
        );

        if (success != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('lbl_تم_تحديث_مركز_التكلفة_بنجاح'.tr()),
              backgroundColor: Colors.green,
            ),
          );
          widget.onSaved?.call();
          Navigator.pop(context, true);
        }
      } else {
        // ✅ إضافة مركز جديد
        final success = await _costCenterService.createCostCenter(
          companyId: _companyId!,
          code: _codeController.text.trim(),
          name: _nameController.text.trim(),
          nameAr: _nameArController.text.trim().isNotEmpty
              ? _nameArController.text.trim()
              : null,
          description: _descriptionController.text.trim().isNotEmpty
              ? _descriptionController.text.trim()
              : null,
          parentCostCenterId: _selectedParentId,
          branchId: _selectedBranchId,
          costCenterType: _selectedType,
          budget: double.tryParse(_budgetController.text) ?? 0,
          periodId: _selectedPeriodId,
          createdBy: null,
        );

        if (success != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('lbl_تم_إضافة_مركز_التكلفة_بنجاح'.tr()),
              backgroundColor: Colors.green,
            ),
          );
          widget.onSaved?.call();
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('lbl_خطأ'.tr(args: [e.toString()])),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final isEdit = widget.costCenter != null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          isEdit ? 'cost_center_edit_title'.tr() : 'cost_center_add_title'.tr(),
        ),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          if (isEdit)
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.white),
              onPressed: _showDeleteConfirmation,
              tooltip: 'cost_center_delete_action'.tr(),
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildBasicInfoSection(isDark),
                    const SizedBox(height: 24),
                    _buildParentSection(isDark),
                    const SizedBox(height: 24),
                    _buildBudgetSection(isDark),
                    const SizedBox(height: 24),
                    _buildActionsSection(pc),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildBasicInfoSection(bool isDark) {
    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'cost_center_basic_information'.tr(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            // ✅ الكود
            TextFormField(
              controller: _codeController,
              decoration: InputDecoration(
                labelText: 'cost_center_code_label'.tr(),
                hintText: 'example_cost_center_code'.tr(),
                prefixIcon: const Icon(Icons.code),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'enter_code_required'.tr();
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            // ✅ الاسم (إنجليزي)
            TextFormField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'name_en'.tr(),
                hintText: 'example_main_cost_center'.tr(),
                prefixIcon: const Icon(Icons.text_fields),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'enter_name_required'.tr();
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            // ✅ الاسم (عربي)
            TextFormField(
              controller: _nameArController,
              decoration: InputDecoration(
                labelText: 'name_ar'.tr(),
                hintText: 'example_cost_center_name'.tr(),
                prefixIcon: const Icon(Icons.text_fields),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // ✅ الوصف
            TextFormField(
              controller: _descriptionController,
              decoration: InputDecoration(
                labelText: 'cost_center_description_label'.tr(),
                hintText: 'cost_center_short_description'.tr(),
                prefixIcon: const Icon(Icons.description),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              maxLines: 3,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildParentSection(bool isDark) {
    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'hierarchy_and_linking'.tr(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            // ✅ المركز الأب
            DropdownButtonFormField<String>(
              initialValue: _selectedParentId,
              hint: Text('select_parent_optional'.tr()),
              decoration: InputDecoration(
                labelText: 'cost_center_parent_label'.tr(),
                prefixIcon: const Icon(Icons.account_tree),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              items: [
                DropdownMenuItem<String>(
                  value: null,
                  child: Text('lbl_بدون_أب'.tr()),
                ),
                ..._parentCostCenters.map((center) {
                  return DropdownMenuItem<String>(
                    value: center.id,
                    child: Text('${center.code} - ${center.displayName}'),
                  );
                }),
              ],
              onChanged: (value) {
                setState(() => _selectedParentId = value);
              },
            ),
            const SizedBox(height: 16),
            // ✅ الفرع
            DropdownButtonFormField<String>(
              initialValue: _selectedBranchId,
              hint: Text('select_branch_optional'.tr()),
              decoration: InputDecoration(
                labelText: 'branch'.tr(),
                prefixIcon: const Icon(Icons.business),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              items: [
                DropdownMenuItem<String>(
                  value: null,
                  child: Text('lbl_بدون_فرع'.tr()),
                ),
                ..._branches.map((branch) {
                  return DropdownMenuItem<String>(
                    value: branch.id,
                    child: Text(branch.displayName ?? branch.name),
                  );
                }),
              ],
              onChanged: (value) {
                setState(() => _selectedBranchId = value);
              },
            ),
            const SizedBox(height: 16),
            // ✅ النوع
            DropdownButtonFormField<String>(
              initialValue: _selectedType,
              hint: Text('select_type_optional'.tr()),
              decoration: InputDecoration(
                labelText: 'cost_center_type'.tr(),
                prefixIcon: const Icon(Icons.category),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              items: [
                DropdownMenuItem<String>(
                  value: null,
                  child: Text('lbl_بدون_نوع'.tr()),
                ),
                ..._costCenterTypes.map((type) {
                  return DropdownMenuItem<String>(
                    value: type,
                    child: Text(_getTypeName(type)),
                  );
                }),
              ],
              onChanged: (value) {
                setState(() => _selectedType = value);
              },
            ),
            const SizedBox(height: 16),
            // ✅ الفترة المالية
            DropdownButtonFormField<String>(
              initialValue: _selectedPeriodId,
              hint: Text('select_period_optional'.tr()),
              decoration: InputDecoration(
                labelText: 'filter_report_period'.tr(),
                prefixIcon: const Icon(Icons.calendar_today),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              items: [
                DropdownMenuItem<String>(
                  value: null,
                  child: Text('lbl_بدون_فترة'.tr()),
                ),
                ..._periods.map((period) {
                  return DropdownMenuItem<String>(
                    value: period.id,
                    child: Text(period.periodName),
                  );
                }),
              ],
              onChanged: (value) {
                setState(() => _selectedPeriodId = value);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBudgetSection(bool isDark) {
    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'cost_center_budget_label'.tr(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            // ✅ الميزانية
            TextFormField(
              controller: _budgetController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'allocated_budget'.tr(),
                hintText: '000',
                prefixIcon: const Icon(Icons.attach_money),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              validator: (value) {
                if (value != null && value.trim().isNotEmpty) {
                  if (double.tryParse(value) == null) {
                    return 'enter_valid_integer'.tr();
                  }
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            // ✅ المبلغ المنفق (للإضافة فقط)
            if (widget.costCenter != null) ...[
              TextFormField(
                controller: _spentAmountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'amount_spent'.tr(),
                  hintText: '000',
                  prefixIcon: const Icon(Icons.money_off),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                validator: (value) {
                  if (value != null && value.trim().isNotEmpty) {
                    if (double.tryParse(value) == null) {
                      return 'enter_valid_integer'.tr();
                    }
                  }
                  return null;
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActionsSection(Color pc) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              side: BorderSide(color: pc),
            ),
            child: Text('cost_center_cancel'.tr()),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: ElevatedButton(
            onPressed: _isLoading ? null : _saveCostCenter,
            style: ElevatedButton.styleFrom(
              backgroundColor: pc,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    widget.costCenter != null ? 'cost_center_update'.tr() : 'cost_center_add_action'.tr(),
                  ),
          ),
        ),
      ],
    );
  }

  void _showDeleteConfirmation() {
    final parentNavigator = Navigator.of(context);
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('delete_cost_center'.tr()),
        content: Text('confirm_delete_cost_center'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('cost_center_cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              final success = await _costCenterService.deleteCostCenter(
                widget.costCenter!.id!,
              );
              if (success && mounted) {
                scaffoldMessenger.showSnackBar(
                  SnackBar(
                    content: Text('lbl_تم_الحذف_بنجاح'.tr()),
                    backgroundColor: Colors.green,
                  ),
                );
                widget.onSaved?.call();
                parentNavigator.pop(true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text('cost_center_delete_action'.tr()),
          ),
        ],
      ),
    );
  }

  String _getTypeName(String type) {
    switch (type) {
      case 'operational':
        return 'tr_local_dfd45d'.tr();
      case 'project':
        return 'tr_local_4c8482'.tr();
      case 'department':
        return 'tr_local_14a8ee'.tr();
      case 'service':
        return 'tr_local_7e27fd'.tr();
      default:
        return type;
    }
  }
}
