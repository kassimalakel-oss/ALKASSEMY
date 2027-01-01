// lib/screens/auth/register_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/auth_provider.dart';
import '../../models/currency_model.dart';
import '../../services/currency_service.dart';
import '../../utils/theme_helper.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _companyNameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _agreeTerms = false;
  bool _isLoading = false;
  final CurrencyService _currencyService = CurrencyService();
  List<CurrencyModel> _currencies = [];
  String? _selectedCurrencyId;
  String _selectedLanguage = 'ar';
  bool _isLoadingCurrencies = true;
  String? _currencyLoadError;

  @override
  void initState() {
    super.initState();
    _loadCurrencies();
  }

  Future<void> _loadCurrencies() async {
    if (mounted) {
      setState(() {
        _isLoadingCurrencies = true;
        _currencyLoadError = null;
      });
    }

    try {
      final currencies = await _currencyService.getActiveCurrencies();
      if (!mounted) return;

      final available = currencies
          .where((c) => c.id != null && c.id!.isNotEmpty)
          .toList();

      setState(() {
        _currencies = available;
        // The company manager must explicitly choose the accounting base currency.
        _selectedCurrencyId = null;
        _isLoadingCurrencies = false;
        _currencyLoadError = available.isEmpty
            ? 'no_active_currencies'.tr()
            : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingCurrencies = false;
        _currencyLoadError = 'currency_load_error'.tr(args: [e.toString()]);
      });
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _companyNameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    // التحقق من صحة النموذج
    if (!_formKey.currentState!.validate()) return;

    // التحقق من الموافقة على الشروط
    if (!_agreeTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('agree_terms_required'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (_isLoadingCurrencies || _selectedCurrencyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('load_select_default_currency'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    // ✅ استخدام AuthProvider بدلاً من AuthService مباشرة
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    final result = await authProvider.signUpOwner(
      email: _emailController.text.trim(),
      password: _passwordController.text,
      fullName: _fullNameController.text.trim(),
      companyName: _companyNameController.text.trim(),
      currencyCode: _currencies
          .firstWhere((currency) => currency.id == _selectedCurrencyId)
          .code
          .toUpperCase(),
      language: _selectedLanguage,
    );

    if (!mounted) return;

    setState(() => _isLoading = false);

    if (result['success'] == true) {
      // ✅ نجاح التسجيل - عرض رسالة التأكيد
      _showSuccessDialog(
        _emailController.text.trim(),
        settingsSaved: result['settings_saved'] != false,
      );
    } else {
      // ❌ فشل التسجيل - عرض الخطأ
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['message'] ??
                authProvider.error ??
                'registration_failed'.tr(),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showSuccessDialog(String email, {bool settingsSaved = true}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Column(
            children: [
              const Icon(
                Icons.mark_email_read_outlined,
                size: 60,
                color: Colors.green,
              ),
              const SizedBox(height: 16),
              Text(
                'account_created'.tr(),
                style: const TextStyle(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'confirmation_link_sent'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                email,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: isDark ? Colors.white : Colors.black87,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Text(
                'check_email_to_complete'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[700],
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),

              if (!settingsSaved) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.orange.withValues(alpha: 0.14)
                        : Colors.orange.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.orange.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.orange,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'registration_settings_warning'.tr(),
                          style: TextStyle(
                            color: isDark ? Colors.orange[200] : Colors.orange[900],
                            height: 1.5,
                          ),
                          textAlign: TextAlign.start,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final authProvider =
                    Provider.of<AuthProvider>(context, listen: false);
                Navigator.pop(context);

                final success =
                    await authProvider.resendConfirmationEmail(email);

                if (!context.mounted) return;

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      success
                          ? 'resend_success_message'.tr()
                          : 'resend_failed_message'.tr(),
                    ),
                    backgroundColor: success ? Colors.green : Colors.orange,
                  ),
                );

                if (success) {
                  _showSuccessDialog(email, settingsSaved: settingsSaved);
                }
              },
              child: Text(
                'resend_confirmation'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white70 : null,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text('login'.tr()),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: isDark ? ThemeHelper.darkBackground : null,
      appBar: AppBar(
        title: Text('register'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      body: SafeArea(
        child: ResponsivePageContent(
          maxWidth: 720,
          child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color:
                            primaryColor.withValues(alpha: isDark ? 0.4 : 0.2),
                        blurRadius: 10,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.person_add,
                    size: 40,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),

                // ✅ حقل الاسم الكامل
                _buildTextField(
                  controller: _fullNameController,
                  label: 'full_name'.tr(),
                  icon: Icons.person,
                  textInputAction: TextInputAction.next,
                  isDark: isDark,
                  primaryColor: primaryColor,
                  validator: (v) {
                    if (v == null || v.isEmpty) {
                      return 'full_name_required'.tr();
                    }
                    if (v.length < 2) return 'full_name_min_length'.tr();
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // ✅ حقل البريد الإلكتروني
                _buildTextField(
                  controller: _emailController,
                  label: 'email'.tr(),
                  icon: Icons.email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  isDark: isDark,
                  primaryColor: primaryColor,
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'email_required'.tr();
                    final emailRegex = RegExp(r'^[^@]+@[^@]+\.[^@]+$');
                    if (!emailRegex.hasMatch(v)) return 'invalid_email'.tr();
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // ✅ حقل اسم الشركة
                _buildTextField(
                  controller: _companyNameController,
                  label: 'company_name'.tr(),
                  icon: Icons.business,
                  textInputAction: TextInputAction.next,
                  isDark: isDark,
                  primaryColor: primaryColor,
                  validator: (v) {
                    if (v == null || v.isEmpty) {
                      return 'company_name_required'.tr();
                    }
                    if (v.length < 2) return 'company_name_min_length'.tr();
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // العملة الافتراضية للشركة
                DropdownButtonFormField<String>(
                  initialValue: _selectedCurrencyId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'company_base_currency'.tr(),
                    prefixIcon: const Icon(Icons.currency_exchange),
                    border: const OutlineInputBorder(),
                  ),
                  hint: Text(
                    _isLoadingCurrencies
                        ? 'loading_currencies'.tr()
                        : 'choose_currency'.tr(),
                  ),
                  items: _currencies.map((currency) {
                    return DropdownMenuItem<String>(
                      value: currency.id!,
                      child: Text(
                        '${currency.code} - ${currency.displayName} (${currency.fullSymbol})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: _isLoadingCurrencies
                      ? null
                      : (value) {
                          setState(() => _selectedCurrencyId = value);
                        },
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'currency_required'.tr();
                    }
                    return null;
                  },
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8, end: 8, top: 6),
                  child: Text(
                    'company_base_currency_help'.tr(),
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ),
                if (_currencyLoadError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _currencyLoadError!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                  TextButton(
                    onPressed: _loadCurrencies,
                    child: Text('reload_currencies'.tr()),
                  ),
                ],
                const SizedBox(height: 16),

                // اللغة الافتراضية للشركة
                DropdownButtonFormField<String>(
                  initialValue: _selectedLanguage,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'default_company_language'.tr(),
                    prefixIcon: const Icon(Icons.language),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(value: 'ar', child: Text('language_arabic'.tr())),
                    DropdownMenuItem(value: 'en', child: Text('language_english'.tr())),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedLanguage = value);
                    }
                  },
                ),
                const SizedBox(height: 16),

                // ✅ حقل كلمة المرور
                _buildTextField(
                  controller: _passwordController,
                  label: 'password'.tr(),
                  icon: Icons.lock,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.next,
                  isDark: isDark,
                  primaryColor: primaryColor,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                      color: isDark ? Colors.grey[400] : null,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'password_required'.tr();
                    if (v.length < 6) return 'password_min_error'.tr();
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // ✅ حقل تأكيد كلمة المرور
                _buildTextField(
                  controller: _confirmPasswordController,
                  label: 'confirm_password'.tr(),
                  icon: Icons.lock_outline,
                  obscureText: _obscureConfirmPassword,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _handleRegister(),
                  isDark: isDark,
                  primaryColor: primaryColor,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureConfirmPassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                      color: isDark ? Colors.grey[400] : null,
                    ),
                    onPressed: () => setState(() =>
                        _obscureConfirmPassword = !_obscureConfirmPassword),
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty) {
                      return 'confirm_password_required'.tr();
                    }
                    if (v != _passwordController.text) {
                      return 'password_mismatch'.tr();
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // ✅ الموافقة على الشروط
                Row(
                  children: [
                    Checkbox(
                      value: _agreeTerms,
                      onChanged: (v) =>
                          setState(() => _agreeTerms = v ?? false),
                      activeColor: primaryColor,
                      checkColor: Colors.white,
                      fillColor: WidgetStateProperty.resolveWith((states) {
                        if (states.contains(WidgetState.selected)) {
                          return primaryColor;
                        }
                        return isDark ? Colors.grey[600] : Colors.grey[300];
                      }),
                    ),
                    Expanded(
                      child: Text(
                        'agree_terms'.tr(),
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // ✅ زر إنشاء الحساب
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: (_isLoading) ? null : _handleRegister,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor:
                          primaryColor.withValues(alpha: 0.6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: isDark ? 2 : 4,
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            'create_account'.tr(),
                            style: const TextStyle(
                              fontSize: 18,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 16),

                // ✅ رابط تسجيل الدخول
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'has_account'.tr(),
                      style: TextStyle(
                        color: isDark ? Colors.grey[400] : Colors.black54,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const LoginScreen(),
                          ),
                        );
                      },
                      child: Text(
                        'login'.tr(),
                        style: TextStyle(
                          color: primaryColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }

  // ✅ ويدجت حقل نصي موحد
  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool obscureText = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    Widget? suffixIcon,
    void Function(String)? onFieldSubmitted,
    required bool isDark,
    required Color primaryColor,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onFieldSubmitted: onFieldSubmitted,
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black87,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: isDark ? Colors.grey[400] : null,
        ),
        prefixIcon: Icon(
          icon,
          color: isDark ? Colors.grey[400] : null,
        ),
        suffixIcon: suffixIcon,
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
            color: primaryColor,
            width: 2,
          ),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      validator: validator,
    );
  }
}
