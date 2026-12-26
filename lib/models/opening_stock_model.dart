// lib/models/opening_stock_model.dart
import 'product_model.dart';
import 'warehouse_model.dart';
import 'period_model.dart';
import 'package:easy_localization/easy_localization.dart';
import 'cash_box_model.dart'; // 🆕 إضافة

class OpeningStockModel {
  final String? id;
  final String companyId;
  final String productId;
  final String warehouseId;
  final double quantity;
  final double unitCost;
  final double totalCost;
  final DateTime entryDate;
  final bool isPosted;
  final DateTime? postedAt;
  final String? createdBy;
  final String? postedBy;
  final DateTime createdAt;

  // ✅ ربط الفترة المالية
  final String? periodId;
  final PeriodModel? period;

  // 🆕 دعم العملات
  final String currencyCode;
  final double exchangeRate;
  final double? baseAmount; // المبلغ بالعملة الأساسية

  // 🆕 ربط الصندوق
  final String? cashBoxId;
  final CashBoxModel? cashBox;
  final String? cashBoxName;

  // العلاقات
  final ProductModel? product;
  final WarehouseModel? warehouse;

  OpeningStockModel({
    this.id,
    required this.companyId,
    required this.productId,
    required this.warehouseId,
    required this.quantity,
    required this.unitCost,
    required this.totalCost,
    required this.entryDate,
    this.isPosted = false,
    this.postedAt,
    this.createdBy,
    this.postedBy,
    required this.createdAt,
    this.product,
    this.warehouse,
    // ✅ الفترة
    this.periodId,
    this.period,
    // 🆕 العملات
    this.currencyCode = 'YER',
    this.exchangeRate = 1.0,
    this.baseAmount,
    // 🆕 الصندوق
    this.cashBoxId,
    this.cashBox,
    this.cashBoxName,
  });

  // ============================================================
  // 📥 من JSON
  // ============================================================

  factory OpeningStockModel.fromJson(Map<String, dynamic> json) {
    // ✅ استخراج الفترة من العلاقة
    final period = json['period'] as Map<String, dynamic>?;

    // 🆕 استخراج الصندوق من العلاقة
    final cashBox = json['cash_box'] as Map<String, dynamic>?;

    return OpeningStockModel(
      id: json['id'],
      companyId: json['company_id'] ?? '',
      productId: json['product_id'] ?? '',
      warehouseId: json['warehouse_id'] ?? '',
      quantity: (json['quantity'] ?? 0).toDouble(),
      unitCost: (json['unit_cost'] ?? 0).toDouble(),
      totalCost: (json['total_cost'] ?? 0).toDouble(),
      entryDate: DateTime.tryParse(json['entry_date'] ?? '') ?? DateTime.now(),
      isPosted: json['is_posted'] ?? false,
      postedAt: json['posted_at'] != null
          ? DateTime.tryParse(json['posted_at'])
          : null,
      createdBy: json['created_by'],
      postedBy: null,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      product: json['product'] != null
          ? ProductModel.fromJson(json['product'])
          : null,
      warehouse: json['warehouse'] != null
          ? WarehouseModel.fromJson(json['warehouse'])
          : null,
      // ✅ الفترة
      periodId: json['period_id'] ?? period?['id'],
      period: period != null ? PeriodModel.fromJson(period) : null,
      // 🆕 العملات
      currencyCode: json['original_currency_code'] ?? json['currency_code'] ?? 'YER',
      exchangeRate: (json['original_unit_cost'] as num?) != null && (json['base_currency_unit_cost'] as num?) != null && (json['original_unit_cost'] as num) != 0
          ? (json['base_currency_unit_cost'] as num).toDouble() / (json['original_unit_cost'] as num).toDouble()
          : 1.0,
      baseAmount: (json['base_currency_total_cost'] as num?)?.toDouble(),
      // 🆕 الصندوق
      cashBoxId: json['cash_box_id'] ?? cashBox?['id'],
      cashBoxName: cashBox?['name_ar'] ?? cashBox?['name'],
      cashBox: cashBox != null ? CashBoxModel.fromJson(cashBox) : null,
    );
  }

