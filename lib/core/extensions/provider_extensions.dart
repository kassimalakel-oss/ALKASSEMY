// lib/core/extensions/provider_extensions.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../services/notification_service.dart';
import '../../services/supabase_service.dart';
import '../../services/auth_service.dart';
import '../../services/company_service.dart';
import '../../services/accounting_service.dart';
import '../../services/payment_service.dart';
import '../../services/product_service.dart';
import '../../services/customer_service.dart';
import '../../services/supplier_service.dart';
import '../../services/sales_service.dart';
import '../../services/purchase_service.dart';
import '../../services/pos_service.dart';

/// ✅ امتدادات للوصول السريع لكل خدمات التطبيق
extension AppProvidersExtension on BuildContext {
  // ============================================================
  // 🔔 Notification Service
  // ============================================================
  NotificationService get notification => read<NotificationService>();
  NotificationService get watchNotification => watch<NotificationService>();
  int get unreadCount => watch<NotificationService>().unreadCount;

  // ============================================================
  // 🗄️ Supabase Service
  // ============================================================
  SupabaseService get supabase => read<SupabaseService>();
  SupabaseService get watchSupabase => watch<SupabaseService>();

  // ============================================================
  // 👤 Auth Service
  // ============================================================
  AuthService get auth => read<AuthService>();
  AuthService get watchAuth => watch<AuthService>();

  // ============================================================
  // 🏢 Company Service
  // ============================================================
  CompanyService get company => read<CompanyService>();
  CompanyService get watchCompany => watch<CompanyService>();

  // ============================================================
  // 📊 Accounting Service
  // ============================================================
  AccountingService get accounting => read<AccountingService>();
  AccountingService get watchAccounting => watch<AccountingService>();

  // ============================================================
  // 💰 Payment Service
  // ============================================================
  PaymentService get payment => read<PaymentService>();

  // ============================================================
  // 📦 Product Service
  // ============================================================
  ProductService get product => read<ProductService>();

  // ============================================================
  // 👥 Customer Service
  // ============================================================
  CustomerService get customer => read<CustomerService>();

  // ============================================================
  // 🚚 Supplier Service
  // ============================================================
  SupplierService get supplier => read<SupplierService>();

  // ============================================================
  // 🛒 Sales Service
  // ============================================================
  SalesService get sales => read<SalesService>();

  // ============================================================
  // 📥 Purchase Service
  // ============================================================
  PurchaseService get purchase => read<PurchaseService>();

  // ============================================================
  // 🏪 POS Service
  // ============================================================
  PosService get pos => read<PosService>();

  // ============================================================
  // ✅ دوال مساعدة
  // ============================================================
  bool get hasNotification => _serviceExists<NotificationService>();
  bool get hasSupabase => _serviceExists<SupabaseService>();
  bool get hasAuth => _serviceExists<AuthService>();

  bool _serviceExists<T>() {
    try {
      read<T>();
      return true;
    } catch (_) {
      return false;
    }
  }
}
