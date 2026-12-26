// lib/models/product_barcode_model.dart

class ProductBarcodeModel {
  final String productId;
  final String productName;
  final String productCode;

  /// nullable: قد يكون المنتج بدون باركود
  final String? barcode;

  /// nullable: لأن selling_price قد تكون NULL في DB
  final double? sellingPrice;

  /// nullable: لإظهار الكمية إذا كانت متاحة في الاستعلام
  final double? quantity;

  const ProductBarcodeModel({
    required this.productId,
    required this.productName,
    required this.productCode,
    this.barcode,
    this.sellingPrice,
    this.quantity,
  });

  bool get hasBarcode => (barcode ?? '').trim().isNotEmpty;

  factory ProductBarcodeModel.fromJson(Map<String, dynamic> json) {
    // معالجة السعر
    final rawSellingPrice = json['selling_price'];
    final parsedSellingPrice =
        rawSellingPrice is num ? rawSellingPrice.toDouble() : null;

    // معالجة الباركود
    final rawBarcode = json['barcode'];
    final parsedBarcode = rawBarcode is String && rawBarcode.trim().isNotEmpty
        ? rawBarcode.trim()
        : null;

    // معالجة الكمية
    final rawQuantity = json['quantity'];
    final parsedQuantity = rawQuantity is num ? rawQuantity.toDouble() : null;

    return ProductBarcodeModel(
      productId: json['product_id']?.toString() ?? '',
      productName: json['product_name']?.toString() ?? '',
      productCode: json['product_code']?.toString() ?? '',
      barcode: parsedBarcode,
      sellingPrice: parsedSellingPrice,
      quantity: parsedQuantity,
    );
  }

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'product_name': productName,
        'product_code': productCode,
        'barcode': barcode,
        'selling_price': sellingPrice,
        'quantity': quantity,
      };

  @override
  String toString() {
    return 'ProductBarcodeModel('
        'productId: $productId, '
        'productName: $productName, '
        'productCode: $productCode, '
        'barcode: ${barcode ?? "null"}, '
        'sellingPrice: $sellingPrice, '
        'quantity: $quantity'
        ')';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProductBarcodeModel &&
          productId == other.productId &&
          productName == other.productName &&
          productCode == other.productCode &&
          barcode == other.barcode &&
          sellingPrice == other.sellingPrice &&
          quantity == other.quantity;

  @override
  int get hashCode => Object.hash(
        productId,
        productName,
        productCode,
        barcode,
        sellingPrice,
        quantity,
      );
}