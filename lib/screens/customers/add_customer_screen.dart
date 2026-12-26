// lib/screens/customers/add_customer_screen.dart
import 'package:material_ui/material_ui.dart';
import '../parties/add_party_screen.dart';

/// شاشة إضافة عميل جديد
/// يتم توجيه المستخدم إلى شاشة إضافة جهة مع تحديد دور العميل مسبقاً
class AddCustomerScreen extends StatelessWidget {
  const AddCustomerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AddPartyScreen(
      initialRole: 'customer',
      showOpeningBalance: true, // ✅ إظهار حقل الرصيد الافتتاحي
    );
  }
}
