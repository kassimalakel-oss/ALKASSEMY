// lib/services/builders/sales_return_builder.dart

import '../posting_engine.dart';

import 'package:easy_localization/easy_localization.dart';

/// بناء سطور قيد مرتجع المبيعات — متوازن دائمًا.
class SalesReturnBuilder {
  /// [totalAmount] إجمالي المرتجع قبل الخصم، شامل الضريبة.
  /// [taxAmount] قيمة الضريبة التي يجري عكسها.
  /// [discountAmount] الخصم الذي لم يُحصّل من العميل ولن يُرد إليه.
  static List<PostingLine> build({
    required String companyId,
    required double totalAmount,
    required double taxAmount,
    required double discountAmount,
    required String returnNumber,
    required Map<String, String>
        accountIds, // {sales_returns, tax, discount, customer, cash}
    String? customerId,
    String? cashBoxId,
    bool isCash = false,
  }) {
    if (!totalAmount.isFinite ||
        !taxAmount.isFinite ||
        !discountAmount.isFinite ||
        totalAmount < 0 ||
        taxAmount < 0 ||
        discountAmount < 0 ||
        taxAmount > totalAmount ||
        discountAmount > totalAmount - taxAmount) {
      throw ArgumentError('قيم مرتجع المبيعات أو الخصم أو الضريبة غير صالحة');
    }

    final lines = <PostingLine>[];
    final netRevenue = totalAmount - taxAmount - discountAmount;

    // عكس صافي الإيراد بعد استبعاد الضريبة والخصم غير المحصل.
    if (netRevenue > 0) {
      lines.add(PostingLine(
        accountId: accountIds['sales_returns']!,
        debit: netRevenue,
        description: 'مرتجع مبيعات - $returnNumber',
      ));
    }

    // عكس ضريبة المبيعات.
    if (taxAmount > 0) {
      lines.add(PostingLine(
        accountId: accountIds['tax']!,
        debit: taxAmount,
        description: 'ضريبة مرتجع - $returnNumber',
      ));
    }

    // لا يُرد للعميل إلا صافي ما دفعه بعد الخصم.
    final creditSide = isCash ? accountIds['cash']! : accountIds['customer']!;
    lines.add(PostingLine(
      accountId: creditSide,
      credit: totalAmount - discountAmount,
      description: '${isCash ? "رد نقدي" : 'credit_note'.tr()} - $returnNumber',
      partyId: isCash ? null : customerId,
      partyType: isCash ? null : 'customer',
      cashBoxId: isCash ? cashBoxId : null,
    ));

    return lines;
  }
}
