// lib/screens/settings/company_settings_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/settings_service.dart';
import '../../services/currency_service.dart';
import 'backup_restore_screen';
import '../../models/company_settings_model.dart';
import '../../models/currency_model.dart';
import '../../utils/theme_helper.dart';

class CompanySettingsScreen extends StatefulWidget {
  const CompanySettingsScreen({super.key});

  @override
  State<CompanySettingsScreen> createState() => _CompanySettingsScreenState();
}

class _CompanySettingsScreenState extends State<CompanySettingsScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _companyNameController;
  late TextEditingController _taxNumberController;
  late TextEditingController _vatNumberController;
  late TextEditingController _addressController;
  late TextEditingController _phoneController;
  late TextEditingController _emailController;
  late TextEditingController _websiteController;
  late TextEditingController _vatRateController;

  String _selectedCurrency = 'YER';
  String _selectedLanguage = 'ar';
  String _selectedCountry = 'YE';
  double _vatRate = 5.0;

  bool _isLoading = true;
  bool _isSaving = false;
  List<CurrencyModel> _currencies = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeControllers();
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _companyNameController.dispose();
    _taxNumberController.dispose();
    _vatNumberController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _websiteController.dispose();
    _vatRateController.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    // إعادة بناء الواجهة عند تغيير اللغة
    if (mounted) {
      setState(() {});
    }
  }

  void _initializeControllers() {
    _companyNameController = TextEditingController();
    _taxNumberController = TextEditingController();
    _vatNumberController = TextEditingController();
    _addressController = TextEditingController();
    _phoneController = TextEditingController();
    _emailController = TextEditingController();
    _websiteController = TextEditingController();
    _vatRateController = TextEditingController();
  }

  // دوال مساعدة للحصول على القوائم المترجمة ديناميكياً
  List<Map<String, String>> _getLanguages() {
    return [
      {'code': 'ar', 'name': 'arabic'.tr()},
      {'code': 'en', 'name': 'english'.tr()},
    ];
  }

  List<Map<String, String>> _getCountries() {
    return [
      {'code': 'SA', 'name': 'saudi_arabia'.tr()},
      {'code': 'YE', 'name': 'yemen'.tr()},
      {'code': 'AE', 'name': 'uae'.tr()},
      {'code': 'US', 'name': 'usa'.tr()},
      {'code': 'EG', 'name': 'egypt'.tr()},
      {'code': 'JO', 'name': 'jordan'.tr()},
      {'code': 'KW', 'name': 'kuwait'.tr()},
      {'code': 'QA', 'name': 'qatar'.tr()},
      {'code': 'BH', 'name': 'bahrain'.tr()},
      {'code': 'OM', 'name': 'oman'.tr()},
    ];
  }

  Future<void> _loadData() async {
    if (!mounted) return;

    setState(() => _isLoading = true);

    try {
      final settingsService = SettingsService();
      final currencyService = CurrencyService();
      final authService = Provider.of<AuthService>(context, listen: false);
      final currencies = await currencyService.getAllCurrencies();
      if (!mounted) return;
      final companyId = await authService.getCurrentCompanyId();

      CompanySettingsModel? settings;
      CurrencyModel? companyBaseCurrency;
      if (companyId != null) {
        companyBaseCurrency =
            await currencyService.getCompanyBaseCurrency(companyId);
        settings = await settingsService.getCompanySettings(companyId);
      }

      if (mounted) {
        setState(() {
          _currencies = currencies;
          if (settings != null) {
            _companyNameController.text = settings.companyName;
            _taxNumberController.text = settings.taxNumber ?? '';
            _vatNumberController.text = settings.vatNumber ?? '';
            _addressController.text = settings.address ?? '';
            _phoneController.text = settings.phone ?? '';
            _emailController.text = settings.email ?? '';
            _websiteController.text = settings.website ?? '';
            _selectedCurrency =
                settings.baseCurrencyCode ?? companyBaseCurrency?.code ?? 'YER';
            _selectedLanguage = settings.language;
            _selectedCountry = settings.country;
            _vatRate = settings.vatRate;
            _vatRateController.text = _vatRate.toString();
          } else {
            _selectedCurrency = companyBaseCurrency?.code ?? 'YER';
            _selectedCountry = _selectedCurrency == 'SAR' ? 'SA' : 'YE';
            _vatRate = 5.0;
            _vatRateController.text = _vatRate.toString();
          }
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;
    if (!mounted) return;

    setState(() => _isSaving = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId != null) {
        final settingsService = SettingsService();
        final success = await settingsService.updateCompanySettings(
          companyName: _companyNameController.text,
          taxNumber: _taxNumberController.text,
          vatNumber: _vatNumberController.text,
          address: _addressController.text,
          phone: _phoneController.text,
          email: _emailController.text,
          website: _websiteController.text,
          baseCurrencyCode: _selectedCurrency,
          language: _selectedLanguage,
          country: _selectedCountry,
          vatRate: _vatRate,
        );

        if (mounted) {
          if (success) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('company_settings_saved'.tr()),
                backgroundColor: Colors.green,
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('company_settings_error'.tr()),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // هذا السطر مهم جداً - يجعل الواجهة تستمع لتغييرات اللغة
    final _ = context.locale;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = Theme.of(context).colorScheme.onSurfaceVariant;
    final languages = _getLanguages();
    final countries = _getCountries();

    if (_isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('company_settings'.tr()),
          centerTitle: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
        ),
        body: Center(child: CircularProgressIndicator(color: pc)),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('company_settings'.tr()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.save, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _isSaving ? null : _saveSettings,
            tooltip: 'save'.tr(),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // قسم معلومات الشركة
              _buildSectionCard(
                title: 'company_info'.tr(),
                icon: Icons.business,
                color: pc,
                isDark: isDark,
                children: [
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _companyNameController,
                    label: 'company_name'.tr(),
                    icon: Icons.business,
                    isDark: isDark,
                    validator: (v) => v == null || v.isEmpty
                        ? 'company_name_required'.tr()
                        : null,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _buildTextField(
                          controller: _taxNumberController,
                          label: 'tax_number'.tr(),
                          icon: Icons.numbers,
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildTextField(
                          controller: _vatNumberController,
                          label: 'vat_number'.tr(),
                          icon: Icons.receipt,
                          isDark: isDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _addressController,
                    label: 'address'.tr(),
                    icon: Icons.location_on,
                    isDark: isDark,
                    maxLines: 2,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _buildTextField(
                          controller: _phoneController,
                          label: 'phone'.tr(),
                          icon: Icons.phone,
                          isDark: isDark,
                          keyboardType: TextInputType.phone,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildTextField(
                          controller: _emailController,
                          label: 'email'.tr(),
                          icon: Icons.email,
                          isDark: isDark,
                          keyboardType: TextInputType.emailAddress,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _websiteController,
                    label: 'website'.tr(),
                    icon: Icons.web,
                    isDark: isDark,
                    keyboardType: TextInputType.url,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              // قسم الإعدادات المالية
              _buildSectionCard(
                title: 'financial_settings'.tr(),
                icon: Icons.attach_money,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                isDark: isDark,
                children: [
                  const SizedBox(height: 16),
                  _buildDropdown(
                    value: _selectedCurrency,
                    label: 'base_currency'.tr(),
                    icon: Icons.currency_exchange,
                    isDark: isDark,
                    items: _currencies
                        .map((c) => DropdownMenuItem(
                              value: c.code,
                              child:
                                  Text('${c.nameAr} (${c.code}) - ${c.symbol}'),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedCurrency = v!),
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8, end: 8),
                    child: Text(
                      'base_currency_locked_after_activity'.tr(),
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.orange[200] : Colors.orange[800],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _vatRateController,
                    label: 'vat_rate'.tr(),
                    icon: Icons.percent,
                    isDark: isDark,
                    keyboardType: TextInputType.number,
                    onChanged: (v) => _vatRate = double.tryParse(v) ?? 0,
                    suffixText: '%',
                  ),
                  const SizedBox(height: 8),
                  if (_vatRate > 0)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color:
                            Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 16,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'vat_rate_info'.tr(args: [_vatRate.toString()]),
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              // قسم الإعدادات الإقليمية
              _buildSectionCard(
                title: 'regional_settings'.tr(),
                icon: Icons.public,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                isDark: isDark,
                children: [
                  const SizedBox(height: 16),
                  _buildDropdown(
                    value: _selectedLanguage,
                    label: 'language'.tr(),
                    icon: Icons.language,
                    isDark: isDark,
                    items: languages
                        .map((l) => DropdownMenuItem(
                              value: l['code'],
                              child: Row(
                                children: [
                                  Text(l['name']!),
                                  if (l['code'] == _selectedLanguage) ...[
                                    const SizedBox(width: 8),
                                    const Icon(Icons.check_circle,
                                        size: 16, color: Colors.green),
                                  ],
                                ],
                              ),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedLanguage = v!),
                  ),
                  const SizedBox(height: 16),
                  _buildDropdown(
                    value: _selectedCountry,
                    label: 'country'.tr(),
                    icon: Icons.flag,
                    isDark: isDark,
                    items: countries
                        .map((c) => DropdownMenuItem(
                              value: c['code'],
                              child: Row(
                                children: [
                                  Text(c['name']!),
                                  const SizedBox(width: 8),
                                  Text(
                                    c['code']!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.grey[400]
                                          : Colors.grey[600],
                                    ),
                                  ),
                                ],
                              ),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedCountry = v!),
                  ),
                  if (_selectedLanguage.isNotEmpty ||
                      _selectedCountry.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color:
                            Colors.green.withValues(alpha: isDark ? 0.2 : 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_outline,
                            size: 16,
                            color: Colors.green,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'regional_settings_info'.tr(),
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
                ],
              ),
              const SizedBox(height: 24),
              _buildSectionCard(
                title: 'النسخ الاحتياطي',
                icon: Icons.backup_outlined,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                isDark: isDark,
                children: [
                  const SizedBox(height: 12),
                  const Text(
                    'إنشاء نسخة محلية لبيانات Offline-First للشركة واستعادتها أو تصديرها.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const BackupRestoreScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.backup),
                    label: const Text('إدارة النسخ الاحتياطية'),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              // زر الحفظ
              _buildSaveButton(isDark, pc),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Color color,
    required bool isDark,
    required List<Widget> children,
  }) {
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool isDark,
    TextInputType? keyboardType,
    int maxLines = 1,
    String? Function(String?)? validator,
    void Function(String)? onChanged,
    String? suffixText,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        prefixIcon: Icon(
          icon,
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
        suffixText: suffixText,
        suffixStyle: TextStyle(
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.primary,
            width: 2,
          ),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      validator: validator,
      onChanged: onChanged,
    );
  }

  Widget _buildDropdown({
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
        labelStyle: TextStyle(
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
        prefixIcon: Icon(
          icon,
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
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
          borderSide: BorderSide(
            color: ThemeHelper.primaryColor,
            width: 2,
          ),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.grey[50],
      ),
      dropdownColor: Theme.of(context).colorScheme.surface,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      items: items,
      onChanged: onChanged,
      isExpanded: true,
    );
  }

  Widget _buildSaveButton(bool isDark, Color pc) {
    return ElevatedButton(
      onPressed: _isSaving ? null : _saveSettings,
      style: ElevatedButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        disabledBackgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        elevation: 0,
      ),
      child: _isSaving
          ? SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                strokeWidth: 2,
              ),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.save, size: 20),
                const SizedBox(width: 8),
                Text(
                  'save_settings'.tr(),
                  style: TextStyle(
                    fontSize: 18,
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
    );
  }
}
