// lib/screens/dashboard/tabs/profile_tab.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../services/auth_service.dart';
import '../../../services/role_service.dart';
import '../../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  String? _roleDisplayName;
  bool _isLoading = true;

  // ✅ متغيرات الفرع
  String? _currentBranchName;
  String? _currentBranchId;

  @override
  void initState() {
    super.initState();
    _loadRoleName();
    _loadCurrentBranch();
  }

  Future<void> _loadRoleName() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final userProfile = await authService.getUserProfile();
    final roleId = userProfile?['role_id'] as String?;
    final companyId = await authService.getCurrentCompanyId();

    if (roleId != null && companyId != null) {
      try {
        final roleService = RoleService();
        final roles = await roleService.getRoles(companyId);
        final role = roles.firstWhere((r) => r.id == roleId);
        if (mounted) {
          setState(() {
            _roleDisplayName = role.displayName;
            _isLoading = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _roleDisplayName = userProfile?['role'] ?? 'lbl_مستخدم'.tr();
            _isLoading = false;
          });
        }
      }
    } else {
      if (mounted) {
        setState(() {
          _roleDisplayName = userProfile?['role'] ?? 'lbl_مستخدم'.tr();
          _isLoading = false;
        });
      }
    }
  }

  // ✅ دالة تحميل الفرع الحالي
  void _loadCurrentBranch() {
    final authService = Provider.of<AuthService>(context, listen: false);
    setState(() {
      _currentBranchName = authService.currentBranchName;
      _currentBranchId = authService.currentBranchId;
    });
  }

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    final screenWidth = MediaQuery.of(context).size.width;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: SingleChildScrollView(
        padding: EdgeInsets.all(screenWidth < 600 ? 16 : 28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // ✅ صورة الملف الشخصي
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: primaryColor.withValues(alpha: isDark ? 0.4 : 0.2),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: CircleAvatar(
                radius: 60,
                backgroundColor: primaryColor,
                child: const Icon(Icons.person, size: 60, color: Colors.white),
              ),
            ),
            const SizedBox(height: 24),

            // ✅ معلومات المستخدم
            FutureBuilder<Map<String, dynamic>?>(
              future: authService.getUserProfile(),
              builder: (context, snapshot) {
                if (!snapshot.hasData || snapshot.data == null) {
                  return CircularProgressIndicator(color: primaryColor);
                }
                final data = snapshot.data!;
                final fullName = data['full_name'] ?? '';
                final email = data['email'] ?? '';

                return Column(
                  children: [
                    Text(
                      fullName,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      email,
                      style: TextStyle(
                        fontSize: 16,
                        color: isDark ? Colors.grey[400] : Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color:
                            primaryColor.withValues(alpha: isDark ? 0.3 : 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: primaryColor.withValues(
                              alpha: isDark ? 0.5 : 0.3),
                          width: 1,
                        ),
                      ),
                      child: _isLoading
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: primaryColor,
                              ),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.shield,
                                  size: 16,
                                  color: primaryColor,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _roleDisplayName ?? 'viewer'.tr(),
                                  style: TextStyle(
                                    color: primaryColor,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 40),

            // ✅ بطاقة معلومات إضافية
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? ThemeHelper.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: isDark
                        ? Colors.black38
                        : Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _buildInfoRow(
                    icon: Icons.email_outlined,
                    label: 'supplierEmail'.tr(),
                    value: authService.currentUser?.email ?? 'tr_local_5883c3'.tr(),
                    isDark: isDark,
                    primaryColor: primaryColor,
                  ),
                  const Divider(height: 20),
                  _buildInfoRow(
                    icon: Icons.calendar_today,
                    label: 'lastLogin'.tr(),
                    value: DateTime.now().toString().substring(0, 16),
                    isDark: isDark,
                    primaryColor: primaryColor,
                  ),
                  const Divider(height: 20),
                  _buildInfoRow(
                    icon: Icons.verified_user,
                    label: 'account_status'.tr(),
                    value: 'verified'.tr(),
                    isDark: isDark,
                    primaryColor: primaryColor,
                    valueColor: Colors.green,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ✅ بطاقة الفرع الحالي
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? ThemeHelper.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: isDark
                        ? Colors.black38
                        : Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _buildInfoRow(
                    icon: Icons.store,
                    label: 'active_branch'.tr(),
                    value: _currentBranchName ?? 'not_specified'.tr(),
                    isDark: isDark,
                    primaryColor: primaryColor,
                  ),
                  const Divider(height: 20),
                  _buildInfoRow(
                    icon: Icons.code,
                    label: 'branchCode'.tr(),
                    value: _currentBranchId ?? 'not_specified'.tr(),
                    isDark: isDark,
                    primaryColor: primaryColor,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),

            // ✅ زر تسجيل الخروج
            ElevatedButton.icon(
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    backgroundColor:
                        isDark ? ThemeHelper.darkCard : Colors.white,
                    title: Text(
                      'lbl_تسجيل_خروج'.tr(),
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87),
                    ),
                    content: Text(
                      'tr_local_5a4ada'.tr(),
                      style: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black54),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: Text(
                          'unlink'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.white70 : Colors.black54),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(
                          'lbl_تسجيل_خروج'.tr(),
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                );

                if (confirm == true) {
                  await authService.signOut();
                  if (context.mounted) {
                    Navigator.pushReplacementNamed(context, '/login');
                  }
                }
              },
              icon: const Icon(Icons.logout),
              label: Text('lbl_تسجيل_خروج'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: isDark ? 2 : 4,
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    required bool isDark,
    required Color primaryColor,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: isDark ? 0.2 : 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 20,
            color: primaryColor,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: valueColor ?? (isDark ? Colors.white : Colors.black87),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
