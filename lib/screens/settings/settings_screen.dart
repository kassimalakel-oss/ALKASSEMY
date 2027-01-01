import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../services/auth_service.dart';
import '../../services/company_service.dart';
import '../../providers/permission_provider.dart';
import '../../utils/theme_helper.dart';

import '../company/create_company_screen.dart';
import 'company_settings_screen.dart';
import 'company_logo_settings_screen.dart';
import 'currency_settings_screen.dart';
import 'tax_settings_screen.dart';
import 'user_management_screen.dart';
import 'role_permissions_screen.dart';
import 'audit_logs_screen.dart';
import 'payment_transactions_screen.dart';
import 'opening_balances/opening_balances_screen.dart';
import 'appearance_screen.dart';
import 'offline_sync_status_screen.dart';
import 'app_info_screen.dart';
import '../zakat/zakat_settings_screen.dart';
import '../dashboard/workspace_navigation_scope.dart';

class SettingsPermissions {
  static const String view = 'settings.view';
  static const String update = 'settings.update';
  static const String manageUsers = 'settings.manage_users';
  static const String manageRoles = 'settings.manage_roles';
  static const String manageCompany = 'settings.manage_company';
  static const String manageCurrency = 'settings.manage_currency';
  static const String manageTax = 'settings.manage_tax';
  static const String manageOpeningBalances =
      'settings.manage_opening_balances';
  static const String viewAuditLogs = 'settings.view_audit_logs';
  static const String viewPayments = 'settings.view_payments';
  static const String manageAppearance = 'settings.manage_appearance';
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _userProfile;
  String? _currentCompanyName;
  bool _isLoading = true;

  bool _hasSettingsView = false;
  bool _hasManageUsers = false;
  bool _hasManageRoles = false;
  bool _hasManageCompany = false;
  bool _hasManageCurrency = false;
  bool _hasManageTax = false;
  bool _hasManageOpeningBalances = false;
  bool _hasViewAuditLogs = false;
  bool _hasViewPayments = false;
  bool _hasManageAppearance = true;
  bool _hasZakatAccess = false;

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
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadData() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final authService = context.read<AuthService>();
      final permissionProvider = context.read<PermissionProvider>();
      final companyService = context.read<CompanyService>();

      final profile = await authService.getUserProfile();
      await _loadPermissions(permissionProvider);

      String? companyName;
      final currentId = await authService.getCurrentCompanyId();

      if (currentId != null) {
        final company = await companyService.getCompanyById(currentId);
        companyName = company?.name;
      }

      if (!mounted) return;

      setState(() {
        _userProfile = profile;
        _currentCompanyName = companyName;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading settings data: $e');

      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadPermissions(PermissionProvider pp) async {
    if (pp.isLoading) {
      await Future.delayed(const Duration(milliseconds: 500));
    }

    if (!mounted) return;

    setState(() {
      _hasSettingsView = pp.hasPermission(SettingsPermissions.view);
      _hasZakatAccess = pp.hasPermission('zakat.view') || pp.hasPermission('zakat.manage') || pp.hasPermission('zakat.review') || pp.hasPermission('zakat.approve');
      _hasManageUsers = pp.hasPermission(SettingsPermissions.manageUsers);
      _hasManageRoles = pp.hasPermission(SettingsPermissions.manageRoles);
      _hasManageCompany = pp.hasPermission(SettingsPermissions.manageCompany);
      _hasManageCurrency = pp.hasPermission(SettingsPermissions.manageCurrency);
      _hasManageTax = pp.hasPermission(SettingsPermissions.manageTax);

      _hasManageOpeningBalances =
          pp.hasPermission(SettingsPermissions.manageOpeningBalances);

      _hasViewAuditLogs = pp.hasPermission(SettingsPermissions.viewAuditLogs);

      _hasViewPayments = pp.hasPermission(SettingsPermissions.viewPayments);

      _hasManageAppearance =
          pp.hasPermission(SettingsPermissions.manageAppearance);

      // الحفاظ على السلوك السابق للمظهر.
      if (!_hasManageAppearance) {
        _hasManageAppearance = true;
      }
    });
  }

  Future<void> _navigateToCompanySettings() async {
    final authService = context.read<AuthService>();
    final companyId = await authService.getCurrentCompanyId();

    if (!mounted) return;

    final Widget screen = companyId == null
        ? const CreateCompanyScreen()
        : const CompanySettingsScreen();

    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'company_settings'.tr(), onClosed: () {
        if (mounted) _loadData();
      });
      return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _loadData();
  }

  String _getRoleName() {
    final role = _userProfile?['role'];

    switch (role) {
      case 'admin':
        return 'admin'.tr();
      case 'manager':
        return 'manager'.tr();
      case 'accountant':
        return 'accountant'.tr();
      default:
        return 'viewer'.tr();
    }
  }

  String _getCompanySubtitle() {
    if (_currentCompanyName != null) {
      return '$_currentCompanyName - ${'company_info'.tr()}';
    }

    return 'create_edit_company'.tr();
  }

  String _getAppearanceSubtitle() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return isDark ? 'dark_mode_enabled'.tr() : 'light_mode_enabled'.tr();
  }

