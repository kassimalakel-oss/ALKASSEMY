// lib/screens/settings/user_management_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/user_service.dart';
import '../../services/role_service.dart';
import '../../services/subscription_service.dart';
import '../../models/role_model.dart';
import '../../providers/permission_provider.dart';
import '../../utils/theme_helper.dart';
import '../subscriptions/subscription_plans_screen.dart';
import '../users/add_user_screen.dart';
import '../../screens/settings/assign_user_branches_screen.dart';

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen>
    with WidgetsBindingObserver {
  List<Map<String, dynamic>> _users = [];
  List<RoleModel> _roles = [];
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  String? _companyId;

  final UserService _userService = UserService();
  final RoleService _roleService = RoleService();
  final SubscriptionService _subscriptionService = SubscriptionService();

  // متغيرات الاشتراك
  bool _canAddUser = true;
  String? _subscriptionMessage;
  int _userLimit = 0;
  int _userCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
    _checkSubscriptionLimits();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ============================================================
  // فحص حدود الاشتراك (معدل)
  // ============================================================
  Future<void> _checkSubscriptionLimits() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId == null) return;

      // ✅ استخدام SubscriptionService مباشرة بدلاً من UserService
      final isValid = await _subscriptionService.isSubscriptionValid(companyId);
      final limits = await _subscriptionService.getCurrentLimits(companyId);

      if (limits != null) {
        _userLimit = (limits['max_users'] ?? 1) as int;
        _userCount = (limits['users_used'] ?? 0) as int;
        _canAddUser = _userCount < _userLimit && isValid;

        if (!_canAddUser) {
          if (!isValid) {
            _subscriptionMessage = 'subscription_expired'.tr();
          } else {
            _subscriptionMessage = 'subscription_limit_reached'.tr();
          }
        } else {
          _subscriptionMessage = null;
        }
      }

      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint('Error checking subscription limits: $e');
      // في حالة الخطأ، نسمح بإضافة المستخدمين مؤقتاً
      if (mounted) {
        setState(() {
          _canAddUser = true;
          _subscriptionMessage = null;
        });
      }
    }
  }

  // التنقل لشاشة الترقية
  void _navigateToSubscriptionPlans() {
    final authService = Provider.of<AuthService>(context, listen: false);
    final companyId = authService.companyId ?? '';
    final userId = authService.currentUser?.id ?? '';

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            SubscriptionPlansScreen(companyId: companyId, userId: userId),
      ),
    ).then((_) => _checkSubscriptionLimits());
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) setState(() {});
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();

      if (_companyId == null) {
        if (mounted) {
          setState(() {
            _error = 'company_not_found'.tr();
            _isLoading = false;
          });
        }
        return;
      }

      final userProfiles = await _userService.getUsers(_companyId!);
      final usersList = userProfiles
          .map((user) => {
                'id': user.id,
                'full_name': user.fullName,
                'email': user.email,
                'phone': user.phone,
                'role': user.role,
                'role_id': user.roleId,
                'job_title': user.jobTitle,
                'department': user.department,
                'is_active': user.isActive,
                'is_verified': user.isVerified,
                'avatar_url': user.avatarUrl,
                'last_login_at': user.lastLoginAt?.toIso8601String(),
                'created_at': user.createdAt.toIso8601String(),
              })
          .toList();

      final roles = await _roleService.getRoles(_companyId!);

      if (mounted) {
        setState(() {
          _users = usersList;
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

  Future<void> _refreshData() async {
    await _loadData();
    await _checkSubscriptionLimits();
  }

  // ============================================================
  // التنقل لإضافة مستخدم مع فحص الاشتراك
  // ============================================================
  void _navigateToAddUser() {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('users.create')) {
      _showPermissionDeniedMessage();
      return;
    }

    if (!_canAddUser) {
      _showSubscriptionLimitDialog();
      return;
    }

    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const AddUserScreen()))
        .then((_) {
      if (mounted) {
        _loadData();
        _checkSubscriptionLimits();
      }
    });
  }

  // ============================================================
  // عرض حوار تجاوز الحدود
  // ============================================================
  void _showSubscriptionLimitDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Row(children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          const SizedBox(width: 8),
          Text('subscription_limit_reached'.tr(),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        ]),
        content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_subscriptionMessage ?? 'subscription_upgrade_required'.tr(),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      height: 1.5)),
              if (_userLimit > 0) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: isDark ? Colors.grey[800] : Colors.grey[100],
                      borderRadius: BorderRadius.circular(8)),
                  child: Row(children: [
                    const Icon(Icons.people, size: 16),
                    const SizedBox(width: 8),
                    Text(
                        '${'subscription_users_limit'.tr()}: $_userCount / $_userLimit',
                        style: const TextStyle(fontWeight: FontWeight.w500)),
                  ]),
                ),
              ],
            ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text('close'.tr())),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _navigateToSubscriptionPlans();
            },
            icon: const Icon(Icons.upgrade, size: 18),
            label: Text('upgrade'.tr()),
            style: ElevatedButton.styleFrom(
                backgroundColor: ThemeHelper.primaryColor,
                foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }

  Future<void> _assignBranchesToUser(Map<String, dynamic> user) async {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('users.edit')) {
      _showPermissionDeniedMessage();
      return;
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => AssignUserBranchesScreen(userId: user['id'])),
    );
    if (result == true && mounted) _loadData();
  }

  void _showPermissionDeniedMessage() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('permission_denied_action'.tr()),
        backgroundColor: Colors.red));
  }

  List<Map<String, dynamic>> get _filteredUsers {
    if (_searchQuery.isEmpty) return _users;
    return _users.where((user) {
      final n = user['full_name']?.toString() ?? '';
      final e = user['email']?.toString() ?? '';
      return n.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          e.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();
  }

  String _getRoleName(String? roleId) {
    if (roleId == null || roleId.isEmpty) return 'no_role'.tr();
    final role = _roles.firstWhere((r) => r.id == roleId,
        orElse: () => RoleModel(
            companyId: '',
            name: '',
            nameAr: 'unknown'.tr(),
            createdAt: DateTime.now(),
            updatedAt: DateTime.now()));
    return role.displayName;
  }

  Color _getRoleColor(String? roleId) {
    if (roleId == null) return Colors.grey;
    const roleColors = {
      'admin': Colors.red,
      'manager': Colors.orange,
      'accountant': Colors.blue,
      'viewer': Colors.purple
    };
    final role = _roles.firstWhere((r) => r.id == roleId,
        orElse: () => RoleModel(
            companyId: '',
            name: '',
            nameAr: '',
            createdAt: DateTime.now(),
            updatedAt: DateTime.now()));
    return Theme.of(context).colorScheme.onSurfaceVariant;
  }

  String _getStatusText(bool isActive) =>
      isActive ? 'active'.tr() : 'inactive'.tr();

  Color _getStatusColor(bool isActive, bool isDark) {
    return isActive
        ? Colors.green.withValues(alpha: isDark ? 0.3 : 0.1)
        : Colors.red.withValues(alpha: isDark ? 0.3 : 0.1);
  }

  Future<void> _assignRoleToUser(Map<String, dynamic> user) async {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('users.edit')) {
      _showPermissionDeniedMessage();
      return;
    }
    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = Theme.of(context).colorScheme.onSurfaceVariant;
    final currentRoleId = user['role_id'] as String?;
    RoleModel? selectedRole;

    final result = await showDialog<RoleModel>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
          title: Text('${'change_role'.tr()} ${user['full_name']}',
              style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
          content: SizedBox(
              width: double.maxFinite,
              child: RadioGroup<RoleModel>(
                  groupValue: selectedRole ??
                      _roles.firstWhere((r) => r.id == currentRoleId,
                          orElse: () => _roles.first),
                  onChanged: (v) => setDialog(() => selectedRole = v),
                  child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        '${'current_role'.tr()}: ${_getRoleName(currentRoleId)}',
                        style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black54)),
                    const SizedBox(height: 16),
                    Text('select_new_role'.tr(),
                        style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87)),
                    const SizedBox(height: 8),
                    ..._roles.map((role) {
                      return RadioListTile<RoleModel>(
                        title: Text(role.displayName,
                            style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87)),
                        subtitle: role.isSystem
                            ? Text('system_role'.tr(),
                                style: TextStyle(
                                    fontSize: 10,
                                    color: isDark ? Colors.grey[400] : null))
                            : null,
                        value: role,
                        activeColor: pc,
                      );
                    }),
                  ]))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('cancel'.tr(),
                    style: TextStyle(color: isDark ? Colors.white70 : null))),
            ElevatedButton(
              onPressed:
                  selectedRole == null || selectedRole?.id == currentRoleId
                      ? null
                      : () => Navigator.pop(context, selectedRole),
              style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  disabledBackgroundColor: pc.withValues(alpha: 0.4)),
              child: Text('assign'.tr()),
            ),
          ],
        ),
      ),
    );

    if (result != null && result.id != currentRoleId) {
      if (!mounted) return;
      setState(() => _isLoading = true);
      try {
        final ok = await _userService.updateUserRole(user['id'], result.id);
        if (mounted && ok) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('role_changed'.tr(args: [result.displayName])),
              backgroundColor: Colors.green));
          final authService = Provider.of<AuthService>(context, listen: false);
          if (user['id'] == authService.currentUser?.id) {
            await authService.refreshUserPermissions();
          }
          await _loadData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('${'error'.tr()}: $e'),
              backgroundColor: Colors.red));
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _toggleUserStatus(Map<String, dynamic> user) async {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('users.edit')) {
      _showPermissionDeniedMessage();
      return;
    }
    if (!mounted) return;

    final isActive = user['is_active'] == true;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text(isActive ? 'deactivate_user'.tr() : 'activate_user'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Text(
            isActive
                ? 'confirm_deactivate'.tr(args: [user['full_name']])
                : 'confirm_activate'.tr(args: [user['full_name']]),
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('cancel'.tr())),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(isActive ? 'deactivate'.tr() : 'activate'.tr(),
                  style: const TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm == true && mounted) {
      setState(() => _isLoading = true);
      try {
        await _userService.toggleUserStatus(user['id'] as String, !isActive);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(
                  isActive ? 'user_deactivated'.tr() : 'user_activated'.tr()),
              backgroundColor: Colors.green));
          await _loadData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('${'error'.tr()}: $e'),
              backgroundColor: Colors.red));
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pp = Provider.of<PermissionProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    if (!pp.hasPermission('users.view')) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
            title: Text('user_management'.tr()),
            centerTitle: true,
            backgroundColor: pc,
            foregroundColor: Colors.white,
            elevation: 0),
        body: Center(
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.lock_outline,
              size: 64, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(height: 16),
          Text('permission_denied_page'.tr(),
              style:
                  TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          const SizedBox(height: 8),
          Text('permission_denied_message'.tr(),
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ])),
      );
    }

    final canCreateUser = pp.hasPermission('users.create');
    final canEditUser = pp.hasPermission('users.edit');

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('user_management'.tr()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
              icon: Icon(Icons.search, color: Theme.of(context).colorScheme.onSurfaceVariant),
              onPressed: () => _showSearchDialog(isDark, pc),
              tooltip: 'search'.tr()),
          IconButton(
              icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
              onPressed: _refreshData,
              tooltip: 'refresh'.tr()),
          if (canCreateUser)
            IconButton(
                icon: Icon(Icons.person_add, color: Theme.of(context).colorScheme.onSurfaceVariant),
                onPressed: _navigateToAddUser,
                tooltip: 'add_user'.tr()),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildErrorWidget(pc)
              : _users.isEmpty
                  ? _buildEmptyWidget(isDark, pc, canCreateUser)
                  : RefreshIndicator(
                      onRefresh: _refreshData,
                      color: pc,
                      backgroundColor:
                          isDark ? ThemeHelper.darkCard : Colors.white,
                      child: Column(children: [
                        // شريط تحذير حدود المستخدمين
                        if (!_canAddUser) _buildLimitWarningBanner(isDark),
                        if (_canAddUser &&
                            _userCount >= _userLimit * 0.8 &&
                            _userLimit > 0)
                          _buildLimitWarningBanner(isDark, isWarning: true),
                        Expanded(
                            child: _buildUsersList(canEditUser, isDark, pc)),
                      ])),
      floatingActionButton: canCreateUser
          ? FloatingActionButton.extended(
              onPressed: _navigateToAddUser,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              icon: Icon(Icons.person_add,
                  color: Theme.of(context).colorScheme.onSurface),
              label: Text('add_user'.tr(),
                  style: TextStyle(
                      color: _canAddUser ? Colors.white : Colors.white70,
                      fontWeight: FontWeight.bold)),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  // ============================================================
  // شريط تحذير الحدود
  // ============================================================
  Widget _buildLimitWarningBanner(bool isDark, {bool isWarning = false}) {
    final percent = _userLimit > 0 ? (_userCount / _userLimit) : 0.0;
    final remaining = _userLimit - _userCount;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isWarning
            ? Colors.orange.withValues(alpha: isDark ? 0.2 : 0.1)
            : Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: isWarning
                ? Colors.orange.withValues(alpha: 0.3)
                : Colors.red.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        Icon(isWarning ? Icons.warning_amber : Icons.error_outline,
            color: isWarning ? Colors.orange : Colors.red, size: 20),
        const SizedBox(width: 8),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              isWarning
                  ? '${'subscription_remaining'.tr()}: $remaining ${'user'.tr()}'
                  : _subscriptionMessage ?? 'subscription_limit_reached'.tr(),
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white70 : Colors.black87)),
          const SizedBox(height: 4),
          LinearProgressIndicator(
              value: percent.clamp(0.0, 1.0),
              backgroundColor: (isWarning ? Colors.orange : Colors.red)
                  .withValues(alpha: 0.1),
              valueColor: AlwaysStoppedAnimation<Color>(
                  isWarning ? Colors.orange : Colors.red),
              minHeight: 4,
              borderRadius: BorderRadius.circular(2)),
          const SizedBox(height: 2),
          Text('$_userCount / $_userLimit',
              style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context).colorScheme.onSurfaceVariant[600])),
        ])),
        if (!isWarning)
          TextButton(
              onPressed: _navigateToSubscriptionPlans,
              child: Text('upgrade'.tr(),
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600))),
      ]),
    );
  }

  Widget _buildErrorWidget(Color pc) => Center(
      child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.error_outline, size: 80, color: Colors.red),
            const SizedBox(height: 16),
            Text(_error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: Colors.red)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
                onPressed: _loadData,
                icon: const Icon(Icons.refresh),
                label: Text('retry'.tr()),
                style: ElevatedButton.styleFrom(backgroundColor: pc)),
          ])));

  Widget _buildEmptyWidget(bool isDark, Color pc, bool canCreate) => Center(
      child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                    color: (isDark ? Colors.grey[800] : Colors.grey)!
                        .withValues(alpha: 0.1),
                    shape: BoxShape.circle),
                child: Icon(Icons.people_outline,
                    size: 50, color: isDark ? Colors.grey[400] : Colors.grey)),
            const SizedBox(height: 24),
            Text('no_users'.tr(),
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 8),
            Text('no_users_message'.tr(),
                style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.grey[400] : Colors.grey)),
            if (canCreate) ...[
              const SizedBox(height: 24),
              ElevatedButton.icon(
                  onPressed: _navigateToAddUser,
                  icon: const Icon(Icons.person_add),
                  label: Text('add_user'.tr()),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: pc,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12))),
            ],
          ])));

  Widget _buildUsersList(bool canEdit, bool isDark, Color pc) =>
      ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
        itemCount: _filteredUsers.length,
        itemBuilder: (_, i) {
          final user = _filteredUsers[i];
          final isActive = user['is_active'] == true;
          final roleId = user['role_id'] as String?;
          final roleColor = _getRoleColor(roleId);
          final userName = user['full_name']?.toString() ?? '';
          final userEmail = user['email']?.toString() ?? '';

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: InkWell(
              onTap: canEdit ? () => _assignRoleToUser(user) : null,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                            color: roleColor.withValues(
                                alpha: isDark ? 0.25 : 0.15),
                            borderRadius: BorderRadius.circular(12)),
                        child: Center(
                            child: Text(
                                userName.isNotEmpty
                                    ? userName[0].toUpperCase()
                                    : 'U',
                                style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: roleColor)))),
                    const SizedBox(width: 16),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(userName,
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      isDark ? Colors.white : Colors.black87)),
                          const SizedBox(height: 4),
                          Text(userEmail,
                              style: TextStyle(
                                  fontSize: 13,
                                  color:
                                      isDark ? Colors.grey[400] : Colors.grey)),
                          const SizedBox(height: 6),
                          Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                  color: roleColor.withValues(
                                      alpha: isDark ? 0.2 : 0.1),
                                  borderRadius: BorderRadius.circular(12)),
                              child: Text(_getRoleName(roleId),
                                  style: TextStyle(
                                      fontSize: 11, color: roleColor))),
                        ])),
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                  color: _getStatusColor(isActive, isDark),
                                  borderRadius: BorderRadius.circular(12)),
                              child: Text(_getStatusText(isActive),
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: isActive
                                          ? Colors.green
                                          : Colors.red))),
                          if (canEdit) ...[
                            const SizedBox(height: 8),
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              IconButton(
                                  icon: const Icon(Icons.store,
                                      size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                  onPressed: () => _assignBranchesToUser(user),
                                  tooltip: 'assign_branches'.tr(),
                                  constraints: const BoxConstraints(),
                                  padding: EdgeInsets.zero),
                              const SizedBox(width: 8),
                              IconButton(
                                  icon: const Icon(Icons.admin_panel_settings,
                                      size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                  onPressed: () => _assignRoleToUser(user),
                                  tooltip: 'change_role'.tr(),
                                  constraints: const BoxConstraints(),
                                  padding: EdgeInsets.zero),
                              const SizedBox(width: 8),
                              IconButton(
                                  icon: Icon(
                                      isActive
                                          ? Icons.block
                                          : Icons.check_circle,
                                      size: 20,
                                      color: isActive
                                          ? Colors.orange
                                          : Colors.green),
                                  onPressed: () => _toggleUserStatus(user),
                                  tooltip: isActive
                                      ? 'deactivate'.tr()
                                      : 'activate'.tr(),
                                  constraints: const BoxConstraints(),
                                  padding: EdgeInsets.zero),
                            ]),
                          ],
                        ]),
                  ])),
            ),
          );
        },
      );

  void _showSearchDialog(bool isDark, Color pc) => showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
              title: Row(children: [
                Icon(Icons.search, color: pc),
                const SizedBox(width: 8),
                Text('search_user'.tr(),
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87))
              ]),
              content: TextField(
                  autofocus: true,
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87),
                  decoration: InputDecoration(
                      hintText: 'search_by_name_email'.tr(),
                      prefixIcon: Icon(Icons.search,
                          color: isDark ? Colors.grey[400] : null),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      filled: true,
                      fillColor:
                          isDark ? const Color(0xFF2C2C2C) : Colors.white),
                  onChanged: (v) {
                    setDialogState(() {});
                    setState(() => _searchQuery = v);
                  }),
              actions: [
                TextButton.icon(
                    onPressed: () {
                      setState(() => _searchQuery = '');
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.clear),
                    label: Text('clear'.tr())),
                ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(backgroundColor: pc),
                    child: Text('close'.tr())),
              ],
            ),
          ));
}
