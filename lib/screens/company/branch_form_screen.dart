// lib/screens/company/branch_form_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import '../../services/auth_service.dart';
import '../../services/branch_service.dart';
import '../../models/branch_model.dart';
import '../../utils/theme_helper.dart';

// ✅ Extension لقراءة الثيم من Context بسهولة
extension ThemeExtensions on BuildContext {
  Color get primaryColor => Theme.of(this).primaryColor;
  Color get scaffoldBackgroundColor => Theme.of(this).scaffoldBackgroundColor;
  Brightness get brightness => Theme.of(this).brightness;
  bool get isDark => brightness == Brightness.dark;
  Color get cardColor => isDark ? ThemeHelper.darkCard : Colors.white;
  Color get borderColor =>
      isDark ? const Color(0xFF334155) : Colors.grey.shade200;
  Color get textPrimary => isDark ? Colors.white : Colors.black87;
  Color get textSecondary => isDark ? Colors.grey[400]! : Colors.grey[600]!;
  Color get textHint => isDark ? Colors.grey[500]! : Colors.grey[400]!;
}

class BranchFormScreen extends StatefulWidget {
  final BranchModel? branch;
  const BranchFormScreen({super.key, this.branch});

  @override
  State<BranchFormScreen> createState() => _BranchFormScreenState();
}

