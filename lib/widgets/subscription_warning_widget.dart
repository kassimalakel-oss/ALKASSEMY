// lib/widgets/subscription_warning_widget.dart
import 'package:material_ui/material_ui.dart';
import '../middleware/subscription_middleware.dart';
import '../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class SubscriptionWarningWidget extends StatelessWidget {
  final SubscriptionCheckResult? checkResult;
  final VoidCallback? onUpgrade;
  final VoidCallback? onRenew;
  final bool showDismiss;

  const SubscriptionWarningWidget({
    super.key,
    this.checkResult,
    this.onUpgrade,
    this.onRenew,
    this.showDismiss = false,
  });

  @override
  Widget build(BuildContext context) {
    if (checkResult == null) return const SizedBox.shrink();

    final result = checkResult!;

    // لا تظهر إذا كان الاشتراك نشط وليس تحذير
    if (result.isActive && !result.isWarning) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _getBackgroundColor(result.status),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _getBorderColor(result.status),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // العنوان مع الأيقونة
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _getIconColor(result.status).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                _getIcon(result.status),
                color: _getIconColor(result.status),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _getTitle(result.status),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _getTextColor(result.status),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    result.message,
                    style: TextStyle(
                      color:
                          _getTextColor(result.status).withValues(alpha: 0.8),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (showDismiss)
              IconButton(
                icon: Icon(Icons.close,
                    color: _getTextColor(result.status).withValues(alpha: 0.5),
                    size: 18),
                onPressed: () {
                  // يمكن إضافة منطق الإخفاء هنا
                },
              ),
          ]),

          // معلومات الخطة
          if (result.plan != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color:
                    _getBackgroundColor(result.status).withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(children: [
                const Icon(Icons.workspace_premium, size: 14),
                const SizedBox(width: 4),
                Text(
                  '${'current_plan'.tr()}: ${result.plan!.displayName}',
                  style: TextStyle(
                    color: _getTextColor(result.status),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (result.daysRemaining != null &&
                    result.daysRemaining! > 0) ...[
                  const Spacer(),
                  Icon(Icons.timer,
                      size: 14,
                      color:
                          _getTextColor(result.status).withValues(alpha: 0.7)),
                  const SizedBox(width: 4),
                  Text(
                    'days_remaining'.tr(args: [result.daysRemaining.toString()]),
                    style: TextStyle(
                      color:
                          _getTextColor(result.status).withValues(alpha: 0.7),
                      fontSize: 11,
                    ),
                  ),
                ],
              ]),
            ),
          ],

          // أزرار الإجراءات
          if (_shouldShowActions(result.status)) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onRenew ?? onUpgrade,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: Text(_getButtonText(result.status)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _getButtonColor(result.status),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                    textStyle: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              if (result.status == SubscriptionStatus.trial ||
                  result.status == SubscriptionStatus.expiringSoon) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onUpgrade ?? onRenew,
                    icon: const Icon(Icons.upgrade, size: 16),
                    label: Text('upgrade'.tr()),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _getButtonColor(result.status),
                      side: BorderSide(color: _getButtonColor(result.status)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                      textStyle: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ]),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // 🎨 دوال الألوان والأيقونات
  // ============================================================

  String _getTitle(SubscriptionStatus status) {
    switch (status) {
      case SubscriptionStatus.expired:
        return 'tr_local_244510'.tr();
      case SubscriptionStatus.suspended:
        return 'tr_local_9873e6'.tr();
      case SubscriptionStatus.cancelled:
        return 'tr_local_436e30'.tr();
      case SubscriptionStatus.expiringSoon:
        return 'tr_local_869c08'.tr();
      case SubscriptionStatus.trial:
        return 'tr_local_c9b5b2'.tr();
      case SubscriptionStatus.noSubscription:
        return 'tr_local_902955'.tr();
      default:
        return '';
    }
  }

  bool _shouldShowActions(SubscriptionStatus status) {
    return [
      SubscriptionStatus.expired,
      SubscriptionStatus.expiringSoon,
      SubscriptionStatus.trial,
      SubscriptionStatus.noSubscription,
    ].contains(status);
  }

  String _getButtonText(SubscriptionStatus status) {
    switch (status) {
      case SubscriptionStatus.expired:
        return 'renew_subscription'.tr();
      case SubscriptionStatus.expiringSoon:
        return 'renew_now'.tr();
      case SubscriptionStatus.trial:
        return 'tr_local_3bd898'.tr();
      case SubscriptionStatus.noSubscription:
        return 'choose_plan'.tr();
      default:
        return 'upgrade'.tr();
    }
  }

  Color _getBackgroundColor(SubscriptionStatus status) {
    switch (status) {
      case SubscriptionStatus.expired:
        return Colors.red.shade50;
      case SubscriptionStatus.suspended:
        return Colors.orange.shade50;
      case SubscriptionStatus.cancelled:
        return Colors.grey.shade100;
      case SubscriptionStatus.expiringSoon:
        return Colors.amber.shade50;
      case SubscriptionStatus.trial:
        return Colors.blue.shade50;
      case SubscriptionStatus.noSubscription:
        return Colors.red.shade50;
      default:
        return Colors.grey.shade50;
    }
  }

  Color _getBorderColor(SubscriptionStatus status) {
    switch (status) {
      case SubscriptionStatus.expired:
        return Colors.red.shade300;
      case SubscriptionStatus.suspended:
        return Colors.orange.shade300;
      case SubscriptionStatus.cancelled:
        return Colors.grey.shade300;
      case SubscriptionStatus.expiringSoon:
        return Colors.amber.shade400;
      case SubscriptionStatus.trial:
        return Colors.blue.shade300;
      case SubscriptionStatus.noSubscription:
        return Colors.red.shade300;
      default:
        return Colors.grey.shade300;
    }
  }

  Color _getTextColor(SubscriptionStatus status) {
    switch (status) {
      case SubscriptionStatus.expired:
        return Colors.red.shade800;
      case SubscriptionStatus.suspended:
        return Colors.orange.shade800;
      case SubscriptionStatus.cancelled:
        return Colors.grey.shade700;
      case SubscriptionStatus.expiringSoon:
        return Colors.amber.shade900;
      case SubscriptionStatus.trial:
        return Colors.blue.shade800;
      case SubscriptionStatus.noSubscription:
        return Colors.red.shade800;
      default:
        return Colors.grey.shade700;
    }
  }

  Color _getIconColor(SubscriptionStatus status) => _getTextColor(status);

  Color _getButtonColor(SubscriptionStatus status) {
    switch (status) {
      case SubscriptionStatus.expired:
      case SubscriptionStatus.noSubscription:
        return Colors.red.shade600;
      case SubscriptionStatus.expiringSoon:
        return Colors.amber.shade700;
      case SubscriptionStatus.trial:
        return Colors.blue.shade600;
      default:
        return ThemeHelper.primaryColor;
    }
  }

  IconData _getIcon(SubscriptionStatus status) {
    switch (status) {
      case SubscriptionStatus.expired:
        return Icons.cancel_outlined;
      case SubscriptionStatus.suspended:
        return Icons.pause_circle_outline;
      case SubscriptionStatus.cancelled:
        return Icons.remove_circle_outline;
      case SubscriptionStatus.expiringSoon:
        return Icons.access_time_filled;
      case SubscriptionStatus.trial:
        return Icons.timelapse;
      case SubscriptionStatus.noSubscription:
        return Icons.error_outline;
      default:
        return Icons.info_outline;
    }
  }
}
