// lib/providers/app_providers.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/supabase_service.dart';
import '../services/notification_service.dart';

class AppProviders extends StatelessWidget {
  final Widget child;

  const AppProviders({
    super.key,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // ============================================================
        // 🗄️ مزود Supabase - الخدمة الأساسية للبيانات
        // ============================================================
        ChangeNotifierProvider<SupabaseService>(
          create: (_) => SupabaseService(),
        ),

        // ============================================================
        // 🔔 مزود الإشعارات - يعتمد على SupabaseService
        // ============================================================
        ChangeNotifierProvider<NotificationService>(
          create: (_) {
            final service = NotificationService();
            service.initialize();
            return service;
          },
        ),

        // ============================================================
        // ➕ أضف باقي المزودات هنا مستقبلاً
        // ============================================================
      ],
      child: child,
    );
  }
}
