// lib/main.dart
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart' hide GlobalMaterialLocalizations;
import 'package:material_ui/material_ui.dart' as material_ui show GlobalMaterialLocalizations;
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'config/supabase_config.dart';
import 'data/offline/offline_database.dart';
import 'services/auth_service.dart';
import 'services/company_service.dart';
import 'services/supabase_service.dart';
import 'services/accounting_service.dart';
import 'services/product_service.dart';
import 'services/universal_product_service.dart';
import 'services/warehouse_service.dart';
import 'services/warehouse_report_service.dart';
import 'services/purchase_report_service.dart';
import 'services/sales_report_service.dart';
import 'services/stock_movement_service.dart';
import 'services/purchase_service.dart';
import 'services/sales_service.dart';
import 'services/offline_sync_service.dart';
import 'services/sales_return_service.dart';
import 'services/purchase_return_service.dart';
import 'services/payment_service.dart';
import 'services/role_service.dart';
import 'services/user_service.dart';
import 'services/employee_service.dart';
import 'services/party_service.dart';
import 'services/employee_advance_service.dart';
import 'services/employee_account_service.dart';
import 'services/branch_service.dart';
import 'services/permission_service.dart';
import 'services/notification_service.dart';
import 'services/encryption_service.dart';
import 'services/security_service.dart';
import 'services/session_timeout_service.dart';
import 'services/period_service.dart';
import 'services/chart_service.dart';
import 'services/subscription_service.dart';
import 'services/local_storage_service.dart';
import 'services/company_setup_service.dart';
import 'services/reports_service.dart';
import 'services/inventory_report_service.dart';
import 'providers/company_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/dashboard_provider.dart';
import 'providers/subscription_provider.dart';
import 'providers/chart_provider.dart';
import 'providers/currency_provider.dart';
import 'providers/filter_provider.dart';
import 'providers/inventory_provider.dart';
import 'providers/accounting_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/inventory_report_provider.dart';
import 'providers/reports_provider.dart';
import 'providers/warehouse_provider.dart';
import 'providers/product_provider.dart';
import 'providers/sales_provider.dart';
import 'providers/purchase_provider.dart';
import 'providers/voucher_provider.dart';
import 'providers/payment_provider.dart';
import 'providers/party_provider.dart';
import 'services/opening_stock_service.dart';
import 'services/pos_service.dart';
import 'providers/permission_provider.dart';
import 'providers/branch_provider.dart';
import 'utils/theme_helper.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/auth/forgot_password_screen.dart';
import 'screens/auth/reset_password_screen.dart';
import 'screens/auth/email_confirmation_screen.dart';
import 'screens/dashboard/dashboard_screen.dart';
import 'screens/pos/pos_screen.dart';
import 'screens/auth/splash_screen.dart';
import 'screens/company/branch_selection_screen.dart';
import 'screens/employees/employees_list_screen.dart';
import 'screens/employees/add_employee_screen.dart';
import 'screens/reports/payroll_report_screen.dart';
import 'screens/subscriptions/subscription_plans_screen.dart';
import 'screens/subscriptions/subscription_checkout_screen.dart';
import 'screens/subscriptions/subscription_expired_screen.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/admin/manage_companies_screen.dart';
import 'screens/admin/manage_subscriptions_screen.dart';
import 'screens/admin/manage_plans_screen.dart';
import 'screens/admin/subscription_invoices_screen.dart';
import 'screens/admin/financial_reports_screen.dart';
import 'screens/admin/system_info_screen.dart';
import 'screens/accounts/period_management_screen.dart';
import 'screens/accounts/closing_screen.dart';

