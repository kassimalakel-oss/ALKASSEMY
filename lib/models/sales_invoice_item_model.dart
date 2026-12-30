// lib/models/sales_invoice_item_model.dart
import 'product_uom_model.dart';
import 'product_model.dart';

class SalesInvoiceItemModel {
  final String? id;
  final String invoiceId;
  final String? productId;
  final String? productName;
  final double quantity;
  final double unitPrice;
  final double discountPercent;
  final double discountAmount;
  final double taxRate;
  final double taxAmount;
  final double total;
  /// Unit acquisition cost captured at invoice time, expressed in company base currency.
  final double? costPerUnitBase;
  final String? costCurrencyCode;
  /// Transaction-time unit selection snapshot; quantity/unitPrice stay in base UoM.
  final String? selectedUnitId;
  final String? selectedUnitName;
  final double? selectedQuantity;
  final double? unitFactorToBase;
  final DateTime createdAt;

  // ✅ إضافة حقل تاريخ الانتهاء هنا
  final DateTime? expiryDate;

  // بيانات إضافية
  final ProductModel? product;

  SalesInvoiceItemModel({
    this.id,
    required this.invoiceId,
    this.productId,
    this.productName,
    this.quantity = 1,
    this.unitPrice = 0,
    this.discountPercent = 0,
    this.discountAmount = 0,
    this.taxRate = 0,
    this.taxAmount = 0,
    this.total = 0,
    this.costPerUnitBase,
    this.costCurrencyCode,
    this.selectedUnitId,
    this.selectedUnitName,
    this.selectedQuantity,
    this.unitFactorToBase,
    required this.createdAt,
    this.product,
    // ✅ إضافة المعامل هنا
    this.expiryDate,
  });

  factory SalesInvoiceItemModel.fromJson(Map<String, dynamic> json) {
    return SalesInvoiceItemModel(
      id: json['id'],
      invoiceId: json['invoice_id'] ?? '',
      productId: json['product_id'],
      productName: json['product_name'],
      quantity: (json['quantity'] ?? 1).toDouble(),
      unitPrice: (json['unit_price'] ?? 0).toDouble(),
      discountPercent: (json['discount_percent'] ?? 0).toDouble(),
      discountAmount: (json['discount_amount'] ?? 0).toDouble(),
      taxRate: (json['tax_rate'] ?? 0).toDouble(),
      taxAmount: (json['tax_amount'] ?? 0).toDouble(),
      total: (json['total'] ?? 0).toDouble(),
      costPerUnitBase: (json['cost_per_unit_base'] as num?)?.toDouble(),
      costCurrencyCode: json['cost_currency_code'] as String?,
      selectedUnitId: json['selected_unit_id']?.toString(),
      selectedUnitName: json['selected_unit_name']?.toString(),
      selectedQuantity: (json['selected_quantity'] as num?)?.toDouble(),
      unitFactorToBase: (json['unit_factor_to_base'] as num?)?.toDouble(),
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      product: json['product'] != null
          ? ProductModel.fromJson(json['product'])
          : null,
      // ✅ قراءة تاريخ الانتهاء من JSON
      expiryDate: json['expiry_date'] != null
          ? DateTime.tryParse(json['expiry_date'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'invoice_id': invoiceId,
      'product_id': productId,
      'product_name': productName,
      'quantity': quantity,
      'unit_price': unitPrice,
      'discount_percent': discountPercent,
      'discount_amount': discountAmount,
      'tax_rate': taxRate,
      'tax_amount': taxAmount,
      'total': total,
      if (costPerUnitBase != null) 'cost_per_unit_base': costPerUnitBase,
      if (costCurrencyCode != null) 'cost_currency_code': costCurrencyCode,
      if (selectedUnitId != null) 'selected_unit_id': selectedUnitId,
      if (selectedUnitName != null) 'selected_unit_name': selectedUnitName,
      if (selectedQuantity != null) 'selected_quantity': selectedQuantity,
      if (unitFactorToBase != null) 'unit_factor_to_base': unitFactorToBase,
      // ✅ حفظ تاريخ الانتهاء في JSON (إذا لم يكن فارغاً)
      if (expiryDate != null) 'expiry_date': expiryDate!.toIso8601String(),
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
  double get afterDiscount => subtotal - discountAmount;
  double get afterTax => afterDiscount + taxAmount;
}