class _BranchFormScreenState extends State<BranchFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _nameArController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _managerNameController = TextEditingController();

  bool _isHeadquarters = false;
  bool _isSaving = false;
  bool get _isEditing => widget.branch != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final b = widget.branch!;
      _nameController.text = b.name;
      _nameArController.text = b.nameAr ?? '';
      _addressController.text = b.address ?? '';
      _cityController.text = b.city ?? '';
      _phoneController.text = b.phone ?? '';
      _emailController.text = b.email ?? '';
      _managerNameController.text = b.managerName ?? '';
      _isHeadquarters = b.isHeadquarters;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameArController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _managerNameController.dispose();
    super.dispose();
  }

  // ============================================================
  // 🆕 استيراد من جهات الاتصال
  // ============================================================
  Future<void> _pickContact() async {
    try {
      final permission = await FlutterContacts.permissions.request(
        PermissionType.read,
      );
      if (permission != PermissionStatus.granted &&
          permission != PermissionStatus.limited) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('contact_permission_required'.tr()),
              backgroundColor: ThemeHelper.warningColor,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          );
        }
        return;
      }

      final contact = await FlutterContacts.native.showPicker(
        properties: {
          ContactProperty.name,
          ContactProperty.phone,
          ContactProperty.email,
          ContactProperty.address,
        },
      );

      if (contact != null && mounted) {
        final displayName = contact.displayName;
        if (displayName != null && displayName.isNotEmpty) {
          _nameController.text = displayName;
        }
        if (contact.phones.isNotEmpty) {
          _phoneController.text = contact.phones.first.number;
        }
        if (contact.emails.isNotEmpty) {
          _emailController.text = contact.emails.first.address;
        }
        if (contact.addresses.isNotEmpty) {
          final addr = contact.addresses.first;
          final addressParts = <String>[];
          if (addr.street?.isNotEmpty ?? false) {
            addressParts.add(addr.street!);
          }
          if (addr.city?.isNotEmpty ?? false) {
            addressParts.add(addr.city!);
            _cityController.text = addr.city!;
          }
          if (addr.country?.isNotEmpty ?? false) {
            addressParts.add(addr.country!);
          }
          _addressController.text = addressParts.join('، ');
        }
        setState(() {});
      }
    } catch (e) {
      debugPrint('❌ خطأ في فتح جهات الاتصال: $e');
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final branchService = Provider.of<BranchService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;
      if (companyId == null) throw Exception('company_not_found'.tr());
      final data = BranchModel(
        companyId: companyId,
        code: widget.branch?.code ?? '',
        name: _nameController.text.trim(),
        nameAr: _nameArController.text.trim().isNotEmpty
            ? _nameArController.text.trim()
            : null,
        address: _addressController.text.trim().isNotEmpty
            ? _addressController.text.trim()
            : null,
        city: _cityController.text.trim().isNotEmpty
            ? _cityController.text.trim()
            : null,
        phone: _phoneController.text.trim().isNotEmpty
            ? _phoneController.text.trim()
            : null,
        email: _emailController.text.trim().isNotEmpty
            ? _emailController.text.trim()
            : null,
        managerName: _managerNameController.text.trim().isNotEmpty
            ? _managerNameController.text.trim()
            : null,
        isHeadquarters: _isHeadquarters,
        createdAt: widget.branch?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final success = _isEditing
          ? await branchService.updateBranch(
                  widget.branch!.id!, data.toJson()) !=
              null
          : await branchService.createBranch(data) != null;

      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _isEditing
                    ? 'branch_updated_successfully'.tr()
                    : 'branch_added_successfully'.tr(),
              ),
              backgroundColor: ThemeHelper.successColor,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          );
          Navigator.pop(context, true);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('operation_failed'.tr()),
              backgroundColor: ThemeHelper.errorColor,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: ThemeHelper.errorColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } finally {
      setState(() => _isSaving = false);
    }
  }

  // ============================================================
  // ✅ بناء حقل الإدخال الموحد (محدث لاستخدام context)
  // ============================================================
  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool isRequired = false,
    bool readOnly = false,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
    Widget? suffixIcon,
    String? Function(String?)? validator,
  }) {
    final isDark = context.isDark;
    final pc = context.primaryColor;

    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: TextStyle(
        color: context.textPrimary,
        fontSize: 16,
      ),
      decoration: InputDecoration(
        labelText: isRequired ? '$label *' : label,
        labelStyle: TextStyle(
          color: context.textSecondary,
        ),
        prefixIcon: Icon(icon, color: pc),
        suffixIcon: suffixIcon,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: readOnly
                ? (isDark ? Colors.grey[600]! : Colors.grey[400]!)
                : context.borderColor,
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
            : context.cardColor,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      validator: validator,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final pc = context.primaryColor;
    final authService = Provider.of<AuthService>(context, listen: false);
    final canManageHeadquarters = authService.isAdmin ||
        authService.hasPermission('settings.manage_company');

    return Scaffold(
      backgroundColor: context.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          _isEditing ? 'edit_branch'.tr() : 'add_new_branch'.tr(),
        ),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // The database generates the branch code and serial atomically.
              if (!_isEditing)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: pc.withValues(alpha: isDark ? 0.15 : 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: pc.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'branch_number'.tr(),
                        style: TextStyle(
                          fontSize: 14,
                          color: context.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'code_will_be_generated_automatically'.tr(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.grey[500] : Colors.grey[500],
                        ),
                      ),
                      ),
                    ],
                  ),
                ),

              // ✅ زر استيراد من جهات الاتصال
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      pc,
                      pc.withValues(alpha: 0.8),
                    ],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: InkWell(
                  onTap: _pickContact,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.contacts_outlined,
                          color: Colors.white,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'import_from_contacts'.tr(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.arrow_forward_ios,
                          color: Colors.white,
                          size: 14,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // ✅ اسم الفرع
              _buildTextField(
                controller: _nameController,
                label: 'branch_name'.tr(),
                icon: Icons.store,
                isRequired: true,
                suffixIcon: IconButton(
                  icon: Icon(Icons.contacts, color: pc),
                  onPressed: _pickContact,
                ),
                validator: (v) =>
                    v?.isEmpty == true ? 'required_field'.tr() : null,
              ),
              const SizedBox(height: 16),

              // ✅ اسم الفرع (عربي)
              _buildTextField(
                controller: _nameArController,
                label: 'branch_name_ar'.tr(),
                icon: Icons.translate,
                isRequired: false,
              ),
              const SizedBox(height: 16),

              // ✅ العنوان
              _buildTextField(
                controller: _addressController,
                label: 'address'.tr(),
                icon: Icons.location_on,
                isRequired: false,
                maxLines: 2,
              ),
              const SizedBox(height: 16),

              // ✅ المدينة
              _buildTextField(
                controller: _cityController,
                label: 'city'.tr(),
                icon: Icons.location_city,
                isRequired: false,
              ),
              const SizedBox(height: 16),

              // ✅ رقم الهاتف
              _buildTextField(
                controller: _phoneController,
                label: 'phone'.tr(),
                icon: Icons.phone,
                isRequired: false,
                keyboardType: TextInputType.phone,
                suffixIcon: IconButton(
                  icon: Icon(Icons.contact_phone, color: pc),
                  onPressed: _pickContact,
                ),
              ),
              const SizedBox(height: 16),

              // ✅ البريد الإلكتروني
              _buildTextField(
                controller: _emailController,
                label: 'email'.tr(),
                icon: Icons.email,
                isRequired: false,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 16),

              // ✅ اسم المدير
              _buildTextField(
                controller: _managerNameController,
                label: 'manager_name'.tr(),
                icon: Icons.person,
                isRequired: false,
              ),
              const SizedBox(height: 16),

              // ✅ مقر رئيسي
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: context.cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: context.borderColor,
                  ),
                ),
                child: SwitchListTile(
                  title: Text(
                    'headquarters'.tr(),
                    style: TextStyle(
                      color: context.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'is_headquarters_description'.tr(),
                    style: TextStyle(
                      color: context.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  value: _isHeadquarters,
                  onChanged: (v) => setState(() => _isHeadquarters = v),
                  activeThumbColor: pc,
                  activeTrackColor: pc.withValues(alpha: 0.4),
                  contentPadding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // ✅ زر الحفظ
              ElevatedButton(
                onPressed: _isSaving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 54),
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
                        _isEditing ? 'save_changes'.tr() : 'add_branch'.tr(),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