  // ============================================================
  // 📤 إلى JSON
  // ============================================================

  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'product_id': productId,
      'warehouse_id': warehouseId,
      'quantity': quantity,
      'unit_cost': unitCost,
      'total_cost': totalCost,
      'entry_date': entryDate.toIso8601String().split('T').first,
      'is_posted': isPosted,
      // ✅ الفترة
      if (periodId != null) 'period_id': periodId,
      // Currency values use the schema's original/base currency columns.
      'original_currency_code': currencyCode,
      'original_unit_cost': unitCost,
      'original_total_cost': totalCost,
      'base_currency_unit_cost': unitCost * exchangeRate,
      'base_currency_total_cost': baseAmount ?? (totalCost * exchangeRate),
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
    };
  }

  // ============================================================
  // 📋 نسخة للتحديث
  // ============================================================

  Map<String, dynamic> toUpdateJson() {
    return {
      'company_id': companyId,
      'product_id': productId,
      'warehouse_id': warehouseId,
      'quantity': quantity,
      'unit_cost': unitCost,
      'total_cost': totalCost,
      'entry_date': entryDate.toIso8601String().split('T').first,
      'is_posted': isPosted,
      // opening_stock has no updated_at or posted_by columns.
      // ✅ الفترة
      if (periodId != null) 'period_id': periodId,
      'original_currency_code': currencyCode,
      'original_unit_cost': unitCost,
      'original_total_cost': totalCost,
      'base_currency_unit_cost': unitCost * exchangeRate,
      'base_currency_total_cost': baseAmount ?? (totalCost * exchangeRate),
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
    };
  }

  // ============================================================
  // ✨ خصائص مساعدة
  // ============================================================

  String get formattedUnitCost {
    if (currencyCode != 'YER') {
      return '${unitCost.toStringAsFixed(2)} $currencyCode';
    }
    return '${unitCost.toStringAsFixed(2)} ر.س';
  }

  String get formattedTotalCost {
    if (currencyCode != 'YER') {
      return '${totalCost.toStringAsFixed(2)} $currencyCode';
    }
    return '${totalCost.toStringAsFixed(2)} ر.س';
  }

  String get formattedQuantity => quantity.toStringAsFixed(2);

  /// المبلغ بالعملة الأساسية منسق
  String get formattedBaseAmount {
    if (baseAmount != null) {
      return '${baseAmount!.toStringAsFixed(2)} ر.س';
    }
    return totalCost.toStringAsFixed(2);
  }

  bool get isPostedEntry => isPosted;

  /// هل الرصيد مرتبط بفترة؟
  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;

  /// 🆕 هل لديه صندوق مرتبط؟
  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;

  /// هل لديه عملة مختلفة عن الأساسية؟
  bool get isDifferentCurrency =>
      currencyCode != 'YER' && currencyCode != 'SAR';

  /// اسم الفترة للعرض
  String get displayPeriodName {
    if (period != null) return period!.fullName;
    return 'not_specified'.tr();
  }

  /// 🆕 اسم الصندوق للعرض
  String get displayCashBoxName {
    if (cashBox != null) return cashBox!.displayName;
    if (cashBoxName != null && cashBoxName!.isNotEmpty) return cashBoxName!;
    return 'not_specified'.tr();
  }

  /// رقم الفترة للعرض
  String get displayPeriodNumber {
    if (period != null) return period!.periodNumber.toString();
    return '-';
  }

  /// تقدم الفترة (نسبة مئوية)
  double get periodProgress {
    if (period != null) return period!.progress;
    return 0;
  }

  // ============================================================
  // 📝 نسخة من الرصيد
  // ============================================================

  OpeningStockModel copyWith({
    String? id,
    String? companyId,
    String? productId,
    String? warehouseId,
    double? quantity,
    double? unitCost,
    double? totalCost,
    DateTime? entryDate,
    bool? isPosted,
    DateTime? postedAt,
    String? createdBy,
    String? postedBy,
    DateTime? createdAt,
    String? periodId,
    PeriodModel? period,
    ProductModel? product,
    WarehouseModel? warehouse,
    // 🆕 العملات
    String? currencyCode,
    double? exchangeRate,
    double? baseAmount,
    // 🆕 الصندوق
    String? cashBoxId,
    CashBoxModel? cashBox,
    String? cashBoxName,
  }) {
    return OpeningStockModel(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      productId: productId ?? this.productId,
      warehouseId: warehouseId ?? this.warehouseId,
      quantity: quantity ?? this.quantity,
      unitCost: unitCost ?? this.unitCost,
      totalCost: totalCost ?? this.totalCost,
      entryDate: entryDate ?? this.entryDate,
      isPosted: isPosted ?? this.isPosted,
      postedAt: postedAt ?? this.postedAt,
      createdBy: createdBy ?? this.createdBy,
      postedBy: postedBy ?? this.postedBy,
      createdAt: createdAt ?? this.createdAt,
      product: product ?? this.product,
      warehouse: warehouse ?? this.warehouse,
      periodId: periodId ?? this.periodId,
      period: period ?? this.period,
      currencyCode: currencyCode ?? this.currencyCode,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      baseAmount: baseAmount ?? this.baseAmount,
      cashBoxId: cashBoxId ?? this.cashBoxId,
      cashBox: cashBox ?? this.cashBox,
      cashBoxName: cashBoxName ?? this.cashBoxName,
    );
  }

  // ============================================================
  // 📊 عرض الرصيد كخريطة
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'productName': product?.name ?? 'unknown'.tr(),
      'productCode': product?.code ?? '-',
      'warehouseName': warehouse?.name ?? 'unknown'.tr(),
      'quantity': formattedQuantity,
      'unitCost': formattedUnitCost,
      'totalCost': formattedTotalCost,
      'entryDate': entryDate.toLocal().toString().split(' ')[0],
      'isPosted': isPosted,
      'status': isPosted ? 'مرحل' : 'tr_local_f39a8a'.tr(),
      'periodName': displayPeriodName,
      'periodNumber': displayPeriodNumber,
      'hasPeriod': hasPeriod,
      'periodProgress': periodProgress,
      // 🆕 العملات
      'currencyCode': currencyCode,
      'exchangeRate': exchangeRate,
      'baseAmount': formattedBaseAmount,
      'isDifferentCurrency': isDifferentCurrency,
      // 🆕 الصندوق
      'cashBoxId': cashBoxId,
      'cashBoxName': displayCashBoxName,
      'hasCashBox': hasCashBox,
    };
  }

  // ============================================================
  // ✅ مقارنة
  // ============================================================

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OpeningStockModel &&
        other.id == id &&
        other.companyId == companyId &&
        other.productId == productId &&
        other.warehouseId == warehouseId;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        companyId.hashCode ^
        productId.hashCode ^
        warehouseId.hashCode;
  }

  @override
  String toString() {
    return 'OpeningStockModel(id: $id, productId: $productId, quantity: $quantity, currency: $currencyCode, periodId: $periodId, cashBoxId: $cashBoxId, isPosted: $isPosted)';
  }
}
