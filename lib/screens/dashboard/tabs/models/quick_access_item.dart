// lib/screens/dashboard/tabs/models/quick_access_item.dart
import 'package:material_ui/material_ui.dart';

class QuickAccessItem {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const QuickAccessItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
}