// ============================================================
// 🤖 استيرادات الذكاء الاصطناعي
// ============================================================
import 'ai/ai.dart';
import 'screens/ai_chat/ai_chat_screen.dart';
import 'screens/ai_chat/providers/chat_provider.dart';
import 'services/speech_service.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Environment files are optional and must never be committed or bundled.
  // The AI client falls back safely when no development key is supplied.
  try {
    await dotenv.load(fileName: '.env');
  } catch (error) {
    debugPrint('Optional local environment file is unavailable: $error');
  }

  final geminiApiKey = dotenv.env['GEMINI_API_KEY'] ?? '';
  if (geminiApiKey.isEmpty) {
    debugPrint('Gemini API key is not configured; AI fallback mode is active.');
  }

  await EasyLocalization.ensureInitialized();

  // Open the local database before any network-dependent initialization.
  await OfflineDatabase.instance.database;
  await SupabaseConfig.initialize();
  await EncryptionService().initialize();
  await OfflineSyncService.instance.initialize();

  // ✅ تحميل الإعدادات المحفوظة (الثيم، اللغة، العملة)
  await ThemeHelper.loadTheme();

  // 🆕 تحميل العملة المحفوظة
  final savedCurrency = await LocalStorageService.getBaseCurrency();
  debugPrint(
      '💱 العملة المحفوظة: ${savedCurrency['code']} (${savedCurrency['symbol']})');

  // 🆕 تحميل اللغة المحفوظة
  final savedLanguage = await LocalStorageService.getLanguage();
  debugPrint('🌐 اللغة المحفوظة: $savedLanguage');

  debugPrint('🚀 ALQASEMYSOFT - Starting application');

  runApp(
    EasyLocalization(
      supportedLocales: const [
        Locale('ar'),
        Locale('en'),
        Locale('fr'),
        Locale('es'),
      ],
      path: 'assets/translations',
      fallbackLocale: const Locale('ar'),
      useFallbackTranslations: true,
      startLocale: Locale(savedLanguage),
      saveLocale: true,
      child: const ALQASEMYSOFT(),
    ),
  );
}

class ALQASEMYSOFT extends StatefulWidget {
  const ALQASEMYSOFT({super.key});

  @override
  State<ALQASEMYSOFT> createState() => _ALQASEMYSOFTState();
}

