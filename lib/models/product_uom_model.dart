/// Formats quantities without insignificant trailing zeroes.
String formatProductUomQuantity(double value) {
  var formatted = value.toStringAsFixed(4);
  while (formatted.contains('.') && formatted.endsWith('0')) {
    formatted = formatted.substring(0, formatted.length - 1);
  }
  if (formatted.endsWith('.')) {
    formatted = formatted.substring(0, formatted.length - 1);
  }
  return formatted;
}

/// The factor is always expressed as the number of base-stock units in one
/// selected unit (for example, one box = 30 tablets).
class ProductUomModel {
  final String? id;
  final String companyId;
  final String productId;
  final String name;
  final String? barcode;
  final String kind;
  final double factorToBase;
  final double? purchasePrice;
  final double? sellingPrice;
  final bool isBase;
  final bool isActive;
  final bool isPendingSync;
  final String? lastSyncOperationId;

  ProductUomModel({
    this.id,
    required this.companyId,
    required this.productId,
    required this.name,
    this.barcode,
    this.kind = 'unit',
    required this.factorToBase,
    this.purchasePrice,
    this.sellingPrice,
    this.isBase = false,
    this.isActive = true,
    this.isPendingSync = false,
    this.lastSyncOperationId,
  }) {
    if (companyId.trim().isEmpty || productId.trim().isEmpty) {
      throw ArgumentError('Company and product are required for a product unit.');
    }
    if (name.trim().isEmpty) {
      throw ArgumentError.value(name, 'name', 'Unit name cannot be empty.');
    }
    if (!factorToBase.isFinite || factorToBase <= 0) {
      throw ArgumentError.value(
        factorToBase,
        'factorToBase',
        'Conversion factor must be a finite number greater than zero.',
      );
    }
    if (isBase && factorToBase != 1) {
      throw ArgumentError('The base unit must have a conversion factor of 1.');
    }
    if (purchasePrice != null &&
        (!purchasePrice!.isFinite || purchasePrice! < 0)) {
      throw ArgumentError.value(purchasePrice, 'purchasePrice');
    }
    if (sellingPrice != null &&
        (!sellingPrice!.isFinite || sellingPrice! < 0)) {
      throw ArgumentError.value(sellingPrice, 'sellingPrice');
    }
  }

  double toBaseQuantity(double selectedQuantity) {
    if (!selectedQuantity.isFinite || selectedQuantity < 0) {
      throw ArgumentError.value(selectedQuantity, 'selectedQuantity');
    }
    return selectedQuantity * factorToBase;
  }

  double fromBaseQuantity(double baseQuantity) {
    if (!baseQuantity.isFinite || baseQuantity < 0) {
      throw ArgumentError.value(baseQuantity, 'baseQuantity');
    }
    return baseQuantity / factorToBase;
  }

  /// Converts a price quoted per selected unit into a price per stock unit.
  double toBaseUnitPrice(double selectedUnitPrice) {
    if (!selectedUnitPrice.isFinite || selectedUnitPrice < 0) {
      throw ArgumentError.value(selectedUnitPrice, 'selectedUnitPrice');
    }
    return selectedUnitPrice / factorToBase;
  }

  double toSelectedUnitPrice(double baseUnitPrice) {
    if (!baseUnitPrice.isFinite || baseUnitPrice < 0) {
      throw ArgumentError.value(baseUnitPrice, 'baseUnitPrice');
    }
    return baseUnitPrice * factorToBase;
  }

  factory ProductUomModel.fromJson(Map<String, dynamic> json) {
    double? optionalNumber(dynamic value) =>
        value == null ? null : (value as num).toDouble();

    return ProductUomModel(
      id: json['id']?.toString(),
      companyId: json['company_id']?.toString() ?? '',
      productId: json['product_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      barcode: json['barcode']?.toString(),
      kind: json['kind']?.toString() ?? 'unit',
      factorToBase: (json['factor_to_base'] as num?)?.toDouble() ?? 1,
      purchasePrice: optionalNumber(json['purchase_price']),
      sellingPrice: optionalNumber(json['selling_price']),
      isBase: json['is_base'] == true,
      isActive: json['is_active'] != false,
      isPendingSync: json['_offline_pending_sync'] == true,
      lastSyncOperationId: json['last_sync_operation_id']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'company_id': companyId,
        'product_id': productId,
        'name': name.trim(),
        'barcode': barcode?.trim().isEmpty == true ? null : barcode?.trim(),
        'kind': kind,
        'factor_to_base': factorToBase,
        'purchase_price': purchasePrice,
        'selling_price': sellingPrice,
        'is_base': isBase,
        'is_active': isActive,
      };
}
), '');
}

