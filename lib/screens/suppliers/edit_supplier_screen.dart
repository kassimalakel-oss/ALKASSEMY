// lib/screens/suppliers/edit_supplier_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../models/party_model.dart';
import '../parties/edit_party_screen.dart';

/// شاشة تعديل مورد
/// يتم توجيه المستخدم إلى شاشة تعديل جهة
class EditSupplierScreen extends StatelessWidget {
  final PartyModel supplier;

  const EditSupplierScreen({super.key, required this.supplier});

  @override
  Widget build(BuildContext context) {
    return EditPartyScreen(party: supplier);
  }
}
