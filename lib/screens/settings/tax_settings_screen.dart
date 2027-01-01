// lib/screens/settings/tax_settings_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/tax_service.dart';
import '../../models/tax_setting_model.dart';
import '../../utils/theme_helper.dart';

class TaxSettingsScreen extends StatefulWidget {
  const TaxSettingsScreen({super.key});

  @override
  State<TaxSettingsScreen> createState() => _TaxSettingsScreenState();
}

class _TaxSettingsScreenState extends State<TaxSettingsScreen>
    with WidgetsBindingObserver {
  List<TaxSettingModel> _taxSettings = [];
  bool _isLoading = true;  String? _error;

  final TaxService _taxService = TaxService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadTaxSettings();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    // إعادة بناء الواجهة عند تغيير اللغة
    if (mounted) {    }
  }

  Future<void> _loadTaxSettings() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId != null) {
        final taxSettings = await _taxService.getTaxSettings(companyId);
        if (mounted) {
          setState(() {
            _taxSettings = taxSettings;
            _isLoading = false;          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;        });
      }
    }
  }

  Future<void> _refreshData() async {    await _loadTaxSettings();
  }

  // دوال مساعدة للحصول على النصوص المترجمة
  String _getTaxTypeName(String type) {
    switch (type) {
      case 'vat':
        return 'vat_tax'.tr();
      case 'sales_tax':
        return 'sales_tax'.tr();
      case 'income_tax':
        return 'income_tax'.tr();
      case 'custom':
        return 'custom_tax'.tr();
      default:
        return type;
    }
  }

  String _getAppliesToName(String appliesTo) {
    switch (appliesTo) {
      case 'all':
        return 'applies_all'.tr();
      case 'products':
        return 'applies_products'.tr();
      case 'services':
        return 'applies_services'.tr();
      case 'both':
        return 'applies_both'.tr();
      default:
        return appliesTo;
    }
  }

  IconData _getTaxTypeIcon(String type) {
    switch (type) {
      case 'vat':
        return Icons.receipt_long;
      case 'sales_tax':
        return Icons.shopping_cart;
      case 'income_tax':
        return Icons.account_balance;
      case 'custom':
        return Icons.tune;
      default:
        return Icons.receipt;
    }
  }

  String _getStatusText(bool isActive) {
    return isActive ? 'active'.tr() : 'inactive'.tr();
  }

  Color _getStatusColor(bool isActive) {
    return isActive ? Colors.green : Colors.red;
  }

  Future<void> _addTaxSetting() async {
    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = Theme.of(context).colorScheme.onSurfaceVariant;
    final nameController = TextEditingController();
    final nameArController = TextEditingController();
    final rateController = TextEditingController();
    String selectedType = TaxSettingModel.typeVat;
    String selectedAppliesTo = TaxSettingModel.appliesAll;
    final formKey = GlobalKey<FormState>();

    await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Row(
            children: [
              Icon(Icons.add_circle_outline, color: pc),
              const SizedBox(width: 8),
              Text(
                'add_tax'.tr(),
                style: TextStyle(color: isDark ? Colors.white : Colors.black87),
              ),
            ],
          ),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildDialogTextField(
                    controller: nameController,
                    label: 'tax_name_en'.tr(),
                    hint: 'tax_name_en_hint'.tr(),
                    icon: Icons.language,
                    isDark: isDark,
                    pc: pc,
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'field_required'.tr()
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _buildDialogTextField(
                    controller: nameArController,
                    label: 'tax_name_ar'.tr(),
                    hint: 'tax_name_ar_hint'.tr(),
                    icon: Icons.translate,
                    isDark: isDark,
                    pc: pc,
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'field_required'.tr()
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _buildDialogTextField(
                    controller: rateController,
                    label: 'tax_rate'.tr(),
                    hint: 'tax_rate_hint'.tr(),
                    icon: Icons.percent,
                    isDark: isDark,
                    pc: pc,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    suffixText: '%',
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'field_required'.tr();
                      }
                      final rate = double.tryParse(v);
                      if (rate == null || rate < 0 || rate > 100) {
                        return 'invalid_rate'.tr();
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  _buildDialogDropdown(
                    value: selectedType,
                    label: 'tax_type'.tr(),
                    icon: Icons.category,
                    isDark: isDark,
                    items: [
                      DropdownMenuItem(
                        value: TaxSettingModel.typeVat,
                        child: Row(
                          children: [
                            const Icon(Icons.receipt_long,
                                size: 18, color: Colors.blue),
                            const SizedBox(width: 8),
                            Text('vat_tax'.tr()),
                          ],
                        ),
                      ),
                      DropdownMenuItem(
                        value: TaxSettingModel.typeSalesTax,
                        child: Row(
                          children: [
                            const Icon(Icons.shopping_cart,
                                size: 18, color: Colors.orange),
                            const SizedBox(width: 8),
                            Text('sales_tax'.tr()),
                          ],
                        ),
                      ),
                      DropdownMenuItem(
                        value: TaxSettingModel.typeIncomeTax,
                        child: Row(
                          children: [
                            const Icon(Icons.account_balance,
                                size: 18, color: Colors.purple),
                            const SizedBox(width: 8),
                            Text('income_tax'.tr()),
                          ],
                        ),
                      ),
                      DropdownMenuItem(
                        value: TaxSettingModel.typeCustom,
                        child: Row(
                          children: [
                            Icon(Icons.tune, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Text('custom_tax'.tr()),
                          ],
                        ),
                      ),
                    ],
                    onChanged: (v) => setDialogState(() => selectedType = v!),
                  ),
                  const SizedBox(height: 12),
                  _buildDialogDropdown(
                    value: selectedAppliesTo,
                    label: 'applies_to'.tr(),
                    icon: Icons.alt_route,
                    isDark: isDark,
                    items: [
                      DropdownMenuItem(
                        value: TaxSettingModel.appliesAll,
                        child: Text('applies_all'.tr()),
                      ),
                      DropdownMenuItem(
                        value: TaxSettingModel.appliesProducts,
                        child: Text('applies_products'.tr()),
                      ),
                      DropdownMenuItem(
                        value: TaxSettingModel.appliesServices,
                        child: Text('applies_services'.tr()),
                      ),
                      DropdownMenuItem(
                        value: TaxSettingModel.appliesBoth,
                        child: Text('applies_both'.tr()),
                      ),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => selectedAppliesTo = v!),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                'cancel'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;

                final authService =
                    Provider.of<AuthService>(context, listen: false);
                final companyId = await authService.getCurrentCompanyId();
                if (!context.mounted) return;

                if (companyId != null && nameController.text.isNotEmpty) {
                  final newTax = TaxSettingModel(
                    companyId: companyId,
                    name: nameController.text.trim(),
                    nameAr: nameArController.text.trim(),
                    rate: double.tryParse(rateController.text) ?? 0,
                    type: selectedType,
                    appliesTo: selectedAppliesTo,
                    createdAt: DateTime.now(),
                    updatedAt: DateTime.now(),
                  );

                  await _taxService.createTaxSetting(newTax);
                  await _loadTaxSettings();

                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('tax_added'.tr()),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                }

                if (context.mounted) Navigator.pop(context, true);
              },
              icon: const Icon(Icons.add, size: 18),
              label: Text('add'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: Theme.of(context).colorScheme.onSurface,
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDialogTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    required IconData icon,
    required bool isDark,
    required Color pc,
    TextInputType? keyboardType,
    String? suffixText,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle:
            TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
        hintStyle:
            TextStyle(color: isDark ? Colors.grey[600] : Colors.grey[400]),
        prefixIcon: Icon(icon,
            color: Theme.of(context).colorScheme.onSurfaceVariant, size: 20),
        suffixText: suffixText,
        suffixStyle:
            TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide:
              BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: pc, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Colors.red),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      validator: validator,
    );
  }

  Widget _buildDialogDropdown({
    required String value,
    required String label,
    required IconData icon,
    required bool isDark,
    required List<DropdownMenuItem<String>> items,
    required Function(String?) onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        labelStyle:
            TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600]),
        prefixIcon: Icon(icon,
            color: isDark ? Colors.grey[400] : Colors.grey[600], size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide:
              BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      dropdownColor: Theme.of(context).colorScheme.surface,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      items: items,
      onChanged: onChanged,
      isExpanded: true,
    );
  }

  Future<void> _setAsDefault(TaxSettingModel tax) async {
    if (tax.isDefault) return;

    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            Icon(Icons.star, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 28),
            const SizedBox(width: 8),
            Text(
              'set_as_default'.tr(),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${'confirm_set_default'.tr()} "${tax.nameAr}"?',
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: pc),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'default_tax_info'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'cancel'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.star, size: 18),
            label: Text('set'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _taxService.updateTaxSetting(tax.id!, {'is_default': true});
      await _loadTaxSettings();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('default_tax_set'.tr()),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  Future<void> _toggleTaxStatus(TaxSettingModel tax) async {
    if (!mounted) return;

    // لا يمكن تعطيل الضريبة الافتراضية
    if (tax.isDefault && tax.isActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('cannot_disable_default_tax'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final newStatus = !tax.isActive;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text(
          newStatus ? 'activate_tax'.tr() : 'deactivate_tax'.tr(),
          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
        ),
        content: Text(
          newStatus
              ? 'confirm_activate_tax'.tr(args: [tax.nameAr])
              : 'confirm_deactivate_tax'.tr(args: [tax.nameAr]),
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
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: newStatus ? Colors.green : Colors.red,
            ),
            child: Text(
              newStatus ? 'activate'.tr() : 'deactivate'.tr(),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _taxService.updateTaxSetting(tax.id!, {'is_active': newStatus});
      await _loadTaxSettings();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newStatus ? 'tax_activated'.tr() : 'tax_deactivated'.tr(),
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  Future<void> _deleteTaxSetting(TaxSettingModel tax) async {
    if (tax.isDefault) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('cannot_delete_default_tax'.tr()),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            const Icon(Icons.warning_amber, color: Colors.red, size: 28),
            const SizedBox(width: 8),
            Text(
              'delete_tax'.tr(),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            ),
          ],
        ),
        content: Text(
          '${'confirm_delete_tax'.tr()} "${tax.nameAr}"?',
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
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.delete, size: 18),
            label: Text('delete'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _taxService.deleteTaxSetting(tax.id!);
      await _loadTaxSettings();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('tax_deleted'.tr()),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // هذا السطر مهم جداً - يجعل الواجهة تستمع لتغييرات اللغة
    final _ = context.locale;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.onSurfaceVariant;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('tax_settings'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.add, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _addTaxSetting,
            tooltip: 'add_tax'.tr(),
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _refreshData,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : _error != null
              ? _buildErrorWidget(primaryColor)
              : _taxSettings.isEmpty
                  ? _buildEmptyWidget(isDark, primaryColor)
                  : RefreshIndicator(
                      onRefresh: _refreshData,
                      color: primaryColor,
                      backgroundColor:
                          isDark ? ThemeHelper.darkCard : Colors.white,
                      child: _buildTaxSettingsList(isDark, primaryColor),
                    ),
      floatingActionButton: _taxSettings.isNotEmpty
          ? FloatingActionButton(
              onPressed: _addTaxSetting,
              backgroundColor: primaryColor,
              child: const Icon(Icons.add, color: Colors.white),
            )
          : null,
    );
  }

  Widget _buildErrorWidget(Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              _error!,
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadTaxSettings,
              icon: const Icon(Icons.refresh),
              label: Text('retry'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: pc,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyWidget(bool isDark, Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'no_taxes'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'no_taxes_message'.tr(),
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _addTaxSetting,
              icon: const Icon(Icons.add),
              label: Text('add_tax'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: pc,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTaxSettingsList(bool isDark, Color pc) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      itemCount: _taxSettings.length,
      itemBuilder: (context, index) {
        final tax = _taxSettings[index];
        final isDefault = tax.isDefault;
        final isActive = tax.isActive;
        final taxTypeIcon = _getTaxTypeIcon(tax.type);

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: isDefault ? 4 : 2,
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: isDefault ? BorderSide(color: pc, width: 2) : BorderSide.none,
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    // أيقونة الضريبة
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: pc.withValues(alpha: isDark ? 0.3 : 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(taxTypeIcon, color: pc, size: 28),
                    ),
                    const SizedBox(width: 16),
                    // معلومات الضريبة
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  tax.nameAr,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color:
                                        isDark ? Colors.white : Colors.black87,
                                  ),
                                ),
                              ),
                              if (isDefault) ...[
                                const SizedBox(width: 8),
                                _buildBadge(
                                  text: 'default_label'.tr(),
                                  color: Colors.orange,
                                  isDark: isDark,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${tax.formattedRate} - ${_getTaxTypeName(tax.type)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.grey[400] : Colors.grey,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${'applies_to'.tr()}: ${_getAppliesToName(tax.appliesTo)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? Colors.grey[400] : Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // حالة الضريبة وأزرار الإجراءات
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _buildBadge(
                          text: _getStatusText(isActive),
                          color: _getStatusColor(isActive),
                          isDark: isDark,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!isDefault)
                              IconButton(
                                icon: const Icon(
                                  Icons.star,
                                  size: 20,
                                  color: Colors.orange,
                                ),
                                onPressed: () => _setAsDefault(tax),
                                tooltip: 'set_as_default'.tr(),
                                constraints: const BoxConstraints(),
                                padding: const EdgeInsets.all(4),
                              ),
                            IconButton(
                              icon: Icon(
                                isActive
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                                size: 20,
                                color: isActive ? Colors.green : Colors.red,
                              ),
                              onPressed: () => _toggleTaxStatus(tax),
                              tooltip: isActive
                                  ? 'deactivate'.tr()
                                  : 'activate'.tr(),
                              constraints: const BoxConstraints(),
                              padding: const EdgeInsets.all(4),
                            ),
                            if (!isDefault)
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: Colors.red,
                                ),
                                onPressed: () => _deleteTaxSetting(tax),
                                tooltip: 'delete'.tr(),
                                constraints: const BoxConstraints(),
                                padding: const EdgeInsets.all(4),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
                // معلومات إضافية للضريبة الافتراضية
                if (isDefault)
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey[800] : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: isDark ? Colors.grey[400] : Colors.grey,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'default_tax_hint'.tr(),
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark
                                  ? Colors.grey[400]
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBadge({
    required String text,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.3 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
