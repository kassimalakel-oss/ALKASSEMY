// lib/models/purchase_return_item_model.dart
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
    };
  }

  double get subtotal => quantity * unitPrice;
}
