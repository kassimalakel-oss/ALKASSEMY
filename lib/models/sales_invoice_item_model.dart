// lib/models/sales_invoice_item_model.dart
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
      // ✅ حفظ تاريخ الانتهاء في JSON (إذا لم يكن فارغاً)
      if (expiryDate != null) 'expiry_date': expiryDate!.toIso8601String(),
    };
  }

  double get subtotal => quantity * unitPrice;
  double get afterDiscount => subtotal - discountAmount;
  double get afterTax => afterDiscount + taxAmount;
}
