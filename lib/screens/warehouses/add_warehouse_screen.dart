// lib/screens/warehouses/add_warehouse_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/warehouse_service.dart';
import '../../services/branch_service.dart';
import '../../models/warehouse_model.dart';
import '../../models/branch_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';

class AddWarehouseScreen extends StatefulWidget {
  const AddWarehouseScreen({super.key});

  @override
  State<AddWarehouseScreen> createState() => _AddWarehouseScreenState();
}

class _AddWarehouseScreenState extends State<AddWarehouseScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _managerNameController = TextEditingController();
  final _phoneController = TextEditingController();

  String? _selectedCompanyId;
  String? _selectedBranchId;
  List<BranchModel> _branches = [];
  bool _isDefault = false;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  final WarehouseService _warehouseService = WarehouseService();
  final BranchService _branchService = BranchService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _codeController.dispose();
    _nameController.dispose();
    _addressController.dispose();
    _managerNameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) setState(() {});
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _selectedCompanyId = await authService.getCurrentCompanyId();

      if (_selectedCompanyId != null) {
        // تحميل الفروع
        _branches = await _branchService.getActiveBranches(_selectedCompanyId!);

        // اختيار الفرع الافتراضي (الأول أو الرئيسي)
        if (_branches.isNotEmpty) {
          final defaultBranch = _branches.firstWhere(
            (b) => b.isHeadquarters,
            orElse: () => _branches.first,
          );
          _selectedBranchId = defaultBranch.id;
        }

        // توليد كود مخزن تلقائي
        if (_codeController.text.isEmpty) {
          _codeController.text = await _warehouseService
              .generateWarehouseCode(_selectedCompanyId!);
        }
      }

      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      debugPrint('Error loading data: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveWarehouse() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCompanyId == null) {
      setState(() => _error = 'select_company_required'.tr());
      return;
    }
    if (_selectedBranchId == null) {
      setState(() => _error = 'select_branch_required'.tr());
      return;
    }

    if (!mounted) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final warehouse = WarehouseModel(
        code: _codeController.text.trim(),
        name: _nameController.text.trim(),
        address: _addressController.text.trim().isNotEmpty
            ? _addressController.text.trim()
            : null,
        managerName: _managerNameController.text.trim().isNotEmpty
            ? _managerNameController.text.trim()
            : null,
        phone: _phoneController.text.trim().isNotEmpty
            ? _phoneController.text.trim()
            : null,
        companyId: _selectedCompanyId!,
        isDefault: _isDefault,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      // ✅ تمرير branchId مع warehouse
      final created = await _warehouseService.createWarehouse(
        warehouse: warehouse,
        branchId: _selectedBranchId!,
      );

      if (created != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('warehouse_added'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
      } else if (mounted) {
        setState(() => _error = 'warehouse_code_exists'.tr());
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('add_warehouse'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
      ),
      body: ResponsivePageContent(child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // اختيار الفرع
                  DropdownButtonFormField<String>(
                    initialValue: _selectedBranchId,
                    decoration: InputDecoration(
                      labelText: 'branch'.tr(),
                      labelStyle:
                          TextStyle(color: isDark ? Colors.grey[400] : null),
                      prefixIcon: Icon(Icons.store,
                          color: isDark ? Colors.grey[400] : null),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color:
                                isDark ? Colors.grey[700]! : Colors.grey[300]!),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: pc, width: 2),
                      ),
                      filled: true,
                      fillColor:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                    ),
                    dropdownColor: Theme.of(context).colorScheme.surface,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface),
                    items: _branches.map((branch) {
                      return DropdownMenuItem(
                        value: branch.id,
                        child: Text(branch.displayName),
                      );
                    }).toList(),
                    onChanged: (value) =>
                        setState(() => _selectedBranchId = value),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'select_branch_required'.tr();
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // كود المخزن
                  _tf(
                      controller: _codeController,
                      label: 'warehouse_code'.tr(),
                      hint: 'warehouse_code_hint'.tr(),
                      icon: Icons.numbers,
                      validator: (v) => v == null || v.isEmpty
                          ? 'warehouse_code_required'.tr()
                          : null,
                      isDark: isDark,
                      pc: pc),
                  const SizedBox(height: 16),

                  // اسم المخزن
                  _tf(
                      controller: _nameController,
                      label: 'warehouse_name'.tr(),
                      icon: Icons.warehouse,
                      validator: (v) => v == null || v.isEmpty
                          ? 'warehouse_name_required'.tr()
                          : null,
                      isDark: isDark,
                      pc: pc),
                  const SizedBox(height: 16),

                  // العنوان
                  _tf(
                      controller: _addressController,
                      label: 'address'.tr(),
                      icon: Icons.location_on,
                      maxLines: 2,
                      isDark: isDark,
                      pc: pc),
                  const SizedBox(height: 16),

                  // اسم المدير
                  _tf(
                      controller: _managerNameController,
                      label: 'manager_name'.tr(),
                      icon: Icons.person,
                      isDark: isDark,
                      pc: pc),
                  const SizedBox(height: 16),

                  // رقم الهاتف
                  _tf(
                      controller: _phoneController,
                      label: 'phone'.tr(),
                      icon: Icons.phone,
                      keyboardType: TextInputType.phone,
                      isDark: isDark,
                      pc: pc),
                  const SizedBox(height: 16),

                  // مخزن افتراضي
                  CheckboxListTile(
                    title: Text('default_warehouse'.tr(),
                        style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87)),
                    subtitle: Text('default_warehouse_hint'.tr(),
                        style: TextStyle(
                            fontSize: 12,
                            color:
                                isDark ? Colors.grey[400] : Colors.grey[600])),
                    value: _isDefault,
                    onChanged: (value) =>
                        setState(() => _isDefault = value ?? false),
                    activeColor: pc,
                    checkColor: Colors.white,
                    fillColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.selected)) return pc;
                      return isDark ? Colors.grey[600] : Colors.grey[300];
                    }),
                    contentPadding: EdgeInsets.zero,
                  ),
                  const SizedBox(height: 24),

                  // رسالة الخطأ
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(_error!,
                          style: const TextStyle(color: Colors.red),
                          textAlign: TextAlign.center),
                    ),

                  // زر الحفظ
                  ElevatedButton(
                    onPressed: _isSaving ? null : _saveWarehouse,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: pc,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: pc.withValues(alpha: 0.6),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      elevation: isDark ? 2 : 4,
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : Text('save'.tr(),
                            style: const TextStyle(
                                fontSize: 18, color: Colors.white)),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          if (_isLoading)
            Container(
                color: Colors.black.withValues(alpha: 0.3),
                child: Center(child: CircularProgressIndicator(color: pc))),
        ],
      )),
    );
  }

  Widget _tf({
    required TextEditingController controller,
    required String label,
    String? hint,
    required IconData icon,
    TextInputType? keyboardType,
    int? maxLines,
    String? Function(String?)? validator,
    required bool isDark,
    required Color pc,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines ?? 1,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: isDark ? Colors.grey[400] : null),
        hintText: hint,
        hintStyle: TextStyle(color: isDark ? Colors.grey[600] : Colors.grey),
        prefixIcon: Icon(icon, color: isDark ? Colors.grey[400] : null),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: pc, width: 2),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      validator: validator,
    );
  }
}
