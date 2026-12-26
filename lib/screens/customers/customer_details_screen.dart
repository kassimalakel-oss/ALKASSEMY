// lib/screens/customers/customer_details_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../models/party_model.dart';
import '../parties/party_details_screen.dart';

/// شاشة تفاصيل العميل
/// يتم توجيه المستخدم إلى شاشة تفاصيل الجهة مع تركيز على تبويب العميل
class CustomerDetailsScreen extends StatelessWidget {
  final PartyModel customer;

  const CustomerDetailsScreen({super.key, required this.customer});

  @override
  Widget build(BuildContext context) {
    return PartyDetailsScreen(
      party: customer,
      initialTab: 0, // ✅ تبويب المعلومات الأساسية
    );
  }
}