  IconData _getAppearanceIcon() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return isDark ? Icons.dark_mode : Icons.light_mode;
  }

  @override
  Widget build(BuildContext context) {
    // الاستماع لتغييرات اللغة.
    final _ = context.locale;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    if (!_hasSettingsView && !_isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('settings'.tr()),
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
                'permission_denied_settings'.tr(),
                style: TextStyle(
                  fontSize: 18,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'permission_denied_message'.tr(),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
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
        title: Text('settings'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(color: primaryColor),
            )
          : ResponsivePageContent(
              child: SingleChildScrollView(
              child: Column(
                children: [
                  _buildProfileSection(primaryColor),
                  const SizedBox(height: 12),

                  // إعدادات المظهر.
                  if (_hasManageAppearance) ...[
                    _buildSection(
                      title: 'appearance'.tr().tr(),
                      icon: _getAppearanceIcon(),
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      items: [
                        _buildMenuItem(
                          title: 'appearance_themes'.tr(),
                          subtitle: _getAppearanceSubtitle(),
                          icon: _getAppearanceIcon(),
                          onTap: () => _navigateTo(
                            context,
                            const AppearanceScreen(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],

                  // إعدادات الشركة والعملات والضرائب.
                  if (_hasManageCompany ||
                      _hasManageCurrency ||
                      _hasManageTax) ...[
                    _buildSection(
                      title: 'company'.tr(),
                      icon: Icons.business,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      items: [
                        if (_hasManageCompany)
                          _buildMenuItem(
                            title: 'company_settings'.tr(),
                            subtitle: _getCompanySubtitle(),
                            icon: Icons.settings,
                            onTap: _navigateToCompanySettings,
                          ),

                        // خيار إدارة شعار الشركة.
                        if (_hasManageCompany)
                          _buildMenuItem(
                            title: 'company_logo'.tr(),
                            subtitle: 'lbl_إضافة_شعار_الشركة_أو_تغييره_أو_حذفه'.tr(),
                            icon: Icons.image_outlined,
                            onTap: () => _navigateTo(
                              context,
                              const CompanyLogoSettingsScreen(),
                            ),
                          ),

                        if (_hasManageCurrency)
                          _buildMenuItem(
                            title: 'currency_settings'.tr(),
                            subtitle: 'currency_settings_desc'.tr(),
                            icon: Icons.currency_exchange,
                            onTap: () => _navigateTo(
                              context,
                              const CurrencySettingsScreen(),
                            ),
                          ),

                        if (_hasManageTax)
                          _buildMenuItem(
                            title: 'tax_settings'.tr(),
                            subtitle: 'tax_settings_desc'.tr(),
                            icon: Icons.receipt,
                            onTap: () => _navigateTo(
                              context,
                              const TaxSettingsScreen(),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (_hasZakatAccess) ...[
                    _buildSection(
                      title: 'zakat_module'.tr(),
                      icon: Icons.volunteer_activism_outlined,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      items: [
                        _buildMenuItem(
                          title: 'zakat_module'.tr(),
                          subtitle: 'zakat_global_framework_note'.tr(),
                          icon: Icons.calculate_outlined,
                          onTap: () => _navigateTo(context, const ZakatSettingsScreen()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],

                  // الأرصدة الافتتاحية.
                  if (_hasManageOpeningBalances) ...[
                    _buildSection(
                      title: 'opening_balances'.tr(),
                      icon: Icons.balance,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      items: [
                        _buildMenuItem(
                          title: 'manage_opening_balances'.tr(),
                          subtitle: 'opening_balances_desc'.tr(),
                          icon: Icons.account_balance_wallet,
                          onTap: () => _navigateTo(
                            context,
                            const OpeningBalancesScreen(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],

                  // إدارة المستخدمين والصلاحيات.
                  if (_hasManageUsers || _hasManageRoles) ...[
                    _buildSection(
                      title: 'users_permissions'.tr(),
                      icon: Icons.people,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      items: [
                        if (_hasManageUsers)
                          _buildMenuItem(
                            title: 'user_management'.tr(),
                            subtitle: 'user_management_desc'.tr(),
                            icon: Icons.people_outline,
                            onTap: () => _navigateTo(
                              context,
                              const UserManagementScreen(),
                            ),
                          ),
                        if (_hasManageRoles)
                          _buildMenuItem(
                            title: 'roles_permissions'.tr(),
                            subtitle: 'roles_permissions_desc'.tr(),
                            icon: Icons.admin_panel_settings,
                            onTap: () => _navigateTo(
                              context,
                              const RolePermissionsScreen(),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],

                  // حالة المزامنة المحلية لكل مستخدم.
                  _buildSection(
                    title: 'offline_sync_status_title'.tr(),
                    icon: Icons.sync,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    items: [
                      _buildMenuItem(
                        title: 'offline_sync_status_title'.tr(),
                        subtitle: 'offline_sync_status_subtitle'.tr(),
                        icon: Icons.cloud_sync_outlined,
                        onTap: () => _navigateTo(
                          context,
                          const OfflineSyncStatusScreen(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // سجل التدقيق والمدفوعات.
                  if (_hasViewAuditLogs || _hasViewPayments) ...[
                    _buildSection(
                      title: 'system'.tr(),
                      icon: Icons.computer,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      items: [
                        if (_hasViewAuditLogs)
                          _buildMenuItem(
                            title: 'audit_logs'.tr(),
                            subtitle: 'audit_logs_desc'.tr(),
                            icon: Icons.history,
                            onTap: () => _navigateTo(
                              context,
                              const AuditLogsScreen(),
                            ),
                          ),
                        if (_hasViewPayments)
                          _buildMenuItem(
                            title: 'payment_transactions'.tr(),
                            subtitle: 'payment_transactions_desc'.tr(),
                            icon: Icons.payment,
                            onTap: () => _navigateTo(
                              context,
                              const PaymentTransactionsScreen(),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],

                  // معلومات التطبيق والمطوّر متاحة من إعدادات المستخدم.
                  _buildSection(
                    title: 'app_information'.tr(),
                    icon: Icons.info_outline,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    items: [
                      _buildMenuItem(
                        title: 'app_information'.tr(),
                        subtitle: 'app_information_subtitle'.tr(),
                        icon: Icons.info_outline,
                        onTap: () => _navigateTo(
                          context,
                          const AppInfoScreen(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // الحساب.
                  _buildSection(
                    title: 'account'.tr(),
                    icon: Icons.person,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    items: [
                      _buildMenuItem(
                        title: 'logout'.tr().tr(),
                        subtitle: 'logout_desc'.tr(),
                        icon: Icons.logout,
                        isLogout: true,
                        onTap: () => _logout(context),
                      ),
                    ],
                  ),

                  const SizedBox(height: 30),
                  Center(
                    child: Text(
                      'version'.tr(args: ['1.1.0-dev.1']),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
              ),
          ),
    );
  }

  Widget _buildProfileSection(Color pc) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.2),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 5,
                ),
              ],
            ),
            child: Center(
              child: Icon(Icons.person, size: 35, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _userProfile?['full_name'] ?? 'user'.tr(),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _userProfile?['email'] ?? '',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _getRoleName(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required Color color,
    required List<Widget> items,
  }) {
    if (items.isEmpty) return const SizedBox.shrink();

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 24),
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 0,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          ...items,
        ],
      ),
    );
  }

  Widget _buildMenuItem({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
    bool isLogout = false,
  }) {
    return ListTile(
      leading: Icon(
        icon,
        color: isLogout ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.onSurfaceVariant,
        size: 24,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: isLogout ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Icon(
        Icons.chevron_right,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }

  Future<void> _navigateTo(BuildContext context, Widget screen) async {
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'settings'.tr(), onClosed: () {
        if (mounted) _loadData();
      });
      return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _loadData();
  }

  Future<void> _logout(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          'logout'.tr(),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        content: Text(
          'confirm_logout'.tr(),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              'cancel'.tr(),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'logout'.tr(),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirm == true && context.mounted) {
      final authService = context.read<AuthService>();
      await authService.signOut();

      if (context.mounted) {
        Navigator.pushReplacementNamed(context, '/login');
      }
    }
  }
}
