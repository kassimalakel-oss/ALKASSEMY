// lib/screens/company/create_company_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../services/company_service.dart';
import '../../services/auth_service.dart';
import '../../models/company_model.dart';

import 'package:easy_localization/easy_localization.dart';
class CreateCompanyScreen extends StatefulWidget {
  final CompanyModel? company; // null = إنشاء جديد

  const CreateCompanyScreen({super.key, this.company});

  @override
  State<CreateCompanyScreen> createState() => _CreateCompanyScreenState();
}

class _CreateCompanyScreenState extends State<CreateCompanyScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _taxNumberController = TextEditingController();
  final _addressController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _logoUrlController = TextEditingController();

  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCompanyData();
  }

  void _loadCompanyData() {
    final company = widget.company;
    if (company != null) {
      _nameController.text = company.name;
      _taxNumberController.text = company.taxNumber ?? '';
      _addressController.text = company.address ?? '';
      _phoneController.text = company.phone ?? '';
      _emailController.text = company.email ?? '';
      _logoUrlController.text = company.logoUrl ?? '';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _taxNumberController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _logoUrlController.dispose();
    super.dispose();
  }

  Future<void> _saveCompany() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final companyService =
          Provider.of<CompanyService>(context, listen: false);
      final isEditing = widget.company != null;

      if (isEditing) {
        // تحديث شركة موجودة
        final data = {
          'name': _nameController.text.trim(),
          'tax_number': _taxNumberController.text.trim().isEmpty
              ? null
              : _taxNumberController.text.trim(),
          'address': _addressController.text.trim().isEmpty
              ? null
              : _addressController.text.trim(),
          'phone': _phoneController.text.trim().isEmpty
              ? null
              : _phoneController.text.trim(),
          'email': _emailController.text.trim().isEmpty
              ? null
              : _emailController.text.trim(),
          'logo_url': _logoUrlController.text.trim().isEmpty
              ? null
              : _logoUrlController.text.trim(),
        };

        final success = await companyService.updateCompany(
          widget.company!.id!,
          data,
        );

        if (success && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('lbl_تم_تحديث_الشركة_بنجاح'.tr()),
              backgroundColor: Colors.green,
            ),
          );
          Navigator.pop(context, true);
        } else {
          setState(() => _error = 'tr_local_93e2bb'.tr());
        }
      } else {
        // ✅ الحصول على معرف المستخدم الحالي والبريد الإلكتروني والاسم
        final authService = Provider.of<AuthService>(context, listen: false);
        final userId = authService.currentUser?.id;
        final userEmail = authService.currentUser?.email;

        if (userId == null) {
          setState(() => _error = 'tr_local_209843'.tr());
          return;
        }

        // ✅ استخدام createCompanyWithOwner بدلاً من createCompanyWithDefaults
        final result = await companyService.createCompanyWithOwner(
          companyName: _nameController.text.trim(),
          ownerEmail: userEmail,
          ownerFullName: _nameController.text.trim(),
        );

        if (result['success'] == true && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('lbl_تم_إنشاء_الشركة_بنجاح'.tr()),
              backgroundColor: Colors.green,
            ),
          );
          // ✅ الانتقال إلى لوحة التحكم
          Navigator.pushReplacementNamed(context, '/dashboard');
        } else {
          setState(() => _error = result['message'] ?? 'company_creation_failed'.tr());
        }
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.company != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'edit_company'.tr() : 'tr_local_a5fb90'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // أيقونة
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.business,
                  size: 40,
                  color: Color(0xFF1A237E),
                ),
              ),
              const SizedBox(height: 24),

              // اسم الشركة
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'company_name'.tr(),
                  hintText: 'lbl_مثال_شركة_اليمن_للتجارة'.tr(),
                  prefixIcon: const Icon(Icons.business),
                  border: const OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'company_name_required'.tr();
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // البريد الإلكتروني
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'supplierEmail'.tr(),
                  hintText: 'infocompanycom'.tr(),
                  prefixIcon: const Icon(Icons.email),
                  border: const OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value != null && value.isNotEmpty) {
                    if (!value.contains('@') || !value.contains('.')) {
                      return 'invalid_email'.tr();
                    }
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // رقم الهاتف
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'phone'.tr(),
                  hintText: '01xxxxxxxxx'.tr(),
                  prefixIcon: const Icon(Icons.phone),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),

              // الرقم الضريبي
              TextFormField(
                controller: _taxNumberController,
                decoration: InputDecoration(
                  labelText: '_pdf_dynamic_label_0086'.tr(),
                  hintText: '123456789'.tr(),
                  prefixIcon: const Icon(Icons.numbers),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),

              // العنوان
              TextFormField(
                controller: _addressController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'warehouseAddress'.tr(),
                  hintText: 'lbl_صنعاء_اليمن'.tr(),
                  prefixIcon: const Icon(Icons.location_on),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),

              // رابط الشعار
              TextFormField(
                controller: _logoUrlController,
                decoration: InputDecoration(
                  labelText: 'lbl_رابط_شعار_الشركة'.tr(),
                  hintText: 'https://example.com/logo.png',
                  prefixIcon: const Icon(Icons.link),
                  border: const OutlineInputBorder(),
                  suffixIcon: _logoUrlController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _logoUrlController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),

              // معاينة الشعار
              if (_logoUrlController.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Container(
                    height: 100,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Image.network(
                        _logoUrlController.text,
                        errorBuilder: (context, error, stackTrace) {
                          return Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.error, color: Colors.red),
                              const SizedBox(height: 8),
                              Text('lbl_تعذر_تحميل_الصورة'.tr()),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),

              const SizedBox(height: 24),

              // ملاحظة للإنشاء الجديد
              if (!isEditing)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 24),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'tr_local_aef6e6'.tr(),
                          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),

              if (_error != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.red),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 24),

              // أزرار الحفظ والإلغاء
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _isSaving ? null : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text('unlink'.tr()),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _saveCompany,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        foregroundColor: Theme.of(context).colorScheme.onPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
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
                          : Text(
                              isEditing ? 'save_changes'.tr() : 'tr_local_9d52d2'.tr(),
                              style: const TextStyle(
                                fontSize: 16,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
