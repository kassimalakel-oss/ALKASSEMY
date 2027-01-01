// lib/screens/parties/add_party_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/auth_service.dart';
import '../../services/party_service.dart';
import '../../models/party_model.dart';
import '../../utils/theme_helper.dart';

class AddPartyScreen extends StatefulWidget {
  final String? initialRole;
  final bool showOpeningBalance;

  const AddPartyScreen({
    super.key,
    this.initialRole,
    this.showOpeningBalance = false,
  });

  @override
  State<AddPartyScreen> createState() => _AddPartyScreenState();
}

class _AddPartyScreenState extends State<AddPartyScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();
  final _taxNumberController = TextEditingController();
  final _companyNameController = TextEditingController();
  final _vatNumberController = TextEditingController();
  final _commercialRegisterController = TextEditingController();
  final _mobileController = TextEditingController();
  final _cityController = TextEditingController();
  final _countryController = TextEditingController();
  final _postalCodeController = TextEditingController();
  final _websiteController = TextEditingController();
  final _creditDaysController = TextEditingController(text: '30');
  final _currencyController = TextEditingController();
  final _creditLimitController = TextEditingController();
  final _openingBalanceController = TextEditingController();

  String? _companyId;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;
  String? _generatedCode;

  final List<Map<String, dynamic>> _availableRoles = [
    {
      'value': 'customer',
      'label': 'customer',
      'icon': Icons.person,
      'color': Colors.blue,
    },
    {
      'value': 'supplier',
      'label': 'supplier',
      'icon': Icons.business,
      'color': Colors.orange,
    },
    {
      'value': 'employee',
      'label': 'employee',
      'icon': Icons.badge,
      'color': Colors.teal,
    },
  ];

  List<String> _selectedRoles = [];
  String _entityKind = 'person';
  String _contactType = 'contact';
  String? _parentPartyId;
  List<PartyModel> _parentCandidates = [];
  PartyModel? _existingPartyToExtend;
  final PartyService _partyService = PartyService();

  @override
  void initState() {
    super.initState();
    _loadCompanyId();
    _generatePartyCode();

    if (widget.initialRole != null &&
        _availableRoles.any((r) => r['value'] == widget.initialRole)) {
      _selectedRoles = [widget.initialRole!];
    } else {
      _selectedRoles = ['customer'];
    }
  }

  Future<void> _loadCompanyId() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();
      if (_companyId != null) {
        final parties = await _partyService.getAllParties(_companyId!);
        _parentCandidates = parties
            .where((party) => party.isActive && party.entityKind == 'company')
            .toList();
      }
    } catch (e) {
      debugPrint('Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _generatePartyCode() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId == null) return;

      final parties = await _partyService.getAllParties(companyId);

      int lastNumber = 0;
      for (var party in parties) {
        final code = party.code;
        if (code.startsWith('PRT-')) {
          final numberStr = code.replaceFirst('PRT-', '');
          final number = int.tryParse(numberStr);
          if (number != null && number > lastNumber) lastNumber = number;
        }
      }

      final nextNumber = lastNumber + 1;
      _generatedCode = 'PRT-${nextNumber.toString().padLeft(4, '0')}';
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('❌ خطأ في توليد الكود: $e');
      _generatedCode = 'PRT-${DateTime.now().millisecondsSinceEpoch}';
      if (mounted) setState(() {});
    }
  }

  // ============================================================
  // 🆕 استيراد من جهات الاتصال
  // ============================================================
  Future<void> _pickContact() async {
    try {
      if (!await FlutterContacts.requestPermission()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('contact_permission_required'.tr()),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      final contact = await FlutterContacts.openExternalPick();

      if (contact != null && mounted) {
        final displayName = contact.displayName;
        if (displayName.isNotEmpty) {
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
          if (addr.street.isNotEmpty) addressParts.add(addr.street);
          if (addr.city.isNotEmpty) addressParts.add(addr.city);
          if (addr.country.isNotEmpty) addressParts.add(addr.country);
          _addressController.text = addressParts.join('، ');
        }

        setState(() {});
      }
    } catch (e) {
      debugPrint('❌ خطأ في فتح جهات الاتصال: $e');
    }
  }

  // A party insert is authorized by the unified permission or by the
  // permission for every selected role. Company admins are also authorized;
  // the database RLS policy independently validates the company-admin role.
  bool _canCreateParty(PermissionProvider permissions) {
    if (_existingPartyToExtend != null) {
      return permissions.isAdmin || permissions.hasPermission('parties.update');
    }
    if (permissions.isAdmin || permissions.hasPermission('parties.create')) {
      return true;
    }
    // Every selected role must be authorized; a permission for one role
    // must not authorize creating a multi-role party.
    return _selectedRoles.isNotEmpty &&
        _selectedRoles.every((role) {
          final module = switch (role) {
            'customer' => 'customers',
            'supplier' => 'suppliers',
            'employee' => 'employees',
            _ => null,
          };
          return module != null && permissions.hasPermission('$module.create');
        });
  }

  Future<void> _chooseExistingParty() async {
    if (_companyId == null) return;
    final parties = await _partyService.getAllParties(_companyId!);
    if (!mounted) return;
    String filter = '';
    final selected = await showDialog<PartyModel>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('select_existing_party'.tr()),
          content: SizedBox(
            width: 520,
            height: 420,
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'search_parties'.tr(),
                  ),
                  onChanged: (value) =>
                      setDialogState(() => filter = value.trim().toLowerCase()),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: parties
                        .where((party) {
                          final q = filter;
                          return q.isEmpty ||
                              party.displayName.toLowerCase().contains(q) ||
                              party.code.toLowerCase().contains(q) ||
                              (party.phone ?? '').toLowerCase().contains(q) ||
                              (party.taxNumber ?? '').toLowerCase().contains(
                                q,
                              ) ||
                              (party.vatNumber ?? '').toLowerCase().contains(
                                q,
                              ) ||
                              (party.commercialRegister ?? '')
                                  .toLowerCase()
                                  .contains(q);
                        })
                        .map(
                          (party) => ListTile(
                            leading: Icon(
                              party.typeIcon,
                              color: party.typeColor,
                            ),
                            title: Text(party.displayName),
                            subtitle: Text(
                              '${party.code} • ${party.rolesDisplayAr}',
                            ),
                            onTap: () => Navigator.of(dialogContext).pop(party),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text('cancel'.tr()),
            ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _existingPartyToExtend = selected;
      _nameController.text = selected.displayName;
      _phoneController.text = selected.phone ?? '';
      _emailController.text = selected.email ?? '';
      _addressController.text = selected.address ?? '';
      _companyNameController.text = selected.companyName ?? '';
      _taxNumberController.text = selected.taxNumber ?? '';
      _vatNumberController.text = selected.vatNumber ?? '';
      _commercialRegisterController.text = selected.commercialRegister ?? '';
      _mobileController.text = selected.mobile ?? '';
      _cityController.text = selected.city ?? '';
      _countryController.text = selected.country ?? '';
      _postalCodeController.text = selected.postalCode ?? '';
      _websiteController.text = selected.website ?? '';
      _creditDaysController.text = selected.creditDays.toString();
      _currencyController.text = selected.preferredCurrencyCode ?? '';
      _creditLimitController.text = selected.creditLimit?.toString() ?? '';
      _entityKind = selected.entityKind;
      _contactType = selected.contactType;
      _parentPartyId = selected.parentPartyId;
      _selectedRoles = <String>{...selected.roles, ..._selectedRoles}.toList();
    });
  }

  // ============================================================
  // 💾 حفظ الجهة + ضمان ربط حسابات الذمم الافتراضية
  // ============================================================
  Future<void> _saveParty() async {
    if (!_formKey.currentState!.validate()) return;
    final pp = Provider.of<PermissionProvider>(context, listen: false);
    if (!_canCreateParty(pp)) {
      _showPermissionDeniedMessage();
      return;
    }
    if (_companyId == null) {
      setState(() => _error = 'company_required'.tr());
      return;
    }
    if (_selectedRoles.isEmpty) {
      setState(() => _error = 'select_at_least_one_role'.tr());
      return;
    }
    if (_existingPartyToExtend == null && _generatedCode == null) {
      setState(() => _error = 'code_generation_error'.tr());
      return;
    }

    final openingBalance = double.tryParse(_openingBalanceController.text) ?? 0;
    if (_existingPartyToExtend != null && openingBalance != 0) {
      setState(
        () => _error =
            'لا يمكن ترحيل رصيد افتتاحي أثناء إضافة دور إلى جهة موجودة. استخدم إجراء الرصيد الافتتاحي الخاص بالدور بعد الحفظ.',
      );
      return;
    }
    if (_existingPartyToExtend != null &&
        !pp.isAdmin &&
        !pp.hasPermission('parties.update')) {
      _showPermissionDeniedMessage();
      return;
    }
    if (openingBalance != 0 &&
        _selectedRoles.contains('customer') &&
        _selectedRoles.contains('supplier')) {
      setState(
        () => _error =
            'لا يمكن إدخال رصيد افتتاحي واحد لجهة تجمع بين العميل والمورد. أنشئ الجهة أولاً ثم سجّل رصيد كل حساب من شاشته المختصة.',
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    _partyService.clearError();
    try {
      String partyType = _selectedRoles.length > 1
          ? 'all'
          : _selectedRoles.first;

      final party = PartyModel(
        id: null,
        companyId: _companyId!,
        partyType: partyType,
        roles: _selectedRoles,
        code: _generatedCode ?? _existingPartyToExtend?.code ?? '',
        firstName: _nameController.text.trim(),
        fullName: _nameController.text.trim(),
        phone: _phoneController.text.trim().isNotEmpty
            ? _phoneController.text.trim()
            : null,
        email: _emailController.text.trim().isNotEmpty
            ? _emailController.text.trim()
            : null,
        address: _addressController.text.trim().isNotEmpty
            ? _addressController.text.trim()
            : null,
        taxNumber: _taxNumberController.text.trim().isNotEmpty
            ? _taxNumberController.text.trim()
            : null,
        companyName: _companyNameController.text.trim().isNotEmpty
            ? _companyNameController.text.trim()
            : null,
        vatNumber: _vatNumberController.text.trim().isNotEmpty
            ? _vatNumberController.text.trim()
            : null,
        commercialRegister: _commercialRegisterController.text.trim().isNotEmpty
            ? _commercialRegisterController.text.trim()
            : null,
        mobile: _mobileController.text.trim().isNotEmpty
            ? _mobileController.text.trim()
            : null,
        city: _cityController.text.trim().isNotEmpty
            ? _cityController.text.trim()
            : null,
        country: _countryController.text.trim().isNotEmpty
            ? _countryController.text.trim()
            : null,
        postalCode: _postalCodeController.text.trim().isNotEmpty
            ? _postalCodeController.text.trim()
            : null,
        website: _websiteController.text.trim().isNotEmpty
            ? _websiteController.text.trim()
            : null,
        entityKind: _entityKind,
        parentPartyId: (_parentPartyId?.isNotEmpty ?? false)
            ? _parentPartyId
            : null,
        contactType: _contactType,
        creditDays: int.tryParse(_creditDaysController.text) ?? 30,
        preferredCurrencyCode: _currencyController.text.trim().isNotEmpty
            ? _currencyController.text.trim().toUpperCase()
            : null,
        creditLimit: double.tryParse(_creditLimitController.text) ?? 0,
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      // Create a new identity, or add the selected role(s) to the
      // existing unified contact without creating a duplicate record.
      final PartyModel? created;
      if (_existingPartyToExtend != null) {
        final mergedRoles = <String>{
          ..._existingPartyToExtend!.roles,
          ..._selectedRoles,
        }.toList();
        created = await _partyService.updateParty(_existingPartyToExtend!.id!, {
          'roles': mergedRoles,
          'party_type': mergedRoles.length > 1 ? 'all' : mergedRoles.first,
          'first_name': _nameController.text.trim(),
          'full_name': _nameController.text.trim(),
          'phone': _phoneController.text.trim().isEmpty
              ? null
              : _phoneController.text.trim(),
          'email': _emailController.text.trim().isEmpty
              ? null
              : _emailController.text.trim(),
          'address': _addressController.text.trim().isEmpty
              ? null
              : _addressController.text.trim(),
          'tax_number': _taxNumberController.text.trim().isEmpty
              ? null
              : _taxNumberController.text.trim(),
          'company_name': _companyNameController.text.trim().isEmpty
              ? null
              : _companyNameController.text.trim(),
          'vat_number': _vatNumberController.text.trim().isEmpty
              ? null
              : _vatNumberController.text.trim(),
          'commercial_register':
              _commercialRegisterController.text.trim().isEmpty
              ? null
              : _commercialRegisterController.text.trim(),
          'mobile': _mobileController.text.trim().isEmpty
              ? null
              : _mobileController.text.trim(),
          'city': _cityController.text.trim().isEmpty
              ? null
              : _cityController.text.trim(),
          'country': _countryController.text.trim().isEmpty
              ? null
              : _countryController.text.trim(),
          'postal_code': _postalCodeController.text.trim().isEmpty
              ? null
              : _postalCodeController.text.trim(),
          'website': _websiteController.text.trim().isEmpty
              ? null
              : _websiteController.text.trim(),
          'entity_kind': _entityKind,
          'parent_party_id': _parentPartyId,
          'contact_type': _contactType,
          'credit_days': int.tryParse(_creditDaysController.text) ?? 30,
          'preferred_currency_code': _currencyController.text.trim().isEmpty
              ? null
              : _currencyController.text.trim().toUpperCase(),
          'credit_limit': double.tryParse(_creditLimitController.text) ?? 0,
        });
      } else {
        created = await _partyService.createParty(party);
      }

      if (created == null || !mounted) {
        if (mounted) {
          setState(
            () => _error = _partyService.error ?? 'party_create_failed'.tr(),
          );
        }
        return;
      }

      // ============================================================
      // 2) اربط حساب الذمم الافتراضي للشركة (مع الحفاظ على أي حساب مخصص موجود)
      // ============================================================
      PartyModel updatedParty = created;

      if (created.isCustomer) {
        final customerAccount = await _partyService.createCustomerAccount(
          created,
        );
        if (customerAccount == null) {
          throw Exception(
            'تعذر إنشاء أو ربط الحساب المحاسبي للعميل. لم تكتمل العملية.',
          );
        }
        debugPrint('✅ حساب ذمم العملاء: ${customerAccount.code}');
      }

      if (created.isSupplier) {
        final supplierAccount = await _partyService.createSupplierAccount(
          created,
        );
        if (supplierAccount == null) {
          throw Exception(
            'تعذر إنشاء أو ربط الحساب المحاسبي للمورد. لم تكتمل العملية.',
          );
        }
        debugPrint('✅ حساب ذمم الموردين: ${supplierAccount.code}');
      }

      // 3) أعد تحميل الجهة لقراءة الحسابات المُنشأة
      final refreshed = await _partyService.getPartyById(created.id!);
      if (refreshed == null ||
          (created.isCustomer && refreshed.customerAccountId == null) ||
          (created.isSupplier && refreshed.supplierAccountId == null)) {
        throw Exception(
          'لم يتم تأكيد ربط جميع الحسابات المحاسبية بالجهة. لم تكتمل العملية.',
        );
      }
      updatedParty = refreshed;

      // ============================================================
      // 4) الرصيد الافتتاحي (إن وُجد)
      // ============================================================
      if (openingBalance != 0) {
        if (updatedParty.isCustomer && updatedParty.customerAccountId != null) {
          final posted = await _partyService.postCustomerOpeningBalance(
            updatedParty,
            openingBalance,
          );
          if (!posted) {
            throw Exception('فشل ترحيل الرصيد الافتتاحي للعميل.');
          }
        } else if (updatedParty.isSupplier &&
            updatedParty.supplierAccountId != null) {
          final posted = await _partyService.postSupplierOpeningBalance(
            updatedParty,
            openingBalance,
          );
          if (!posted) {
            throw Exception('فشل ترحيل الرصيد الافتتاحي للمورد.');
          }
        } else {
          throw Exception(
            'لا يمكن ترحيل الرصيد الافتتاحي: الحساب المحاسبي غير مرتبط.',
          );
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'party_created'.tr()} - ${updatedParty.code}'),
            backgroundColor: Colors.green,
          ),
        );
        final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('permission_denied_create_party'.tr()),
        backgroundColor: Colors.red,
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _taxNumberController.dispose();
    _companyNameController.dispose();
    _vatNumberController.dispose();
    _commercialRegisterController.dispose();
    _mobileController.dispose();
    _cityController.dispose();
    _countryController.dispose();
    _postalCodeController.dispose();
    _websiteController.dispose();
    _creditDaysController.dispose();
    _currencyController.dispose();
    _creditLimitController.dispose();
    _openingBalanceController.dispose();
    super.dispose();
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    String? hint,
    String? suffix,
    TextInputType? keyboardType,
    int maxLines = 1,
    String? Function(String?)? validator,
    Widget? suffixIcon,
    required bool isDark,
    required Color primaryColor,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: isDark ? Colors.grey[400] : null),
        hintText: hint,
        hintStyle: TextStyle(color: isDark ? Colors.grey[600] : Colors.grey),
        prefixIcon: Icon(icon, color: isDark ? Colors.grey[400] : null),
        suffixIcon: suffixIcon,
        suffixText: suffix,
        suffixStyle: TextStyle(
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primaryColor, width: 2),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      validator: validator,
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final pp = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final canCreate = _canCreateParty(pp);

    if (!canCreate) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('add_party'.tr()),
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
                color: isDark ? Colors.grey[400] : Colors.grey,
              ),
              const SizedBox(height: 16),
              Text(
                'permission_denied_create_party'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'permission_denied_message'.tr(),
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
        title: Text('add_party'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
      ),
      body: Stack(
        children: [
          ResponsivePageContent(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 🆕 زر استيراد من جهات الاتصال
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.blue.shade600, Colors.blue.shade400],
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
                    const SizedBox(height: 16),

                    // كود الجهة
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.grey[800] : Colors.grey[100],
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? Colors.grey[600]! : Colors.grey[300]!,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.numbers,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'party_code'.tr(),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                              Text(
                                _generatedCode ?? 'tr_local_e8e6bd'.tr(),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'auto_generated'.tr(),
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.green,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    _buildTextField(
                      _nameController,
                      'party_name'.tr(),
                      Icons.business,
                      validator: (v) => v == null || v.isEmpty
                          ? 'party_name_required'.tr()
                          : null,
                      isDark: isDark,
                      primaryColor: pc,
                      suffixIcon: IconButton(
                        icon: Icon(Icons.contacts, color: pc),
                        onPressed: _pickContact,
                        tooltip: 'import_from_contacts'.tr(),
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (pp.isAdmin || pp.hasPermission('parties.update'))
                      OutlinedButton.icon(
                        onPressed: _isSaving ? null : _chooseExistingParty,
                        icon: const Icon(Icons.person_search_outlined),
                        label: Text(
                          _existingPartyToExtend == null
                              ? 'select_existing_party'.tr()
                              : '${'existing_party_selected'.tr()}: ${_existingPartyToExtend!.displayName}',
                        ),
                      ),
                    if (_existingPartyToExtend != null)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton.icon(
                          onPressed: () => setState(() {
                            _existingPartyToExtend = null;
                            _selectedRoles = widget.initialRole != null
                                ? [widget.initialRole!]
                                : ['customer'];
                          }),
                          icon: const Icon(Icons.close),
                          label: Text('clear_existing_party'.tr()),
                        ),
                      ),
                    const SizedBox(height: 12),
                    // اختيار الأدوار
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'select_roles'.tr(),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'select_at_least_one_role'.tr(),
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.grey[400]
                                  : Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 12),
                          ..._availableRoles.map((role) {
                            final value = role['value'] as String;
                            final label = role['label'] as String;
                            final icon = role['icon'] as IconData;
                            final color = role['color'] as Color;
                            final isSelected = _selectedRoles.contains(value);
                            return CheckboxListTile(
                              value: isSelected,
                              onChanged: (bool? checked) {
                                setState(() {
                                  if (checked == true) {
                                    _selectedRoles.add(value);
                                  } else {
                                    _selectedRoles.remove(value);
                                  }
                                });
                              },
                              title: Text(
                                label.tr(),
                                style: TextStyle(
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              secondary: Icon(icon, color: color),
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                              activeColor: color,
                              contentPadding: EdgeInsets.zero,
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    _buildTextField(
                      _phoneController,
                      'phone'.tr(),
                      Icons.phone,
                      keyboardType: TextInputType.phone,
                      isDark: isDark,
                      primaryColor: pc,
                      suffixIcon: IconButton(
                        icon: Icon(Icons.contact_phone, color: pc),
                        onPressed: _pickContact,
                        tooltip: 'tr_local_a7d0bb'.tr(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _emailController,
                      'email'.tr(),
                      Icons.email,
                      keyboardType: TextInputType.emailAddress,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _mobileController,
                      'mobile'.tr(),
                      Icons.phone_android,
                      keyboardType: TextInputType.phone,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _addressController,
                      'address'.tr(),
                      Icons.location_on,
                      maxLines: 2,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _cityController,
                      'city'.tr(),
                      Icons.location_city,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _countryController,
                      'country'.tr(),
                      Icons.public,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _postalCodeController,
                      'postal_code'.tr(),
                      Icons.markunread_mailbox,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _companyNameController,
                      'company_name'.tr(),
                      Icons.apartment,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _taxNumberController,
                      'tax_number'.tr(),
                      Icons.receipt,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _vatNumberController,
                      'vat_number'.tr(),
                      Icons.receipt_long,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _commercialRegisterController,
                      'commercial_register'.tr(),
                      Icons.business_center,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _websiteController,
                      'website'.tr(),
                      Icons.language,
                      keyboardType: TextInputType.url,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _entityKind,
                      decoration: InputDecoration(
                        labelText: 'entity_kind'.tr(),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'person',
                          child: Text('person'.tr()),
                        ),
                        DropdownMenuItem(
                          value: 'company',
                          child: Text('company'.tr()),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => _entityKind = value ?? 'person'),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _contactType,
                      decoration: InputDecoration(
                        labelText: 'contact_type'.tr(),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'contact',
                          child: Text('contact'.tr()),
                        ),
                        DropdownMenuItem(
                          value: 'invoice',
                          child: Text('invoice_address'.tr()),
                        ),
                        DropdownMenuItem(
                          value: 'delivery',
                          child: Text('delivery_address'.tr()),
                        ),
                        DropdownMenuItem(
                          value: 'other',
                          child: Text('other'.tr()),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => _contactType = value ?? 'contact'),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _parentPartyId ?? '',
                      decoration: InputDecoration(
                        labelText: 'parent_company'.tr(),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: '',
                          child: Text('no_parent_company'.tr()),
                        ),
                        ..._parentCandidates
                            .where(
                              (party) => party.id != _existingPartyToExtend?.id,
                            )
                            .map(
                              (party) => DropdownMenuItem(
                                value: party.id!,
                                child: Text(
                                  party.displayName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                      ],
                      onChanged: (value) => setState(
                        () => _parentPartyId = value?.isEmpty == true
                            ? null
                            : value,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _currencyController,
                      'preferred_currency'.tr(),
                      Icons.currency_exchange,
                      isDark: isDark,
                      primaryColor: pc,
                      hint: 'YER / USD / SAR',
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _creditDaysController,
                      'credit_days'.tr(),
                      Icons.event,
                      keyboardType: TextInputType.number,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      _creditLimitController,
                      'credit_limit'.tr(),
                      Icons.credit_card,
                      suffix: settings.currencySymbol,
                      keyboardType: TextInputType.number,
                      isDark: isDark,
                      primaryColor: pc,
                    ),
                    const SizedBox(height: 16),
                    if (widget.showOpeningBalance)
                      _buildTextField(
                        _openingBalanceController,
                        'opening_balance'.tr(),
                        Icons.money,
                        suffix: settings.currencySymbol,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        isDark: isDark,
                        primaryColor: pc,
                      ),
                    const SizedBox(height: 24),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Colors.red),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ElevatedButton(
                      onPressed: _isSaving ? null : _saveParty,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: pc,
                        foregroundColor: Colors.white,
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
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : Text(
                              'save'.tr(),
                              style: const TextStyle(
                                fontSize: 18,
                                color: Colors.white,
                              ),
                            ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
          if (_isLoading)
            Container(
              color: Colors.black.withValues(alpha: 0.3),
              child: Center(child: CircularProgressIndicator(color: pc)),
            ),
        ],
      ),
    );
  }
}
