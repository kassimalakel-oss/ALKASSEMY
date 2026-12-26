// lib/screens/suppliers/add_supplier_screen.dart
import 'package:material_ui/material_ui.dart';
import '../parties/add_party_screen.dart';

/// شاشة إضافة مورد جديد
/// يتم توجيه المستخدم إلى شاشة إضافة جهة مع تحديد دور المورد مسبقاً
class AddSupplierScreen extends StatelessWidget {
  const AddSupplierScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AddPartyScreen(
      initialRole: 'supplier',
      showOpeningBalance: true, // ✅ إظهار حقل الرصيد الافتتاحي
    );
  }
}
