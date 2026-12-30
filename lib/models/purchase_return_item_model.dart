// lib/models/purchase_return_item_model.dart
import 'product_uom_model.dart';
import 'product_model.dart';

class PurchaseReturnItemModel {
  final String? id;
  final String returnId;
  final String? productId;
  /// Exact source document line for cumulative-return and historical-cost validation.
  final String? sourceItemId;
  final String? productName;
  final double quantity;
  final double unitPrice;
  final double discountAmount;
  final double taxAmount;
  final double total;
  final String? reason;
  final DateTime createdAt;
  /// Transaction-time unit selection snapshot; quantity/unitPrice stay in base UoM.
  final String? selectedUnitId;
  final String? selectedUnitName;
  final double? selectedQuantity;
  final double? unitFactorToBase;

  // بيانات إضافية
  final ProductModel? product;

  PurchaseReturnItemModel({
    this.id,
    required this.returnId,
    this.productId,
    this.sourceItemId,
    this.productName,
    this.quantity = 1,
    this.unitPrice = 0,
    this.discountAmount = 0,
    this.taxAmount = 0,
    this.total = 0,
    this.reason,
    required this.createdAt,
    this.product,
    this.selectedUnitId,
    this.selectedUnitName,
    this.selectedQuantity,
    this.unitFactorToBase,
  });

  factory PurchaseReturnItemModel.fromJson(Map<String, dynamic> json) {
    return PurchaseReturnItemModel(
      id: json['id'],
      returnId: json['return_id'] ?? '',
      productId: json['product_id'],
      sourceItemId: json['source_item_id'] as String?,
      productName: json['product_name'],
      quantity: (json['quantity'] ?? 1).toDouble(),
      unitPrice: (json['unit_price'] ?? 0).toDouble(),
      discountAmount: (json['discount_amount'] ?? 0).toDouble(),
      taxAmount: (json['tax_amount'] ?? 0).toDouble(),
      total: (json['total'] ?? 0).toDouble(),
      reason: json['reason'],
      selectedUnitId: json['selected_unit_id']?.toString(),
      selectedUnitName: json['selected_unit_name']?.toString(),
      selectedQuantity: (json['selected_quantity'] as num?)?.toDouble(),
      unitFactorToBase: (json['unit_factor_to_base'] as num?)?.toDouble(),
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      product: json['product'] != null
          ? ProductModel.fromJson(json['product'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'return_id': returnId,
      'product_id': productId,
      if (sourceItemId != null) 'source_item_id': sourceItemId,
      'product_name': productName,
      'quantity': quantity,
      'unit_price': unitPrice,
      'discount_amount': discountAmount,
      'tax_amount': taxAmount,
      'total': total,
      'reason': reason,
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

  double get subtotal => quantity * unitPrice;
}
