// lib/screens/employees/add_employee_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/employee_service.dart';
import '../../services/party_service.dart';
import '../../providers/permission_provider.dart';
import '../../models/employee_model.dart';
import '../../models/party_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import '../../config/supabase_config.dart';

class AddEmployeeScreen extends StatefulWidget {
  const AddEmployeeScreen({super.key});

  @override
  State<AddEmployeeScreen> createState() => _AddEmployeeScreenState();
}

class _AddEmployeeScreenState extends State<AddEmployeeScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();

  final _codeController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _mobileController = TextEditingController();

  final _nationalIdController = TextEditingController();
  final _passportNumberController = TextEditingController();
  final _birthDateController = TextEditingController();
  final _nationalityController = TextEditingController();
  String? _gender;
  String? _maritalStatus;

  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _countryController = TextEditingController();
  final _postalCodeController = TextEditingController();

  final _emergencyContactNameController = TextEditingController();
  final _emergencyContactPhoneController = TextEditingController();

  final _jobTitleController = TextEditingController();
  final _departmentController = TextEditingController();
  String? _employmentType;
  final _hireDateController = TextEditingController();
  final _terminationDateController = TextEditingController();

  String? _selectedBranchId;
  String? _selectedBranchName;
  List<Map<String, dynamic>> _branches = [];
  bool _isLoadingBranches = false;

  final _salaryController = TextEditingController();
  final _allowancesController = TextEditingController();
  String? _salaryCurrency;
  final _bankNameController = TextEditingController();
  final _bankAccountNumberController = TextEditingController();
  final _bankIbanController = TextEditingController();

  final _notesController = TextEditingController();

  final PartyService _partyService = PartyService();
  List<PartyModel> _existingParties = [];
  PartyModel? _selectedExistingParty;
  bool _isLoadingExistingParties = false;

  bool _isActive = true;
  bool _isSaving = false;
  int _currentStep = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadBranches();
    _loadExistingParties();
    _generateAutoCode();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    _codeController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _mobileController.dispose();
    _nationalIdController.dispose();
    _passportNumberController.dispose();
    _birthDateController.dispose();
    _nationalityController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _countryController.dispose();
    _postalCodeController.dispose();
    _emergencyContactNameController.dispose();
    _emergencyContactPhoneController.dispose();
    _jobTitleController.dispose();
    _departmentController.dispose();
    _hireDateController.dispose();
    _terminationDateController.dispose();
    _salaryController.dispose();
    _allowancesController.dispose();
    _bankNameController.dispose();
    _bankAccountNumberController.dispose();
    _bankIbanController.dispose();
    _notesController.dispose();
    _partyService.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) setState(() {});
  }

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  Future<void> _generateAutoCode() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null && mounted) {
        final employeeService =
            Provider.of<EmployeeService>(context, listen: false);
        final code = await employeeService.generateEmployeeCode(companyId);
        _codeController.text = code;
      }
    } catch (e) {
      debugPrint('Error generating code: $e');
    }
  }

  Future<void> _loadBranches() async {
    setState(() => _isLoadingBranches = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null && mounted) {
        final supabase = SupabaseConfig.client;
        final response = await supabase
            .from('company_branches')
            .select('id, name, code')
            .eq('company_id', companyId)
            .eq('is_active', true)
            .order('name');
        if (mounted) {
          setState(() {
            _branches = List<Map<String, dynamic>>.from(response);
            _isLoadingBranches = false;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingBranches = false);
    }
  }

  Future<void> _loadExistingParties() async {
    if (mounted) setState(() => _isLoadingExistingParties = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId == null) return;
      final parties = await _partyService.getAllParties(companyId);
      final employeeRows = await SupabaseConfig.client
          .from('employees')
          .select('party_id')
          .eq('company_id', companyId);
      final alreadyLinkedPartyIds = employeeRows
          .map((row) => row['party_id'] as String?)
          .whereType<String>()
          .toSet();
      if (!mounted) return;
      setState(() {
        _existingParties = parties
            .where((party) => party.id != null && !alreadyLinkedPartyIds.contains(party.id))
            .toList();
      });
    } catch (e) {
      debugPrint('Error loading existing parties for employee linking: $e');
    } finally {
      if (mounted) setState(() => _isLoadingExistingParties = false);
    }
  }

  void _clearSelectedPartyFields() {
    _selectedExistingParty = null;
    _firstNameController.clear();
    _lastNameController.clear();
    _emailController.clear();
    _phoneController.clear();
    _mobileController.clear();
    _addressController.clear();
    _cityController.clear();
    _countryController.clear();
    _postalCodeController.clear();
  }

  Widget _buildExistingPartySelector(bool isDark, Color pc) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Autocomplete<PartyModel>(
          displayStringForOption: (party) =>
              '${party.displayName} — ${party.code}',
          optionsBuilder: (value) {
            final query = value.text.trim().toLowerCase();
            return _existingParties.where((party) =>
                query.isEmpty ||
                party.displayName.toLowerCase().contains(query) ||
                party.code.toLowerCase().contains(query) ||
                (party.phone ?? '').toLowerCase().contains(query));
          },
          onSelected: (party) {
            setState(() {
              _selectedExistingParty = party;
              _firstNameController.text = party.firstName;
              _lastNameController.text = party.lastName ?? '';
              _emailController.text = party.email ?? '';
              _phoneController.text = party.phone ?? '';
              _mobileController.text = party.mobile ?? '';
              _addressController.text = party.address ?? '';
              _cityController.text = party.city ?? '';
              _countryController.text = party.country ?? '';
              _postalCodeController.text = party.postalCode ?? '';
            });
          },
          fieldViewBuilder: (context, controller, focusNode, onSubmitted) {
            return TextFormField(
              controller: controller,
              focusNode: focusNode,
              onChanged: (value) {
                if (_selectedExistingParty != null &&
                    value != '${_selectedExistingParty!.displayName} — ${_selectedExistingParty!.code}') {
                  setState(_clearSelectedPartyFields);
                }
              },
              decoration: InputDecoration(
                labelText: 'ربط الموظف بجهة موجودة (اختياري)',
                hintText: _isLoadingExistingParties
                    ? 'جارٍ تحميل الجهات...'
                    : 'ابحث بالاسم أو الكود أو الهاتف',
                prefixIcon: const Icon(Icons.link),
                suffixIcon: _selectedExistingParty == null
                    ? null
                    : IconButton(
                        tooltip: 'إلغاء ربط الجهة',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          setState(_clearSelectedPartyFields);
                          controller.clear();
                        },
                      ),
                border: const OutlineInputBorder(),
              ),
            );
          },
        ),
        if (_selectedExistingParty != null) ...[
          const SizedBox(height: 6),
          Text(
            'سيُضاف دور الموظف إلى نفس الجهة مع الاحتفاظ بأدوار العميل أو المورد الحالية.',
            style: TextStyle(
              color: isDark ? Colors.greenAccent.shade100 : Colors.green.shade700,
              fontSize: 12,
            ),
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  String _getStepTitle(int index) {
    switch (index) {
      case 0:
        return 'basic'.tr();
      case 1:
        return 'identity'.tr();
      case 2:
        return 'job'.tr();
      case 3:
        return 'financial'.tr();
      case 4:
        return 'other'.tr();
      default:
        return '';
    }
  }

  void _showPermissionDeniedMessage() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text('permission_denied_add_employee'.tr()),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(1950),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
      locale: context.locale,
      builder: (context, child) => Theme(
          data: Theme.of(context).copyWith(
              colorScheme: ColorScheme.fromSeed(
                  seedColor: pc,
                  brightness: isDark ? Brightness.dark : Brightness.light)),
          child: child!),
    );
    if (date != null) controller.text = date.toIso8601String().split('T')[0];
  }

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
          final nameParts = displayName.split(' ');
          _firstNameController.text = nameParts.first;
          if (nameParts.length > 1) {
            _lastNameController.text = nameParts.sublist(1).join(' ');
          }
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
          if (addr.city.isNotEmpty) {
            addressParts.add(addr.city);
            _cityController.text = addr.city;
          }
          if (addr.country.isNotEmpty) addressParts.add(addr.country);
          _addressController.text = addressParts.join('، ');
          _countryController.text = addr.country;
        }

        setState(() {});
      }
    } catch (e) {
      debugPrint('❌ خطأ في فتح جهات الاتصال: $e');
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('employees.create')) {
      _showPermissionDeniedMessage();
      return;
    }
    if (!mounted) return;

    setState(() => _isSaving = true);

    try {
      final service = Provider.of<EmployeeService>(context, listen: false);
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      final userId = authService.currentUser?.id;
      if (companyId == null) throw Exception('company_not_found'.tr());

      final fullName =
          '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'
              .trim();

      final partyData = PartyModel(
        companyId: companyId,
        partyType: 'employee',
        roles: ['employee'],
        code: 'EMP-${_codeController.text.trim()}',
        firstName: _firstNameController.text.trim().isEmpty
            ? 'tr_local_841e1a'.tr()
            : _firstNameController.text.trim(),
        lastName: _lastNameController.text.trim().isEmpty
            ? '-'
            : _lastNameController.text.trim(),
        fullName: fullName.isEmpty ? 'tr_local_a7a620'.tr() : fullName,
        email: _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim(),
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        mobile: _mobileController.text.trim().isEmpty
            ? null
            : _mobileController.text.trim(),
        address: _addressController.text.trim().isEmpty
            ? null
            : _addressController.text.trim(),
        city: _cityController.text.trim().isEmpty
            ? null
            : _cityController.text.trim(),
        country: _countryController.text.trim().isEmpty
            ? null
            : _countryController.text.trim(),
        postalCode: _postalCodeController.text.trim().isEmpty
            ? null
            : _postalCodeController.text.trim(),
        isActive: _isActive,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final employeeData = EmployeeModel(
        companyId: companyId,
        branchId: _selectedBranchId,
        code: _codeController.text.trim(),
        jobTitle: _jobTitleController.text.trim().isEmpty
            ? null
            : _jobTitleController.text.trim(),
        department: _departmentController.text.trim().isEmpty
            ? null
            : _departmentController.text.trim(),
        employmentType: _employmentType,
        hireDate: DateTime.tryParse(_hireDateController.text) ?? DateTime.now(),
        terminationDate: _terminationDateController.text.isEmpty
            ? null
            : DateTime.tryParse(_terminationDateController.text),
        salary: _salaryController.text.trim().isEmpty
            ? null
            : double.tryParse(_salaryController.text.trim()),
        allowances: _allowancesController.text.trim().isEmpty
            ? null
            : double.tryParse(_allowancesController.text.trim()),
        salaryCurrency: _salaryCurrency,
        bankName: _bankNameController.text.trim().isEmpty
            ? null
            : _bankNameController.text.trim(),
        bankAccountNumber: _bankAccountNumberController.text.trim().isEmpty
            ? null
            : _bankAccountNumberController.text.trim(),
        bankIban: _bankIbanController.text.trim().isEmpty
            ? null
            : _bankIbanController.text.trim(),
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        isActive: _isActive,
        emergencyContactName:
            _emergencyContactNameController.text.trim().isEmpty
                ? null
                : _emergencyContactNameController.text.trim(),
        emergencyContactPhone:
            _emergencyContactPhoneController.text.trim().isEmpty
                ? null
                : _emergencyContactPhoneController.text.trim(),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        branchName: _selectedBranchName,
      );

      final created = await service.createEmployee(
        companyId: companyId,
        partyData: partyData,
        existingPartyId: _selectedExistingParty?.id,
        employeeData: employeeData,
        createdBy: userId ?? '',
      );

      if (mounted) {
        if (created != null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('employee_saved'.tr()),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating));
          final workspace = WorkspaceNavigationScope.maybeOf(context);
        if (workspace != null) {
          workspace.closeCurrentPage();
        } else {
          Navigator.pop(context, true);
        }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(service.error ?? 'save_failed'.tr()),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'error'.tr()}: ${e.toString()}'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDesktop = MediaQuery.of(context).size.width >= 900;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final permissionProvider = context.watch<PermissionProvider>();
    final canCreate = permissionProvider.hasPermission('employees.create') ||
        permissionProvider.isAdmin;

    if (!canCreate) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
            title: Text('add_employee'.tr()),
            centerTitle: true,
            backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0),
        body: Center(
            child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.lock_outline,
                          size: 64,
                          color: isDark ? Colors.grey[400] : Colors.grey),
                      const SizedBox(height: 16),
                      Text('permission_denied_add_employee'.tr(),
                          style: TextStyle(
                              fontSize: 18,
                              color: isDark ? Colors.white70 : Colors.black54),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 8),
                      Text('contact_admin'.tr(),
                          style: TextStyle(
                              fontSize: 14,
                              color: isDark
                                  ? Colors.grey[500]
                                  : Colors.grey[600])),
                    ]))),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('add_employee'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        // ✅ عرض العملة في AppBar
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          IconButton(
              icon: const Icon(Icons.save_outlined),
              tooltip: 'quick_save'.tr(),
              onPressed: _isSaving ? null : _save),
          const SizedBox(width: 8),
        ],
      ),
      body: isDesktop
          ? _buildDesktopLayout(isDark, pc)
          : _buildMobileLayout(isDark, pc),
    );
  }

  Widget _buildDesktopLayout(bool isDark, Color pc) {
    return Row(children: [
      NavigationRail(
        selectedIndex: _currentStep,
        onDestinationSelected: (index) => setState(() => _currentStep = index),
        labelType: NavigationRailLabelType.all,
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        selectedIconTheme: IconThemeData(color: pc, size: 28),
        unselectedIconTheme: IconThemeData(
            color: isDark ? Colors.grey[500] : Colors.grey[600], size: 24),
        selectedLabelTextStyle:
            TextStyle(color: pc, fontWeight: FontWeight.bold),
        unselectedLabelTextStyle:
            TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
        destinations: [
          NavigationRailDestination(
              icon: const Icon(Icons.person_outline),
              selectedIcon: const Icon(Icons.person),
              label: Text('basic'.tr())),
          NavigationRailDestination(
              icon: const Icon(Icons.badge_outlined),
              selectedIcon: const Icon(Icons.badge),
              label: Text('identity'.tr())),
          NavigationRailDestination(
              icon: const Icon(Icons.work_outline),
              selectedIcon: const Icon(Icons.work),
              label: Text('job'.tr())),
          NavigationRailDestination(
              icon: const Icon(Icons.monetization_on_outlined),
              selectedIcon: const Icon(Icons.monetization_on),
              label: Text('financial'.tr())),
          NavigationRailDestination(
              icon: const Icon(Icons.more_horiz_outlined),
              selectedIcon: const Icon(Icons.more_horiz),
              label: Text('other'.tr())),
        ],
      ),
      VerticalDivider(
          width: 1, color: isDark ? Colors.grey[700] : Colors.grey[300]),
      Expanded(
          child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildDesktopSection(_currentStep, isDark, pc),
                        const SizedBox(height: 32),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              if (_currentStep > 0)
                                OutlinedButton.icon(
                                    onPressed: () =>
                                        setState(() => _currentStep--),
                                    icon: const Icon(Icons.arrow_back),
                                    label: Text('previous'.tr()),
                                    style: OutlinedButton.styleFrom(
                                        foregroundColor: pc,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 24, vertical: 16),
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12))))
                              else
                                const SizedBox(),
                              ElevatedButton.icon(
                                onPressed: _currentStep < 4
                                    ? () => setState(() => _currentStep++)
                                    : _isSaving
                                        ? null
                                        : _save,
                                icon: Icon(_currentStep < 4
                                    ? Icons.arrow_forward
                                    : Icons.save),
                                label: Text(_currentStep < 4
                                    ? 'next'.tr()
                                    : 'save_employee'.tr()),
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 32, vertical: 16),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    elevation: 4),
                              ),
                            ]),
                      ])))),
    ]);
  }

  Widget _buildMobileLayout(bool isDark, Color pc) {
    return Form(
        key: _formKey,
        child: Column(children: [
          _buildStepIndicator(isDark, pc),
          Expanded(
              child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  child: _buildMobileSection(_currentStep, isDark, pc))),
          _buildBottomBar(isDark, pc),
        ]));
  }

  Widget _buildStepIndicator(bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                blurRadius: 10,
                offset: const Offset(0, 2))
          ]),
      child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (index) {
            final isActive = index == _currentStep;
            final isCompleted = index < _currentStep;
            return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                      width: isActive ? 40 : 32,
                      height: isActive ? 40 : 32,
                      decoration: BoxDecoration(
                          color: isActive
                              ? pc
                              : isCompleted
                                  ? Colors.green
                                  : (isDark
                                      ? Colors.grey[700]
                                      : Colors.grey[300]),
                          shape: BoxShape.circle),
                      child: Center(
                          child: isCompleted
                              ? const Icon(Icons.check,
                                  color: Colors.white, size: 18)
                              : Text('${index + 1}',
                                  style: TextStyle(
                                      color: isActive
                                          ? Colors.white
                                          : (isDark
                                              ? Colors.grey[400]
                                              : Colors.grey[600]),
                                      fontWeight: FontWeight.bold)))),
                  const SizedBox(height: 4),
                  Text(_getStepTitle(index),
                      style: TextStyle(
                          fontSize: 10,
                          color: isActive
                              ? pc
                              : (isDark ? Colors.grey[400] : Colors.grey),
                          fontWeight:
                              isActive ? FontWeight.bold : FontWeight.normal)),
                ]));
          })),
    );
  }

  Widget _buildBottomBar(bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                blurRadius: 10,
                offset: const Offset(0, -5))
          ]),
      child: Row(children: [
        if (_currentStep > 0)
          Expanded(
              child: OutlinedButton(
                  onPressed: () => setState(() => _currentStep--),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: pc,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12))),
                  child: Text('previous'.tr(),
                      style: const TextStyle(fontSize: 16)))),
        if (_currentStep > 0) const SizedBox(width: 12),
        Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: _currentStep < 4
                  ? () => setState(() => _currentStep++)
                  : _isSaving
                      ? null
                      : _save,
              style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  elevation: 4),
              child: _currentStep < 4
                  ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('next'.tr(), style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_forward)
                    ])
                  : _isSaving
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : Text('save_employee'.tr(),
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
            )),
      ]),
    );
  }

  Widget _buildMobileSection(int step, bool isDark, Color pc) {
    switch (step) {
      case 0:
        return _buildBasicInfoSection(isDark, pc);
      case 1:
        return _buildIdentitySection(isDark, pc);
      case 2:
        return _buildJobSection(isDark, pc);
      case 3:
        return _buildFinancialSection(isDark, pc);
      case 4:
        return _buildOtherSection(isDark, pc);
      default:
        return const SizedBox();
    }
  }

  Widget _buildDesktopSection(int step, bool isDark, Color pc) {
    switch (step) {
      case 0:
        return _buildBasicInfoDesktop(isDark, pc);
      case 1:
        return _buildIdentityDesktop(isDark, pc);
      case 2:
        return _buildJobSection(isDark, pc);
      case 3:
        return _buildFinancialDesktop(isDark, pc);
      case 4:
        return _buildOtherDesktop(isDark, pc);
      default:
        return const SizedBox();
    }
  }

  Widget _buildSectionCard(
      {required String title,
      required List<Widget> children,
      required bool isDark,
      required Color pc}) {
    return Card(
        elevation: isDark ? 3 : 2,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.3 : 0.1),
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
            padding: const EdgeInsets.all(20),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : pc)),
              Divider(
                  height: 24,
                  color: isDark ? Colors.grey[700] : Colors.grey[300]),
              ...children
            ])));
  }

  Widget _buildTextField(
      {required TextEditingController controller,
      required String label,
      required IconData icon,
      TextInputType? keyboardType,
      int maxLines = 1,
      String? Function(String?)? validator,
      Widget? suffixIcon,
      required bool isDark,
      required Color pc}) {
    return TextFormField(
        controller: controller,
        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        decoration: InputDecoration(
            labelText: label,
            labelStyle:
                TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
            prefixIcon: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
            suffixIcon: suffixIcon,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                    color: isDark ? Colors.grey[700]! : Colors.grey[300]!)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: pc, width: 2)),
            errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.red)),
            filled: true,
            fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white),
        keyboardType: keyboardType,
        maxLines: maxLines,
        validator: validator);
  }

  Widget _buildDateField(
      {required TextEditingController controller,
      required String label,
      required IconData icon,
      String? Function(String?)? validator,
      required bool isDark,
      required Color pc}) {
    return TextFormField(
        controller: controller,
        readOnly: true,
        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        decoration: InputDecoration(
            labelText: label,
            labelStyle:
                TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
            prefixIcon: Icon(icon, color: isDark ? Colors.grey[400] : pc),
            suffixIcon: IconButton(
                icon: Icon(Icons.calendar_today,
                    color: isDark ? Colors.grey[400] : pc),
                onPressed: () => _pickDate(controller)),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                    color: isDark ? Colors.grey[700]! : Colors.grey[300]!)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: pc, width: 2)),
            filled: true,
            fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white),
        validator: validator,
        onTap: () => _pickDate(controller));
  }

  Widget _buildDropdown<T>(
      {required T? value,
      required String label,
      required IconData icon,
      required List<T> items,
      required List<String> itemLabels,
      required Function(T?) onChanged,
      required bool isDark,
      required Color pc}) {
    return DropdownButtonFormField<T>(
        initialValue: value,
        decoration: InputDecoration(
            labelText: label,
            labelStyle:
                TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
            prefixIcon: Icon(icon, color: isDark ? Colors.grey[400] : pc),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                    color: isDark ? Colors.grey[700]! : Colors.grey[300]!)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: pc, width: 2)),
            filled: true,
            fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white),
        dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        items: List.generate(
            items.length,
            (index) => DropdownMenuItem(
                value: items[index], child: Text(itemLabels[index]))),
        onChanged: onChanged);
  }

  Widget _buildBranchDropdown({required bool isDark, required Color pc}) {
    if (_isLoadingBranches) {
      return const Center(child: CircularProgressIndicator());
    }
    final branchNames = _branches.map((b) => b['name'] as String).toList();
    final branchIds = _branches.map((b) => b['id'] as String).toList();
    final allNames = ['lbl_بدون_فرع'.tr(), ...branchNames];
    final allIds = <String?>[null, ...branchIds];
    final currentIndex = allIds.indexOf(_selectedBranchId);
    return DropdownButtonFormField<int>(
        initialValue: currentIndex >= 0 ? currentIndex : 0,
        decoration: InputDecoration(
            labelText: 'branch'.tr(),
            labelStyle:
                TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
            prefixIcon:
                Icon(Icons.store, color: Theme.of(context).colorScheme.onSurfaceVariant),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                    color: isDark ? Colors.grey[700]! : Colors.grey[300]!)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: pc, width: 2)),
            filled: true,
            fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white),
        dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        items: List.generate(
            allNames.length,
            (index) =>
                DropdownMenuItem(value: index, child: Text(allNames[index]))),
        onChanged: (index) {
          if (index != null) {
            setState(() {
              _selectedBranchId = allIds[index];
              _selectedBranchName = index > 0 ? allNames[index] : null;
            });
          }
        });
  }

  // ============================================================
  // 📋 أقسام النموذج
  // ============================================================
  Widget _buildBasicInfoSection(bool isDark, Color pc) {
    return Column(children: [
      Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
            gradient: LinearGradient(
                colors: [Colors.blue.shade600, Colors.blue.shade400]),
            borderRadius: BorderRadius.circular(12)),
        child: InkWell(
            onTap: _pickContact,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
                padding: const EdgeInsets.all(8),
                child:
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.contacts_outlined,
                      color: Colors.white, size: 22),
                  const SizedBox(width: 8),
                  Text('import_from_contacts'.tr(),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_ios,
                      color: Colors.white, size: 14)
                ]))),
      ),
      _buildSectionCard(
          title: '${'basic_information'.tr()} 📋',
          isDark: isDark,
          pc: pc,
          children: [
            _buildExistingPartySelector(isDark, pc),
            _buildTextField(
                controller: _codeController,
                label: 'employee_code'.tr(),
                icon: Icons.badge_outlined,
                isDark: isDark,
                pc: pc),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                  child: _buildTextField(
                      controller: _firstNameController,
                      label: 'first_name'.tr(),
                      icon: Icons.person_outlined,
                      suffixIcon: IconButton(
                          icon: Icon(Icons.contacts, color: pc),
                          onPressed: _pickContact),
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildTextField(
                      controller: _lastNameController,
                      label: 'last_name'.tr(),
                      icon: Icons.person_outlined,
                      isDark: isDark,
                      pc: pc)),
            ]),
            const SizedBox(height: 16),
            _buildTextField(
                controller: _emailController,
                label: 'email'.tr(),
                icon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                isDark: isDark,
                pc: pc),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                  child: _buildTextField(
                      controller: _phoneController,
                      label: 'phone'.tr(),
                      icon: Icons.phone_outlined,
                      keyboardType: TextInputType.phone,
                      suffixIcon: IconButton(
                          icon: Icon(Icons.contact_phone, color: pc),
                          onPressed: _pickContact),
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildTextField(
                      controller: _mobileController,
                      label: 'mobile'.tr(),
                      icon: Icons.phone_android_outlined,
                      keyboardType: TextInputType.phone,
                      isDark: isDark,
                      pc: pc)),
            ]),
          ]),
      const SizedBox(height: 24),
      _buildSectionCard(
          title: '${'emergency_contacts'.tr()} 🆘',
          isDark: isDark,
          pc: pc,
          children: [
            Row(children: [
              Expanded(
                  child: _buildTextField(
                      controller: _emergencyContactNameController,
                      label: 'emergency_contact_name'.tr(),
                      icon: Icons.contact_emergency_outlined,
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildTextField(
                      controller: _emergencyContactPhoneController,
                      label: 'emergency_contact_phone'.tr(),
                      icon: Icons.phone_in_talk_outlined,
                      keyboardType: TextInputType.phone,
                      isDark: isDark,
                      pc: pc)),
            ]),
          ]),
    ]);
  }

  Widget _buildBasicInfoDesktop(bool isDark, Color pc) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          flex: 2,
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      colors: [Colors.blue.shade600, Colors.blue.shade400]),
                  borderRadius: BorderRadius.circular(12)),
              child: InkWell(
                  onTap: _pickContact,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.contacts_outlined,
                                color: Colors.white, size: 22),
                            const SizedBox(width: 8),
                            Text('import_from_contacts'.tr(),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold)),
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward_ios,
                                color: Colors.white, size: 14)
                          ]))),
            ),
            _buildSectionCard(
                title: '${'basic_information'.tr()} 📋',
                isDark: isDark,
                pc: pc,
                children: [
                  _buildExistingPartySelector(isDark, pc),
                  _buildTextField(
                      controller: _codeController,
                      label: 'employee_code'.tr(),
                      icon: Icons.badge_outlined,
                      isDark: isDark,
                      pc: pc),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                        child: _buildTextField(
                            controller: _firstNameController,
                            label: 'first_name'.tr(),
                            icon: Icons.person_outlined,
                            suffixIcon: IconButton(
                                icon: Icon(Icons.contacts, color: pc),
                                onPressed: _pickContact),
                            isDark: isDark,
                            pc: pc)),
                    const SizedBox(width: 16),
                    Expanded(
                        child: _buildTextField(
                            controller: _lastNameController,
                            label: 'last_name'.tr(),
                            icon: Icons.person_outlined,
                            isDark: isDark,
                            pc: pc)),
                  ]),
                  const SizedBox(height: 16),
                  _buildTextField(
                      controller: _emailController,
                      label: 'email'.tr(),
                      icon: Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                      isDark: isDark,
                      pc: pc),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                        child: _buildTextField(
                            controller: _phoneController,
                            label: 'phone'.tr(),
                            icon: Icons.phone_outlined,
                            keyboardType: TextInputType.phone,
                            suffixIcon: IconButton(
                                icon: Icon(Icons.contact_phone, color: pc),
                                onPressed: _pickContact),
                            isDark: isDark,
                            pc: pc)),
                    const SizedBox(width: 16),
                    Expanded(
                        child: _buildTextField(
                            controller: _mobileController,
                            label: 'mobile'.tr(),
                            icon: Icons.phone_android_outlined,
                            keyboardType: TextInputType.phone,
                            isDark: isDark,
                            pc: pc)),
                  ]),
                ]),
          ])),
      const SizedBox(width: 24),
      Expanded(
          flex: 1,
          child: _buildSectionCard(
              title: '${'emergency_contacts'.tr()} 🆘',
              isDark: isDark,
              pc: pc,
              children: [
                _buildTextField(
                    controller: _emergencyContactNameController,
                    label: 'emergency_contact_name'.tr(),
                    icon: Icons.contact_emergency_outlined,
                    isDark: isDark,
                    pc: pc),
                const SizedBox(height: 16),
                _buildTextField(
                    controller: _emergencyContactPhoneController,
                    label: 'emergency_contact_phone'.tr(),
                    icon: Icons.phone_in_talk_outlined,
                    keyboardType: TextInputType.phone,
                    isDark: isDark,
                    pc: pc),
              ])),
    ]);
  }

  Widget _buildIdentitySection(bool isDark, Color pc) {
    return Column(children: [
      _buildSectionCard(
          title: '${'identity'.tr()} 🆔',
          isDark: isDark,
          pc: pc,
          children: [
            Row(children: [
              Expanded(
                  child: _buildTextField(
                      controller: _nationalIdController,
                      label: 'national_id'.tr(),
                      icon: Icons.badge_outlined,
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildTextField(
                      controller: _passportNumberController,
                      label: 'passport_number'.tr(),
                      icon: Icons.flight_outlined,
                      isDark: isDark,
                      pc: pc))
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                  child: _buildDateField(
                      controller: _birthDateController,
                      label: 'birth_date'.tr(),
                      icon: Icons.cake_outlined,
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildTextField(
                      controller: _nationalityController,
                      label: 'nationality'.tr(),
                      icon: Icons.flag_outlined,
                      isDark: isDark,
                      pc: pc))
            ]),
          ]),
      const SizedBox(height: 24),
      _buildSectionCard(
          title: '${'personal_information'.tr()} 👤',
          isDark: isDark,
          pc: pc,
          children: [
            Row(children: [
              Expanded(
                  child: _buildDropdown(
                      value: _gender,
                      label: 'gender'.tr(),
                      icon: Icons.people_outline,
                      items: const ['male', 'female', 'other'],
                      itemLabels: ['male'.tr(), 'female'.tr(), 'other'.tr()],
                      onChanged: (v) => setState(() => _gender = v),
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildDropdown(
                      value: _maritalStatus,
                      label: 'marital_status'.tr(),
                      icon: Icons.favorite_outline,
                      items: const ['single', 'married', 'divorced', 'widowed'],
                      itemLabels: [
                        'single'.tr(),
                        'married'.tr(),
                        'divorced'.tr(),
                        'widowed'.tr()
                      ],
                      onChanged: (v) => setState(() => _maritalStatus = v),
                      isDark: isDark,
                      pc: pc))
            ]),
          ]),
      const SizedBox(height: 24),
      _buildSectionCard(
          title: '${'address'.tr()} 📍',
          isDark: isDark,
          pc: pc,
          children: [
            _buildTextField(
                controller: _addressController,
                label: 'address'.tr(),
                icon: Icons.home_outlined,
                maxLines: 2,
                isDark: isDark,
                pc: pc),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                  child: _buildTextField(
                      controller: _cityController,
                      label: 'city'.tr(),
                      icon: Icons.location_city_outlined,
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildTextField(
                      controller: _countryController,
                      label: 'country'.tr(),
                      icon: Icons.public_outlined,
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  flex: 1,
                  child: _buildTextField(
                      controller: _postalCodeController,
                      label: 'postal_code'.tr(),
                      icon: Icons.pin_outlined,
                      keyboardType: TextInputType.number,
                      isDark: isDark,
                      pc: pc))
            ]),
          ]),
    ]);
  }

  Widget _buildIdentityDesktop(bool isDark, Color pc) {
    return Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child: _buildSectionCard(
                title: '${'identity'.tr()} 🆔',
                isDark: isDark,
                pc: pc,
                children: [
              Row(children: [
                Expanded(
                    child: _buildTextField(
                        controller: _nationalIdController,
                        label: 'national_id'.tr(),
                        icon: Icons.badge_outlined,
                        isDark: isDark,
                        pc: pc)),
                const SizedBox(width: 16),
                Expanded(
                    child: _buildTextField(
                        controller: _passportNumberController,
                        label: 'passport_number'.tr(),
                        icon: Icons.flight_outlined,
                        isDark: isDark,
                        pc: pc))
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                    child: _buildDateField(
                        controller: _birthDateController,
                        label: 'birth_date'.tr(),
                        icon: Icons.cake_outlined,
                        isDark: isDark,
                        pc: pc)),
                const SizedBox(width: 16),
                Expanded(
                    child: _buildTextField(
                        controller: _nationalityController,
                        label: 'nationality'.tr(),
                        icon: Icons.flag_outlined,
                        isDark: isDark,
                        pc: pc))
              ]),
            ])),
        const SizedBox(width: 24),
        Expanded(
            child: _buildSectionCard(
                title: '${'personal_information'.tr()} 👤',
                isDark: isDark,
                pc: pc,
                children: [
              Row(children: [
                Expanded(
                    child: _buildDropdown(
                        value: _gender,
                        label: 'gender'.tr(),
                        icon: Icons.people_outline,
                        items: const ['male', 'female', 'other'],
                        itemLabels: ['male'.tr(), 'female'.tr(), 'other'.tr()],
                        onChanged: (v) => setState(() => _gender = v),
                        isDark: isDark,
                        pc: pc)),
                const SizedBox(width: 16),
                Expanded(
                    child: _buildDropdown(
                        value: _maritalStatus,
                        label: 'marital_status'.tr(),
                        icon: Icons.favorite_outline,
                        items: const [
                          'single',
                          'married',
                          'divorced',
                          'widowed'
                        ],
                        itemLabels: [
                          'single'.tr(),
                          'married'.tr(),
                          'divorced'.tr(),
                          'widowed'.tr()
                        ],
                        onChanged: (v) => setState(() => _maritalStatus = v),
                        isDark: isDark,
                        pc: pc))
              ]),
            ])),
      ]),
      const SizedBox(height: 24),
      _buildSectionCard(
          title: '${'address'.tr()} 📍',
          isDark: isDark,
          pc: pc,
          children: [
            _buildTextField(
                controller: _addressController,
                label: 'address'.tr(),
                icon: Icons.home_outlined,
                maxLines: 2,
                isDark: isDark,
                pc: pc),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                  flex: 2,
                  child: _buildTextField(
                      controller: _cityController,
                      label: 'city'.tr(),
                      icon: Icons.location_city_outlined,
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  flex: 2,
                  child: _buildTextField(
                      controller: _countryController,
                      label: 'country'.tr(),
                      icon: Icons.public_outlined,
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  flex: 1,
                  child: _buildTextField(
                      controller: _postalCodeController,
                      label: 'postal_code'.tr(),
                      icon: Icons.pin_outlined,
                      keyboardType: TextInputType.number,
                      isDark: isDark,
                      pc: pc))
            ]),
          ]),
    ]);
  }

  Widget _buildJobSection(bool isDark, Color pc) {
    return Column(children: [
      _buildSectionCard(
          title: '${'job'.tr()} 💼',
          isDark: isDark,
          pc: pc,
          children: [
            Row(children: [
              Expanded(
                  child: _buildTextField(
                      controller: _jobTitleController,
                      label: 'job_title'.tr(),
                      icon: Icons.work_outline,
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildTextField(
                      controller: _departmentController,
                      label: 'department'.tr(),
                      icon: Icons.business_outlined,
                      isDark: isDark,
                      pc: pc))
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                  child: _buildDropdown(
                      value: _employmentType,
                      label: 'employment_type'.tr(),
                      icon: Icons.work_history_outlined,
                      items: const [
                        'full_time',
                        'part_time',
                        'contract',
                        'intern',
                        'temporary'
                      ],
                      itemLabels: [
                        'full_time'.tr(),
                        'part_time'.tr(),
                        'contract'.tr(),
                        'intern'.tr(),
                        'temporary'.tr()
                      ],
                      onChanged: (v) => setState(() => _employmentType = v),
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildDateField(
                      controller: _hireDateController,
                      label: 'hire_date'.tr(),
                      icon: Icons.calendar_today_outlined,
                      validator: (v) =>
                          v?.isEmpty == true ? 'required'.tr() : null,
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildDateField(
                      controller: _terminationDateController,
                      label: 'termination_date'.tr(),
                      icon: Icons.calendar_month_outlined,
                      isDark: isDark,
                      pc: pc))
            ]),
          ]),
      const SizedBox(height: 24),
      _buildSectionCard(
          title: '🏢 ${'branch'.tr()}',
          isDark: isDark,
          pc: pc,
          children: [_buildBranchDropdown(isDark: isDark, pc: pc)]),
    ]);
  }

  Widget _buildFinancialSection(bool isDark, Color pc) {
    return Column(children: [
      _buildSectionCard(
          title: '${'salary'.tr()} 💰',
          isDark: isDark,
          pc: pc,
          children: [
            Row(children: [
              Expanded(
                  flex: 2,
                  child: _buildTextField(
                      controller: _salaryController,
                      label: 'basic_salary'.tr(),
                      icon: Icons.monetization_on_outlined,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  flex: 1,
                  child: _buildDropdown(
                      value: _salaryCurrency,
                      label: 'currency'.tr(),
                      icon: Icons.currency_exchange_outlined,
                      items: const ['SAR', 'USD', 'EUR', 'AED', 'KWD'],
                      itemLabels: const ['SAR', 'USD', 'EUR', 'AED', 'KWD'],
                      onChanged: (v) => setState(() => _salaryCurrency = v),
                      isDark: isDark,
                      pc: pc))
            ]),
            const SizedBox(height: 16),
            _buildTextField(
                controller: _allowancesController,
                label: 'allowances'.tr(),
                icon: Icons.card_giftcard_outlined,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                isDark: isDark,
                pc: pc),
          ]),
      const SizedBox(height: 24),
      _buildSectionCard(
          title: '${'bank_information'.tr()} 🏦',
          isDark: isDark,
          pc: pc,
          children: [
            _buildTextField(
                controller: _bankNameController,
                label: 'bank_name'.tr(),
                icon: Icons.account_balance_outlined,
                isDark: isDark,
                pc: pc),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                  child: _buildTextField(
                      controller: _bankAccountNumberController,
                      label: 'account_number'.tr(),
                      icon: Icons.credit_card_outlined,
                      keyboardType: TextInputType.number,
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  child: _buildTextField(
                      controller: _bankIbanController,
                      label: 'iban'.tr(),
                      icon: Icons.numbers_outlined,
                      isDark: isDark,
                      pc: pc))
            ]),
          ]),
    ]);
  }

  Widget _buildFinancialDesktop(bool isDark, Color pc) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          child: _buildSectionCard(
              title: '${'salary'.tr()} 💰',
              isDark: isDark,
              pc: pc,
              children: [
            Row(children: [
              Expanded(
                  flex: 2,
                  child: _buildTextField(
                      controller: _salaryController,
                      label: 'basic_salary'.tr(),
                      icon: Icons.monetization_on_outlined,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      isDark: isDark,
                      pc: pc)),
              const SizedBox(width: 16),
              Expanded(
                  flex: 1,
                  child: _buildDropdown(
                      value: _salaryCurrency,
                      label: 'currency'.tr(),
                      icon: Icons.currency_exchange_outlined,
                      items: const ['SAR', 'USD', 'EUR', 'AED', 'KWD'],
                      itemLabels: const ['SAR', 'USD', 'EUR', 'AED', 'KWD'],
                      onChanged: (v) => setState(() => _salaryCurrency = v),
                      isDark: isDark,
                      pc: pc))
            ]),
            const SizedBox(height: 16),
            _buildTextField(
                controller: _allowancesController,
                label: 'allowances'.tr(),
                icon: Icons.card_giftcard_outlined,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                isDark: isDark,
                pc: pc),
          ])),
      const SizedBox(width: 24),
      Expanded(
          child: _buildSectionCard(
              title: '${'bank_information'.tr()} 🏦',
              isDark: isDark,
              pc: pc,
              children: [
            _buildTextField(
                controller: _bankNameController,
                label: 'bank_name'.tr(),
                icon: Icons.account_balance_outlined,
                isDark: isDark,
                pc: pc),
            const SizedBox(height: 16),
            _buildTextField(
                controller: _bankAccountNumberController,
                label: 'account_number'.tr(),
                icon: Icons.credit_card_outlined,
                keyboardType: TextInputType.number,
                isDark: isDark,
                pc: pc),
            const SizedBox(height: 16),
            _buildTextField(
                controller: _bankIbanController,
                label: 'iban'.tr(),
                icon: Icons.numbers_outlined,
                isDark: isDark,
                pc: pc),
          ])),
    ]);
  }

  Widget _buildOtherSection(bool isDark, Color pc) {
    return Column(children: [
      _buildSectionCard(
          title: '${'notes'.tr()} 📝',
          isDark: isDark,
          pc: pc,
          children: [
            _buildTextField(
                controller: _notesController,
                label: 'notes'.tr(),
                icon: Icons.notes_outlined,
                maxLines: 5,
                isDark: isDark,
                pc: pc)
          ]),
      const SizedBox(height: 24),
      _buildSectionCard(
          title: '${'settings'.tr()} ⚙️',
          isDark: isDark,
          pc: pc,
          children: [
            SwitchListTile(
                title: Text('active'.tr(),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('activate_deactivate_employee'.tr()),
                value: _isActive,
                onChanged: (v) => setState(() => _isActive = v),
                activeThumbColor: pc,
                secondary: Icon(_isActive ? Icons.check_circle : Icons.cancel,
                    color: _isActive ? Colors.green : Colors.red))
          ]),
    ]);
  }

  Widget _buildOtherDesktop(bool isDark, Color pc) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          flex: 2,
          child: _buildSectionCard(
              title: '${'notes'.tr()} 📝',
              isDark: isDark,
              pc: pc,
              children: [
                _buildTextField(
                    controller: _notesController,
                    label: 'notes'.tr(),
                    icon: Icons.notes_outlined,
                    maxLines: 8,
                    isDark: isDark,
                    pc: pc)
              ])),
      const SizedBox(width: 24),
      Expanded(
          flex: 1,
          child: _buildSectionCard(
              title: '${'settings'.tr()} ⚙️',
              isDark: isDark,
              pc: pc,
              children: [
                SwitchListTile(
                    title: Text('active'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('activate_deactivate_employee'.tr()),
                    value: _isActive,
                    onChanged: (v) => setState(() => _isActive = v),
                    activeThumbColor: pc,
                    secondary: Icon(
                        _isActive ? Icons.check_circle : Icons.cancel,
                        color: _isActive ? Colors.green : Colors.red))
              ])),
    ]);
  }
}
