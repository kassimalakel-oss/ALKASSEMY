import 'package:easy_localization/easy_localization.dart';
// lib/utils/app_strings.dart
class AppStrings {
  // ============================================================
  // عام
  // ============================================================
  static const String appName = 'ALQASEMYSOFT';
  static const String loading = 'جاري التحميل...';
  static const String error = 'حدث خطأ';
  static const String success = 'تم بنجاح';
  static const String save = 'حفظ';
  static const String cancel = 'إلغاء';
  static const String delete = 'حذف';
  static const String edit = 'تعديل';
  static const String add = 'إضافة';
  static const String search = 'بحث';
  static const String filter = 'فلترة';
  static const String refresh = 'تحديث';
  static const String noData = 'لا توجد بيانات';
  static const String yes = 'نعم';
  static const String no = 'لا';
  static const String back = 'رجوع';
  static const String next = 'التالي';
  static const String confirm = 'تأكيد';
  static const String close = 'إغلاق';
  static const String clear = 'مسح'; // ✅ أضف هذا السطر

  // ============================================================
  // دليل الحسابات
  // ============================================================
  static const String accounts = 'الحسابات';
  static const String chartOfAccounts = 'دليل الحسابات';
  static const String addAccount = 'إضافة حساب';
  static const String editAccount = 'تعديل حساب';
  static const String accountDetails = 'تفاصيل الحساب';
  static const String deleteAccount = 'حذف الحساب';
  static const String accountCode = 'رقم الحساب';
  static const String accountName = 'اسم الحساب';
  static const String accountNameAr = 'اسم الحساب (عربي)';
  static const String accountType = 'نوع الحساب';
  static const String parentAccount = 'الحساب الأب';
  static const String openingBalance = 'الرصيد الافتتاحي';
  static const String currentBalance = 'الرصيد الحالي';
  static const String balance = 'الرصيد';
  static const String debit = 'مدين';
  static const String credit = 'دائن';
  static const String accountCreated = 'تم إنشاء الحساب بنجاح';
  static const String accountUpdated = 'تم تحديث الحساب بنجاح';
  static const String accountDeleted = 'تم حذف الحساب بنجاح';
  static const String confirmDelete = 'هل أنت متأكد من حذف هذا الحساب؟';
  static final String cannotDelete =
      'tr_local_9bce5b'.tr();
  static const String duplicateCode = 'رقم الحساب موجود مسبقاً';

  // أنواع الحسابات
  static const String asset = 'أصل';
  static const String liability = 'التزام';
  static const String equity = 'حقوق ملكية';
  static const String revenue = 'إيراد';
  static const String expense = 'مصروف';

  // قائمة الأنواع
  static const List<String> accountTypesList = [
    'asset',
    'liability',
    'equity',
    'revenue',
    'expense'
  ];

  static String getAccountTypeName(String type) {
    switch (type) {
      case 'asset':
        return asset;
      case 'liability':
        return liability;
      case 'equity':
        return equity;
      case 'revenue':
        return revenue;
      case 'expense':
        return expense;
      default:
        return type;
    }
  }

  // ============================================================
  // رسائل الخطأ
  // ============================================================
  static const String errorRequired = 'هذا الحقل مطلوب';
  static const String errorMinLength = 'يجب أن يكون على الأقل 3 أحرف';
  static const String errorMaxLength = 'يتجاوز الحد المسموح';
  static const String errorInvalidEmail = 'بريد إلكتروني غير صحيح';
  static const String errorInvalidPhone = 'رقم هاتف غير صحيح';
  static const String errorInvalidNumber = 'رقم غير صحيح';
  static const String errorNegativeNumber = 'لا يمكن أن يكون رقماً سالباً';

  // ============================================================
  // إجراءات سريعة
  // ============================================================
  static const String quickActions = 'إجراءات سريعة';
  static const String newJournalEntry = 'قيد يومي جديد';
  static const String newInvoice = 'فاتورة جديدة';
  static const String newProduct = 'منتج جديد';
  static const String newCustomer = 'عميل جديد';

  // ============================================================
  // إحصائيات
  // ============================================================
  static const String totalRevenue = 'إجمالي الإيرادات';
  static const String totalExpenses = 'إجمالي المصروفات';
  static const String netProfit = 'صافي الربح';
  static const String totalInvoices = 'عدد الفواتير';
}
