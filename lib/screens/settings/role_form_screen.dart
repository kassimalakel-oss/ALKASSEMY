// lib/screens/settings/role_form_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/role_service.dart';
import '../../services/auth_service.dart';
import '../../models/role_model.dart';
import '../../providers/permission_provider.dart';
import '../../utils/theme_helper.dart';

class RoleFormScreen extends StatefulWidget {
  final RoleModel? role;

  const RoleFormScreen({super.key, this.role});

  @override
  State<RoleFormScreen> createState() => _RoleFormScreenState();
}

class _RoleFormScreenState extends State<RoleFormScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _nameArController = TextEditingController();
  final _nameEnController = TextEditingController();
  final _descriptionController = TextEditingController();  bool _isSaving = false;
  bool _isEditing = false;
  String? _companyId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isEditing = widget.role != null;
    _loadCompanyId();

    if (_isEditing) {
      _nameArController.text = widget.role!.nameAr;
      _nameEnController.text = widget.role!.name;
      _descriptionController.text = widget.role!.description ?? '';
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nameArController.dispose();
    _nameEnController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    // إعادة بناء الواجهة عند تغيير اللغة
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadCompanyId() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    _companyId = await authService.getCurrentCompanyId();
  }

  // دالة مساعدة للحصول على العنوان
  String _getTitle() {
    return _isEditing ? 'edit_role'.tr() : 'add_role'.tr();
  }

  // دالة مساعدة للحصول على نص الزر
  String _getButtonText() {
    return _isEditing ? 'update_role'.tr() : 'create_role'.tr();
  }

  // دالة مساعدة للحصول على رسالة النجاح
  String _getSuccessMessage() {
    return _isEditing ? 'role_updated'.tr() : 'role_created'.tr();
  }

  Future<void> _saveRole() async {
    if (!_formKey.currentState!.validate()) return;

    if (_companyId == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('company_not_found'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    if (!mounted) return;

    setState(() => _isSaving = true);

    try {
      final roleService = Provider.of<RoleService>(context, listen: false);
      bool success;

      if (_isEditing && widget.role!.id != null) {
        // تحديث دور موجود
        success = await roleService.updateRole(
          widget.role!.id!,
          {
            'name': _nameEnController.text.trim().toLowerCase(),
            'name_ar': _nameArController.text.trim(),
            'description': _descriptionController.text.trim().isEmpty
                ? null
                : _descriptionController.text.trim(),
          },
          widget.role!.permissionIds,
        );
      } else {
        // إنشاء دور جديد
        final newRole = RoleModel(
          companyId: _companyId!,
          name: _nameEnController.text.trim().toLowerCase(),
          nameAr: _nameArController.text.trim(),
          description: _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
          isSystem: false,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        final created = await roleService.createRole(newRole, []);
        success = created != null;
      }

      if (!mounted) return;

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_getSuccessMessage()),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(roleService.error ?? 'operation_failed'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    required IconData icon,
    int maxLines = 1,
    String? Function(String?)? validator,
    required bool isDark,
    required Color primaryColor,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.sentences,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black87,
        fontSize: 14,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
        hintText: hint,
        hintStyle: TextStyle(
          color: isDark ? Colors.grey[600] : Colors.grey[400],
        ),
        prefixIcon: Icon(
          icon,
          color: isDark ? Colors.grey[400] : Colors.grey[600],
          size: 20,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primaryColor, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red, width: 2),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.grey[50],
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),
      validator: validator,
    );
  }

  Widget _buildInfoCard({
    required bool isDark,
    required Color primaryColor,
  }) {
    if (_isEditing) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: primaryColor.withValues(alpha: isDark ? 0.15 : 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: primaryColor.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline,
            color: primaryColor,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'role_creation_info'.tr(),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'role_creation_description'.tr(),
                  style: TextStyle(
                    color: isDark ? Colors.white70 : Colors.black54,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // هذا السطر مهم جداً - يجعل الواجهة تستمع لتغييرات اللغة
    final _ = context.locale;

    final permissionProvider = Provider.of<PermissionProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    final hasPermission = _isEditing
        ? permissionProvider.hasPermission('roles.update')
        : permissionProvider.hasPermission('roles.create');

    if (!hasPermission && !permissionProvider.isAdmin) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(_getTitle()),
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
                  'permission_denied_action'.tr(),
                  style: TextStyle(
                    fontSize: 18,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'admin_only'.tr(),
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.grey[500] : Colors.grey[600],
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(_getTitle()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          if (_isEditing)
            IconButton(
              icon: const Icon(Icons.info_outline, color: Colors.white),
              onPressed: () => _showRoleInfo(isDark, primaryColor),
              tooltip: 'role_info'.tr(),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // بطاقة معلومات (لإنشاء دور جديد فقط)
              _buildInfoCard(isDark: isDark, primaryColor: primaryColor),

              // بطاقة نموذج الدور
              Card(
                elevation: isDark ? 3 : 2,
                color: isDark ? ThemeHelper.darkCard : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // عنوان القسم
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: primaryColor.withValues(
                                alpha: isDark ? 0.2 : 0.1,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.badge,
                              color: primaryColor,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'role_details'.tr(),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // اسم الدور بالعربية
                      _buildTextField(
                        controller: _nameArController,
                        label: 'role_name_ar'.tr(),
                        hint: 'role_name_ar_hint'.tr(),
                        icon: Icons.translate,
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'field_required'.tr()
                            : null,
                        isDark: isDark,
                        primaryColor: primaryColor,
                      ),
                      const SizedBox(height: 16),

                      // اسم الدور بالإنجليزية
                      _buildTextField(
                        controller: _nameEnController,
                        label: 'role_name_en'.tr(),
                        hint: 'role_name_en_hint'.tr(),
                        icon: Icons.language,
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'field_required'.tr()
                            : null,
                        isDark: isDark,
                        primaryColor: primaryColor,
                        textCapitalization: TextCapitalization.none,
                      ),
                      const SizedBox(height: 16),

                      // وصف الدور
                      _buildTextField(
                        controller: _descriptionController,
                        label: 'role_description'.tr(),
                        hint: 'role_description_hint'.tr(),
                        icon: Icons.description_outlined,
                        maxLines: 3,
                        isDark: isDark,
                        primaryColor: primaryColor,
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 32),

              // زر الحفظ
              _buildSaveButton(isDark, primaryColor),

              // زر الإلغاء
              const SizedBox(height: 12),
              _buildCancelButton(isDark),

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSaveButton(bool isDark, Color primaryColor) {
    return ElevatedButton(
      onPressed: _isSaving ? null : _saveRole,
      style: ElevatedButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
        disabledBackgroundColor: primaryColor.withValues(alpha: 0.6),
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        elevation: isDark ? 2 : 4,
      ),
      child: _isSaving
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2,
              ),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _isEditing ? Icons.save : Icons.add_circle_outline,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  _getButtonText(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildCancelButton(bool isDark) {
    return TextButton(
      onPressed: () => Navigator.pop(context),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: Text(
        'cancel'.tr(),
        style: TextStyle(
          fontSize: 14,
          color: isDark ? Colors.white70 : Colors.black54,
        ),
      ),
    );
  }

  void _showRoleInfo(bool isDark, Color primaryColor) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            Icon(Icons.info_outline, color: primaryColor),
            const SizedBox(width: 8),
            Text(
              'role_info'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildInfoRow(
              icon: Icons.badge,
              label: 'role_name_ar'.tr(),
              value: _nameArController.text,
              isDark: isDark,
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              icon: Icons.language,
              label: 'role_name_en'.tr(),
              value: _nameEnController.text,
              isDark: isDark,
            ),
            if (_descriptionController.text.isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildInfoRow(
                icon: Icons.description,
                label: 'role_description'.tr(),
                value: _descriptionController.text,
                isDark: isDark,
              ),
            ],
            if (widget.role != null) ...[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              _buildInfoRow(
                icon: Icons.lock,
                label: 'permissions_count'.tr(
                  args: [widget.role!.permissionIds.length.toString()],
                ),
                value: '',
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              _buildInfoRow(
                icon: Icons.calendar_today,
                label: 'created_at'.tr(),
                value: _formatDate(widget.role!.createdAt),
                isDark: isDark,
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'close'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    required bool isDark,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 16,
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey[500] : Colors.grey[600],
                ),
              ),
              if (value.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }
}
