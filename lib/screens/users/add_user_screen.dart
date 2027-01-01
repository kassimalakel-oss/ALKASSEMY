// lib/screens/users/add_user_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/auth_service.dart';
import '../../services/user_service.dart';
import '../../services/role_service.dart';
import '../../services/branch_service.dart';
import '../../models/role_model.dart';
import '../../models/branch_model.dart';
import '../../utils/theme_helper.dart';

class AddUserScreen extends StatefulWidget {
  const AddUserScreen({super.key});

  @override
  State<AddUserScreen> createState() => _AddUserScreenState();
}

class _AddUserScreenState extends State<AddUserScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _jobTitleController = TextEditingController();
  final _departmentController = TextEditingController();

  String? _selectedRole;
  String? _companyId;
  List<RoleModel> _roles = [];

  // متغيرات الفروع
  List<BranchModel> _branches = [];
  List<String> _selectedBranchIds = [];
  bool _isLoadingBranches = false;

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  final UserService _userService = UserService();
  final RoleService _roleService = RoleService();
  final BranchService _branchService = BranchService();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();

      if (_companyId != null) {
        final roles = await _roleService.getRoles(_companyId!);
        await _loadBranches();
        if (mounted) setState(() => _roles = roles);
      }
    } catch (e) {
      debugPrint('Error loading data: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadBranches() async {
    setState(() => _isLoadingBranches = true);
    try {
      if (_companyId != null) {
        _branches = await _branchService.getActiveBranches(_companyId!);

        if (_branches.isNotEmpty && _selectedBranchIds.isEmpty) {
          final defaultBranch = _branches.firstWhere(
            (b) => b.isHeadquarters,
            orElse: () => _branches.first,
          );
          _selectedBranchIds.add(defaultBranch.id!);
        }
      }
    } catch (e) {
      debugPrint('Error loading branches: $e');
    } finally {
      setState(() => _isLoadingBranches = false);
    }
  }

  Future<void> _saveUser() async {
    if (!_formKey.currentState!.validate()) return;
    if (_companyId == null) {
      setState(() => _error = 'company_not_selected'.tr());
      return;
    }

    if (_selectedBranchIds.isEmpty) {
      setState(() => _error = 'select_at_least_one_branch'.tr());
      return;
    }

    if (_selectedRole == null) {
      setState(() => _error = 'role_required'.tr());
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      // ✅ استخدام createUser بدلاً من createUserAndGetUser
      final result = await _userService.createUser(
        fullName: _nameController.text.trim(),
        email: _emailController.text.trim(),
        roleId: _selectedRole,
        roleName: null,
        phone: _phoneController.text.trim(),
        jobTitle: _jobTitleController.text.trim(),
        department: _departmentController.text.trim(),
        branchIds: _selectedBranchIds,
        sendInvitation: true,
      );

      if (result['success'] == true && mounted) {
        // The invitation function creates the profile and branch memberships with rollback on failure.
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('user_added_successfully'.tr()),
            backgroundColor: ThemeHelper.successColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
        Navigator.pop(context, true);
      } else if (mounted) {
        setState(
            () => _error = result['message'] ?? 'failed_to_create_user'.tr());
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ============================================================
  // ✅ بناء واجهة اختيار الفروع - ديناميكية بالكامل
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
    bool obscureText = false,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return TextFormField(
      controller: controller,
      obscureText: obscureText,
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
            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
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
        fillColor: isDark ? ThemeHelper.darkCard : Colors.white,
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

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _jobTitleController.dispose();
    _departmentController.dispose();
    super.dispose();
  }

  // ============================================================
  // ✅ البناء الرئيسي - ديناميكي بالكامل
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final permissionProvider = Provider.of<PermissionProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    // 🔒 التحقق من الصلاحية
    if (!permissionProvider.hasPermission('users.create')) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('add_new_user'.tr()),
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
            title: Text('add_new_user'.tr()),
            centerTitle: true,
            backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0,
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

                      // ✅ البريد الإلكتروني
                      _buildTextField(
                        controller: _emailController,
                        label: 'email'.tr(),
                        icon: Icons.email,
                        isRequired: true,
                        keyboardType: TextInputType.emailAddress,
                        validator: (v) {
                          if (v == null || v.isEmpty) {
                            return 'email_required'.tr();
                          }
                          if (!v.contains('@')) return 'invalid_email'.tr();
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'سيتم إرسال رابط دعوة آمن إلى البريد الإلكتروني، ويحدد الموظف كلمة مروره بنفسه بعد تأكيد البريد.',
                        textAlign: TextAlign.start,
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
                        items: _roles
                            .map((r) => DropdownMenuItem<String>(
                                  value: r.id,
                                  child: Text(r.displayName),
                                ))
                            .toList(),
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

                      // ✅ زر الحفظ
                      ElevatedButton(
                        onPressed: _isSaving ? null : _saveUser,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                          disabledBackgroundColor:
                              isDark ? Colors.grey[700] : Colors.grey[300],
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
                                'save'.tr(),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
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
