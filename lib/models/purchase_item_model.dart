// lib/models/purchase_item_model.dart
import 'product_uom_model.dart';
import 'product_model.dart';

import 'package:easy_localization/easy_localization.dart';
class PurchaseItemModel {
  final String? id;
  final String purchaseId;
  final String? productId;
  final String? productName;
  final double quantity;
  final double unitPrice;
  final double discountPercent;
  final double discountAmount;
  final double taxRate;
  final double taxAmount;
  final double total;
  final DateTime createdAt;

  // ✅ تاريخ انتهاء الصلاحية (قابل للـ null)
  final DateTime? expiryDate;
  /// Transaction-time unit selection snapshot; quantity/unitPrice stay in base UoM.
  final String? selectedUnitId;
  final String? selectedUnitName;
  final double? selectedQuantity;
  final double? unitFactorToBase;

  // بيانات إضافية
  final ProductModel? product;

  PurchaseItemModel({
    this.id,
    required this.purchaseId,
    this.productId,
    this.productName,
    this.quantity = 1,
    this.unitPrice = 0,
    this.discountPercent = 0,
    this.discountAmount = 0,
    this.taxRate = 0,
    this.taxAmount = 0,
    this.total = 0,
    this.expiryDate,
    this.selectedUnitId,
    this.selectedUnitName,
    this.selectedQuantity,
    this.unitFactorToBase,
    required this.createdAt,
    this.product,
  });

  // ============================================================
  // 🏗️ fromJson
  // ============================================================
  factory PurchaseItemModel.fromJson(Map<String, dynamic> json) {
    return PurchaseItemModel(
      id: json['id'],
      purchaseId: json['purchase_id'] ?? '',
      productId: json['product_id'],
      productName: json['product_name'],
      quantity: (json['quantity'] ?? 1).toDouble(),
      unitPrice: (json['unit_price'] ?? 0).toDouble(),
      discountPercent: (json['discount_percent'] ?? 0).toDouble(),
      discountAmount: (json['discount_amount'] ?? 0).toDouble(),
      taxRate: (json['tax_rate'] ?? 0).toDouble(),
      taxAmount: (json['tax_amount'] ?? 0).toDouble(),
      total: (json['total'] ?? 0).toDouble(),
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      // ✅ قراءة تاريخ الانتهاء
      expiryDate: json['expiry_date'] != null
          ? DateTime.tryParse(json['expiry_date'].toString())
          : null,
      selectedUnitId: json['selected_unit_id']?.toString(),
      selectedUnitName: json['selected_unit_name']?.toString(),
      selectedQuantity: (json['selected_quantity'] as num?)?.toDouble(),
      unitFactorToBase: (json['unit_factor_to_base'] as num?)?.toDouble(),
      product: json['product'] != null
          ? ProductModel.fromJson(json['product'])
          : null,
    );
  }

  // ============================================================
  // 📦 toJson
  // ============================================================
  Map<String, dynamic> toJson() {
    return {
      'purchase_id': purchaseId,
      'product_id': productId,
      'product_name': productName,
      'quantity': quantity,
      'unit_price': unitPrice,
      'discount_percent': discountPercent,
      'discount_amount': discountAmount,
      'tax_rate': taxRate,
      'tax_amount': taxAmount,
      'total': total,
      // ✅ حفظ تاريخ الانتهاء بصيغة YYYY-MM-DD فقط (أنسب لعمود DATE في DB)
      if (expiryDate != null)
        'expiry_date':
            '${expiryDate!.year}-${expiryDate!.month.toString().padLeft(2, '0')}-${expiryDate!.day.toString().padLeft(2, '0')}',
      if (selectedUnitId != null) 'selected_unit_id': selectedUnitId,
      if (selectedUnitName != null) 'selected_unit_name': selectedUnitName,
      if (selectedQuantity != null) 'selected_quantity': selectedQuantity,
      if (unitFactorToBase != null) 'unit_factor_to_base': unitFactorToBase,
    };
  }

  /// User-facing quantity and price in the selected UoM.
  double get displayQuantity => selectedQuantity ?? quantity;
  double get displayUnitPrice => unitPrice * (unitFactorToBase ?? 1);
  String get displayQuantityLabel {
    final unitName = selectedUnitName ?? product?.unit;
    final formatted = formatProductUomQuantity(displayQuantity);
    return unitName == null || unitName.trim().isEmpty
        ? formatted
        : '$formatted $unitName';
  }

