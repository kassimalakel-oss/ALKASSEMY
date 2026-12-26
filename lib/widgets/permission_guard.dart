// lib/widgets/permission_guard.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../providers/permission_provider.dart';

import 'package:easy_localization/easy_localization.dart';
class PermissionGuard extends StatelessWidget {
  final Widget child;
  final String permissionKey; // ✅ تغيير إلى permissionKey
  final Widget? unauthorizedWidget;
  final bool showPermissionRequired;

  const PermissionGuard({
    super.key,
    required this.child,
    required this.permissionKey,
    this.unauthorizedWidget,
    this.showPermissionRequired = true,
  });

  // ✅ نسخة بديلة للاستخدام مع module و action
  factory PermissionGuard.withModule({
    required String module,
    required String action,
    required Widget child,
    Widget? unauthorizedWidget,
    bool showPermissionRequired = true,
  }) {
    return PermissionGuard(
      permissionKey: '$module.$action',
      unauthorizedWidget: unauthorizedWidget,
      showPermissionRequired: showPermissionRequired,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final permissionProvider = Provider.of<PermissionProvider>(context);

    if (permissionProvider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (permissionProvider.hasPermission(permissionKey)) {
      return child;
    }

    return unauthorizedWidget ?? _buildUnauthorizedMessage();
  }

  Widget _buildUnauthorizedMessage() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.lock_outline, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          Text(
            'permissionDeniedPage'.tr(),
            style: const TextStyle(color: Colors.grey),
          ),
          if (showPermissionRequired) ...[
            const SizedBox(height: 8),
            Text(
              'required_permission'.tr(namedArgs: {'permission': permissionKey}),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            ),
          ],
        ],
      ),
    );
  }
}
