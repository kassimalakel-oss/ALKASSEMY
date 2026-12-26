// lib/widgets/permission_widget.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../providers/permission_provider.dart';

import 'package:easy_localization/easy_localization.dart';
class PermissionWidget extends StatelessWidget {
  final String permissionKey; // ✅ تغيير إلى permissionKey
  final Widget child;
  final Widget? fallback;

  const PermissionWidget({
    super.key,
    required this.permissionKey,
    required this.child,
    this.fallback,
  });

  // ✅ نسخة بديلة للاستخدام مع module و action
  factory PermissionWidget.withModule({
    required String module,
    required String action,
    required Widget child,
    Widget? fallback,
  }) {
    return PermissionWidget(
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

// ✅ Widget لإظهار شاشة كاملة إذا لم يكن لديه صلاحية
class UnauthorizedScreen extends StatelessWidget {
  final String? message;
  final String? requiredPermission; // ✅ إضافة صلاحية مطلوبة للعرض
  final VoidCallback? onBackPressed;

  const UnauthorizedScreen({
    super.key,
    this.message,
    this.requiredPermission,
    this.onBackPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('unauthorized'.tr()),
        centerTitle: true,
        backgroundColor: Colors.red,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 80, color: Colors.grey),
            const SizedBox(height: 20),
            Text(
              message ?? 'permissionDeniedPage'.tr(),
              style: const TextStyle(fontSize: 18, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            if (requiredPermission != null) ...[
              const SizedBox(height: 8),
              Text(
                'required_permission'.tr(namedArgs: {'permission': requiredPermission!}),
                style: const TextStyle(fontSize: 12, color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: onBackPressed ?? () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1A237E),
              ),
              child: Text('back'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
