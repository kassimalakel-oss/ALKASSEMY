// lib/widgets/vouchers/voucher_amount_card.dart
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class VoucherAmountCard extends StatelessWidget {
  final double amount;
  final String type; // 'receipt' or 'payment'
  final String? currencySymbol;

  const VoucherAmountCard({
    super.key,
    required this.amount,
    required this.type,
    this.currencySymbol,
  });

  @override
  Widget build(BuildContext context) {
    final isReceipt = type == 'receipt';
    final color = isReceipt ? Colors.green : Colors.red;
    final icon = isReceipt ? Icons.arrow_downward : Icons.arrow_upward;
    final label = isReceipt ? 'سند قبض' : '_pdf_dynamic_label_0250'.tr();
    final symbol = currencySymbol ?? '_pdf_fragment_0130'.tr();

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color.withValues(alpha: 0.05),
              color.withValues(alpha: 0.15),
            ],
          ),
        ),
        child: Column(
          children: [
            // أيقونة ونوع السند
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    color: color,
                    size: 32,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // المبلغ
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  symbol,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    color: color.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  amount.toStringAsFixed(2),
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // المبلغ بالأرقام العربية
            Text(
              _convertToArabicNumbers(amount.toStringAsFixed(2)),
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // دالة مساعدة لتحويل الأرقام إلى العربية
  String _convertToArabicNumbers(String input) {
    const english = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '.'];
    const arabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩', '٫'];

    String result = input;
    for (int i = 0; i < english.length; i++) {
      result = result.replaceAll(english[i], arabic[i]);
    }
    return result;
  }
}
