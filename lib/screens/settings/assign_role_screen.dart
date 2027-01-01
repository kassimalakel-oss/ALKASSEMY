// lib/screens/settings/assign_role_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/role_service.dart';
import '../../services/auth_service.dart';
import '../../models/role_model.dart';
import '../../providers/permission_provider.dart';
import '../../utils/theme_helper.dart';

class AssignRoleScreen extends StatefulWidget {
  final Map<String, dynamic> user;

  const AssignRoleScreen({super.key, required this.user});

  @override
  State<AssignRoleScreen> createState() => _AssignRoleScreenState();
}

class _AssignRoleScreenState extends State<AssignRoleScreen>
    with WidgetsBindingObserver {
  List<RoleModel> _roles = [];
  RoleModel? _selectedRole;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  String? _companyId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final roleService = Provider.of<RoleService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;

      if (_companyId == null) {
        if (mounted) {
          setState(() {
            _error = 'company_not_found'.tr();
            _isLoading = false;
          });
        }
        return;
      }

      final roles = await roleService.getRoles(_companyId!);
      final activeRoles = roles.where((r) => r.isActive).toList();
      final currentRoleId = widget.user['role_id'] as String?;

      if (mounted) {
        setState(() {
          _roles = activeRoles;
          if (currentRoleId != null) {
            try {
              _selectedRole =
                  activeRoles.firstWhere((role) => role.id == currentRoleId);
            } catch (e) {
              _selectedRole = activeRoles.isNotEmpty ? activeRoles.first : null;
            }
          } else {
            _selectedRole = activeRoles.isNotEmpty ? activeRoles.first : null;
          }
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

  Future<void> _saveRole() async {
    if (_selectedRole == null || !mounted) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final roleService = Provider.of<RoleService>(context, listen: false);
      final userId = widget.user['id'] as String;
      final success =
          await roleService.assignRoleToUser(userId, _selectedRole!.id!);

      if (!mounted) return;

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'role_assigned'.tr(args: [_selectedRole!.displayName]),
            ),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      } else {
        setState(() => _error = roleService.error ?? 'role_assign_failed'.tr());
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  // دوال مساعدة للحصول على النصوص المترجمة
  String _getUserName() {
    return widget.user['full_name'] ?? 'user'.tr();
  }

  String _getUserEmail() {
    return widget.user['email'] ?? 'no_email'.tr();
  }

  String _getCurrentRoleName() {
    final currentRoleId = widget.user['role_id'] as String?;
    if (currentRoleId != null && _roles.isNotEmpty) {
      try {
        return _roles.firstWhere((r) => r.id == currentRoleId).displayName;
      } catch (e) {
        return 'no_role'.tr();
      }
    }
    return 'no_role'.tr();
  }

  String _getStatusText() {
    final isActive = widget.user['is_active'] == true;
    return isActive ? 'active'.tr() : 'inactive'.tr();
  }

  Color _getStatusColor() {
    final isActive = widget.user['is_active'] == true;
    return isActive ? Colors.green : Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    // هذا السطر مهم جداً - يجعل الواجهة تستمع لتغييرات اللغة
    final _ = context.locale;

    final pp = Provider.of<PermissionProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = Theme.of(context).colorScheme.onSurfaceVariant;
    final userName = _getUserName();

    if (!pp.hasPermission('users.update')) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('${'assign_role'.tr()}: $userName'),
          centerTitle: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.lock_outline,
                size: 64,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                'permission_denied_assign_role'.tr(),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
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

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('${'assign_role'.tr()}: $userName'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null && _roles.isEmpty
              ? _buildError(pc)
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildUserInfoCard(isDark, pc),
                      const SizedBox(height: 16),
                      _buildRoleSelectionCard(isDark, pc),
                      const SizedBox(height: 32),
                      _buildSaveButton(isDark, pc),
                      if (_error != null && _roles.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _buildErrorBanner(isDark),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _buildUserInfoCard(bool isDark, Color pc) {
    final email = _getUserEmail();
    final currentRoleName = _getCurrentRoleName();
    final statusText = _getStatusText();
    final statusColor = _getStatusColor();

    return Card(
      elevation: isDark ? 2 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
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
                    color: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.person, color: pc, size: 24),
                ),
                const SizedBox(width: 12),
                Text(
                  'user_info'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildInfoRow(
              icon: Icons.badge_outlined,
              label: 'full_name'.tr(),
              value: _getUserName(),
              isDark: isDark,
            ),
            const SizedBox(height: 8),
            _buildInfoRow(
              icon: Icons.email_outlined,
              label: 'email'.tr(),
              value: email,
              isDark: isDark,
            ),
            const SizedBox(height: 8),
            _buildInfoRow(
              icon: Icons.admin_panel_settings_outlined,
              label: 'current_role'.tr(),
              value: currentRoleName,
              isDark: isDark,
              valueWidget: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  currentRoleName,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: pc,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _buildInfoRow(
              icon: Icons.circle_outlined,
              label: 'status'.tr(),
              value: statusText,
              isDark: isDark,
              valueWidget: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: statusColor,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    required bool isDark,
    Widget? valueWidget,
  }) {
    return Row(
      children: [
        Icon(
          icon,
          size: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 80,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ),
        Expanded(
          child: valueWidget ??
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
        ),
      ],
    );
  }

  Widget _buildRoleSelectionCard(bool isDark, Color pc) {
    return Card(
      elevation: isDark ? 2 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: RadioGroup<RoleModel>(
          groupValue: _selectedRole,
          onChanged: (value) => setState(() => _selectedRole = value),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.swap_horiz, color: pc, size: 24),
                ),
                const SizedBox(width: 12),
                Text(
                  'select_role'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : pc,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_roles.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    children: [
                      Icon(
                        Icons.people_outline,
                        size: 48,
                        color: isDark ? Colors.grey[400] : Colors.grey,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'no_roles_message'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._roles.map((role) {
                final isSelected = _selectedRole?.id == role.id;
                return _buildRoleOption(
                  role: role,
                  isSelected: isSelected,
                  isDark: isDark,
                  pc: pc,
                );
              }),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildRoleOption({
    required RoleModel role,
    required bool isSelected,
    required bool isDark,
    required Color pc,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected
            ? pc.withValues(alpha: isDark ? 0.15 : 0.05)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: isSelected
            ? Border.all(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                width: 2,
              )
            : Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
                width: 1,
              ),
      ),
      child: RadioListTile<RoleModel>(
        title: Row(
          children: [
            Expanded(
              child: Text(
                role.displayName,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
            if (role.isSystem)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'system'.tr(),
                  style: TextStyle(
                    fontSize: 10,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (!role.isActive)
              Container(
                margin: const EdgeInsets.only(left: 4),
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'inactive'.tr(),
                  style: TextStyle(
                    fontSize: 10,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (role.description != null && role.description!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                role.description!,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.grey[400] : Colors.black54,
                ),
              ),
            ],
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  'permissions_count'.tr(
                    args: [role.permissionIds.length.toString()],
                  ),
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.grey[500] : Colors.grey,
                  ),
                ),
              ],
            ),
          ],
        ),
        value: role,        activeColor: pc,
        selected: isSelected,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  Widget _buildSaveButton(bool isDark, Color pc) {
    return ElevatedButton(
      onPressed: (_isSaving || _selectedRole == null) ? null : _saveRole,
      style: ElevatedButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
        disabledBackgroundColor: pc.withValues(alpha: 0.6),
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
                color: Theme.of(context).colorScheme.onPrimary,
                strokeWidth: 2,
              ),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.save, size: 20),
                const SizedBox(width: 8),
                Text(
                  'save_changes'.tr(),
                  style: const TextStyle(
                    fontSize: 16,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildErrorBanner(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.red.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _error!,
              style: const TextStyle(color: Colors.red, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(Color pc) {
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
              onPressed: _loadData,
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
}
