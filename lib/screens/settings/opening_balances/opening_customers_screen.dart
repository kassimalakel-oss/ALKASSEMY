// lib/screens/settings/opening_balances/opening_customers_screen.dart
import 'package:material_ui/material_ui.dart';
import 'opening_parties_screen.dart';

class OpeningCustomersScreen extends StatelessWidget {
  const OpeningCustomersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // ✅ توجيه مباشر للشاشة الجديدة مع فلتر العملاء
    return const OpeningPartiesScreen(initialRole: 'customer');
  }
}
