// lib/widgets/vouchers/voucher_payment_method_chip.dart
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class VoucherPaymentMethodChip extends StatelessWidget {
  final String? method; // 'cash', 'credit', 'bank', 'check'

  const VoucherPaymentMethodChip({
    super.key,
    required this.method,
  });

  @override
  Widget build(BuildContext context) {
    IconData icon;
    String label;
    Color color;

    switch (method) {
      case 'cash':
        icon = Icons.money;
        label = '_pdf_dynamic_label_0365'.tr();
        color = Colors.green;
        break;
      case 'bank':
        icon = Icons.account_balance;
        label = '_pdf_dynamic_label_0172'.tr();
        color = Colors.blue;
        break;
      case 'check':
        icon = Icons.receipt;
        label = '_pdf_dynamic_label_0254'.tr();
        color = Colors.purple;
        break;
      case 'credit':
        icon = Icons.calendar_month;
        label = '_pdf_dynamic_label_0011'.tr();
        color = Colors.orange;
        break;
      default:
        icon = Icons.help_outline;
        label = method ?? 'not_specified'.tr();
        color = Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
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
