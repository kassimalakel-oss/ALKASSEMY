import 'dart:async';
// lib/screens/auth/login_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/auth_provider.dart';
import '../../utils/theme_helper.dart';
import 'register_screen.dart';
import 'forgot_password_screen.dart';
import '../../services/offline_reference_data_warmup.dart';
import '../dashboard/dashboard_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();

  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _showEmailSuggestions = false;

  List<String> _savedEmails = [];
  List<String> _filteredEmails = [];
  static const String _emailsKey = 'saved_emails';

  @override
  void initState() {
    super.initState();
    _loadSavedEmails();
    _emailController.addListener(_filterEmailSuggestions);
    _emailFocusNode.addListener(() {
      if (_emailFocusNode.hasFocus && _savedEmails.isNotEmpty) {
        setState(() {
          _showEmailSuggestions = true;
          _filteredEmails = List.from(_savedEmails);
        });
      }
    });
  }

  @override
  void dispose() {
    _emailController.removeListener(_filterEmailSuggestions);
    _emailFocusNode.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ✅ تحميل الإيميلات المحفوظة
  Future<void> _loadSavedEmails() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _savedEmails = prefs.getStringList(_emailsKey) ?? [];
    });
  }

  // ✅ حفظ إيميل جديد
  Future<void> _saveEmail(String email) async {
    if (email.trim().isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    List<String> emails = prefs.getStringList(_emailsKey) ?? [];

    emails.remove(email.trim());
    emails.insert(0, email.trim());

    if (emails.length > 5) {
      emails = emails.sublist(0, 5);
    }

    await prefs.setStringList(_emailsKey, emails);
    setState(() {
      _savedEmails = emails;
    });
  }

  // ✅ تصفية الإيميلات المقترحة
  void _filterEmailSuggestions() {
    final query = _emailController.text.toLowerCase();
    setState(() {
      if (query.isEmpty) {
        _filteredEmails = List.from(_savedEmails);
      } else {
        _filteredEmails = _savedEmails
            .where((email) => email.toLowerCase().contains(query))
            .toList();
      }
    });
  }

  // ✅ اختيار إيميل من الاقتراحات
  void _selectEmail(String email) {
    _emailController.text = email;
    _passwordController.clear();
    setState(() {
      _showEmailSuggestions = false;
    });
    FocusScope.of(context).requestFocus(FocusNode());
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (_rememberMe) {
      await _saveEmail(_emailController.text.trim());
    }

    final success = await authProvider.signIn(
      email: _emailController.text.trim(),
      password: _passwordController.text,
    );

    if (!mounted) return;

    if (success) {
      // ✅ بعد تسجيل الدخول، نتحقق من الشركة
      final companyId = authProvider.companyId;

      if (companyId == null || companyId.isEmpty) {
        _showNoCompanyDialog();
      } else {
        // Warm reference data without delaying the login transition.
        unawaited(OfflineReferenceDataWarmup.instance.refresh(
          companyId: companyId,
          branchId: authProvider.currentBranchId,
        ));
        // ✅ التوجيه إلى لوحة التحكم
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const DashboardScreen()),
        );
      }
    } else {
      final error = authProvider.error ?? 'failed_to_login'.tr();

      if (error.contains('confirm'.tr()) || error.contains('_pdf_fragment_0163'.tr())) {
        _showEmailNotConfirmedDialog();
      } else {
        _showErrorSnackBar(error);
      }
    }
  }

  // ✅ تسجيل الدخول عبر Google
  Future<void> _handleGoogleSignIn() async {

    if (_rememberMe && _emailController.text.trim().isNotEmpty) {
      await _saveEmail(_emailController.text.trim());
    }

    // ✅ Google Sign-In عبر AuthProvider
    // ملاحظة: يجب إضافة دالة signInWithGoogle في AuthProvider إذا لم تكن موجودة
    // final success = await authProvider.signInWithGoogle();

    // بدلاً من ذلك، يمكننا استخدام AuthService مباشرة للGoogle
    // لكننا نفضل إضافة الدالة إلى AuthProvider
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('google_sign_in_not_implemented'.tr()),
        backgroundColor: Colors.orange,
      ),
    );
  }

  void _showEmailNotConfirmedDialog() {
    final email = _emailController.text.trim();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Column(
          children: [
            const Icon(
              Icons.mark_email_unread_outlined,
              size: 60,
              color: Colors.orange,
            ),
            const SizedBox(height: 16),
            Text(
              'email_not_confirmed'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white : primaryColor,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'confirm_email_message'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.grey[700],
                fontSize: 16,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              email,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Text(
              'check_inbox'.tr(),
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[600],
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(context);

              // ✅ استخدام AuthProvider
              final authProvider = Provider.of<AuthProvider>(
                context,
                listen: false,
              );

              final success = await authProvider.resendConfirmationEmail(email);

              if (!context.mounted) return;

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    success ? 'resend_success'.tr() : 'resend_failed'.tr(),
                  ),
                  backgroundColor: success ? Colors.green : Colors.red,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: Text(
              'resend_link'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : null),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text('ok'.tr()),
          ),
        ],
      ),
    );
  }

  void _showNoCompanyDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            const Icon(
              Icons.business_outlined,
              color: Colors.orange,
              size: 28,
            ),
            const SizedBox(width: 12),
            Text(
              'no_company_linked'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white : primaryColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          '${'no_company_message'.tr()}\n\n${'please_contact_admin'.tr()}',
          style: TextStyle(
            height: 1.5,
            color: isDark ? Colors.white70 : Colors.black87,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              // ✅ استخدام AuthProvider
              final authProvider = Provider.of<AuthProvider>(
                context,
                listen: false,
              );
              await authProvider.signOut();
              if (context.mounted) {
                Navigator.pop(context);
              }
            },
            child: Text(
              'logout'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : null),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text('ok'.tr()),
          ),
        ],
      ),
    );
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: isDark ? ThemeHelper.darkBackground : null,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [ThemeHelper.darkBackground, ThemeHelper.darkBackground]
                : [ThemeHelper.lightBackground, ThemeHelper.lightBackground],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ResponsivePageContent(
              maxWidth: 520,
              child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // الشعار
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: primaryColor,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: primaryColor.withValues(
                              alpha: isDark ? 0.4 : 0.2),
                          blurRadius: 10,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.account_balance,
                      size: 38,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // عنوان التطبيق
                  Text(
                    'ALQASEMY SOFT'.tr(),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : primaryColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'ERP MANAGEMENT'.tr(),
                    style: TextStyle(
                      fontSize: 16,
                      color: isDark ? Colors.grey[400] : Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 40),

                  // بطاقة تسجيل الدخول
                  Card(
                    elevation: 0,
                    color: isDark ? ThemeHelper.darkCard : Colors.white,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            // حقل البريد الإلكتروني مع الاقتراحات
                            Stack(
                              children: [
                                TextFormField(
                                  controller: _emailController,
                                  focusNode: _emailFocusNode,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  style: TextStyle(
                                    color:
                                        isDark ? Colors.white : Colors.black87,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: 'email'.tr(),
                                    labelStyle: TextStyle(
                                      color: isDark ? Colors.grey[400] : null,
                                    ),
                                    prefixIcon: Icon(
                                      Icons.email,
                                      color: isDark ? Colors.grey[400] : null,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: isDark
                                            ? Colors.grey[700]!
                                            : Colors.grey[300]!,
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
                                    fillColor: isDark
                                        ? const Color(0xFF2C2C2C)
                                        : Colors.white,
                                  ),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'field_required'.tr();
                                    }
                                    if (!value.contains('@') ||
                                        !value.contains('.')) {
                                      return 'invalid_email'.tr();
                                    }
                                    return null;
                                  },
                                ),
                                // قائمة اقتراحات الإيميلات
                                if (_showEmailSuggestions &&
                                    _filteredEmails.isNotEmpty)
                                  Positioned(
                                    top: 60,
                                    left: 0,
                                    right: 0,
                                    child: Material(
                                      elevation: 4,
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          maxHeight: 200,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? ThemeHelper.darkCard
                                              : Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: isDark
                                                ? Colors.grey[700]!
                                                : Colors.grey[300]!,
                                          ),
                                        ),
                                        child: ListView.builder(
                                          shrinkWrap: true,
                                          padding: EdgeInsets.zero,
                                          itemCount: _filteredEmails.length,
                                          itemBuilder: (context, index) {
                                            final email =
                                                _filteredEmails[index];
                                            return ListTile(
                                              dense: true,
                                              leading: Icon(
                                                Icons.email_outlined,
                                                size: 20,
                                                color: primaryColor,
                                              ),
                                              title: Text(
                                                email,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  color: isDark
                                                      ? Colors.white
                                                      : Colors.black87,
                                                ),
                                              ),
                                              onTap: () => _selectEmail(email),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // حقل كلمة المرور
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _handleLogin(),
                              style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                              decoration: InputDecoration(
                                labelText: 'password'.tr(),
                                labelStyle: TextStyle(
                                  color: isDark ? Colors.grey[400] : null,
                                ),
                                prefixIcon: Icon(
                                  Icons.lock,
                                  color: isDark ? Colors.grey[400] : null,
                                ),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                    color: isDark ? Colors.grey[400] : null,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
                                  },
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                    color: isDark
                                        ? Colors.grey[700]!
                                        : Colors.grey[300]!,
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
                                fillColor: isDark
                                    ? const Color(0xFF2C2C2C)
                                    : Colors.white,
                              ),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'field_required'.tr();
                                }
                                if (value.length < 6) {
                                  return 'password_min_error'.tr();
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 8),

                            // تذكرني ونسيت كلمة المرور
                            Row(
                              children: [
                                Checkbox(
                                  value: _rememberMe,
                                  onChanged: (value) {
                                    setState(() {
                                      _rememberMe = value ?? false;
                                    });
                                  },
                                  activeColor: primaryColor,
                                  checkColor: Colors.white,
                                  fillColor: WidgetStateProperty.resolveWith(
                                    (states) {
                                      if (states
                                          .contains(WidgetState.selected)) {
                                        return primaryColor;
                                      }
                                      return isDark
                                          ? Colors.grey[600]
                                          : Colors.grey[300];
                                    },
                                  ),
                                ),
                                Text(
                                  'remember_me'.tr(),
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black87,
                                  ),
                                ),
                                const Spacer(),
                                TextButton(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const ForgotPasswordScreen(),
                                      ),
                                    );
                                  },
                                  child: Text(
                                    'forgot_password'.tr(),
                                    style: TextStyle(
                                      color: primaryColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // ✅ زر تسجيل الدخول - باستخدام AuthProvider
                            Consumer<AuthProvider>(
                              builder: (context, authProvider, child) {
                                return SizedBox(
                                  width: double.infinity,
                                  height: 50,
                                  child: ElevatedButton(
                                    onPressed: authProvider.isLoading
                                        ? null
                                        : _handleLogin,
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
                                    child: authProvider.isLoading
                                        ? const SizedBox(
                                            width: 24,
                                            height: 24,
                                            child: CircularProgressIndicator(
                                              color: Colors.white,
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Text(
                                            'login'.tr(),
                                            style: const TextStyle(
                                              fontSize: 18,
                                              color: Colors.white,
                                            ),
                                          ),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 16),

                            // فاصل "أو"
                            Row(
                              children: [
                                Expanded(
                                  child: Divider(
                                    color: isDark
                                        ? Colors.grey[700]
                                        : Colors.grey[300],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: Text(
                                    'or'.tr(),
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.grey[400]
                                          : Colors.grey[600],
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Divider(
                                    color: isDark
                                        ? Colors.grey[700]
                                        : Colors.grey[300],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // ✅ زر تسجيل الدخول عبر Google
                            Consumer<AuthProvider>(
                              builder: (context, authProvider, child) {
                                return SizedBox(
                                  width: double.infinity,
                                  height: 50,
                                  child: OutlinedButton.icon(
                                    onPressed: authProvider.isLoading
                                        ? null
                                        : _handleGoogleSignIn,
                                    icon: Image.asset(
                                      'assets/icons/google_logo.png',
                                      width: 24,
                                      height: 24,
                                      errorBuilder:
                                          (context, error, stackTrace) =>
                                              const Icon(
                                        Icons.g_mobiledata,
                                        size: 30,
                                        color: Colors.red,
                                      ),
                                    ),
                                    label: Text(
                                      'login_with_google'.tr(),
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(
                                        color: isDark
                                            ? Colors.grey[600]!
                                            : Colors.grey,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      backgroundColor: isDark
                                          ? Colors.transparent
                                          : Colors.white,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // رابط إنشاء حساب جديد
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'no_account'.tr(),
                        style: TextStyle(
                          color: isDark ? Colors.grey[400] : Colors.black54,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const RegisterScreen(),
                            ),
                          );
                        },
                        child: Text(
                          'create_account'.tr(),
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
      ),
    );
  }
}
