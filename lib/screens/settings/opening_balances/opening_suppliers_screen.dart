// lib/screens/settings/opening_balances/opening_suppliers_screen.dart
import 'package:material_ui/material_ui.dart';
import 'opening_parties_screen.dart';

class OpeningSuppliersScreen extends StatelessWidget {
  const OpeningSuppliersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const OpeningPartiesScreen(initialRole: 'supplier');
  }
}
