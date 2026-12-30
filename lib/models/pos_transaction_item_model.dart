// lib/models/pos_transaction_item_model.dart
import 'product_uom_model.dart';
// ============================================================
// 📦 نموذج عناصر فاتورة نقطة البيع
// ============================================================
class PosTransactionItemModel {
  final String? id;
  final String? transactionId;
  final String? sourceItemId;
  final String productId;
  final String productName;
  final String? barcode;
  final double quantity;
  final double unitPrice;
  final double costPerUnit; // سعر التكلفة (ضروري لـ COGS)
  final double discountPercent;
  final double discountAmount;
  final double taxRate;
  final double taxAmount;
  final double total;
  /// Transaction-time unit selection snapshot; quantity/unitPrice stay in base UoM.
  final String? selectedUnitId;
  final String? selectedUnitName;
  final double? selectedQuantity;
  final double? unitFactorToBase;
  final DateTime? createdAt;

  PosTransactionItemModel({
    this.id,
    this.transactionId,
    this.sourceItemId,
    required this.productId,
    required this.productName,
    this.barcode,
    required this.quantity,
    required this.unitPrice,
    this.costPerUnit = 0,
    this.discountPercent = 0,
    this.discountAmount = 0,
    this.taxRate = 0,
    this.taxAmount = 0,
    required this.total,
    this.selectedUnitId,
    this.selectedUnitName,
    this.selectedQuantity,
    this.unitFactorToBase,
    this.createdAt,
  });

  /// User-facing quantity and price in the selected UoM.
  double get displayQuantity => selectedQuantity ?? quantity;
  double get displayUnitPrice => unitPrice * (unitFactorToBase ?? 1);
  String get displayQuantityLabel {
    final formatted = formatProductUomQuantity(displayQuantity);
    return selectedUnitName == null || selectedUnitName!.trim().isEmpty
        ? formatted
        : '$formatted $selectedUnitName';
  }

  /// حساب السعر الإجمالي للعنصر
  double get subtotal => quantity * unitPrice;

  /// حساب السعر بعد الخصم
  double get afterDiscount => subtotal - discountAmount;

  /// حساب الضريبة للعنصر
  double get calculatedTax => afterDiscount * (taxRate / 100);

  /// حساب التكلفة الإجمالية (لـ COGS)
  double get totalCost => quantity * costPerUnit;

  /// صافي الربح
  double get profit => (unitPrice - costPerUnit) * quantity;

  /// تحويل من JSON (يدوي)
  factory PosTransactionItemModel.fromJson(Map<String, dynamic> json) {
    return PosTransactionItemModel(
      id: json['id'] as String?,
      transactionId: json['transaction_id'] as String?,
      sourceItemId: json['source_item_id'] as String?,
      productId: json['product_id'] as String,
      productName: json['product_name'] as String,
      barcode: json['barcode'] as String?,
      quantity: (json['quantity'] ?? 1).toDouble(),
      unitPrice: (json['unit_price'] ?? 0).toDouble(),
      costPerUnit: (json['cost_per_unit'] ?? 0).toDouble(),
      discountPercent: (json['discount_percent'] ?? 0).toDouble(),
      discountAmount: (json['discount_amount'] ?? 0).toDouble(),
      taxRate: (json['tax_rate'] ?? 0).toDouble(),
      taxAmount: (json['tax_amount'] ?? 0).toDouble(),
      total: (json['total'] ?? 0).toDouble(),
      selectedUnitId: json['selected_unit_id']?.toString(),
      selectedUnitName: json['selected_unit_name']?.toString(),
      selectedQuantity: (json['selected_quantity'] as num?)?.toDouble(),
      unitFactorToBase: (json['unit_factor_to_base'] as num?)?.toDouble(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'])
          : null,
    );
  }

  /// تحويل إلى JSON (يدوي)
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'transaction_id': transactionId,
      'source_item_id': sourceItemId,
      'product_id': productId,
      'product_name': productName,
      'barcode': barcode,
      'quantity': quantity,
      'unit_price': unitPrice,
      'cost_per_unit': costPerUnit,
      'discount_percent': discountPercent,
      'discount_amount': discountAmount,
      'tax_rate': taxRate,
      'tax_amount': taxAmount,
      'total': total,
      if (selectedUnitId != null) 'selected_unit_id': selectedUnitId,
      if (selectedUnitName != null) 'selected_unit_name': selectedUnitName,
      if (selectedQuantity != null) 'selected_quantity': selectedQuantity,
      if (unitFactorToBase != null) 'unit_factor_to_base': unitFactorToBase,
      'created_at': createdAt?.toIso8601String(),
    };
  }

  /// نسخة معدلة من النموذج
  PosTransactionItemModel copyWith({
    String? id,
    String? transactionId,
    String? sourceItemId,
    String? productId,
    String? productName,
    String? barcode,
    double? quantity,
    double? unitPrice,
    double? costPerUnit,
    double? discountPercent,
    double? discountAmount,
    double? taxRate,
    double? taxAmount,
    double? total,
    DateTime? createdAt,
    String? selectedUnitId,
    String? selectedUnitName,
    double? selectedQuantity,
    double? unitFactorToBase,
  }) {
    return PosTransactionItemModel(
      id: id ?? this.id,
      transactionId: transactionId ?? this.transactionId,
      sourceItemId: sourceItemId ?? this.sourceItemId,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      barcode: barcode ?? this.barcode,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      costPerUnit: costPerUnit ?? this.costPerUnit,
      discountPercent: discountPercent ?? this.discountPercent,
      discountAmount: discountAmount ?? this.discountAmount,
      taxRate: taxRate ?? this.taxRate,
      taxAmount: taxAmount ?? this.taxAmount,
      total: total ?? this.total,
      createdAt: createdAt ?? this.createdAt,
      selectedUnitId: selectedUnitId ?? this.selectedUnitId,
      selectedUnitName: selectedUnitName ?? this.selectedUnitName,
      selectedQuantity: selectedQuantity ?? this.selectedQuantity,
      unitFactorToBase: unitFactorToBase ?? this.unitFactorToBase,
    );
  }

  @override
  String toString() {
    return 'PosTransactionItemModel(productName: $productName, quantity: $quantity, unitPrice: $unitPrice, total: $total)';
  }
}
