// lib/screens/customers/edit_customer_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../models/party_model.dart';
import '../parties/edit_party_screen.dart';

/// شاشة تعديل عميل
/// يتم توجيه المستخدم إلى شاشة تعديل جهة
class EditCustomerScreen extends StatelessWidget {
  final PartyModel customer;

  const EditCustomerScreen({super.key, required this.customer});

  @override
  Widget build(BuildContext context) {
    return EditPartyScreen(party: customer);
  }
}