  // ============================================================
  // 💰 خصائص محسوبة
  // ============================================================
  double get subtotal => quantity * unitPrice;
  double get afterDiscount => subtotal - discountAmount;
  double get afterTax => afterDiscount + taxAmount;

  // ============================================================
  // 📅 خصائص الصلاحية (جديدة)
  // ============================================================

  /// هل للمنتج تاريخ انتهاء؟
  bool get hasExpiry => expiryDate != null;

  /// هل المنتج منتهي الصلاحية؟
  bool get isExpired {
    if (expiryDate == null) return false;
    return expiryDate!.isBefore(DateTime.now());
  }

  /// هل المنتج قريب من الانتهاء (أقل من 30 يوم)؟
  bool get isExpiringSoon {
    if (expiryDate == null) return false;
    final days = expiryDate!.difference(DateTime.now()).inDays;
    return days >= 0 && days < 30;
  }

  /// هل المنتج صالح؟
  bool get isValid {
    if (expiryDate == null) return true; // بدون تاريخ = صالح
    return expiryDate!.isAfter(DateTime.now());
  }

  /// عدد الأيام المتبقية (سالب إذا انتهى)
  int get daysRemaining {
    if (expiryDate == null) return 0;
    return expiryDate!.difference(DateTime.now()).inDays;
  }

  /// تاريخ الانتهاء مُنسّق للعرض (YYYY-MM-DD)
  String get formattedExpiryDate {
    if (expiryDate == null) return '—';
    return '${expiryDate!.year}-${expiryDate!.month.toString().padLeft(2, '0')}-${expiryDate!.day.toString().padLeft(2, '0')}';
  }

  /// وصف حالة الصلاحية بالعربية
  String get expiryStatusAr {
    if (expiryDate == null) return 'no_expiry'.tr();
    if (isExpired) return 'منتهي الصلاحية (منذ ${daysRemaining.abs()} يوم)';
    if (isExpiringSoon) return 'قريب الانتهاء (متبقي $daysRemaining يوم)';
    return 'valid'.tr();
  }

  // ============================================================
  // 📝 copyWith
  // ============================================================
  PurchaseItemModel copyWith({
    String? id,
    String? purchaseId,
    String? productId,
    String? productName,
    double? quantity,
    double? unitPrice,
    double? discountPercent,
    double? discountAmount,
    double? taxRate,
    double? taxAmount,
    double? total,
    DateTime? createdAt,
    DateTime? expiryDate,
    ProductModel? product,
    bool clearExpiryDate = false,
    String? selectedUnitId,
    String? selectedUnitName,
    double? selectedQuantity,
    double? unitFactorToBase,
  }) {
    return PurchaseItemModel(
      id: id ?? this.id,
      purchaseId: purchaseId ?? this.purchaseId,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      discountPercent: discountPercent ?? this.discountPercent,
      discountAmount: discountAmount ?? this.discountAmount,
      taxRate: taxRate ?? this.taxRate,
      taxAmount: taxAmount ?? this.taxAmount,
      total: total ?? this.total,
      createdAt: createdAt ?? this.createdAt,
      expiryDate: clearExpiryDate ? null : (expiryDate ?? this.expiryDate),
      product: product ?? this.product,
      selectedUnitId: selectedUnitId ?? this.selectedUnitId,
      selectedUnitName: selectedUnitName ?? this.selectedUnitName,
      selectedQuantity: selectedQuantity ?? this.selectedQuantity,
      unitFactorToBase: unitFactorToBase ?? this.unitFactorToBase,
    );
  }

  // ============================================================
  // 📊 toString (للتشخيص)
  // ============================================================
  @override
  String toString() {
    return 'PurchaseItemModel('
        'productId: $productId, '
        'name: $productName, '
        'qty: $quantity, '
        'price: $unitPrice, '
        'expiry: ${expiryDate?.toIso8601String() ?? 'null'}'
        ')';
  }

  // ============================================================
  // ✅ == و hashCode (للمقارنة)
  // ============================================================
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PurchaseItemModel &&
        other.id == id &&
        other.purchaseId == purchaseId &&
        other.productId == productId &&
        other.quantity == quantity &&
        other.unitPrice == unitPrice &&
        other.expiryDate == expiryDate;
  }

  @override
  int get hashCode {
    return Object.hash(
        id, purchaseId, productId, quantity, unitPrice, expiryDate);
  }
}
