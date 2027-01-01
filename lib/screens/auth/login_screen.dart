import 'dart:async';
// lib/screens/auth/login_screen.dart
import 'package:material_ui/material_ui.dart';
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
    final odooPurple = Theme.of(context).colorScheme.primary;

    Widget loginForm() {
      return Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('login'.tr(),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                    )),
            const SizedBox(height: 8),
            Text('ERP MANAGEMENT'.tr(),
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 28),
            Stack(
              clipBehavior: Clip.none,
              children: [
                TextFormField(
                  controller: _emailController,
                  focusNode: _emailFocusNode,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'email'.tr(),
                    prefixIcon: const Icon(Icons.alternate_email),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: odooPurple, width: 1.5),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) return 'field_required'.tr();
                    if (!value.contains('@') || !value.contains('.')) return 'invalid_email'.tr();
                    return null;
                  },
                ),
                if (_showEmailSuggestions && _filteredEmails.isNotEmpty)
                  Positioned(
                    top: 58,
                    left: 0,
                    right: 0,
                    child: Material(
                      elevation: 8,
                      borderRadius: BorderRadius.circular(6),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 180),
                        child: ListView.builder(
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          itemCount: _filteredEmails.length,
                          itemBuilder: (context, index) {
                            final email = _filteredEmails[index];
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.email_outlined, size: 18),
                              title: Text(email),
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
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _handleLogin(),
              decoration: InputDecoration(
                labelText: 'password'.tr(),
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(_obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: odooPurple, width: 1.5),
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) return 'field_required'.tr();
                if (value.length < 6) return 'password_min_error'.tr();
                return null;
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Checkbox(
                  value: _rememberMe,
                  activeColor: odooPurple,
                  onChanged: (value) => setState(() => _rememberMe = value ?? false),
                ),
                Expanded(child: Text('remember_me'.tr(), style: Theme.of(context).textTheme.bodySmall)),
                TextButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotPasswordScreen())),
                  child: Text('forgot_password'.tr(), style: TextStyle(color: odooPurple)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Consumer<AuthProvider>(
              builder: (context, authProvider, _) => SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: authProvider.isLoading ? null : _handleLogin,
                  style: FilledButton.styleFrom(
                    backgroundColor: odooPurple,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                  ),
                  child: authProvider.isLoading
                      ? const SizedBox(width: 21, height: 21, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary))
                      : Text('login'.tr(), style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('or'.tr(), style: Theme.of(context).textTheme.bodySmall),
              ),
              const Expanded(child: Divider()),
            ]),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: context.watch<AuthProvider>().isLoading ? null : _handleGoogleSignIn,
              icon: const Icon(Icons.account_circle_outlined),
              label: Text('login_with_google'.tr()),
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface,
                minimumSize: const Size.fromHeight(46),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('no_account'.tr(), style: Theme.of(context).textTheme.bodySmall),
                TextButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                  child: Text('create_account'.tr(), style: TextStyle(color: odooPurple, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final desktop = constraints.maxWidth >= 900 && constraints.maxHeight >= 620;
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: desktop ? 1120 : 520),
                child: Container(
                  margin: EdgeInsets.symmetric(horizontal: desktop ? 28 : 16, vertical: desktop ? 36 : 20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(desktop ? 8 : 6),
                    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.12 : 0.06),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: desktop
                      ? Row(
                          children: [
                            Expanded(
                              flex: 5,
                              child: Container(
                                constraints: const BoxConstraints(minHeight: 650),
                                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                padding: const EdgeInsets.symmetric(horizontal: 54, vertical: 48),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(children: [
                                      Container(
                                        width: 46,
                                        height: 46,
                                        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(8)),
                                        child: Icon(Icons.account_balance_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 27),
                                      ),
                                      const SizedBox(width: 14),
                                      Text('ALQASEMY SOFT', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                                    ]),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('ERP MANAGEMENT'.tr(), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13, letterSpacing: 2, fontWeight: FontWeight.w600)),
                                        const SizedBox(height: 18),
                                        Text('ALQASEMY SOFT'.tr(), style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 34, height: 1.2, fontWeight: FontWeight.w700)),
                                        const SizedBox(height: 16),
                                        Container(width: 54, height: 3, color: Theme.of(context).colorScheme.outlineVariant),
                                        const SizedBox(height: 18),
                                        Text(
                                          'login'.tr(),
                                          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 16, height: 1.6),
                                        ),
                                      ],
                                    ),
                                    Text('ALQASEMY • BUSINESS MANAGEMENT', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11, letterSpacing: 1)),
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 4,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 54, vertical: 48),
                                child: SingleChildScrollView(child: loginForm()),
                              ),
                            ),
                          ],
                        )
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(24, 30, 24, 22),
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                Container(
                                  width: 58,
                                  height: 58,
                                  decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, border: Border.all(color: Theme.of(context).colorScheme.outlineVariant), borderRadius: BorderRadius.circular(8)),
                                  child: Icon(Icons.account_balance_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant, size: 30),
                                ),
                                const SizedBox(height: 14),
                                const Text('ALQASEMY SOFT', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
                                const SizedBox(height: 28),
                                loginForm(),
                              ],
                            ),
                          ),
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
