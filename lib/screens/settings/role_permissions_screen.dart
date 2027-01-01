// lib/screens/settings/role_permissions_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/role_service.dart';
import '../../services/auth_service.dart';
import '../../models/role_model.dart';
import '../../providers/permission_provider.dart';
import '../../utils/theme_helper.dart';
import 'assign_permissions_screen.dart';

class RolePermissionsScreen extends StatefulWidget {
  const RolePermissionsScreen({super.key});

  @override
  State<RolePermissionsScreen> createState() => _RolePermissionsScreenState();
}

class _RolePermissionsScreenState extends State<RolePermissionsScreen>
    with WidgetsBindingObserver {
  List<RoleModel> _roles = [];
  bool _isLoading = true;
  String? _error;
  String? _companyId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCompanyAndRoles();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    // إعادة بناء الواجهة عند تغيير اللغة
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadCompanyAndRoles() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();

      if (_companyId != null) {
        await _loadRoles();
      } else {
        if (mounted) {
          setState(() {
            _error = 'company_not_found'.tr();
            _isLoading = false;
          });
        }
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

  Future<void> _loadRoles() async {
    if (_companyId == null || !mounted) return;

    try {
      final roleService = Provider.of<RoleService>(context, listen: false);
      final roles = await roleService.getRoles(_companyId!);

      if (mounted) {
        setState(() {
          _roles = roles;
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

  // دوال مساعدة للصلاحيات
  bool get _canCreateRole =>
      Provider.of<PermissionProvider>(context, listen: false)
          .hasPermission('roles.create') ||
      Provider.of<PermissionProvider>(context, listen: false).isAdmin;

  bool get _canEditRole =>
      Provider.of<PermissionProvider>(context, listen: false)
          .hasPermission('roles.update') ||
      Provider.of<PermissionProvider>(context, listen: false).isAdmin;

  bool get _canDeleteRole =>
      Provider.of<PermissionProvider>(context, listen: false)
          .hasPermission('roles.delete') ||
      Provider.of<PermissionProvider>(context, listen: false).isAdmin;

  bool get _canViewPermissions =>
      Provider.of<PermissionProvider>(context, listen: false)
          .hasPermission('roles.view') ||
      Provider.of<PermissionProvider>(context, listen: false).isAdmin;

  // دوال مساعدة للحصول على النصوص المترجمة
  void _showPermissionDeniedMessage() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('permission_denied_action'.tr()),
        backgroundColor: Colors.red,
      ),
    );
  }

  Future<void> _addRole() async {
    if (!_canCreateRole) {
      _showPermissionDeniedMessage();
      return;
    }

    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final nameController = TextEditingController();
    final nameArController = TextEditingController();
    final descriptionController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            Icon(Icons.add_circle_outline, color: pc),
            const SizedBox(width: 8),
            Text(
              'add_role'.tr(),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDialogTextField(
                controller: nameController,
                label: 'role_name_en'.tr(),
                hint: 'role_name_en_hint'.tr(),
                icon: Icons.language,
                isDark: isDark,
                pc: pc,
              ),
              const SizedBox(height: 12),
              _buildDialogTextField(
                controller: nameArController,
                label: 'role_name_ar'.tr(),
                hint: 'role_name_ar_hint'.tr(),
                icon: Icons.translate,
                isDark: isDark,
                pc: pc,
              ),
              const SizedBox(height: 12),
              _buildDialogTextField(
                controller: descriptionController,
                label: 'role_description'.tr(),
                hint: 'role_description_hint'.tr(),
                icon: Icons.description_outlined,
                isDark: isDark,
                pc: pc,
                maxLines: 2,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'cancel'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.add, size: 18),
            label: Text('add'.tr()),
            style: ElevatedButton.styleFrom(backgroundColor: pc),
          ),
        ],
      ),
    );

    if (confirmed != true || _companyId == null) return;

    if (nameController.text.trim().isEmpty ||
        nameArController.text.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('role_name_required'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    if (!mounted) return;

    setState(() => _isLoading = true);

    try {
      final roleService = Provider.of<RoleService>(context, listen: false);
      final newRole = RoleModel(
        companyId: _companyId!,
        name: nameController.text.trim().toLowerCase(),
        nameAr: nameArController.text.trim(),
        description: descriptionController.text.trim().isEmpty
            ? null
            : descriptionController.text.trim(),
        isSystem: false,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final created = await roleService.createRole(newRole, []);

      if (created != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('role_created'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        await _loadRoles();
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
        setState(() => _isLoading = false);
      }
    }
  }

  Widget _buildDialogTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    required IconData icon,
    required bool isDark,
    required Color pc,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle:
            TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
        hintStyle:
            TextStyle(color: isDark ? Colors.grey[600] : Colors.grey[400]),
        prefixIcon: Icon(icon,
            color: isDark ? Colors.grey[400] : Colors.grey[600], size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide:
              BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: pc, width: 2),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
    );
  }

  Future<void> _editRole(RoleModel role) async {
    if (!_canEditRole) {
      _showPermissionDeniedMessage();
      return;
    }

    if (role.isSystem) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('cannot_edit_system_role'.tr())),
        );
      }
      return;
    }

    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final nameController = TextEditingController(text: role.name);
    final nameArController = TextEditingController(text: role.nameAr);
    final descriptionController =
        TextEditingController(text: role.description ?? '');
    bool isActive = role.isActive;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
          title: Row(
            children: [
              Icon(Icons.edit, color: pc),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${'edit_role'.tr()}: ${role.displayName}',
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDialogTextField(
                  controller: nameController,
                  label: 'role_name_en'.tr(),
                  icon: Icons.language,
                  isDark: isDark,
                  pc: pc,
                ),
                const SizedBox(height: 12),
                _buildDialogTextField(
                  controller: nameArController,
                  label: 'role_name_ar'.tr(),
                  icon: Icons.translate,
                  isDark: isDark,
                  pc: pc,
                ),
                const SizedBox(height: 12),
                _buildDialogTextField(
                  controller: descriptionController,
                  label: 'role_description'.tr(),
                  icon: Icons.description_outlined,
                  isDark: isDark,
                  pc: pc,
                  maxLines: 2,
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  title: Text(
                    'active'.tr(),
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87),
                  ),
                  subtitle: Text(
                    isActive ? 'role_active'.tr() : 'role_inactive'.tr(),
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  value: isActive,
                  onChanged: (value) => setDialog(() => isActive = value),
                  activeThumbColor: pc,
                  secondary: Icon(
                    isActive ? Icons.check_circle : Icons.block,
                    color: isActive ? Colors.green : Colors.red,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                'cancel'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.save, size: 18),
              label: Text('save'.tr()),
              style: ElevatedButton.styleFrom(backgroundColor: pc),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isLoading = true);

    try {
      final roleService = Provider.of<RoleService>(context, listen: false);
      final success = await roleService.updateRole(
        role.id!,
        {
          'name': nameController.text.trim().toLowerCase(),
          'name_ar': nameArController.text.trim(),
          'description': descriptionController.text.trim().isEmpty
              ? null
              : descriptionController.text.trim(),
          'is_active': isActive,
        },
        role.permissionIds,
      );

      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('role_updated'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        await _loadRoles();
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
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _deleteRole(RoleModel role) async {
    if (!_canDeleteRole) {
      _showPermissionDeniedMessage();
      return;
    }

    if (role.isSystem) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('cannot_delete_system_role'.tr())),
        );
      }
      return;
    }

    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            const Icon(Icons.warning_amber, color: Colors.red, size: 28),
            const SizedBox(width: 8),
            Text(
              'delete_role'.tr(),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${'confirm_delete_role'.tr()}: "${role.displayName}"?',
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
                      'delete_role_warning'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.red[200] : Colors.red[800],
                      ),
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
            child: Text(
              'cancel'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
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

    if (confirm != true || !mounted) return;

    setState(() => _isLoading = true);

    try {
      final roleService = Provider.of<RoleService>(context, listen: false);
      final success = await roleService.deleteRole(role.id!, role.isSystem);

      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('role_deleted'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        await _loadRoles();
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
        setState(() => _isLoading = false);
      }
    }
  }

  void _navigateToAssignPermissions(RoleModel role) {
    if (!_canViewPermissions) {
      _showPermissionDeniedMessage();
      return;
    }

    Navigator.of(context)
        .push(
      MaterialPageRoute(
        builder: (_) => AssignPermissionsScreen(role: role),
      ),
    )
        .then((_) {
      if (mounted) {
        _loadRoles();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // هذا السطر مهم جداً - يجعل الواجهة تستمع لتغييرات اللغة
    final _ = context.locale;

    final pp = Provider.of<PermissionProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    if (!pp.hasPermission('roles.view') && !pp.isAdmin) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('roles_permissions'.tr()),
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
        title: Text('roles_permissions'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          if (_canCreateRole)
            IconButton(
              icon: const Icon(Icons.add, color: Colors.white),
              onPressed: _addRole,
              tooltip: 'add_role'.tr(),
            ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadRoles,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildErrorWidget(pc)
              : _roles.isEmpty
                  ? _buildEmptyWidget(isDark, pc)
                  : RefreshIndicator(
                      onRefresh: _loadRoles,
                      color: pc,
                      backgroundColor:
                          isDark ? ThemeHelper.darkCard : Colors.white,
                      child: _buildRolesList(isDark, pc),
                    ),
      floatingActionButton: _canCreateRole && _roles.isNotEmpty
          ? FloatingActionButton(
              onPressed: _addRole,
              backgroundColor: pc,
              child: const Icon(Icons.add, color: Colors.white),
            )
          : null,
    );
  }

  Widget _buildErrorWidget(Color pc) {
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
              onPressed: _loadCompanyAndRoles,
              icon: const Icon(Icons.refresh),
              label: Text('retry'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyWidget(bool isDark, Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.admin_panel_settings,
              size: 64,
              color: isDark ? Colors.grey[400] : Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              'no_roles'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'no_roles_message'.tr(),
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.grey[500] : Colors.grey[600],
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            if (_canCreateRole)
              ElevatedButton.icon(
                onPressed: _addRole,
                icon: const Icon(Icons.add),
                label: Text('add_role'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRolesList(bool isDark, Color pc) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      itemCount: _roles.length,
      itemBuilder: (context, index) {
        final role = _roles[index];
        final isSystem = role.isSystem;
        final isActive = role.isActive;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: isDark ? 2 : 2,
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: InkWell(
            onTap: _canViewPermissions
                ? () => _navigateToAssignPermissions(role)
                : null,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // أيقونة الدور
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: isSystem
                          ? Colors.blue.withValues(alpha: isDark ? 0.3 : 0.1)
                          : Colors.green.withValues(alpha: isDark ? 0.3 : 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isSystem ? Icons.admin_panel_settings : Icons.person,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  // معلومات الدور
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // اسم الدور والوسوم
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                role.displayName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),
                            if (isSystem) ...[
                              const SizedBox(width: 8),
                              _buildBadge(
                                text: 'system'.tr(),
                                color: Colors.blue,
                                isDark: isDark,
                              ),
                            ],
                            if (!isActive) ...[
                              const SizedBox(width: 8),
                              _buildBadge(
                                text: 'inactive'.tr(),
                                color: Colors.red,
                                isDark: isDark,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        // الاسم بالإنجليزية
                        Text(
                          role.name,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.grey[400] : Colors.grey,
                          ),
                        ),
                        // الوصف
                        if (role.description != null &&
                            role.description!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            role.description!,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.grey[400] : Colors.grey,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 4),
                        // عدد الصلاحيات
                        Row(
                          children: [
                            Icon(
                              Icons.lock_outline,
                              size: 12,
                              color: isDark
                                  ? Colors.grey[500]
                                  : Colors.grey.shade600,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'permissions_count'.tr(
                                args: [role.permissionIds.length.toString()],
                              ),
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // أزرار الإجراءات
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Icon(
                        Icons.chevron_right,
                        color: isDark ? Colors.grey[500] : Colors.grey.shade400,
                      ),
                      if (_canEditRole || _canDeleteRole) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_canEditRole && !isSystem)
                              IconButton(
                                icon: const Icon(
                                  Icons.edit,
                                  size: 18,
                                  color: Colors.blue,
                                ),
                                onPressed: () => _editRole(role),
                                tooltip: 'edit'.tr(),
                                constraints: const BoxConstraints(),
                                padding: const EdgeInsets.all(4),
                              ),
                            if (_canDeleteRole && !isSystem)
                              IconButton(
                                icon: const Icon(
                                  Icons.delete,
                                  size: 18,
                                  color: Colors.red,
                                ),
                                onPressed: () => _deleteRole(role),
                                tooltip: 'delete'.tr(),
                                constraints: const BoxConstraints(),
                                padding: const EdgeInsets.all(4),
                              ),
                          ],
                        ),
                      ],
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

  Widget _buildBadge({
    required String text,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.3 : 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
