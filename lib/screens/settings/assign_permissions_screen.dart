// lib/screens/settings/assign_permissions_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/permission_service.dart';
import '../../services/role_service.dart';
import '../../models/role_model.dart';
import '../../models/permission_model.dart';
import '../../providers/permission_provider.dart';
import '../../utils/theme_helper.dart';

class AssignPermissionsScreen extends StatefulWidget {
  final RoleModel role;

  const AssignPermissionsScreen({super.key, required this.role});

  @override
  State<AssignPermissionsScreen> createState() =>
      _AssignPermissionsScreenState();
}

class _AssignPermissionsScreenState extends State<AssignPermissionsScreen>
    with WidgetsBindingObserver {
  Map<String, List<PermissionModel>> _groupedPermissions = {};
  Set<String> _selectedPermissionIds = {};
  Map<String, bool> _expandedGroups = {};
  bool _isLoading = true;
  bool _isSaving = false;

  late PermissionService _permissionService;
  late RoleService _roleService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _permissionService = Provider.of<PermissionService>(context, listen: false);
    _roleService = Provider.of<RoleService>(context, listen: false);
    _loadData();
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

  Future<void> _loadData() async {
    if (!mounted) return;

    setState(() => _isLoading = true);
    try {
      final grouped = await _permissionService.getGroupedPermissions();
      final selectedIds = widget.role.permissionIds.toSet();
      final expanded = <String, bool>{};
      for (var module in grouped.keys) {
        expanded[module] = false;
      }
      if (mounted) {
        setState(() {
          _groupedPermissions = grouped;
          _selectedPermissionIds = selectedIds;
          _expandedGroups = expanded;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading permissions: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  bool _isPermissionSelected(String id) => _selectedPermissionIds.contains(id);

  void _togglePermission(String id) {
    setState(() {
      if (_isPermissionSelected(id)) {
        _selectedPermissionIds.remove(id);
      } else {
        _selectedPermissionIds.add(id);
      }
    });
  }

  void _toggleAllInModule(String module) {
    final perms = _groupedPermissions[module] ?? [];
    final allSelected = perms.every((p) => _isPermissionSelected(p.id));
    setState(() {
      for (var p in perms) {
        if (allSelected) {
          _selectedPermissionIds.remove(p.id);
        } else {
          _selectedPermissionIds.add(p.id);
        }
      }
    });
  }

  bool _areAllModulePermissionsSelected(String module) {
    final perms = _groupedPermissions[module] ?? [];
    if (perms.isEmpty) return false;
    return perms.every((p) => _isPermissionSelected(p.id));
  }

  // دالة مساعدة للحصول على عدد الصلاحيات المحددة في الوحدة
  int _getSelectedCountInModule(String module) {
    final perms = _groupedPermissions[module] ?? [];
    return _selectedPermissionIds
        .where((id) => perms.any((p) => p.id == id))
        .length;
  }

  // دالة مساعدة للحصول على نسبة اكتمال الصلاحيات
  double _getModuleProgress(String module) {
    final perms = _groupedPermissions[module] ?? [];
    if (perms.isEmpty) return 0.0;
    return _getSelectedCountInModule(module) / perms.length;
  }

  Future<void> _savePermissions() async {
    if (!mounted) return;

    setState(() => _isSaving = true);
    try {
      final success = await _roleService.updateRole(
        widget.role.id!,
        {'updated_at': DateTime.now().toIso8601String()},
        _selectedPermissionIds.toList(),
      );

      if (!mounted) return;

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('permissions_saved'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_roleService.error ?? 'permissions_save_failed'.tr()),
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

  // دوال مساعدة للحصول على البيانات المترجمة
  Color _getModuleColor(String m) => PermissionService.getModuleColor(m);
  IconData _getModuleIcon(String m) => PermissionService.getModuleIcon(m);
  String _getModuleNameAr(String m) => PermissionService.getModuleNameAr(m);
  String _getActionNameAr(String a) => PermissionService.getActionNameAr(a);

  // دالة مساعدة للحصول على أيقونة الإجراء
  IconData _getActionIcon(String action) {
    switch (action) {
      case 'view':
        return Icons.visibility;
      case 'create':
        return Icons.add_circle;
      case 'update':
        return Icons.edit;
      case 'delete':
        return Icons.delete;
      case 'export':
        return Icons.download;
      case 'import':
        return Icons.upload;
      case 'print':
        return Icons.print;
      case 'approve':
        return Icons.check_circle;
      case 'reject':
        return Icons.cancel;
      case 'adjust':
        return Icons.tune;
      case 'manage':
        return Icons.admin_panel_settings;
      case 'assign':
        return Icons.person_add;
      default:
        return Icons.lock;
    }
  }

  // دالة مساعدة للحصول على لون الإجراء
  Color _getActionColor(String action, bool isDark) {
    switch (action) {
      case 'view':
        return Colors.blue;
      case 'create':
        return Colors.green;
      case 'update':
        return Colors.orange;
      case 'delete':
        return Colors.red;
      case 'export':
        return Colors.purple;
      case 'import':
        return Colors.teal;
      case 'print':
        return Colors.indigo;
      case 'approve':
        return Colors.green;
      case 'reject':
        return Colors.red;
      case 'adjust':
        return Colors.amber;
      case 'manage':
        return Colors.deepPurple;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    // هذا السطر مهم جداً - يجعل الواجهة تستمع لتغييرات اللغة
    final _ = context.locale;

    final pp = Provider.of<PermissionProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    if (!pp.hasPermission('roles.update') && !pp.isAdmin) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('${'permissions'.tr()}: ${widget.role.displayName}'),
          centerTitle: true,
          backgroundColor: pc,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: Center(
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
                'permission_denied_edit_permissions'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'admin_only'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.grey[500] : Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final modules = _groupedPermissions.keys.toList();
    modules.sort((a, b) => _getModuleNameAr(a).compareTo(_getModuleNameAr(b)));

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('${'permissions'.tr()}: ${widget.role.displayName}'),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (!_isLoading)
            IconButton(
              icon: const Icon(Icons.save, color: Colors.white),
              onPressed: _isSaving ? null : _savePermissions,
              tooltip: 'save_permissions'.tr(),
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _buildPermissionsList(isDark, pc, modules),
      bottomNavigationBar: _isSaving
          ? Container(
              padding: const EdgeInsets.all(16),
              color: isDark ? ThemeHelper.darkCard : Colors.white,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: pc,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'saving_permissions'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ],
              ),
            )
          : null,
    );
  }

  Widget _buildPermissionsList(bool isDark, Color pc, List<String> modules) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: modules.length,
      itemBuilder: (_, i) {
        final module = modules[i];
        final permissions = _groupedPermissions[module] ?? [];
        final allSelected = _areAllModulePermissionsSelected(module);
        final color = _getModuleColor(module);
        final selectedCount = _getSelectedCountInModule(module);
        final progress = _getModuleProgress(module);
        final isExpanded = _expandedGroups[module] ?? false;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              // رأس البطاقة
              _buildModuleHeader(
                isDark,
                module,
                color,
                allSelected,
                selectedCount,
                permissions.length,
                progress,
              ),
              // محتوى البطاقة الموسع
              if (isExpanded)
                _buildExpandedContent(isDark, module, permissions),
            ],
          ),
        );
      },
    );
  }

  Widget _buildModuleHeader(
    bool isDark,
    String module,
    Color color,
    bool allSelected,
    int selectedCount,
    int totalCount,
    double progress,
  ) {
    return Column(
      children: [
        ListTile(
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_getModuleIcon(module), color: color, size: 24),
          ),
          title: Text(
            _getModuleNameAr(module),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Text(
                'permissions_count'.tr(args: [totalCount.toString()]),
                style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  fontSize: 12,
                ),
              ),
              if (progress > 0 && progress < 1) ...[
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Colors.grey.withValues(alpha: 0.2),
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                    minHeight: 3,
                  ),
                ),
              ],
            ],
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: () => _toggleAllInModule(module),
                child: Text(
                  allSelected ? 'deselect_all'.tr() : 'select_all'.tr(),
                  style: TextStyle(
                    color: allSelected ? Colors.red : color,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: allSelected
                      ? Colors.green.withValues(alpha: isDark ? 0.3 : 0.1)
                      : Colors.orange.withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      allSelected ? Icons.check_circle : Icons.info_outline,
                      size: 14,
                      color: allSelected ? Colors.green : Colors.orange,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$selectedCount/$totalCount',
                      style: TextStyle(
                        fontSize: 11,
                        color: allSelected ? Colors.green : Colors.orange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: Icon(
                  _expandedGroups[module]!
                      ? Icons.expand_less
                      : Icons.expand_more,
                  color: isDark ? Colors.grey[400] : null,
                ),
                onPressed: () => setState(
                    () => _expandedGroups[module] = !_expandedGroups[module]!),
              ),
            ],
          ),
          onTap: () => setState(
              () => _expandedGroups[module] = !_expandedGroups[module]!),
        ),
        if (progress > 0 && progress < 1)
          LinearProgressIndicator(
            value: progress,
            backgroundColor: Colors.transparent,
            valueColor: AlwaysStoppedAnimation<Color>(
              color.withValues(alpha: 0.5),
            ),
            minHeight: 2,
          ),
      ],
    );
  }

  Widget _buildExpandedContent(
      bool isDark, String module, List<PermissionModel> permissions) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.grey.shade50,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(16),
          bottomRight: Radius.circular(16),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: permissions.map((perm) {
          final isSelected = _isPermissionSelected(perm.id);
          final actionColor = _getActionColor(perm.action, isDark);

          return FilterChip(
            label: Text(_getActionNameAr(perm.action)),
            selected: isSelected,
            onSelected: (_) => _togglePermission(perm.id),
            selectedColor: Colors.green.withValues(alpha: isDark ? 0.3 : 0.1),
            checkmarkColor: Colors.green,
            avatar: Icon(
              _getActionIcon(perm.action),
              size: 16,
              color: isSelected ? Colors.green : actionColor,
            ),
            backgroundColor: isDark ? Colors.grey[800] : Colors.white,
            side: BorderSide(
              color: isSelected
                  ? Colors.green
                  : (isDark ? Colors.grey[600]! : Colors.grey.shade300),
            ),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          );
        }).toList(),
      ),
    );
  }
}