// ✅ إضافة WidgetsBindingObserver لمراقبة حالة التطبيق (مفتوح / بالخلفية)
class _ALQASEMYSOFTState extends State<ALQASEMYSOFT>
    with WidgetsBindingObserver {
  late final AppLinks _appLinks;
  bool _deepLinkProcessed = false;

  // 🤖 متغيرات الذكاء الاصطناعي
  late AIInterface _aiInterface;
  late CommandRegistry _commandRegistry;
  late CommandEngine _commandEngine;

  // ✅ متغير ReportsService
  late ReportsService _reportsService;

  // ✅ متغير InventoryReportService
  late InventoryReportService _inventoryReportService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this); // 👈 تفعيل مراقب حالة التطبيق
    _initDeepLinks();
    _initializeAI();
    _initializeReportsService();
    _initializeInventoryService();

    // 👈 تشغيل الفحص الآلي للفواتير المتأخرة بمجرد اكتمال بناء الواجهة لأول مرة
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runScheduledChecks();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this); // 👈 إيقاف المراقب
    super.dispose();
  }

  // ============================================================
  // ⏰ مراقب حالة التطبيق (للفحص التلقائي عند فتح التطبيق كل يوم)
  // ============================================================
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      debugPrint('📱 التطبيق عاد للواجهة: جاري تشغيل مهام الفحص المجدولة...');
      _runScheduledChecks();
    }
  }

  /// 🚀 محرك تشغيل المهام الزمنية (مثل فحص الاستحقاقات)
  Future<void> _runScheduledChecks() async {
    // نستخدم navigatorKey للحصول على الـ context الخاص بالـ Providers
    final context = navigatorKey.currentContext;
    if (context == null) return;

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final notificationService =
          Provider.of<NotificationService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId != null && companyId.isNotEmpty) {
        // 🔥 استدعاء دالة الفحص التي صنعناها في NotificationService
        await notificationService.checkAndNotifyOverdueInvoices(companyId);
      }
    } catch (e) {
      debugPrint('❌ خطأ أثناء تشغيل الفحص المجدول: $e');
    }
  }

  /// ✅ تهيئة خدمة التقارير
  void _initializeReportsService() {
    _reportsService = ReportsService();
    debugPrint('📊 ReportsService initialized');
  }

  /// ✅ تهيئة خدمة المخزون
  void _initializeInventoryService() {
    _inventoryReportService = InventoryReportService();
    debugPrint('📦 InventoryReportService initialized');
  }

  /// 🤖 تهيئة الذكاء الاصطناعي
  void _initializeAI() {
    try {
      debugPrint('🤖 Initializing AI System...');

      _commandRegistry = CommandRegistry();
      _commandEngine = CommandEngine(registry: _commandRegistry);

      final apiKey = dotenv.env['GEMINI_API_KEY'] ?? '';

      if (apiKey.isEmpty) {
        debugPrint('Gemini API key is not configured; AI fallback mode is active.');
      }

      _aiInterface = AIInterface(
        registry: _commandRegistry,
        engine: _commandEngine,
        apiKey: apiKey.isNotEmpty ? apiKey : 'dummy_key_for_fallback',
        companyId: '',
      );

      debugPrint('✅ AI System initialized successfully');
      debugPrint('📋 Commands available: ${_commandRegistry.totalCommands}');
    } catch (e) {
      debugPrint('❌ Error initializing AI: $e');
    }
  }

  Future<void> _initDeepLinks() async {
    _appLinks = AppLinks();

    try {
      final initialLink = await _appLinks.getInitialLink();
      if (initialLink != null && !_deepLinkProcessed) {
        _deepLinkProcessed = true;
        _handleDeepLink(initialLink);
      }
    } catch (e) {
      debugPrint('Error getting initial link: $e');
    }

    _appLinks.uriLinkStream.listen(
      (Uri uri) {
        if (!_deepLinkProcessed) {
          _deepLinkProcessed = true;
          _handleDeepLink(uri);
        }
      },
      onError: (error) {
        debugPrint('Error on link stream: $error');
      },
    );
  }

  void _handleDeepLink(Uri uri) {
    debugPrint('Deep link received: $uri');
    debugPrint('Query params: ${uri.queryParameters}');

    final type = uri.queryParameters['type'];

    if (type == 'recovery') {
      final hasSession = SupabaseConfig.client.auth.currentSession != null;

      if (!hasSession) {
        Future.delayed(const Duration(milliseconds: 500), () {
          if (navigatorKey.currentState != null) {
            navigatorKey.currentState!.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const ResetPasswordScreen()),
              (route) => false,
            );
          }
        });
      } else {
        debugPrint('⚠️ Deep link recovery ignored - user already logged in');
      }
    }
  }

  // 🤖 دالة للحصول على واجهة الذكاء الاصطناعي
  AIInterface get aiInterface => _aiInterface;

  // 🤖 دالة للحصول على سجل الأوامر
  CommandRegistry get commandRegistry => _commandRegistry;

  // ✅ دالة للحصول على خدمة التقارير
  ReportsService get reportsService => _reportsService;

  // ✅ دالة للحصول على خدمة المخزون
  InventoryReportService get inventoryReportService => _inventoryReportService;

  @override
  Widget build(BuildContext context) {
    final brightness = ThemeHelper.currentBrightness;
    final isDark = brightness == Brightness.dark;

    return MultiProvider(
      providers: [
        // ✅ AuthProvider (جديد - الواجهة الرئيسية للمصادقة)
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          lazy: false,
        ),

        // ✅ AuthService (يبقى كمزود للتوافق مع الكود القديم)
        ChangeNotifierProvider<AuthService>(
          create: (_) {
            final authService = AuthService();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              authService.initialize();
            });
            return authService;
          },
          lazy: false,
        ),

        ChangeNotifierProvider<NotificationService>(create: (_) {
          final service = NotificationService();
          service.initialize();
          return service;
        }),
        ChangeNotifierProvider<PermissionService>(
            create: (_) => PermissionService()),
        ChangeNotifierProvider<RoleService>(create: (_) => RoleService()),
        ChangeNotifierProvider<CompanyService>(create: (_) => CompanyService()),
        ChangeNotifierProvider<SupabaseService>(
            create: (_) => SupabaseService()),
        ChangeNotifierProvider<CompanyProvider>(
            create: (_) => CompanyProvider()),
        ChangeNotifierProvider<SettingsProvider>(
            create: (_) => SettingsProvider()),
        ChangeNotifierProvider<CurrencyProvider>(
          create: (_) => CurrencyProvider(),
          lazy: false,
        ),
        ChangeNotifierProvider<FilterProvider>(
          create: (_) => FilterProvider(),
          lazy: false,
        ),
        ChangeNotifierProvider<AccountingService>(
            create: (_) => AccountingService()),
        ChangeNotifierProvider<EmployeeService>(
            create: (_) => EmployeeService()),
        Provider<PeriodService>(create: (_) => PeriodService()),
        ChangeNotifierProvider<EmployeeAdvanceService>(
            create: (_) => EmployeeAdvanceService()),
        ChangeNotifierProvider<EmployeeAccountService>(
            create: (_) => EmployeeAccountService()),
        ChangeNotifierProvider<PartyService>(create: (_) => PartyService()),
        ChangeNotifierProvider<ChartService>(create: (context) {
          final accounting =
              Provider.of<AccountingService>(context, listen: false);
          return ChartService(accounting);
        }),
        ChangeNotifierProvider<PermissionProvider>(
          create: (context) => PermissionProvider(
            authService: Provider.of<AuthService>(context, listen: false),
            permissionService:
                Provider.of<PermissionService>(context, listen: false),
            roleService: Provider.of<RoleService>(context, listen: false),
          ),
        ),
        ChangeNotifierProvider<DashboardProvider>(
            create: (_) => DashboardProvider()),
        ChangeNotifierProvider<BranchProvider>(
          create: (context) => BranchProvider(
            authService: Provider.of<AuthService>(context, listen: false),
            branchService: Provider.of<BranchService>(context, listen: false),
          ),
        ),
        ChangeNotifierProvider<SubscriptionProvider>(
            create: (_) => SubscriptionProvider()),
        Provider<PosService>(create: (_) => PosService()),
        Provider<EncryptionService>(create: (_) => EncryptionService()),
        Provider<SecurityService>(create: (_) => SecurityService()),
        Provider<SessionTimeoutService>(create: (_) => SessionTimeoutService()),
        Provider<ProductService>(create: (_) => ProductService()),
        Provider<UniversalProductService>(
            create: (_) => UniversalProductService()),
        Provider<WarehouseService>(create: (_) => WarehouseService()),
        Provider<WarehouseReportService>(
            create: (_) => WarehouseReportService()),
        Provider<PurchaseReportService>(create: (_) => PurchaseReportService()),
        Provider<SalesReportService>(create: (_) => SalesReportService()),
        Provider<BranchService>(create: (_) => BranchService()),
        Provider<StockMovementService>(create: (_) => StockMovementService()),
        Provider<OpeningStockService>(create: (_) => OpeningStockService()),
        Provider<PurchaseService>(create: (_) => PurchaseService()),
        Provider<SalesService>(create: (_) => SalesService()),
        Provider<SalesReturnService>(create: (_) => SalesReturnService()),
        Provider<PurchaseReturnService>(create: (_) => PurchaseReturnService()),
        Provider<PaymentService>(create: (_) => PaymentService()),
        Provider<UserService>(create: (_) => UserService()),
        Provider<SubscriptionService>(create: (_) => SubscriptionService()),
        Provider<CompanySetupService>(create: (_) => CompanySetupService()),

        // ✅ إضافة ReportsService كمزود
        ChangeNotifierProvider<ReportsService>(
          create: (_) => _reportsService,
          lazy: false,
        ),

        // ✅ إضافة InventoryProvider كمزود
        ChangeNotifierProvider<InventoryProvider>(
          create: (_) => InventoryProvider(),
          lazy: false,
        ),

        // ✅ إضافة ChartProvider كمزود
        ChangeNotifierProvider<ChartProvider>(
          create: (context) {
            final accounting =
                Provider.of<AccountingService>(context, listen: false);
            final provider = ChartProvider();
            provider.initialize(accounting);
            return provider;
          },
          lazy: false,
        ),

        // ✅ إضافة AccountingProvider كمزود
        ChangeNotifierProvider<AccountingProvider>(
          create: (_) => AccountingProvider(),
          lazy: false,
        ),

        // ✅ إضافة InventoryReportProvider كمزود
        ChangeNotifierProvider<InventoryReportProvider>(
          create: (_) => InventoryReportProvider(),
          lazy: false,
        ),

        // ✅ إضافة ReportsProvider كمزود
        ChangeNotifierProvider<ReportsProvider>(
          create: (_) => ReportsProvider(),
          lazy: false,
        ),

        // ✅ إضافة WarehouseProvider كمزود
        ChangeNotifierProvider<WarehouseProvider>(
          create: (_) => WarehouseProvider(),
          lazy: false,
        ),

        // ✅ إضافة ProductProvider كمزود
        ChangeNotifierProvider<ProductProvider>(
          create: (_) => ProductProvider(),
          lazy: false,
        ),

        // ✅ إضافة SalesProvider كمزود
        ChangeNotifierProvider<SalesProvider>(
          create: (_) => SalesProvider(),
          lazy: false,
        ),

        // ✅ إضافة PurchaseProvider كمزود
        ChangeNotifierProvider<PurchaseProvider>(
          create: (_) => PurchaseProvider(),
          lazy: false,
        ),

        // ✅ إضافة VoucherProvider كمزود
        ChangeNotifierProvider<VoucherProvider>(
          create: (_) => VoucherProvider(),
          lazy: false,
        ),

        // ✅ إضافة PaymentProvider كمزود
        ChangeNotifierProvider<PaymentProvider>(
          create: (_) => PaymentProvider(),
          lazy: false,
        ),

        // ✅ إضافة PartyProvider كمزود
        ChangeNotifierProvider<PartyProvider>(
          create: (_) => PartyProvider(),
          lazy: false,
        ),

        // 🤖 مزودات الذكاء الاصطناعي
        Provider<AIInterface>(
          create: (_) => _aiInterface,
          lazy: false,
        ),
        Provider<CommandRegistry>(
          create: (_) => _commandRegistry,
          lazy: false,
        ),
        Provider<CommandEngine>(
          create: (_) => _commandEngine,
          lazy: false,
        ),
        Provider<SpeechService>(
          create: (_) => SpeechService(),
          lazy: false,
        ),
        ChangeNotifierProxyProvider<AuthService, ChatProvider>(
          create: (context) {
            final auth = context.read<AuthService>();
            return ChatProvider(
              context.read<AIInterface>(),
              companyId: auth.companyId ?? '',
              branchId: auth.currentBranchId,
              userId: auth.currentUserId,
            );
          },
          update: (context, auth, chatProvider) {
            final provider = chatProvider ??
                ChatProvider(
                  context.read<AIInterface>(),
                  companyId: auth.companyId ?? '',
                  branchId: auth.currentBranchId,
                  userId: auth.currentUserId,
                );
            provider.updateCompanyId(auth.companyId ?? '');
            provider.updateBranchId(auth.currentBranchId);
            provider.updateUserId(auth.currentUserId);
            provider.updateAuthorization(
              isAdmin: auth.isAdmin,
              isOwner: auth.isOwner,
              permissions: auth.userPermissions ?? const [],
            );
            return provider;
          },
          lazy: false,
        ),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        title: 'ALQASEMYSOFT',
        debugShowCheckedModeBanner: false,
        // Use material_ui's localization types to match the active widget framework.
        localizationsDelegates: [
          ...context.localizationDelegates,
          ...material_ui.GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: context.supportedLocales,
        locale: context.locale,
        builder: (context, child) {
          // Bridge legacy Flutter Material widgets during the material_ui migration.
          // ignore: deprecated_member_use
          return MaterialUiCompatibilityBridge(
            child: Directionality(
              textDirection: context.locale.languageCode == 'ar'
                  ? ui.TextDirection.rtl
                  : ui.TextDirection.ltr,
              child: child!,
            ),
          );
        },
        theme: ThemeHelper.getTheme(brightness: Brightness.light),
        darkTheme: ThemeHelper.getTheme(brightness: Brightness.dark),
        themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
        initialRoute: '/splash',
        routes: {
          '/splash': (context) => const SplashScreen(),
          '/login': (context) => const LoginScreen(),
          '/register': (context) => const RegisterScreen(),
          '/forgot-password': (context) => const ForgotPasswordScreen(),
          '/reset-password': (context) => const ResetPasswordScreen(),
          '/email-confirmation': (context) {
            final args = ModalRoute.of(context)!.settings.arguments
                as Map<String, String>?;
            return EmailConfirmationScreen(email: args?['email'] ?? '');
          },
          '/dashboard': (context) => const DashboardScreen(),
          '/pos': (context) => const PosScreen(),
          '/branch-selection': (context) => const BranchSelectionScreen(),
          '/employees-list': (context) => const EmployeesListScreen(),
          '/add-employee': (context) => const AddEmployeeScreen(),
          '/payroll-report': (context) => const PayrollReportScreen(),
          '/period-management': (context) {
            final args = ModalRoute.of(context)!.settings.arguments
                as Map<String, String>?;
            return PeriodManagementScreen(
              companyId: args?['companyId'] ?? '',
              userId: args?['userId'],
            );
          },
          '/closing': (context) {
            final args = ModalRoute.of(context)!.settings.arguments
                as Map<String, String>?;
            return ClosingScreen(
              companyId: args?['companyId'] ?? '',
              userId: args?['userId'],
            );
          },
          '/subscription-plans': (context) =>
              const SubscriptionPlansScreen(companyId: '', userId: ''),
          '/subscription-checkout': (context) {
            final args = ModalRoute.of(context)!.settings.arguments
                as Map<String, String>?;
            return SubscriptionCheckoutScreen(
              planId: args?['planId'] ?? '',
              planName: args?['planName'] ?? '',
              planPrice: double.tryParse(args?['planPrice'] ?? '0') ?? 0,
              planType: args?['planType'] ?? 'monthly',
            );
          },
          '/subscription-expired': (context) {
            final args = ModalRoute.of(context)!.settings.arguments
                as Map<String, String>?;
            return SubscriptionExpiredScreen(
                companyId: args?['companyId'] ?? '');
          },
          '/admin-dashboard': (context) => const AdminDashboardScreen(),
          '/admin-companies': (context) => const ManageCompaniesScreen(),
          '/admin-subscriptions': (context) =>
              const ManageSubscriptionsScreen(),
          '/admin-plans': (context) => const ManagePlansScreen(),
          '/admin-invoices': (context) => const SubscriptionInvoicesScreen(),
          '/admin-reports': (context) => const FinancialReportsScreen(),
          '/admin-system': (context) => const SystemInfoScreen(),
          '/ai-chat': (context) => const AIChatScreen(),
        },
        onGenerateRoute: (settings) {
          if (settings.name == '/email-confirmation') {
            final args = settings.arguments as Map<String, String>?;
            if (args != null && args.containsKey('email')) {
              return MaterialPageRoute(
                  builder: (_) =>
                      EmailConfirmationScreen(email: args['email']!));
            }
          }
          return MaterialPageRoute(
            builder: (context) => Scaffold(
              body: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline,
                        size: 64, color: Colors.red),
                    const SizedBox(height: 16),
                    Text('page_not_found'.tr(args: [settings.name ?? ''])),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () =>
                          Navigator.pushReplacementNamed(context, '/login'),
                      child: Text('back_to_login'.tr()),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
