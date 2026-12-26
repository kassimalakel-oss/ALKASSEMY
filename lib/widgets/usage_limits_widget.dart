// lib/widgets/usage_limits_widget.dart
import 'package:material_ui/material_ui.dart';
import '../middleware/subscription_middleware.dart';
import '../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class UsageLimitsWidget extends StatelessWidget {
  final LimitsCheckResult limitsResult;
  final bool compact;

  const UsageLimitsWidget({
    super.key,
    required this.limitsResult,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (limitsResult.limits == null) return const SizedBox.shrink();

    final limits = limitsResult.limits!;

    return Card(
      margin: const EdgeInsets.all(12),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: EdgeInsets.all(compact ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // العنوان
            if (!compact) ...[
              Row(children: [
                Icon(Icons.speed, color: ThemeHelper.primaryColor, size: 20),
                const SizedBox(width: 8),
                Text('lbl_حدود_الاستخدام'.tr(),
                    style:
                        const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const Spacer(),
                if (!limitsResult.allGood)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('warning_label'.tr(),
                        style: const TextStyle(
                            color: Colors.orange,
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                  ),
              ]),
              const SizedBox(height: 16),
            ],

            // شرائط الاستخدام
            _buildUsageBar(
              icon: Icons.receipt_long,
              label: 'invoiceNotifications'.tr(),
              used: limits.invoicesUsed,
              max: limits.maxInvoices,
              compact: compact,
              isDark: isDark,
            ),
            SizedBox(height: compact ? 10 : 14),

            _buildUsageBar(
              icon: Icons.inventory_2,
              label: 'purchaseItems'.tr(),
              used: limits.productsUsed,
              max: limits.maxProducts,
              compact: compact,
              isDark: isDark,
            ),
            SizedBox(height: compact ? 10 : 14),

            _buildUsageBar(
              icon: Icons.people,
              label: 'users'.tr(),
              used: limits.usersUsed,
              max: limits.maxUsers,
              compact: compact,
              isDark: isDark,
            ),

            // التحذيرات
            if (!limitsResult.allGood && limitsResult.warnings.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 8),
              ...limitsResult.warnings.map((warning) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: Colors.orange, size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            warning,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.orange[200]
                                  : Colors.orange[800],
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUsageBar({
    required IconData icon,
    required String label,
    required int used,
    required int max,
    required bool compact,
    required bool isDark,
  }) {
    final percent = max > 0 ? (used / max).clamp(0.0, 1.0) : 0.0;

    // تحديد اللون حسب النسبة
    final Color barColor;
    final String statusText;

    if (percent >= 1.0) {
      barColor = Colors.red;
      statusText = 'limit_status_full'.tr();
    } else if (percent >= 0.9) {
      barColor = Colors.deepOrange;
      statusText = 'limit_status_critical'.tr();
    } else if (percent >= 0.7) {
      barColor = Colors.orange;
      statusText = 'limit_status_high'.tr();
    } else if (percent >= 0.5) {
      barColor = Colors.amber;
      statusText = 'limit_status_medium'.tr();
    } else {
      barColor = Colors.green;
      statusText = 'limit_status_good'.tr();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // العنوان مع الأرقام
        Row(children: [
          Icon(icon, size: compact ? 14 : 16, color: barColor),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 12 : 13,
              color: isDark ? Colors.grey[300] : Colors.grey[700],
            ),
          ),
          const Spacer(),
          Text(
            '$used / $max',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: compact ? 12 : 13,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          if (!compact) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: barColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                statusText,
                style: TextStyle(
                  fontSize: 10,
                  color: barColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 6),

        // شريط التقدم
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: percent,
            backgroundColor: (isDark ? Colors.grey[800] : Colors.grey[200])!,
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
            minHeight: compact ? 6 : 8,
          ),
        ),

        // النسبة المئوية
        if (!compact) ...[
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${(percent * 100).toStringAsFixed(0)}%',
              style: TextStyle(
                fontSize: 10,
                color: isDark ? Colors.grey[500] : Colors.grey[500],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
