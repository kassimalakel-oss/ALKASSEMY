// lib/widgets/permission_builder.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../providers/permission_provider.dart';

class PermissionBuilder extends StatelessWidget {
  final String permissionKey; // ✅ تغيير إلى permissionKey
  final Widget child;
  final Widget? fallback;

  const PermissionBuilder({
    super.key,
    required this.permissionKey,
    required this.child,
    this.fallback,
  });

  // ✅ نسخة بديلة للاستخدام مع module و action
  factory PermissionBuilder.withModule({
    required String module,
    required String action,
    required Widget child,
    Widget? fallback,
  }) {
    return PermissionBuilder(
      permissionKey: '$module.$action',
      fallback: fallback,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final permissionProvider = Provider.of<PermissionProvider>(context);

    if (permissionProvider.hasPermission(permissionKey)) {
      return child;
    }

    return fallback ?? const SizedBox.shrink();
  }
}
