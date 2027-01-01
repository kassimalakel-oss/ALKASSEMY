// lib/screens/accounts/edit_account_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:alqasemysoft/providers/settings_provider.dart';
import 'package:alqasemysoft/services/auth_service.dart';
import 'package:alqasemysoft/services/accounting_service.dart';
import 'package:alqasemysoft/models/account_model.dart';
import 'package:alqasemysoft/utils/theme_helper.dart';
import 'package:alqasemysoft/config/supabase_config.dart'; // ✅ تم الاستيراد للوصول المباشر لقاعدة البيانات
import '../dashboard/workspace_navigation_scope.dart';

class EditAccountScreen extends StatefulWidget {
  final AccountModel account;
  const EditAccountScreen({super.key, required this.account});

  @override
  State<EditAccountScreen> createState() => _EditAccountScreenState();
}

class _EditAccountScreenState extends State<EditAccountScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _nameController = TextEditingController();
  final _nameArController = TextEditingController();

  String _selectedType = 'asset';
  String? _selectedParentId;
  List<AccountModel> _parentAccounts = [];
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  double _accountBalance = 0.0;
  bool _isBalanceLoading = false;

  final AccountingService _accountService = AccountingService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _codeController.text = widget.account.code;
    _nameController.text = widget.account.name;
    // ✅ تم إزالة `?? ''` لأن nameAr نص غير قابل للفراغ (Non-nullable)
    _nameArController.text = widget.account.nameAr;
    _selectedType = widget.account.type;
    _selectedParentId = widget.account.parentId;
    _loadParentAccounts();
    _loadAccountBalance();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _codeController.dispose();
    _nameController.dispose();
    _nameArController.dispose();
    super.dispose();
  }

  // ✅ الاستماع لتغييرات اللغة
  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadAccountBalance() async {
    setState(() => _isBalanceLoading = true);
    try {
      if (widget.account.id != null) {
        final balance = await _accountService.getAccountBalance(
            accountId: widget.account.id!);
        if (mounted) setState(() => _accountBalance = balance);
      }
    } catch (e) {
      debugPrint('Error: $e');
    } finally {
      if (mounted) setState(() => _isBalanceLoading = false);
    }
  }

  Future<void> _loadParentAccounts() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final accounts = await _accountService.getParentAccounts(companyId);
        if (mounted) {
          setState(() => _parentAccounts =
              accounts.where((a) => a.id != widget.account.id).toList());
        }
      }
    } catch (e) {
      debugPrint('Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updateAccount() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final data = {
        'code': _codeController.text,
        'name': _nameController.text,
        'name_ar':
            _nameArController.text.isNotEmpty ? _nameArController.text : null,
        'type': _selectedType,
        'parent_id': _selectedParentId,
        'updated_at': DateTime.now().toIso8601String(), // ✅ تحديث وقت التعديل
      };

      // ✅ التحديث عبر SupabaseClient مباشرة لتجاوز غياب الدالة في AccountingService
      await SupabaseConfig.client
          .from('chart_of_accounts')
          .update(data)
          .eq('id', widget.account.id!);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('account_updated_success'.tr()),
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
      setState(() => _error = e.toString());
    } finally {
      setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteAccount() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text(
          'delete_account_title'.tr(),
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: Text(
          'delete_account_confirm'.tr(),
          style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'cancel'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text('delete'.tr()),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final success = await _accountService.deleteAccount(widget.account.id!);
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('account_deleted_success'.tr()),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    }
  }

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  @override
  Widget build(BuildContext context) {
    // ✅ استخدام settingsProvider بدلاً من watch
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('edit_account_title'
            .tr(args: [widget.account.getDisplayName(context)])),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: _deleteAccount,
            tooltip: 'delete'.tr(),
          ),
        ],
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
                  // ✅ بطاقة العملة الحالية
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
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
                    child: Row(children: [
                      Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.currency_exchange,
                              color: Colors.white, size: 20)),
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
                          ]),
                    ]),
                  ),
                  // ✅ بطاقة الرصيد الحالي
                  Card(
                    elevation: isDark ? 2 : 2,
                    color: isDark ? ThemeHelper.darkCard : Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(children: [
                        Row(children: [
                          Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                  color: widget.account.typeLightColor,
                                  borderRadius: BorderRadius.circular(8)),
                              child: Icon(widget.account.typeIcon,
                                  color: widget.account.typeColor, size: 20)),
                          const SizedBox(width: 12),
                          Text('current_account_balance'.tr(),
                              style: TextStyle(
                                  fontSize: 14,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey.shade700)),
                        ]),
                        const SizedBox(height: 12),
                        _isBalanceLoading
                            ? CircularProgressIndicator(color: primaryColor)
                            : Text(
                                settings.formatMoney(_accountBalance),
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? (_accountBalance >= 0
                                          ? Colors.green.shade400
                                          : Colors.red.shade400)
                                      : (_accountBalance >= 0
                                          ? Colors.green.shade700
                                          : Colors.red.shade700),
                                ),
                              ),
                        const SizedBox(height: 4),
                        Text(
                            widget.account.isDebitNormal
                                ? 'account_nature_debit'.tr()
                                : 'account_nature_credit'.tr(),
                            style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? Colors.grey[500]
                                    : Colors.grey.shade500)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // ✅ كود الحساب
                  TextFormField(
                    controller: _codeController,
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: 'account_code'.tr(),
                      labelStyle:
                          TextStyle(color: isDark ? Colors.grey[400] : null),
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
                        v == null || v.isEmpty ? 'required'.tr() : null,
                  ),
                  const SizedBox(height: 16),
                  // ✅ اسم الحساب (إنجليزي)
                  TextFormField(
                    controller: _nameController,
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: 'account_name_en'.tr(),
                      labelStyle:
                          TextStyle(color: isDark ? Colors.grey[400] : null),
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
                        v == null || v.isEmpty ? 'required'.tr() : null,
                  ),
                  const SizedBox(height: 16),
                  // ✅ اسم الحساب (عربي)
                  TextFormField(
                    controller: _nameArController,
                    style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: 'account_name_ar'.tr(),
                      labelStyle:
                          TextStyle(color: isDark ? Colors.grey[400] : null),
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
                  // ✅ نوع الحساب (مترجم)
                  DropdownButtonFormField<String>(
                    initialValue: _selectedType,
                    decoration: InputDecoration(
                      labelText: 'account_type'.tr(),
                      labelStyle:
                          TextStyle(color: isDark ? Colors.grey[400] : null),
                      prefixIcon: Icon(Icons.category,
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
                    items: [
                      'asset',
                      'liability',
                      'equity',
                      'revenue',
                      'expense'
                    ].map((t) {
                      String label = t == 'asset'
                          ? 'asset'.tr()
                          : t == 'liability'
                              ? 'liability'.tr()
                              : t == 'equity'
                                  ? 'equity'.tr()
                                  : t == 'revenue'
                                      ? 'revenue'.tr()
                                      : 'expense'.tr();
                      return DropdownMenuItem(
                        value: t,
                        child: Text(label),
                      );
                    }).toList(),
                    onChanged: (v) => setState(() => _selectedType = v!),
                  ),
                  const SizedBox(height: 16),
                  // ✅ الحساب الأب (مترجم)
                  if (_parentAccounts.isNotEmpty)
                    DropdownButtonFormField<String>(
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
                            child: Text(
                                '${a.code} - ${a.getDisplayName(context)}'))),
                      ],
                      onChanged: (v) => setState(() => _selectedParentId = v),
                    ),
                  const SizedBox(height: 24),
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(_error!,
                            style: const TextStyle(color: Colors.red),
                            textAlign: TextAlign.center)),
                  // ✅ زر الحفظ
                  ElevatedButton(
                    onPressed: _isSaving ? null : _updateAccount,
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