/// Product-specific units of measure and retail packaging conversions.
///
/// The factor is always expressed as the number of base-stock units in one
/// selected unit (for example, one box = 30 tablets).
class ProductUomModel {
  final String? id;
  final String companyId;
  final String productId;
  final String name;
  final String? barcode;
  final String kind;
  final double factorToBase;
  final double? purchasePrice;
  final double? sellingPrice;
  final bool isBase;
  final bool isActive;
  final bool isPendingSync;
  final String? lastSyncOperationId;

  ProductUomModel({
    this.id,
    required this.companyId,
    required this.productId,
    required this.name,
    this.barcode,
    this.kind = 'unit',
    required this.factorToBase,
    this.purchasePrice,
    this.sellingPrice,
    this.isBase = false,
    this.isActive = true,
    this.isPendingSync = false,
    this.lastSyncOperationId,
  }) {
    if (companyId.trim().isEmpty || productId.trim().isEmpty) {
      throw ArgumentError('Company and product are required for a product unit.');
    }
    if (name.trim().isEmpty) {
      throw ArgumentError.value(name, 'name', 'Unit name cannot be empty.');
    }
    if (!factorToBase.isFinite || factorToBase <= 0) {
      throw ArgumentError.value(
        factorToBase,
        'factorToBase',
        'Conversion factor must be a finite number greater than zero.',
      );
    }
    if (isBase && factorToBase != 1) {
      throw ArgumentError('The base unit must have a conversion factor of 1.');
    }
    if (purchasePrice != null &&
        (!purchasePrice!.isFinite || purchasePrice! < 0)) {
      throw ArgumentError.value(purchasePrice, 'purchasePrice');
    }
    if (sellingPrice != null &&
        (!sellingPrice!.isFinite || sellingPrice! < 0)) {
      throw ArgumentError.value(sellingPrice, 'sellingPrice');
    }
  }

  double toBaseQuantity(double selectedQuantity) {
    if (!selectedQuantity.isFinite || selectedQuantity < 0) {
      throw ArgumentError.value(selectedQuantity, 'selectedQuantity');
    }
    return selectedQuantity * factorToBase;
  }

  double fromBaseQuantity(double baseQuantity) {
    if (!baseQuantity.isFinite || baseQuantity < 0) {
      throw ArgumentError.value(baseQuantity, 'baseQuantity');
    }
    return baseQuantity / factorToBase;
  }

  /// Converts a price quoted per selected unit into a price per stock unit.
  double toBaseUnitPrice(double selectedUnitPrice) {
    if (!selectedUnitPrice.isFinite || selectedUnitPrice < 0) {
      throw ArgumentError.value(selectedUnitPrice, 'selectedUnitPrice');
    }
    return selectedUnitPrice / factorToBase;
  }

  double toSelectedUnitPrice(double baseUnitPrice) {
    if (!baseUnitPrice.isFinite || baseUnitPrice < 0) {
      throw ArgumentError.value(baseUnitPrice, 'baseUnitPrice');
    }
    return baseUnitPrice * factorToBase;
  }

  factory ProductUomModel.fromJson(Map<String, dynamic> json) {
    double? optionalNumber(dynamic value) =>
        value == null ? null : (value as num).toDouble();

    return ProductUomModel(
      id: json['id']?.toString(),
      companyId: json['company_id']?.toString() ?? '',
      productId: json['product_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      barcode: json['barcode']?.toString(),
      kind: json['kind']?.toString() ?? 'unit',
      factorToBase: (json['factor_to_base'] as num?)?.toDouble() ?? 1,
      purchasePrice: optionalNumber(json['purchase_price']),
      sellingPrice: optionalNumber(json['selling_price']),
      isBase: json['is_base'] == true,
      isActive: json['is_active'] != false,
      isPendingSync: json['_offline_pending_sync'] == true,
      lastSyncOperationId: json['last_sync_operation_id']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'company_id': companyId,
        'product_id': productId,
        'name': name.trim(),
        'barcode': barcode?.trim().isEmpty == true ? null : barcode?.trim(),
        'kind': kind,
        'factor_to_base': factorToBase,
        'purchase_price': purchasePrice,
        'selling_price': sellingPrice,
        'is_base': isBase,
        'is_active': isActive,
      };
}
