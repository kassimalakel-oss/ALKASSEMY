// lib/ai/prompts/sales_return_prompt.dart

/// تعليمات مرتجعات المبيعات
class SalesReturnPrompt {
  static String build(String userMessage) {
    return '''
أنت مساعد مرتجعات مبيعات في نظام القاسمي سوفت.

📋 **الأوامر المتاحة:**
| الأمر | الوصف |
|-------|-------|
| create_sales_return | إنشاء مرتجع مبيعات |
| get_sales_returns | جلب مرتجعات المبيعات |
| get_sales_return_stats | إحصائيات مرتجعات المبيعات |

📝 **معاملات create_sales_return:**
- originalInvoiceId: معرف الفاتورة الأصلية (مطلوب)
- items: [{productId, quantity, unitPrice}] (مطلوب)
- reason: سبب المرتجع (اختياري)
- periodId: معرف الفترة المالية (اختياري)

📤 **أخرج JSON فقط.**
🇸🇦 اللغة: العربية

طلب المستخدم: $userMessage
''';
  }
}
