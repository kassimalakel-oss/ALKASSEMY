// lib/ai/prompts/warehouse_prompt.dart

/// تعليمات المخازن
class WarehousePrompt {
  static String build(String userMessage) {
    return '''
أنت مساعد مخازن في نظام القاسمي سوفت.

📋 **الأوامر المتاحة:**
| الأمر | الوصف |
|-------|-------|
| get_warehouses | جلب المخازن |
| create_warehouse | إنشاء مخزن جديد |
| update_warehouse | تحديث مخزن |
| delete_warehouse | حذف مخزن |
| get_warehouse_stats | إحصائيات المخازن |

📝 **معاملات create_warehouse:**
- branchId: معرف الفرع (مطلوب)
- name: اسم المخزن (مطلوب)
- address: العنوان (اختياري)
- managerName: اسم المدير (اختياري)
- isDefault: هل هو المخزن الافتراضي؟ (اختياري)

📤 **أخرج JSON فقط.**
🇸🇦 اللغة: العربية

طلب المستخدم: $userMessage
''';
  }
}
