// lib/screens/users/edit_user_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/permission_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/user_service.dart';
import '../../services/role_service.dart';
import '../../services/branch_service.dart';
import '../../models/user_model.dart';
import '../../models/role_model.dart';
import '../../models/branch_model.dart';
import '../../utils/theme_helper.dart';

class EditUserScreen extends StatefulWidget {
  final UserProfileModel user;
  const EditUserScreen({super.key, required this.user});

  @override
  State<EditUserScreen> createState() => _EditUserScreenState();
}

class _EditUserScreenState extends State<EditUserScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _jobTitleController = TextEditingController();
  final _departmentController = TextEditingController();

  String? _selectedRole;
  String? _companyId;
  List<RoleModel> _roles = [];
  String? _currentRoleName;

  // متغيرات الفروع
  List<BranchModel> _branches = [];
  List<String> _selectedBranchIds = [];
  bool _isLoadingBranches = false;

  bool _isLoading = false;
  bool _isSaving = false;
  bool _isChangingPassword = false;
  String? _error;

  final UserService _userService = UserService();
  final RoleService _roleService = RoleService();
  final BranchService _branchService = BranchService();

  @override
  void initState() {
    super.initState();
    _loadUserData();
    _loadData();
  }

  void _loadUserData() {
    _nameController.text = widget.user.fullName;
    _emailController.text = widget.user.email;
    _phoneController.text = widget.user.phone ?? '';
    _jobTitleController.text = widget.user.jobTitle ?? '';
    _departmentController.text = widget.user.department ?? '';
    _selectedRole = widget.user.roleId;
    _currentRoleName = widget.user.roleName;
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();

      if (_companyId != null) {
        // تحميل الأدوار
        final roles = await _roleService.getRoles(_companyId!);

        // تحميل فروع المستخدم الحالية
        await _loadUserBranches();

        if (mounted) setState(() => _roles = roles);
      }
    } catch (e) {
      debugPrint('Error loading data: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // تحميل فروع المستخدم الحالية
  Future<void> _loadUserBranches() async {
    setState(() => _isLoadingBranches = true);
    try {
      if (_companyId != null) {
        // جلب جميع الفروع النشطة
        _branches = await _branchService.getActiveBranches(_companyId!);

        // جلب فروع المستخدم الحالية
        final userBranches =
            await _branchService.getUserBranches(widget.user.id);

        // تحديد الفروع المحددة
        _selectedBranchIds =
            userBranches.where((b) => b.id != null).map((b) => b.id!).toList();

        // إذا لم يكن للمستخدم فروع، نحدد الفرع الافتراضي
        if (_selectedBranchIds.isEmpty && _branches.isNotEmpty) {
          final defaultBranch = _branches.firstWhere(
            (b) => b.isHeadquarters,
            orElse: () => _branches.first,
          );
          _selectedBranchIds.add(defaultBranch.id!);
        }
      }
    } catch (e) {
      debugPrint('Error loading user branches: $e');
    } finally {
      setState(() => _isLoadingBranches = false);
    }
  }

  Future<void> _updateUser() async {
    if (!_formKey.currentState!.validate()) return;
    if (_companyId == null) {
      setState(() => _error = 'company_not_selected'.tr());
      return;
    }

    if (_selectedBranchIds.isEmpty) {
      setState(() => _error = 'select_at_least_one_branch'.tr());
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final success = await _userService.updateUserWithAccess(
        userId: widget.user.id,
        fullName: _nameController.text.trim(),
        phone: _phoneController.text.trim().isNotEmpty
            ? _phoneController.text.trim()
            : null,
        jobTitle: _jobTitleController.text.trim().isNotEmpty
            ? _jobTitleController.text.trim()
            : null,
        department: _departmentController.text.trim().isNotEmpty
            ? _departmentController.text.trim()
            : null,
        roleId: _selectedRole,
        branchIds: _selectedBranchIds,
      );

      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('user_updated_successfully'.tr()),
            backgroundColor: ThemeHelper.successColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
        Navigator.pop(context, true);
      } else if (mounted) {
        setState(() => _error = 'failed_to_update_user'.tr());
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ============================================================
  // ✅ بناء واجهة اختيار الفروع
  // ============================================================
  Widget _buildBranchesSection() {
    if (_isLoadingBranches) {
      return Container(
        padding: const EdgeInsets.all(24),
        alignment: Alignment.center,
        child: const CircularProgressIndicator(),
      );
    }

    if (_branches.isEmpty) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.grey[700]! : Colors.grey[200]!,
        ),
        boxShadow: isDark ? null : ThemeHelper.defaultShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.store, size: 20, color: pc),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'allowed_branches'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              const Text(
                '*',
                style: TextStyle(color: ThemeHelper.errorColor, fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'select_branches_description'.tr(),
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_selectedBranchIds.length} / ${_branches.length} ${'branches_selected'.tr()}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.grey[300] : Colors.grey[700],
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    if (_selectedBranchIds.length == _branches.length) {
                      _selectedBranchIds.clear();
                    } else {
                      _selectedBranchIds = _branches
                          .where((b) => b.id != null)
                          .map((b) => b.id!)
                          .toList();
                    }
                  });
                },
                icon: Icon(
                  _selectedBranchIds.length == _branches.length
                      ? Icons.check_box
                      : Icons.check_box_outline_blank,
                  size: 18,
                  color: pc,
                ),
                label: Text(
                  _selectedBranchIds.length == _branches.length
                      ? 'deselect_all'.tr()
                      : 'select_all'.tr(),
                  style: TextStyle(color: pc),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
              ),
            ),
            child: Column(
              children: _branches.map((branch) {
                final isSelected = _selectedBranchIds.contains(branch.id);
                return CheckboxListTile(
                  value: isSelected,
                  onChanged: (value) {
                    setState(() {
                      if (value == true) {
                        _selectedBranchIds.add(branch.id!);
                      } else {
                        _selectedBranchIds.remove(branch.id!);
                      }
                    });
                  },
                  title: Text(
                    branch.displayName,
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  subtitle: Text(
                    '${'code'.tr()}: ${branch.code}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  secondary: branch.isHeadquarters
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: ThemeHelper.primaryColor
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'headquarters'.tr(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: ThemeHelper.primaryColor,
                            ),
                          ),
                        )
                      : null,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: pc,
                  dense: true,
                  tileColor: Colors.transparent,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 0,
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ بناء حقل الإدخال الموحد
  // ============================================================
  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool isRequired = false,
    bool readOnly = false,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      keyboardType: keyboardType,
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black87,
        fontSize: 16,
      ),
      decoration: InputDecoration(
        labelText: isRequired ? '$label *' : label,
        labelStyle: TextStyle(
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
        prefixIcon: Icon(icon, color: pc),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: readOnly
                ? (isDark ? Colors.grey[600]! : Colors.grey[400]!)
                : (isDark ? Colors.grey[700]! : Colors.grey[300]!),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: pc, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: ThemeHelper.errorColor, width: 1.5),
        ),
        filled: true,
        fillColor: readOnly
            ? (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9))
            : (isDark ? ThemeHelper.darkCard : Colors.white),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      validator: validator,
    );
  }

  // ============================================================
  // ✅ بناء حقل القائمة المنسدلة
  // ============================================================
  Widget _buildDropdownField<T>({
    required T? value,
    required String label,
    required IconData icon,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
    bool isRequired = false,
    String? Function(T?)? validator,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: isRequired ? '$label *' : label,
        labelStyle: TextStyle(
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
        prefixIcon: Icon(icon, color: pc),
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
          borderSide: BorderSide(color: pc, width: 2),
        ),
        filled: true,
        fillColor: isDark ? ThemeHelper.darkCard : Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black87,
        fontSize: 16,
      ),
      items: items,
      onChanged: onChanged,
      validator: validator,
    );
  }

  // ============================================================
  // ✅ بناء زر إعادة تعيين كلمة المرور
  // ============================================================
  Widget _buildResetPasswordSection() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.grey[700]! : Colors.grey[200]!,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.lock_reset, size: 20, color: Colors.orange),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'reset_password'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'reset_password_description'.tr(),
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isChangingPassword ? null : _resetPassword,
              icon: _isChangingPassword
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: pc,
                      ),
                    )
                  : const Icon(Icons.send, color: Colors.orange),
              label: Text(
                _isChangingPassword ? 'sending'.tr() : 'send_reset_link'.tr(),
                style: const TextStyle(
                  color: Colors.orange,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.orange.withValues(alpha: 0.5)),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ✅ إعادة تعيين كلمة المرور - استخدام الدالة المتوفرة
  Future<void> _resetPassword() async {
    setState(() {
      _isChangingPassword = true;
      _error = null;
    });

    try {
      // ✅ استخدام الدالة الصحيحة sendPasswordResetEmail
      final result =
          await _userService.sendPasswordResetEmail(widget.user.email);

      if (result && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('reset_link_sent'.tr()),
            backgroundColor: ThemeHelper.successColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      } else if (mounted) {
        setState(() => _error = 'failed_to_send_reset_link'.tr());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('failed_to_send_reset_link'.tr()),
            backgroundColor: ThemeHelper.errorColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('failed_to_send_reset_link'.tr()),
            backgroundColor: ThemeHelper.errorColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isChangingPassword = false);
    }
  }

  // ============================================================
  // ✅ البناء الرئيسي
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final permissionProvider = Provider.of<PermissionProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    // 🔒 التحقق من الصلاحية
    if (!permissionProvider.hasPermission('users.edit')) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('edit_user'.tr()),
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
                  size: 72,
                  color: isDark ? Colors.grey[500] : Colors.grey[400],
                ),
                const SizedBox(height: 16),
                Text(
                  'permission_denied_title'.tr(),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'permission_denied_description'.tr(),
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'contact_admin'.tr(),
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.grey[500] : Colors.grey[500],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Consumer<SettingsProvider>(
      builder: (context, sp, child) {
        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            title: Text('edit_user'.tr()),
            centerTitle: true,
            backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0,
            actions: [
              Container(
                margin: const EdgeInsets.only(right: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.badge, size: 14, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      '#${widget.user.id.substring(0, 6)}',
                      style: const TextStyle(fontSize: 11, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
          body: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ✅ معلومات المستخدم
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: pc.withValues(alpha: isDark ? 0.15 : 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: pc.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: pc.withValues(alpha: 0.2),
                              child: Text(
                                widget.user.fullName
                                    .substring(0, 1)
                                    .toUpperCase(),
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: pc,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.user.fullName,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                  Text(
                                    '${'user_id'.tr()}: ${widget.user.id.substring(0, 8)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.grey[400]
                                          : Colors.grey[600],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: widget.user.isActive
                                    ? Colors.green.withValues(alpha: 0.15)
                                    : Colors.red.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                widget.user.isActive
                                    ? 'active'.tr()
                                    : 'inactive'.tr(),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: widget.user.isActive
                                      ? Colors.green
                                      : Colors.red,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // ✅ الاسم الكامل
                      _buildTextField(
                        controller: _nameController,
                        label: 'full_name'.tr(),
                        icon: Icons.person,
                        isRequired: true,
                        validator: (v) => v == null || v.isEmpty
                            ? 'full_name_required'.tr()
                            : null,
                      ),
                      const SizedBox(height: 16),

                      // ✅ البريد الإلكتروني (للقراءة فقط)
                      _buildTextField(
                        controller: _emailController,
                        label: 'email'.tr(),
                        icon: Icons.email,
                        isRequired: true,
                        readOnly: true,
                        validator: (v) {
                          if (v == null || v.isEmpty) {
                            return 'email_required'.tr();
                          }
                          if (!v.contains('@')) return 'invalid_email'.tr();
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // ✅ رقم الهاتف
                      _buildTextField(
                        controller: _phoneController,
                        label: 'phone'.tr(),
                        icon: Icons.phone,
                        isRequired: false,
                        keyboardType: TextInputType.phone,
                      ),
                      const SizedBox(height: 16),

                      // ✅ الدور
                      _buildDropdownField<String>(
                        value: _selectedRole,
                        label: 'role'.tr(),
                        icon: Icons.admin_panel_settings,
                        isRequired: true,
                        items: [
                          if (_currentRoleName != null &&
                              !_roles.any((r) => r.id == _selectedRole))
                            DropdownMenuItem<String>(
                              value: _selectedRole,
                              child: Row(
                                children: [
                                  const Icon(Icons.info,
                                      size: 16, color: Colors.blue),
                                  const SizedBox(width: 8),
                                  Text('$_currentRoleName (${'current'.tr()})'),
                                ],
                              ),
                            ),
                          ..._roles.map((r) => DropdownMenuItem<String>(
                                value: r.id,
                                child: Text(r.displayName),
                              )),
                        ],
                        onChanged: (v) => setState(() => _selectedRole = v),
                        validator: (v) =>
                            v == null ? 'role_required'.tr() : null,
                      ),
                      const SizedBox(height: 16),

                      // ✅ الفروع
                      _buildBranchesSection(),

                      // ✅ المسمى الوظيفي
                      _buildTextField(
                        controller: _jobTitleController,
                        label: 'job_title'.tr(),
                        icon: Icons.work,
                        isRequired: false,
                      ),
                      const SizedBox(height: 16),

                      // ✅ القسم
                      _buildTextField(
                        controller: _departmentController,
                        label: 'department'.tr(),
                        icon: Icons.business,
                        isRequired: false,
                      ),
                      const SizedBox(height: 16),

                      // ✅ إعادة تعيين كلمة المرور
                      _buildResetPasswordSection(),

                      const SizedBox(height: 24),

                      // ✅ رسالة الخطأ
                      if (_error != null)
                        Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: ThemeHelper.errorColor
                                .withValues(alpha: isDark ? 0.15 : 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color:
                                  ThemeHelper.errorColor.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline,
                                color: ThemeHelper.errorColor,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: ThemeHelper.errorColor,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // ✅ أزرار الإجراءات
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _isSaving
                                  ? null
                                  : () => Navigator.pop(context),
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                side: BorderSide(
                                  color: isDark
                                      ? Colors.grey[600]!
                                      : Colors.grey[400]!,
                                ),
                              ),
                              child: Text(
                                'cancel'.tr(),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? Colors.grey[300]
                                      : Colors.grey[700],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton(
                              onPressed: _isSaving ? null : _updateUser,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 0,
                              ),
                              child: _isSaving
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  : Text(
                                      'update'.tr(),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),

              // ✅ مؤشر التحميل العام
              if (_isLoading)
                Container(
                  color: Colors.black.withValues(alpha: 0.3),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: isDark ? ThemeHelper.darkCard : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: ThemeHelper.strongShadow,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text(
                            'loading'.tr(),
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
