// lib/models/product_model.dart
// ============================================================
// 🔧 نسخة مُصحَّحة
// المبدأ: quantity = كاش للقراءة فقط يصونه التريغر في القاعدة.
//    ❌ لن تجد quantity في toJson — كتابته من الدارت مستحيلة
//    (كان هذا الباب الخلفي لتضاعف الأرصدة).
// تواريخ الإنتاج/الصلاحية: مهملة على مستوى الصنف — المصدر
//    الرسمي الآن product_batches (الدفعة). تبقى للقراءة
//    (توافق) حتى التنظيف النهائي لقاعدة البيانات.
// ============================================================
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class ProductModel {
  final String? id;
  final String code;
  final String? barcode;
  final String name;
  final String? nameAr;
  final String unit;
  final double purchasePrice;
  /// Currency of purchasePrice; product master cost is stored in company base currency.
  final String? purchasePriceCurrencyCode;
  final double sellingPrice;

  /// ⚠️ [للقراءة فقط — كاش] الرصيد الحالي الإجمالي للصنف.
  /// يصونه التريغر من حركات المخزون فقط — لا يُكتب أبداً من التطبيق.
  /// (deprecated كمصدر للحقيقة: الرصيد الرسمي = stock_movements)
  final double quantity;

  final double minQuantity;
  final double maxQuantity;
  final String? category;
  final String? categoryId;
  final String? brand;
  final String companyId;
  final bool isActive;
  /// Local Outbox state; these flags are never persisted to the products table.
  final bool isOfflinePendingSync;
  final bool hasOfflineSyncConflict;
  final DateTime createdAt;
  final DateTime updatedAt;

  // ✅ الحقول الجديدة لدعم الفروع والمخازن
  final String? branchId;
  final String? warehouseId;
  final String? branchSpecificPrice;
  final double? branchStock;

  /// ⚠️ [deprecated] تواريخ الدفعة — انتقلت إلى product_batches.
  /// تبقى للقراءة (توافق مع البيانات القديمة) حتى التنظيف النهائي.
  final DateTime? productionDate;
  final DateTime? expiryDate;

  ProductModel({
    this.id,
    required this.code,
    this.barcode,
    required this.name,
    this.nameAr,
    this.unit = 'piece',
    this.purchasePrice = 0,
    this.purchasePriceCurrencyCode,
    this.sellingPrice = 0,
    this.quantity = 0,
    this.minQuantity = 0,
    this.maxQuantity = 0,
    this.category,
    this.categoryId,
    this.brand,
    required this.companyId,
    this.isActive = true,
    this.isOfflinePendingSync = false,
    this.hasOfflineSyncConflict = false,
    required this.createdAt,
    required this.updatedAt,
    // ✅ الحقول الجديدة
    this.branchId,
    this.warehouseId,
    this.branchSpecificPrice,
    this.branchStock,
    this.productionDate,
    this.expiryDate,
  });

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id'],
      code: json['code'] ?? '',
      barcode: json['barcode'],
      name: json['name'] ?? '',
      nameAr: json['name_ar'],
      unit: json['unit'] ?? 'piece',
      purchasePrice: ((json['purchase_price'] ?? 0) as num).toDouble(),
      purchasePriceCurrencyCode: json['purchase_price_currency_code'] as String?,
      sellingPrice: ((json['selling_price'] ?? 0) as num).toDouble(),
      quantity: ((json['quantity'] ?? 0) as num).toDouble(),
      minQuantity: ((json['min_quantity'] ?? 0) as num).toDouble(),
      maxQuantity: ((json['max_quantity'] ?? 0) as num).toDouble(),
      category: json['category'],
      categoryId: json['category_id']?.toString(),
      brand: json['brand'],
      companyId: json['company_id'] ?? '',
      isActive: json['is_active'] ?? true,
      isOfflinePendingSync: json['_offline_pending_sync'] == true,
      hasOfflineSyncConflict: json['_offline_sync_conflict'] == true,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      // ✅ الحقول الجديدة
      branchId: json['branch_id'],
      warehouseId: json['warehouse_id'],
      // 🔧 إصلاح انهيار محتمل: العمود قد يعيد String أو num
      //    حسب نوعه في القاعدة — التحويل الموحد يحل الاثنين
      branchSpecificPrice: json['branch_specific_price']?.toString(),
      branchStock: (json['branch_stock'] as num?)?.toDouble(),
      // ✅ قراءة التواريخ (توافق قديم — المصدر الرسمي: الدفعات)
      productionDate: json['production_date'] != null
          ? DateTime.tryParse(json['production_date'].toString())
          : null,
      expiryDate: json['expiry_date'] != null
          ? DateTime.tryParse(json['expiry_date'].toString())
          : null,
    );
  }

  /// 🔧 الإصلاح الجوهري: quantity غير موجودة هنا نهائياً.
  /// أي insert/update عبر هذا الموديل لا يستطيع لمس الكمية —
  /// التريغر وحده يصونها. (كان السبب المتبقي لباب التضاعف الخلفي)
  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'barcode': barcode,
      'name': name,
      'name_ar': nameAr,
      'unit': unit,
      'purchase_price': purchasePrice,
      'purchase_price_currency_code': purchasePriceCurrencyCode,
      'selling_price': sellingPrice,
      // ❌ (محذوف) 'quantity' — كاش للقراءة فقط
      'min_quantity': minQuantity,
      'max_quantity': maxQuantity,
      'category': category,
      'category_id': categoryId,
      'brand': brand,
      'company_id': companyId,
      'is_active': isActive,
      'updated_at': DateTime.now().toIso8601String(),
      // ✅ الحقول الجديدة
      'branch_id': branchId,
      'warehouse_id': warehouseId,
      'branch_specific_price': branchSpecificPrice,
      // 🔧 تواريخ بصيغة date فقط (بدل timestamp كامل)
      //    ⚠️ [deprecated] — للدفعات الجديدة استخدم product_batches
      'production_date': productionDate
          ?.toIso8601String()
          .split('T')
          .first,
      'expiry_date': expiryDate?.toIso8601String().split('T').first,
    };
  }

  ProductModel copyWith({
    String? id,
    String? code,
    String? barcode,
    String? name,
    String? nameAr,
    String? unit,
    double? purchasePrice,
    String? purchasePriceCurrencyCode,
    double? sellingPrice,
    double? quantity,
    double? minQuantity,
    double? maxQuantity,
    String? category,
    String? categoryId,
    String? brand,
    String? companyId,
    bool? isActive,
    bool? isOfflinePendingSync,
    bool? hasOfflineSyncConflict,
    DateTime? createdAt,
    DateTime? updatedAt,
    // ✅ الحقول الجديدة
    String? branchId,
    String? warehouseId,
    String? branchSpecificPrice,
    double? branchStock,
    DateTime? productionDate,
    DateTime? expiryDate,
  }) {
    return ProductModel(
      id: id ?? this.id,
      code: code ?? this.code,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      nameAr: nameAr ?? this.nameAr,
      unit: unit ?? this.unit,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      purchasePriceCurrencyCode: purchasePriceCurrencyCode ?? this.purchasePriceCurrencyCode,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      // ⚠️ quantity موجودة في copyWith للعرض المحلي فقط (حالات
      // تحديث الواجهة بعد حركة مخزون) — لا تصل للقاعدة عبر toJson
      quantity: quantity ?? this.quantity,
      minQuantity: minQuantity ?? this.minQuantity,
      maxQuantity: maxQuantity ?? this.maxQuantity,
      category: category ?? this.category,
      categoryId: categoryId ?? this.categoryId,
      brand: brand ?? this.brand,
      companyId: companyId ?? this.companyId,
      isActive: isActive ?? this.isActive,
      isOfflinePendingSync: isOfflinePendingSync ?? this.isOfflinePendingSync,
      hasOfflineSyncConflict: hasOfflineSyncConflict ?? this.hasOfflineSyncConflict,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      branchId: branchId ?? this.branchId,
      warehouseId: warehouseId ?? this.warehouseId,
      branchSpecificPrice: branchSpecificPrice ?? this.branchSpecificPrice,
      branchStock: branchStock ?? this.branchStock,
      productionDate: productionDate ?? this.productionDate,
      expiryDate: expiryDate ?? this.expiryDate,
    );
  }

  // ============================================================
  // ✅ الحقول المضافة للتوافق مع نظام POS والمحاسبة
  // ============================================================

  double get costPerUnit => purchasePrice;
  double get costPrice => purchasePrice;

  // ============================================================
  // ✅ الدوال المساعدة لدعم الفروع
  // ============================================================

  double getEffectivePrice({String? branchId}) {
    if (branchSpecificPrice != null && branchId == this.branchId) {
      return double.tryParse(branchSpecificPrice!) ?? sellingPrice;
    }
    return sellingPrice;
  }

  /// 🔧 quantity الآن كاش يصونه التريغر → هذا الـ fallback سليم
  ///    أخيراً (سابقاً كان يرجع رقماً مضاعفاً)
  double getCurrentBranchStock() {
    return branchStock ?? quantity;
  }

  bool isAvailableInBranch(
      {required String branchId, double requiredQuantity = 1}) {
    if (this.branchId != null && this.branchId != branchId) return false;
    final stock = getCurrentBranchStock();
    return stock >= requiredQuantity;
  }

  bool get isGlobalProduct => branchId == null;
  bool get isBranchSpecific => branchId != null;

  // ============================================================
  // ✅ دوال الحصول على اسم المنتج حسب اللغة
  // ============================================================

  String getDisplayName({bool isArabic = true}) {
    if (isArabic && nameAr != null && nameAr!.isNotEmpty) {
      return nameAr!;
    }
    return name;
  }

  String get arabicName => nameAr ?? name;
  String get englishName => name;

  // ============================================================
  // الدوال المساعدة الحالية
  // ============================================================

  bool get isLowStock => quantity <= minQuantity && minQuantity > 0;
  bool get isOutOfStock => quantity <= 0;
  double get profitPerUnit => sellingPrice - purchasePrice;
  double get profitMargin =>
      purchasePrice > 0 ? (profitPerUnit / purchasePrice) * 100 : 0;
  double get inventoryValue => quantity * purchasePrice;
  double get expectedSalesValue => quantity * sellingPrice;

  String get displayName =>
      nameAr != null && nameAr!.isNotEmpty ? '$name ($nameAr)' : name;

  String get formattedSellingPrice =>
      '${sellingPrice.toStringAsFixed(2)} ${purchasePriceCurrencyCode ?? 'YER'}';
  String get formattedPurchasePrice =>
      '${purchasePrice.toStringAsFixed(2)} ${purchasePriceCurrencyCode ?? 'YER'}';

  String get stockStatus {
    if (isOutOfStock) return '_pdf_fragment_0198'.tr();
    if (isLowStock) return '_pdf_fragment_0193'.tr();
    return '_pdf_dynamic_label_0313'.tr();
  }

  Color get stockStatusColor {
    if (isOutOfStock) return Colors.red;
    if (isLowStock) return Colors.orange;
    return Colors.green;
  }
}