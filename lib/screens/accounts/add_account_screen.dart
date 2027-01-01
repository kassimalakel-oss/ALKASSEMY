// lib/screens/accounts/add_account_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:alqasemysoft/services/auth_service.dart';
import 'package:alqasemysoft/services/accounting_service.dart';
import 'package:alqasemysoft/providers/settings_provider.dart';
import 'package:alqasemysoft/providers/permission_provider.dart';
import 'package:alqasemysoft/models/account_model.dart';
import 'package:alqasemysoft/models/company_model.dart';
import 'package:alqasemysoft/services/company_service.dart';
import 'package:alqasemysoft/utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'package:alqasemysoft/widgets/permission_widget.dart';
import 'package:alqasemysoft/widgets/permission_guard.dart';

class AddAccountScreen extends StatefulWidget {
  const AddAccountScreen({super.key});

  @override
  State<AddAccountScreen> createState() => _AddAccountScreenState();
}

class _AddAccountScreenState extends State<AddAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _nameController = TextEditingController();
  final _nameArController = TextEditingController();
  final _balanceController = TextEditingController();

  String _selectedType = 'asset';
  String? _selectedCompanyId;
  String? _selectedParentId;
  List<AccountModel> _parentAccounts = [];
  List<CompanyModel> _companies = [];
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  final AccountingService _accountService = AccountingService();
  final CompanyService _companyService = CompanyService();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companies = await _companyService.getAllCompanies();
      final currentCompanyId = await authService.getCurrentCompanyId();

      setState(() {
        _companies = companies;
        _selectedCompanyId = currentCompanyId ??
            (companies.isNotEmpty ? companies.first.id : null);
      });

      if (_selectedCompanyId != null) {
        await _loadParentAccounts(_selectedCompanyId!);
      }
    } catch (e) {
      debugPrint('Error loading data: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadParentAccounts(String companyId) async {
    try {
      final accounts = await _accountService.getParentAccounts(companyId);
      setState(() => _parentAccounts = accounts);
    } catch (e) {
      debugPrint('Error loading accounts: $e');
    }
  }

  Future<void> _onCompanyChanged(String? companyId) async {
    if (companyId == null) return;
    setState(() {
      _selectedCompanyId = companyId;
      _selectedParentId = null;
    });
    await _loadParentAccounts(companyId);
  }

  String _getAccountTypeName(String type) {
    switch (type) {
      case 'asset':
        return 'asset'.tr();
      case 'liability':
        return 'liability'.tr();
      case 'equity':
        return 'equity'.tr();
      case 'revenue':
        return 'revenue'.tr();
      case 'expense':
        return 'expense'.tr();
      default:
        return type;
    }
  }

  IconData _getAccountTypeIcon(String type) {
    switch (type) {
      case 'asset':
        return Icons.account_balance_wallet;
      case 'liability':
        return Icons.request_quote;
      case 'equity':
        return Icons.business_center;
      case 'revenue':
        return Icons.trending_up;
      case 'expense':
        return Icons.trending_down;
      default:
        return Icons.account_balance;
    }
  }

  Color _getAccountTypeColor(String type) {
    switch (type) {
      case 'asset':
        return Colors.blue;
      case 'liability':
        return Colors.orange;
      case 'equity':
        return Colors.purple;
      case 'revenue':
        return Colors.green;
      case 'expense':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  Future<void> _saveAccount() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCompanyId == null) {
      setState(() => _error = 'select_company'.tr());
      return;
    }

    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('accounts.create')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('permission_denied_create'.tr()),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final nameAr = _nameArController.text.trim().isNotEmpty
          ? _nameArController.text.trim()
          : _nameController.text.trim();

      final account = AccountModel(
        code: _codeController.text.trim(),
        name: _nameController.text.trim(),
        nameAr: nameAr,
        type: _selectedType,
        parentId: _selectedParentId,
        companyId: _selectedCompanyId!,
        balance: double.tryParse(_balanceController.text.trim()) ?? 0,
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final created = await _accountService.createAccount(account);

      if (created != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('account_created_success'.tr()),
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
        setState(() => _error = 'account_exists_error'.tr());
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      setState(() => _isSaving = false);
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _nameArController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PermissionGuard(
      permissionKey: 'accounts.create',
      child: _buildScreen(),
    );
  }

  Widget _buildScreen() {
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;
    final currentTypeColor = _getAccountTypeColor(_selectedType);
    final currentTypeIcon = _getAccountTypeIcon(_selectedType);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('add_account'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
      ),
      body: ResponsivePageContent(child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: isDark
                            ? [
                                primaryColor.withValues(alpha: 0.9),
                                secondaryColor.withValues(alpha: 0.9),
                              ]
                            : [
                                primaryColor.withValues(alpha: 0.8),
                                secondaryColor.withValues(alpha: 0.8),
                              ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.currency_exchange,
                              color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('base_currency'.tr(),
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 12)),
                            Text(
                                '${settings.currencyCode} (${settings.currencySymbol})',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold)),
                          ],
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12)),
                          child: Text('all_amounts_in_currency'.tr(),
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 10)),
                        ),
                      ],
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedCompanyId,
                    decoration: InputDecoration(
                      labelText: 'company_name'.tr(),
                      labelStyle:
                          TextStyle(color: isDark ? Colors.grey[400] : null),
                      prefixIcon: Icon(Icons.business,
                          color: isDark ? Colors.grey[400] : null),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color:
                                isDark ? Colors.grey[700]! : Colors.grey[300]!),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: primaryColor, width: 2),
                      ),
                      filled: true,
                      fillColor:
                          isDark ? const Color(0xFF2C2C2C) : Colors.white,
                    ),
                    dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87),
                    items: _companies
                        .map((c) =>
                            DropdownMenuItem(value: c.id, child: Text(c.name)))
                        .toList(),
                    onChanged: _isLoading ? null : _onCompanyChanged,
                    validator: (v) =>
                        v == null || v.isEmpty ? 'select_company'.tr() : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _codeController,
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: 'account_code'.tr(),
                      labelStyle:
                          TextStyle(color: isDark ? Colors.grey[400] : null),
                      hintText: 'account_code_hint'.tr(),
                      prefixIcon: Icon(Icons.numbers,
                          color: isDark ? Colors.grey[400] : null),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color:
                                isDark ? Colors.grey[700]! : Colors.grey[300]!),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: primaryColor, width: 2),
                      ),
                      filled: true,
                      fillColor:
                          isDark ? const Color(0xFF2C2C2C) : Colors.white,
                    ),
                    validator: (v) =>
                        v == null || v.isEmpty ? 'field_required'.tr() : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _nameController,
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: 'account_name_en'.tr(),
                      labelStyle:
                          TextStyle(color: isDark ? Colors.grey[400] : null),
                      hintText: 'account_name_en_hint'.tr(),
                      prefixIcon: Icon(Icons.account_balance,
                          color: isDark ? Colors.grey[400] : null),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color:
                                isDark ? Colors.grey[700]! : Colors.grey[300]!),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: primaryColor, width: 2),
                      ),
                      filled: true,
                      fillColor:
                          isDark ? const Color(0xFF2C2C2C) : Colors.white,
                    ),
                    validator: (v) =>
                        v == null || v.isEmpty ? 'field_required'.tr() : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _nameArController,
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: 'account_name_ar'.tr(),
                      labelStyle:
                          TextStyle(color: isDark ? Colors.grey[400] : null),
                      hintText: 'account_name_ar_hint'.tr(),
                      prefixIcon: Icon(Icons.account_balance,
                          color: isDark ? Colors.grey[400] : null),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color:
                                isDark ? Colors.grey[700]! : Colors.grey[300]!),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: primaryColor, width: 2),
                      ),
                      filled: true,
                      fillColor:
                          isDark ? const Color(0xFF2C2C2C) : Colors.white,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                          color: isDark
                              ? Colors.grey[700]!
                              : Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(12),
                      color: isDark ? const Color(0xFF2C2C2C) : null,
                    ),
                    child: RadioGroup<String>(
                      groupValue: _selectedType,
                      onChanged: (v) => setState(() => _selectedType = v!),
                      child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(
                              left: 16, top: 12, right: 16),
                          child: Text('account_type'.tr(),
                              style: TextStyle(
                                  fontSize: 12,
                                  color:
                                      isDark ? Colors.grey[400] : Colors.grey)),
                        ),
                        ...AccountModel.accountTypes
                            .map((type) => RadioListTile<String>(
                                  value: type,
                                  title: Text(
                                    _getAccountTypeName(type),
                                    style: TextStyle(
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87),
                                  ),
                                  secondary: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: _getAccountTypeColor(type)
                                          .withValues(
                                              alpha: isDark ? 0.3 : 0.1),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(_getAccountTypeIcon(type),
                                        color: _getAccountTypeColor(type),
                                        size: 20),
                                  ),
                                  activeColor: _getAccountTypeColor(type),
                                  selected: _selectedType == type,
                                  selectedTileColor: _getAccountTypeColor(type)
                                      .withValues(alpha: isDark ? 0.2 : 0.05),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                )),
                      ],
                    ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_parentAccounts.isNotEmpty)
                    DropdownButtonFormField<String?>(
                      initialValue: _selectedParentId,
                      decoration: InputDecoration(
                        labelText: 'parent_account'.tr(),
                        labelStyle:
                            TextStyle(color: isDark ? Colors.grey[400] : null),
                        prefixIcon: Icon(Icons.account_tree,
                            color: isDark ? Colors.grey[400] : null),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                              color: isDark
                                  ? Colors.grey[700]!
                                  : Colors.grey[300]!),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: primaryColor, width: 2),
                        ),
                        filled: true,
                        fillColor:
                            isDark ? const Color(0xFF2C2C2C) : Colors.white,
                      ),
                      dropdownColor:
                          isDark ? ThemeHelper.darkCard : Colors.white,
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87),
                      items: [
                        DropdownMenuItem(
                            value: null, child: Text('no_parent'.tr())),
                        ..._parentAccounts.map((a) => DropdownMenuItem(
                            value: a.id,
                            child: Text('${a.code} - ${a.nameAr}'))),
                      ],
                      onChanged: (v) => setState(() => _selectedParentId = v),
                    ),
                  if (_parentAccounts.isNotEmpty) const SizedBox(height: 16),
                  TextFormField(
                    controller: _balanceController,
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: 'opening_balance'.tr(),
                      labelStyle:
                          TextStyle(color: isDark ? Colors.grey[400] : null),
                      prefixIcon: Icon(Icons.money, color: currentTypeColor),
                      suffixText: settings.currencySymbol,
                      suffixStyle: TextStyle(
                          fontWeight: FontWeight.bold, color: currentTypeColor),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color:
                                isDark ? Colors.grey[700]! : Colors.grey[300]!),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            BorderSide(color: currentTypeColor, width: 2),
                      ),
                      filled: true,
                      fillColor:
                          isDark ? const Color(0xFF2C2C2C) : Colors.white,
                    ),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) =>
                        v != null && v.isNotEmpty && double.tryParse(v) == null
                            ? 'invalid_number'.tr()
                            : null,
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: currentTypeColor.withValues(
                          alpha: isDark ? 0.2 : 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: currentTypeColor.withValues(
                              alpha: isDark ? 0.4 : 0.3)),
                    ),
                    child: Row(children: [
                      Icon(Icons.info_outline,
                          color: currentTypeColor, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'account_auto_added'.tr(),
                          style: TextStyle(
                            color: isDark
                                ? currentTypeColor.withValues(alpha: 0.8)
                                : currentTypeColor,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  if (_codeController.text.isNotEmpty &&
                      _nameArController.text.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color:
                            isDark ? ThemeHelper.darkCard : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: isDark
                                ? Colors.grey[700]!
                                : Colors.grey.shade200),
                      ),
                      child: Row(children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: currentTypeColor.withValues(
                                alpha: isDark ? 0.3 : 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(currentTypeIcon,
                              color: currentTypeColor, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_codeController.text} - ${_nameArController.text}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              Text(
                                _getAccountTypeName(_selectedType),
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey.shade600,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_balanceController.text.isNotEmpty)
                          Text(
                            '${_balanceController.text} ${settings.currencySymbol}',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: currentTypeColor),
                          ),
                      ]),
                    ),
                  if (_codeController.text.isNotEmpty &&
                      _nameArController.text.isNotEmpty)
                    const SizedBox(height: 16),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.red),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  PermissionWidget(
                    permissionKey: 'accounts.create',
                    child: ElevatedButton(
                      onPressed: _isSaving || _isLoading ? null : _saveAccount,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                            primaryColor.withValues(alpha: 0.6),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        elevation: isDark ? 2 : 4,
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2))
                          : Text('save'.tr(),
                              style: const TextStyle(
                                  fontSize: 18, color: Colors.white)),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          if (_isLoading)
            Container(
              color: Colors.black.withValues(alpha: 0.3),
              child:
                  Center(child: CircularProgressIndicator(color: primaryColor)),
            ),
        ],
      )),
    );
  }
}
