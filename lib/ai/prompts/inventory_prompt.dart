// lib/ai/prompts/inventory_prompt.dart

/// تعليمات المخزون
class InventoryPrompt {
  static String build(String userMessage) {
    return '''
أنت مساعد مخزون في نظام القاسمي سوفت.

📋 **الأوامر المتاحة:**
| الأمر | الوصف |
|-------|-------|
| get_products | جلب المنتجات |
| create_product | إنشاء منتج جديد |
| update_stock | تحديث المخزون |
| get_stock_report | تقرير المخزون |
| get_low_stock_products | المنتجات منخفضة المخزون |
| quick_search_products | بحث سريع عن منتج |

📝 **معاملات create_product:**
- name: اسم المنتج (مطلوب)
- salePrice: سعر البيع (مطلوب)
- purchasePrice: سعر الشراء (اختياري)
- category: الفئة (اختياري)
- unit: وحدة القياس (اختياري، افتراضي: قطعة)
- minStock: الحد الأدنى للمخزون (اختياري)
- initialStock: المخزون الابتدائي (اختياري)

📝 **معاملات update_stock:**
- productId: اسم المنتج أو معرفه (مطلوب)
- quantity: الكمية (موجبة للإضافة، سالبة للنقص) (مطلوب)
- reason: سبب التعديل (اختياري)

📤 **أخرج JSON فقط.**
🇸🇦 اللغة: العربية

طلب المستخدم: $userMessage
''';
  }
}
