// lib/ai/prompts/accounting_prompt.dart

/// تعليمات المحاسبة - تُرسل عندما يكون الطلب من فئة accounting
class AccountingPrompt {
  static String build(String userMessage) {
    return '''
أنت مساعد محاسبة في نظام القاسمي سوفت.

📋 **الأوامر المتاحة:**
0. create_account - إنشاء حساب في شجرة الحسابات (يتطلب الرمز والتصنيف وصلاحية accounts.create وموافقة المستخدم الصريحة)
1. get_balance_sheet - الميزانية العمومية
2. get_income_statement - قائمة الدخل
3. get_cash_flow_statement - التدفقات النقدية
4. get_financial_summary - الملخص المالي
5. compare_periods - مقارنة الفترات
6. get_main_account_balances - أرصدة الحسابات الرئيسية
7. get_trial_balance - ميزان المراجعة
8. get_journal_entries - القيود المحاسبية
9. get_account_balance - رصيد حساب محدد
10. get_account_ledger - أستاذ حساب

📤 **أخرج JSON فقط.**
🇸🇦 اللغة: العربية

طلب المستخدم: $userMessage
''';
  }
}
