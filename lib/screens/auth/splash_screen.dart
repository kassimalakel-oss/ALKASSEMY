import 'dart:async';
// lib/screens/auth/splash_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:alqasemysoft/services/auth_service.dart';
import 'package:alqasemysoft/services/subscription_service.dart';
import 'package:alqasemysoft/utils/theme_helper.dart';
import 'package:alqasemysoft/config/supabase_config.dart';
import 'package:alqasemysoft/providers/settings_provider.dart'; // 🆕 إضافة
import 'package:alqasemysoft/providers/currency_provider.dart'; // 🆕 إضافة
import 'package:alqasemysoft/services/local_storage_service.dart'; // 🆕 إضافة
import 'package:alqasemysoft/services/offline_reference_data_warmup.dart';
import 'login_screen.dart';
import 'email_confirmation_screen.dart';
import 'reset_password_screen.dart';
import 'package:alqasemysoft/screens/dashboard/dashboard_screen.dart';
import 'package:alqasemysoft/screens/subscriptions/subscription_expired_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  String _statusMessage = 'loading'.tr();
  bool _isInitializing = true; // 🆕 منع الضغط على زر الرجوع أثناء التحميل

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _initializeApp();
  }

  void _initAnimations() {
    _animationController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeIn),
    );

    _scaleAnimation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Curves.elasticOut,
      ),
    );

    _animationController.forward();
  }

  // 🆕 دالة تحميل العملة المحفوظة
  Future<void> _loadSavedCurrency() async {
    try {
      debugPrint('💱 جاري تحميل العملة المحفوظة...');

      final settingsProvider =
          Provider.of<SettingsProvider>(context, listen: false);
      final savedCurrency = await LocalStorageService.getCurrency();
      if (savedCurrency['code'] != null) {
        final currencyCode = savedCurrency['code'] as String;
        if (!mounted) return;

        // تحديث العملة في SettingsProvider
        await settingsProvider.updateCurrency(currencyCode);
        debugPrint('✅ تم تحميل العملة المحفوظة: $currencyCode');
      } else {
        debugPrint('ℹ️ لا توجد عملة محفوظة، سيتم استخدام العملة الافتراضية');
      }
    } catch (e) {
      debugPrint('❌ خطأ في تحميل العملة المحفوظة: $e');
    }
  }

  // 🆕 دالة تهيئة CurrencyProvider
  Future<void> _initializeCurrencyProvider(String companyId) async {
    try {
      debugPrint('💱 جاري تهيئة CurrencyProvider...');
      final currencyProvider =
          Provider.of<CurrencyProvider>(context, listen: false);
      await currencyProvider.initialize(companyId: companyId);
      debugPrint('✅ تم تهيئة CurrencyProvider بنجاح');
    } catch (e) {
      debugPrint('❌ خطأ في تهيئة CurrencyProvider: $e');
    }
  }

  Future<void> _initializeApp() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      debugPrint('✅ Supabase already initialized');

      await Future.delayed(const Duration(milliseconds: 500));

      if (!mounted) return;

      // ✅ التحقق من نوع الجلسة
      final currentSession = SupabaseConfig.client.auth.currentSession;

      if (currentSession != null) {
        debugPrint('🔑 Session found: ${currentSession.user.email}');

        final userMetadata = currentSession.user.userMetadata;
        final isRecoverySession = userMetadata == null || userMetadata.isEmpty;

        if (isRecoverySession) {
          debugPrint('🔑 Recovery session detected - Opening reset password');
          _isInitializing = false;
          _navigateToResetPassword();
          return;
        }

        // AuthService performs a bounded profile revalidation. Supabase
        // manages token refresh itself; a second explicit refresh here only
        // delays startup on slow/offline connections.
      }

      if (mounted) {
        setState(() {
          _statusMessage = 'initializing'.tr();
        });
      }

      await authService.initialize();

      await Future.delayed(const Duration(milliseconds: 1500));

      if (!mounted) return;

      final currentUser = authService.currentUser;

      if (currentUser != null) {
        if (mounted) {
          setState(() {
            _statusMessage = 'checking_account'.tr();
          });
        }

        final isEmailConfirmed = authService.isEmailConfirmed;

        if (isEmailConfirmed) {
          final companyId = await authService.getCurrentCompanyId();

          if (companyId != null && companyId.isNotEmpty) {
            debugPrint(
                '✅ User: ${currentUser.email}, Role: ${authService.userRole}');

            // Offline unlock must not wait on currency/subscription APIs.
            // Their last synchronized values remain available locally.
            if (authService.isOfflineSession) {
              _isInitializing = false;
              _navigateToDashboard();
              return;
            }

            // Refresh local lookup snapshots in the background. Never
            // block first paint or dashboard navigation on this work.
            unawaited(OfflineReferenceDataWarmup.instance.refresh(
              companyId: companyId,
              branchId: authService.currentBranchId,
            ));

            // 🆕 تحميل العملة المحفوظة
            await _loadSavedCurrency();

            // 🆕 تهيئة CurrencyProvider
            await _initializeCurrencyProvider(companyId);

            // 🆕 فحص الاشتراك
            final subscriptionService = SubscriptionService();
            final isSubValid =
                await subscriptionService.isSubscriptionValid(companyId);
            final isTrial = await subscriptionService.isTrialActive(companyId);

            _isInitializing = false;

            if (isSubValid || isTrial) {
              // ✅ الاشتراك ساري أو في فترة تجريبية
              _navigateToDashboard();
            } else {
              // ❌ الاشتراك منتهي
              debugPrint('⚠️ Subscription expired for company: $companyId');
              _navigateToSubscriptionExpired(companyId);
            }
          } else {
            debugPrint('⚠️ No company found');
            _isInitializing = false;
            _navigateToLoginWithMessage('no_company_message'.tr());
          }
        } else {
          debugPrint('⚠️ Email not confirmed');
          _isInitializing = false;
          _navigateToEmailConfirmation(currentUser.email ?? '');
        }
      } else {
        debugPrint('🔐 No user logged in');
        _isInitializing = false;
        _navigateToLogin();
      }
    } catch (e) {
      debugPrint('❌ Error in splash: $e');
      _isInitializing = false;
      _navigateToLogin();
    }
  }

  void _navigateToDashboard() {
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const DashboardScreen()),
    );
  }

  void _navigateToLogin() {
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  void _navigateToResetPassword() {
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const ResetPasswordScreen()),
    );
  }

  void _navigateToEmailConfirmation(String email) {
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => EmailConfirmationScreen(email: email),
      ),
    );
  }

  void _navigateToSubscriptionExpired(String companyId) {
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => SubscriptionExpiredScreen(companyId: companyId),
      ),
    );
  }

  void _navigateToLoginWithMessage(String message) {
    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );

    Future.delayed(const Duration(milliseconds: 100), () {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
        ),
      );
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;
    final isDark = ThemeHelper.currentBrightness == Brightness.dark;

    // ✅ حماية من الخروج أثناء التحميل
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || _isInitializing || !mounted) return;
        final shouldPop = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
            title: Text('exit_app'.tr()),
            content: Text('confirm_exit_app'.tr()),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text('cancel'.tr()),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text('exit'.tr(),
                    style: const TextStyle(color: Colors.red)),
              ),
            ],
          ),
        );
        if (shouldPop == true && mounted) await SystemNavigator.pop();
      },
      child: Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? [
                      primaryColor.withValues(alpha: 0.9),
                      secondaryColor.withValues(alpha: 0.9),
                      const Color(0xFF42A5F5).withValues(alpha: 0.7),
                    ]
                  : [
                      primaryColor,
                      secondaryColor,
                      const Color(0xFF42A5F5),
                    ],
            ),
          ),
          child: Center(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: ScaleTransition(
                scale: _scaleAnimation,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: isDark ? 0.4 : 0.26),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                          BoxShadow(
                            color: primaryColor.withValues(alpha: 0.3),
                            blurRadius: 30,
                            offset: const Offset(0, 15),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Icon(
                          Icons.account_balance,
                          size: 70,
                          color: primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 30),
                    Text(
                      'ALQASEMY SOFT'.tr(),
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'COMPANY MANAGEMENT'.tr(),
                        style: const TextStyle(
                          fontSize: 16,
                          color: Colors.white70,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 50),
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 3,
                        backgroundColor: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    const SizedBox(height: 20),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Text(
                        _statusMessage,
                        key: ValueKey(_statusMessage),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),
                    Text(
                      'app_version'.tr(),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 12,
                      ),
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
