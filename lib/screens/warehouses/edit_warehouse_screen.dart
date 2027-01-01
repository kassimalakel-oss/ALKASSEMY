// lib/screens/warehouses/edit_warehouse_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/warehouse_service.dart';
import '../../models/warehouse_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';

class EditWarehouseScreen extends StatefulWidget {
  final WarehouseModel warehouse;
  const EditWarehouseScreen({super.key, required this.warehouse});

  @override
  State<EditWarehouseScreen> createState() => _EditWarehouseScreenState();
}

class _EditWarehouseScreenState extends State<EditWarehouseScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _managerNameController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _isDefault = false;
  bool _isSaving = false;
  String? _error;

  final WarehouseService _warehouseService = WarehouseService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeControllers();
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

  void _initializeControllers() {
    _codeController.text = widget.warehouse.code;
    _nameController.text = widget.warehouse.name;
    _addressController.text = widget.warehouse.address ?? '';
    _managerNameController.text = widget.warehouse.managerName ?? '';
    _phoneController.text = widget.warehouse.phone ?? '';
    _isDefault = widget.warehouse.isDefault;
  }

  Future<void> _updateWarehouse() async {
    if (!_formKey.currentState!.validate()) return;
    if (!mounted) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final data = {
        'code': _codeController.text,
        'name': _nameController.text,
        'address':
            _addressController.text.isNotEmpty ? _addressController.text : null,
        'manager_name': _managerNameController.text.isNotEmpty
            ? _managerNameController.text
            : null,
        'phone':
            _phoneController.text.isNotEmpty ? _phoneController.text : null,
        'is_default': _isDefault,
      };

      final updated =
          await _warehouseService.updateWarehouse(widget.warehouse.id!, data);

      if (updated != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('warehouse_updated'.tr()),
              backgroundColor: Colors.green),
        );
        final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteWarehouse() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            const Icon(Icons.warning_amber, color: Colors.red, size: 28),
            const SizedBox(width: 8),
            Text('delete_warehouse'.tr(),
                style:
                    TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${'confirm_delete_warehouse'.tr()} "${widget.warehouse.name}"?',
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning, color: Colors.red, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'delete_warehouse_warning'.tr(),
                      style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.red[200] : Colors.red[800]),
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
            icon: const Icon(Icons.delete, size: 18),
            label: Text('delete'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success =
          await _warehouseService.deleteWarehouse(widget.warehouse.id!);
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('warehouse_deleted'.tr()),
              backgroundColor: Colors.green),
        );
        final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('${'edit_warehouse'.tr()}: ${widget.warehouse.name}'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: _deleteWarehouse,
            tooltip: 'delete_warehouse'.tr(),
          ),
        ],
      ),
      body: ResponsivePageContent(child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // كود المخزن
              _tf(
                controller: _codeController,
                label: 'warehouse_code'.tr(),
                icon: Icons.numbers,
                validator: (v) => v == null || v.isEmpty
                    ? 'warehouse_code_required'.tr()
                    : null,
                isDark: isDark,
                pc: pc,
              ),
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
                pc: pc,
              ),
              const SizedBox(height: 16),

              // العنوان
              _tf(
                controller: _addressController,
                label: 'address'.tr(),
                icon: Icons.location_on,
                maxLines: 2,
                isDark: isDark,
                pc: pc,
              ),
              const SizedBox(height: 16),

              // اسم المدير
              _tf(
                controller: _managerNameController,
                label: 'manager_name'.tr(),
                icon: Icons.person,
                isDark: isDark,
                pc: pc,
              ),
              const SizedBox(height: 16),

              // رقم الهاتف
              _tf(
                controller: _phoneController,
                label: 'phone'.tr(),
                icon: Icons.phone,
                keyboardType: TextInputType.phone,
                isDark: isDark,
                pc: pc,
              ),
              const SizedBox(height: 16),

              // مخزن افتراضي
              CheckboxListTile(
                title: Text('default_warehouse'.tr(),
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87)),
                subtitle: Text('default_warehouse_hint'.tr(),
                    style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[400] : Colors.grey[600])),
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
                onPressed: _isSaving ? null : _updateWarehouse,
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
                    : Text('save_changes'.tr(),
                        style:
                            const TextStyle(fontSize: 18, color: Colors.white)),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      )),
    );
  }

  Widget _tf({
    required TextEditingController controller,
    required String label,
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
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      validator: validator,
    );
  }
}
