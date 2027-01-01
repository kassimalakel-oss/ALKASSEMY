// lib/screens/parties/edit_party_screen.dart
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

class EditPartyScreen extends StatefulWidget {
  final PartyModel party;

  const EditPartyScreen({super.key, required this.party});

  @override
  State<EditPartyScreen> createState() => _EditPartyScreenState();
}

class _EditPartyScreenState extends State<EditPartyScreen> {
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
  final _creditDaysController = TextEditingController();
  final _currencyController = TextEditingController();
  final _creditLimitController = TextEditingController();

  String? _companyId;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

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
  bool _isActive = true;
  String _entityKind = 'person';
  String _contactType = 'contact';
  String? _parentPartyId;
  List<PartyModel> _parentCandidates = [];

  final PartyService _partyService = PartyService();

  @override
  void initState() {
    super.initState();
    _initializeData();
    _loadCompanyId();
  }

  void _initializeData() {
    final p = widget.party;
    _nameController.text = p.displayName;
    _phoneController.text = p.phone ?? '';
    _emailController.text = p.email ?? '';
    _addressController.text = p.address ?? '';
    _taxNumberController.text = p.taxNumber ?? '';
    _companyNameController.text = p.companyName ?? '';
    _vatNumberController.text = p.vatNumber ?? '';
    _commercialRegisterController.text = p.commercialRegister ?? '';
    _mobileController.text = p.mobile ?? '';
    _cityController.text = p.city ?? '';
    _countryController.text = p.country ?? '';
    _postalCodeController.text = p.postalCode ?? '';
    _websiteController.text = p.website ?? '';
    _creditDaysController.text = p.creditDays.toString();
    _currencyController.text = p.preferredCurrencyCode ?? '';
    _entityKind = p.entityKind;
    _contactType = p.contactType;
    _parentPartyId = p.parentPartyId;
    _creditLimitController.text = p.creditLimit?.toString() ?? '';
    _selectedRoles = List.from(p.roles);
    _isActive = p.isActive;
  }

  Future<void> _loadCompanyId() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();
      if (_companyId != null) {
        _parentCandidates = (await _partyService.getAllParties(_companyId!))
            .where(
              (party) =>
                  party.isActive &&
                  (party.entityKind == 'company' ||
                      party.id == widget.party.parentPartyId) &&
                  party.id != widget.party.id,
            )
            .toList();
      }
    } catch (e) {
      debugPrint('Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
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
        if (displayName.isNotEmpty) _nameController.text = displayName;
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

  Future<void> _saveParty() async {
    if (!_formKey.currentState!.validate()) return;
    final pp = Provider.of<PermissionProvider>(context, listen: false);
    if (!pp.hasPermission('parties.update')) {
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

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      String partyType = _selectedRoles.length > 1
          ? 'all'
          : _selectedRoles.first;

      final updatedData = {
        'party_type': partyType,
        'roles': _selectedRoles,
        'first_name': _nameController.text.trim(),
        'full_name': _nameController.text.trim(),
        'phone': _phoneController.text.trim().isNotEmpty
            ? _phoneController.text.trim()
            : null,
        'email': _emailController.text.trim().isNotEmpty
            ? _emailController.text.trim()
            : null,
        'address': _addressController.text.trim().isNotEmpty
            ? _addressController.text.trim()
            : null,
        'tax_number': _taxNumberController.text.trim().isNotEmpty
            ? _taxNumberController.text.trim()
            : null,
        'company_name': _companyNameController.text.trim().isNotEmpty
            ? _companyNameController.text.trim()
            : null,
        'vat_number': _vatNumberController.text.trim().isNotEmpty
            ? _vatNumberController.text.trim()
            : null,
        'commercial_register':
            _commercialRegisterController.text.trim().isNotEmpty
            ? _commercialRegisterController.text.trim()
            : null,
        'mobile': _mobileController.text.trim().isNotEmpty
            ? _mobileController.text.trim()
            : null,
        'city': _cityController.text.trim().isNotEmpty
            ? _cityController.text.trim()
            : null,
        'country': _countryController.text.trim().isNotEmpty
            ? _countryController.text.trim()
            : null,
        'postal_code': _postalCodeController.text.trim().isNotEmpty
            ? _postalCodeController.text.trim()
            : null,
        'website': _websiteController.text.trim().isNotEmpty
            ? _websiteController.text.trim()
            : null,
        'entity_kind': _entityKind,
        'parent_party_id': _parentPartyId,
        'contact_type': _contactType,
        'credit_days': int.tryParse(_creditDaysController.text) ?? 30,
        'preferred_currency_code': _currencyController.text.trim().isNotEmpty
            ? _currencyController.text.trim().toUpperCase()
            : null,
        'credit_limit': double.tryParse(_creditLimitController.text) ?? 0,
        'is_active': _isActive,
        'updated_at': DateTime.now().toIso8601String(),
      };

      // Provision accounts before activating the new role. This prevents
      // a party from becoming selectable as customer/supplier without its
      // corresponding accounting subaccount being linked.
      final roleCandidate = widget.party.copyWith(
        partyType: partyType,
        roles: _selectedRoles,
      );
      final ensured = await _partyService.ensurePartyAccounts(roleCandidate);
      if ((_selectedRoles.contains('customer') &&
              ensured?.customerAccountId == null) ||
          (_selectedRoles.contains('supplier') &&
              ensured?.supplierAccountId == null)) {
        throw StateError(
          'تعذر إنشاء أو ربط الحسابات المحاسبية للأدوار المحددة؛ لم يتم اعتماد تغيير الأدوار.',
        );
      }

      final updated = await _partyService.updateParty(
        widget.party.id!,
        updatedData,
      );

      if (updated != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('party_updated'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
      } else if (mounted) {
        setState(() => _error = 'party_update_failed'.tr());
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
        content: Text('permission_denied_update_party'.tr()),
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
    final canUpdate = pp.hasPermission('parties.update') || pp.isAdmin;

    if (!canUpdate) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('edit_party'.tr()),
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
                'permission_denied_update_party'.tr(),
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
        title: Text('${'edit_party'.tr()}: ${widget.party.displayName}'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.save_outlined),
            tooltip: 'save'.tr(),
            onPressed: _isSaving ? null : _saveParty,
          ),
        ],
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
                                widget.party.code,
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
                              color: _isActive
                                  ? Colors.green.withValues(alpha: 0.1)
                                  : Colors.red.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _isActive ? 'active'.tr() : 'inactive'.tr(),
                              style: TextStyle(
                                fontSize: 10,
                                color: _isActive ? Colors.green : Colors.red,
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
                      initialValue:
                          _parentCandidates.any(
                            (party) => party.id == _parentPartyId,
                          )
                          ? _parentPartyId
                          : '',
                      decoration: InputDecoration(
                        labelText: 'parent_company'.tr(),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: '',
                          child: Text('no_parent_company'.tr()),
                        ),
                        ..._parentCandidates.map(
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

                    SwitchListTile(
                      title: Text(
                        'active'.tr(),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      subtitle: Text(
                        'activate_deactivate_party'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                      value: _isActive,
                      onChanged: (v) => setState(() => _isActive = v),
                      activeThumbColor: pc,
                      secondary: Icon(
                        _isActive ? Icons.check_circle : Icons.cancel,
                        color: _isActive ? Colors.green : Colors.red,
                      ),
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
                              'save_changes'.tr(),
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
