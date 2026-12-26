// lib/models/product_inventory_model.dart
// ============================================================
// 🔧 نسخة مُصحَّحة:
// 1. معالجة دفاعية للعلاقات (products/warehouses/branches):
//    PostgREST قد يعيدها Map أو List — القديمة كانت تنهار مع List
// 2. تحويل دفاعي للأرقام (num/String/Map)
// 3. توافق مع المصدرين: branch_inventory (القديم) و
//    item_warehouse_stock (الجديد — last_updated→updated_at،
//    min/max من علاقة الصنف)
// ============================================================
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class ProductInventoryModel {
  final String? id;
  final String productId;
  final String branchId;
  final String? warehouseId;
  final double quantity;
  final double minQuantity;
  final double maxQuantity;
  final DateTime lastUpdated;
  final String? updatedBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  // بيانات إضافية من العلاقات (لا تحفظ في الجدول)
  final String? productName;
  final String? productNameAr;
  final String? productCode;
  final String? productBarcode;
  final String? productUnit;
  final double? productPurchasePrice;
  final double? productSellingPrice;
  final String? warehouseName;
  final String? branchName;

  ProductInventoryModel({
    this.id,
    required this.productId,
    required this.branchId,
    this.warehouseId,
    this.quantity = 0,
    this.minQuantity = 0,
    this.maxQuantity = 0,
    required this.lastUpdated,
    this.updatedBy,
    required this.createdAt,
    required this.updatedAt,
    // بيانات العلاقات
    this.productName,
    this.productNameAr,
    this.productCode,
    this.productBarcode,
    this.productUnit,
    this.productPurchasePrice,
    this.productSellingPrice,
    this.warehouseName,
    this.branchName,
  });

  // ============================================================
  // 🛡️ أدوات تحويل دفاعية
  // ============================================================

  /// رقم آمن: يقبل num / String / null
  static double _asDouble(dynamic v, [double fallback = 0]) {
    if (v == null) return fallback;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  /// علاقة آمنة: يقبل Map / List (أخذ أول عنصر) / null
  /// 🔴 القديمة كانت تنهار إذا أعاد PostgREST العلاقة كمصفوفة
  static Map<String, dynamic>? _asMap(dynamic v) {
    if (v == null) return null;
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return v.cast<String, dynamic>();
    if (v is List && v.isNotEmpty) {
      final first = v.first;
      if (first is Map<String, dynamic>) return first;
      if (first is Map) return first.cast<String, dynamic>();
    }
    return null;
  }

  static DateTime _asDate(dynamic v) =>
      v != null ? (DateTime.tryParse(v.toString()) ?? DateTime.now()) : DateTime.now();

  static String? _asStr(dynamic v) => v?.toString();

  // ============================================================
  // 🏗️ fromJson
  // ============================================================
  factory ProductInventoryModel.fromJson(Map<String, dynamic> json) {
    // 🛡️ العلاقات — Map أو List بأمان
    final product = _asMap(json['products']);
    final warehouse = _asMap(json['warehouses']);
    final branch = _asMap(json['branches']);

    return ProductInventoryModel(
      id: _asStr(json['id']),
      productId: _asStr(json['product_id']) ?? '',
      // فارغ عند القراءة من item_warehouse_stock (لا يوجد فرع هناك)
      branchId: _asStr(json['branch_id']) ?? '',
      warehouseId: _asStr(json['warehouse_id']),
      quantity: _asDouble(json['quantity']),
      // 🔧 min/max: من الصف، أو من علاقة الصنف
      //    (item_warehouse_stock لا يحمل min/max — المصدر: products)
      minQuantity: _asDouble(
          json['min_quantity'] ?? product?['min_quantity']),
      maxQuantity: _asDouble(
          json['max_quantity'] ?? product?['max_quantity']),
      // 🔧 last_updated أو updated_at (حسب الجدول المصدر)
      lastUpdated: _asDate(json['last_updated'] ?? json['updated_at']),
      updatedBy: _asStr(json['updated_by']),
      createdAt: _asDate(json['created_at']),
      updatedAt: _asDate(json['updated_at']),
      // بيانات العلاقات
      productName: _asStr(json['product_name']) ?? _asStr(product?['name']),
      productNameAr:
          _asStr(json['product_name_ar']) ?? _asStr(product?['name_ar']),
      productCode: _asStr(json['product_code']) ?? _asStr(product?['code']),
      productBarcode:
          _asStr(json['product_barcode']) ?? _asStr(product?['barcode']),
      productUnit: _asStr(json['product_unit']) ?? _asStr(product?['unit']),
      productPurchasePrice: _asDouble(json['product_purchase_price'] ??
          product?['purchase_price']),
      productSellingPrice: _asDouble(
          json['product_selling_price'] ?? product?['selling_price']),
      warehouseName:
          _asStr(json['warehouse_name']) ?? _asStr(warehouse?['name']),
      branchName: _asStr(json['branch_name']) ?? _asStr(branch?['name']),
    );
  }

  // ============================================================
  // 📦 toJson
  // ============================================================
  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'product_id': productId,
      'branch_id': branchId,
      'warehouse_id': warehouseId,
      'quantity': quantity,
      'min_quantity': minQuantity,
      'max_quantity': maxQuantity,
      'last_updated': lastUpdated.toIso8601String(),
      'updated_by': updatedBy,
      'created_at': createdAt.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  // ============================================================
  // 📋 toJson للإدراج (بدون id و created_at)
  // ⚠️ للقراءة أساساً — الكتابة المباشرة في branch_inventory
  //    مكفولة للتريغر (انظر سجل جولة القاعدة النهائية)
  // ============================================================
  Map<String, dynamic> toInsertJson() {
    return {
      'product_id': productId,
      'branch_id': branchId,
      'warehouse_id': warehouseId,
      'quantity': quantity,
      'min_quantity': minQuantity,
      'max_quantity': maxQuantity,
      'last_updated': DateTime.now().toIso8601String(),
      'updated_by': updatedBy,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  // ============================================================
  // 🔄 copyWith
  // ============================================================
  ProductInventoryModel copyWith({
    String? id,
    String? productId,
    String? branchId,
    String? warehouseId,
    double? quantity,
    double? minQuantity,
    double? maxQuantity,
    DateTime? lastUpdated,
    String? updatedBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? productName,
    String? productNameAr,
    String? productCode,
    String? productBarcode,
    String? productUnit,
    double? productPurchasePrice,
    double? productSellingPrice,
    String? warehouseName,
    String? branchName,
  }) {
    return ProductInventoryModel(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      branchId: branchId ?? this.branchId,
      warehouseId: warehouseId ?? this.warehouseId,
      quantity: quantity ?? this.quantity,
      minQuantity: minQuantity ?? this.minQuantity,
      maxQuantity: maxQuantity ?? this.maxQuantity,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      productName: productName ?? this.productName,
      productNameAr: productNameAr ?? this.productNameAr,
      productCode: productCode ?? this.productCode,
      productBarcode: productBarcode ?? this.productBarcode,
      productUnit: productUnit ?? this.productUnit,
      productPurchasePrice: productPurchasePrice ?? this.productPurchasePrice,
      productSellingPrice: productSellingPrice ?? this.productSellingPrice,
      warehouseName: warehouseName ?? this.warehouseName,
      branchName: branchName ?? this.branchName,
    );
  }

  // ============================================================
  // 📊 خصائص محسوبة
  // ============================================================

  /// اسم العرض للمنتج
  String get displayName {
    if (productNameAr != null && productNameAr!.isNotEmpty) {
      return productNameAr!;
    }
    return productName ?? '---';
  }

  /// كود المنتج مع الاسم
  String get fullDisplayName {
    final code = productCode ?? '';
    final name = displayName;
    return code.isNotEmpty ? '$code - $name' : name;
  }

  /// قيمة المخزون بسعر التكلفة
  double get costValue => quantity * (productPurchasePrice ?? 0);

  /// قيمة المخزون بسعر البيع
  double get salesValue => quantity * (productSellingPrice ?? 0);

  /// الربح المتوقع
  double get expectedProfit => salesValue - costValue;

  /// هل المخزون منخفض؟
  bool get isLowStock => quantity <= minQuantity && minQuantity > 0;

  /// هل المخزون نفذ؟
  bool get isOutOfStock => quantity <= 0;

  /// هل المخزون متوفر؟
  bool get isAvailable => quantity > 0;

  /// هل تجاوز الحد الأقصى؟
  bool get isOverMax => maxQuantity > 0 && quantity > maxQuantity;

  /// حالة المخزون
  String get stockStatus {
    if (isOutOfStock) return '_pdf_fragment_0198'.tr();
    if (isLowStock) return '_pdf_fragment_0193'.tr();
    if (isOverMax) return 'tr_local_2b3969'.tr();
    return '_pdf_dynamic_label_0313'.tr();
  }

  /// لون حالة المخزون
  Color get stockStatusColor {
    if (isOutOfStock) return Colors.red;
    if (isLowStock) return Colors.orange;
    if (isOverMax) return Colors.purple;
    return Colors.green;
  }

  /// أيقونة حالة المخزون
  IconData get stockStatusIcon {
    if (isOutOfStock) return Icons.error_outline;
    if (isLowStock) return Icons.warning_amber;
    if (isOverMax) return Icons.arrow_upward;
    return Icons.check_circle;
  }

  /// هامش الربح
  double get profitMargin {
    if (productPurchasePrice == null || productPurchasePrice! <= 0) return 0;
    return ((productSellingPrice ?? 0) - productPurchasePrice!) /
        productPurchasePrice! *
        100;
  }

  /// كمية المخزون منسقة
  String get formattedQuantity {
    if (productUnit != null && productUnit!.isNotEmpty) {
      return '${quantity.toStringAsFixed(2)} $productUnit';
    }
    return quantity.toStringAsFixed(2);
  }

  /// سعر التكلفة منسق
  String get formattedPurchasePrice {
    return '${(productPurchasePrice ?? 0).toStringAsFixed(2)} ر.ي';
  }

  /// سعر البيع منسق
  String get formattedSellingPrice {
    return '${(productSellingPrice ?? 0).toStringAsFixed(2)} ر.ي';
  }

  /// قيمة التكلفة منسقة
  String get formattedCostValue {
    return '${costValue.toStringAsFixed(2)} ر.ي';
  }

  /// قيمة البيع منسقة
  String get formattedSalesValue {
    return '${salesValue.toStringAsFixed(2)} ر.ي';
  }

  /// الربح المتوقع منسق
  String get formattedExpectedProfit {
    return '${expectedProfit.toStringAsFixed(2)} ر.ي';
  }

  // ============================================================
  // ✅ دوال التحقق
  // ============================================================

  /// هل يمكن صرف كمية معينة؟
  bool canDeduct(double amount) => quantity >= amount;

  /// هل يمكن إضافة كمية؟
  bool canAdd(double amount) {
    if (maxQuantity <= 0) return true;
    return (quantity + amount) <= maxQuantity;
  }

  /// النسبة المئوية للمخزون من الحد الأقصى
  double get stockPercentage {
    if (maxQuantity <= 0) return 100;
    return (quantity / maxQuantity * 100).clamp(0, 100);
  }

  // ============================================================
  // 📅 تنسيق التواريخ
  // ============================================================
  String get formattedLastUpdated {
    return '${lastUpdated.year}-${lastUpdated.month.toString().padLeft(2, '0')}-${lastUpdated.day.toString().padLeft(2, '0')}';
  }

  String get formattedCreatedAt {
    return '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}';
  }
}