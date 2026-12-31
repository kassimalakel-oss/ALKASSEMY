// lib/screens/dashboard/tabs/models/quick_access_item.dart
import 'package:material_ui/material_ui.dart';

class QuickAccessItem {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final List<String> requiredPermissions;
  final bool requireAnyPermission;

  const QuickAccessItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    required this.requiredPermissions,
    this.requireAnyPermission = false,
  });
}
