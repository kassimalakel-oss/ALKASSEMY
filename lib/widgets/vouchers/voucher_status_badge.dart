// lib/widgets/vouchers/voucher_status_badge.dart
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class VoucherStatusBadge extends StatelessWidget {
  final String status; // 'draft', 'posted', 'cancelled'

  const VoucherStatusBadge({
    super.key,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    Color color;
    IconData icon;
    String label;

    switch (status.toLowerCase()) {
      case 'posted':
        color = Colors.green;
        icon = Icons.check_circle;
        label = '_pdf_dynamic_label_0322'.tr();
        break;
      case 'cancelled':
        color = Colors.red;
        icon = Icons.cancel;
        label = '_pdf_fragment_0191'.tr();
        break;
      case 'draft':
      default:
        color = Colors.orange;
        icon = Icons.edit;
        label = '_pdf_dynamic_label_0327'.tr();
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: color.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
