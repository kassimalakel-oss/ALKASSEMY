// lib/screens/suppliers/supplier_details_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../models/party_model.dart';
import '../parties/party_details_screen.dart';

/// شاشة تفاصيل المورد
/// يتم توجيه المستخدم إلى شاشة تفاصيل الجهة مع تركيز على تبويب المورد
class SupplierDetailsScreen extends StatelessWidget {
  final PartyModel supplier;

  const SupplierDetailsScreen({super.key, required this.supplier});

  @override
  Widget build(BuildContext context) {
    return PartyDetailsScreen(
      party: supplier,
      initialTab: 0, // ✅ تبويب المعلومات الأساسية
    );
  }
}
