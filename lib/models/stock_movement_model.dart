// lib/models/stock_movement_model.dart
import 'package:material_ui/material_ui.dart';
import 'product_model.dart';
import 'warehouse_model.dart';
import 'period_model.dart';

import 'package:easy_localization/easy_localization.dart';
class StockMovementModel {
  final String? id;
  final String movementNumber;
  final String movementType;

  final String? productId;
  final String? warehouseId;
  final String? branchId; // 🆕 الفرع (لصيانة branch_inventory تلقائياً)

  final double quantity;
  final double? beforeQuantity; // 🔒 للقراءة فقط — يحسبها التريغر
  final double? afterQuantity; // 🔒 للقراءة فقط

  final double? unitCost;
  final String? referenceType;
  final String? referenceId;
  final String? referenceLineId; // 🆕 سطر المستند (منع الترحيل المزدوج)
  final String? batchId; // 🆕 الدفعة (تواريخ الإنتاج/الصلاحية)
  final String? reversesMovementId; // 🆕 الحركة المعكوسة لهذه الحركة

  final String? notes;
  final String? createdBy;
  final String? companyId;
  final DateTime createdAt;

  // بيانات العلاقات (للعرض فقط)
  final ProductModel? product;
  final WarehouseModel? warehouse;
  final String? periodId;
  final PeriodModel? period;
  final String? periodName;

  StockMovementModel({
    this.id,
    required this.movementNumber,
    required this.movementType,
    this.productId,
    this.warehouseId,
    this.branchId,
    required this.quantity,
    this.beforeQuantity,
    this.afterQuantity,
    this.unitCost,
    this.referenceType,
    this.referenceId,
    this.referenceLineId,
    this.batchId,
    this.reversesMovementId,
    this.notes,
    this.createdBy,
    this.companyId,
    required this.createdAt,
    this.product,
    this.warehouse,
    this.periodId,
    this.period,
    this.periodName,
  });

  factory StockMovementModel.fromJson(Map<String, dynamic> json) {
    final period = json['period'] as Map<String, dynamic>?;

    return StockMovementModel(
      id: json['id'],
      movementNumber: json['movement_number'] ??
          (json['id'] != null ? json['id'].toString().substring(0, 8) : ''),
      movementType: (json['movement_type'] ?? json['type'] ?? '') as String,
      productId: json['product_id'],
      warehouseId: json['warehouse_id'],
      branchId: json['branch_id'],
      quantity: ((json['quantity'] ?? 0) as num).toDouble(),
      beforeQuantity: (json['before_quantity'] as num?)?.toDouble(),
      afterQuantity: (json['after_quantity'] as num?)?.toDouble(),
      unitCost: (json['unit_cost'] as num?)?.toDouble(),
      referenceType: json['reference_type'],
      referenceId: json['reference_id'],
      referenceLineId: json['reference_line_id'],
      batchId: json['batch_id'],
      reversesMovementId: json['reverses_movement_id'],
      notes: json['notes'],
      createdBy: json['created_by'],
      companyId: json['company_id'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      product: json['product'] != null && json['product'] is Map
          ? ProductModel.fromJson(json['product'])
          : null,
      warehouse: json['warehouse'] != null && json['warehouse'] is Map
          ? WarehouseModel.fromJson(json['warehouse'])
          : null,
      periodId: json['period_id'] ?? period?['id'],
      period: _tryParsePeriod(period),
      periodName: json['period_name'] ?? period?['period_name'],
    );
  }

  static PeriodModel? _tryParsePeriod(Map<String, dynamic>? p) {
    if (p == null) return null;
    try {
      return PeriodModel.fromJson(p);
    } catch (_) {
      return null; // دفاعي: لا نُفجّر التطبيق بسبب حقل ناقص في العرض
    }
  }

  /// ✅ الإصلاح الجوهري: الكتابة بعمود type الصحيح،
  ///    بدون before/after (التريغر مصدر الحقيقة)، ومع unit_cost
  Map<String, dynamic> toJson() {
    return {
      'movement_number': movementNumber,
      'type': movementType,
      'product_id': productId,
      'warehouse_id': warehouseId,
      if (branchId != null) 'branch_id': branchId,
      'quantity': quantity.abs(),
      'unit_cost': unitCost,
      'reference_type': referenceType,
      'reference_id': referenceId,
      if (referenceLineId != null) 'reference_line_id': referenceLineId,
      if (batchId != null) 'batch_id': batchId,
      if (reversesMovementId != null)
        'reverses_movement_id': reversesMovementId,
      'notes': notes,
      'created_by': createdBy,
      'company_id': companyId,
      if (periodId != null) 'period_id': periodId,
      'created_at': createdAt.toIso8601String(),
      // ❌ عمداً بدون before_quantity / after_quantity
    };
  }

  StockMovementModel copyWith({
    String? id,
    String? movementNumber,
    String? movementType,
    String? productId,
    String? warehouseId,
    String? branchId,
    double? quantity,
    double? beforeQuantity,
    double? afterQuantity,
    double? unitCost,
    String? referenceType,
    String? referenceId,
    String? referenceLineId,
    String? batchId,
    String? reversesMovementId,
    String? notes,
    String? createdBy,
    String? companyId,
    DateTime? createdAt,
    ProductModel? product,
    WarehouseModel? warehouse,
    String? periodId,
    PeriodModel? period,
    String? periodName,
  }) {
    return StockMovementModel(
      id: id ?? this.id,
      movementNumber: movementNumber ?? this.movementNumber,
      movementType: movementType ?? this.movementType,
      productId: productId ?? this.productId,
      warehouseId: warehouseId ?? this.warehouseId,
      branchId: branchId ?? this.branchId,
      quantity: quantity ?? this.quantity,
      beforeQuantity: beforeQuantity ?? this.beforeQuantity,
      afterQuantity: afterQuantity ?? this.afterQuantity,
      unitCost: unitCost ?? this.unitCost,
      referenceType: referenceType ?? this.referenceType,
      referenceId: referenceId ?? this.referenceId,
      referenceLineId: referenceLineId ?? this.referenceLineId,
      batchId: batchId ?? this.batchId,
      reversesMovementId: reversesMovementId ?? this.reversesMovementId,
      notes: notes ?? this.notes,
      createdBy: createdBy ?? this.createdBy,
      companyId: companyId ?? this.companyId,
      createdAt: createdAt ?? this.createdAt,
      product: product ?? this.product,
      warehouse: warehouse ?? this.warehouse,
      periodId: periodId ?? this.periodId,
      period: period ?? this.period,
      periodName: periodName ?? this.periodName,
    );
  }

  // ============================================================
  // أنواع الحركة
  // ============================================================
  static const String typePurchaseIn = 'purchase_in';
  static const String typeSaleOut = 'sale_out';
  static const String typeReturnIn = 'return_in';
  static const String typeReturnOut = 'return_out';
  static const String typeTransferIn = 'transfer_in';
  static const String typeTransferOut = 'transfer_out';
  static const String typeAdjustmentIn = 'adjustment_in';
  static const String typeAdjustmentOut = 'adjustment_out';
  static const String typeInitialBalance = 'initial_balance';
  static const String typeReversalIn = 'reversal_in'; // 🆕
  static const String typeReversalOut = 'reversal_out'; // 🆕

  /// Canonical inbound movement aliases, aligned with public.movement_type_direction.
  static const Set<String> incomingMovementTypes = {
    typePurchaseIn, typeReturnIn, typeTransferIn, typeAdjustmentIn,
    typeInitialBalance, typeReversalIn, 'in', 'opening_stock',
  };

  static bool isIncomingMovementType(String? type) =>
      type != null && incomingMovementTypes.contains(type.trim().toLowerCase());
  // ============================================================
  // 📋 قائمة أنواع الحركة (للشاشات والفلاتر — مُستعادة)
  // ============================================================
  static List<Map<String, String>> get movementTypes {
    return [
      {'value': typePurchaseIn, 'label': 'tr_local_99f83c'.tr()},
      {'value': typeSaleOut, 'label': 'tr_local_ed86fc'.tr()},
      {'value': typeReturnIn, 'label': 'tr_local_c4637b'.tr()},
      {'value': typeReturnOut, 'label': 'tr_local_f8a2a0'.tr()},
      {'value': typeTransferIn, 'label': 'tr_local_1a491b'.tr()},
      {'value': typeTransferOut, 'label': 'tr_local_7edb48'.tr()},
      {'value': typeAdjustmentIn, 'label': 'tr_local_977135'.tr()},
      {'value': typeAdjustmentOut, 'label': 'tr_local_2bdc52'.tr()},
      {'value': typeInitialBalance, 'label': '_pdf_dynamic_label_0232'.tr()},
      {'value': typeReversalIn, 'label': 'tr_local_cfc0be'.tr()},
      {'value': typeReversalOut, 'label': 'tr_local_a74b1a'.tr()},
    ];
  }

  // ============================================================
  // 📊 التحويل إلى Map للعرض (مُستعادة)
  // ============================================================
  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'movementNumber': movementNumber,
      'movementType': getMovementTypeName(),
      'productName': product?.name ?? 'unknown'.tr(),
      'warehouseName': warehouse?.name ?? 'unknown'.tr(),
      'quantity': formattedQuantity,
      'unitCost': unitCost?.toStringAsFixed(2) ?? '0.00',
      'referenceType': referenceType ?? '-',
      'createdAt': createdAt.toLocal().toString().split(' ')[0],
      'periodName': displayPeriodName,
      'hasPeriod': hasPeriod,
      'isIncoming': isIncoming,
      'isOutgoing': isOutgoing,
    };
  }

  bool get isIncoming => isIncomingMovementType(movementType);

  bool get isOutgoing => !isIncoming && movementType.isNotEmpty;

  bool get isReversal =>
      movementType == typeReversalIn || movementType == typeReversalOut;

  String get quantitySign => isIncoming ? '+' : '-';
  Color get quantityColor => isIncoming ? Colors.green : Colors.red;
  double get absoluteQuantity => quantity.abs();
  String get formattedQuantity =>
      '$quantitySign${absoluteQuantity.toStringAsFixed(2)}';

  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;
  String get displayPeriodName {
    if (periodName != null && periodName!.isNotEmpty) return periodName!;
    return 'lbl_بدون_فترة'.tr();
  }

  String getMovementTypeName() =>
      StockMovementModel.getMovementTypeNameStatic(movementType);

  static String getMovementTypeNameStatic(String type) {
    switch (type) {
      case typePurchaseIn:
        return 'tr_local_99f83c'.tr();
      case typeSaleOut:
        return 'tr_local_ed86fc'.tr();
      case typeReturnIn:
        return 'tr_local_c4637b'.tr();
      case typeReturnOut:
        return 'tr_local_f8a2a0'.tr();
      case typeTransferIn:
        return 'tr_local_1a491b'.tr();
      case typeTransferOut:
        return 'tr_local_7edb48'.tr();
      case typeAdjustmentIn:
        return 'tr_local_977135'.tr();
      case typeAdjustmentOut:
        return 'tr_local_2bdc52'.tr();
      case typeInitialBalance:
        return '_pdf_dynamic_label_0232'.tr();
      case typeReversalIn:
        return 'tr_local_cfc0be'.tr();
      case typeReversalOut:
        return 'tr_local_a74b1a'.tr();
      case 'in':
        return 'tr_local_269168'.tr();
      case 'out':
        return 'tr_local_608066'.tr();
      default:
        return type;
    }
  }

  IconData getMovementTypeIcon() {
    switch (movementType) {
      case typePurchaseIn:
        return Icons.shopping_cart;
      case typeSaleOut:
        return Icons.sell;
      case typeReturnIn:
        return Icons.undo;
      case typeReturnOut:
        return Icons.redo;
      case typeTransferIn:
      case typeTransferOut:
        return Icons.swap_horiz;
      case typeAdjustmentIn:
        return Icons.add_circle;
      case typeAdjustmentOut:
        return Icons.remove_circle;
      case typeInitialBalance:
        return Icons.balance;
      case typeReversalIn:
      case typeReversalOut:
        return Icons.history;
      default:
        return Icons.move_to_inbox;
    }
  }

  Color getMovementTypeColor() => isIncoming ? Colors.green : Colors.red;

  @override
  String toString() =>
      'StockMovementModel(id: $id, number: $movementNumber, type: $movementType, '
      'productId: $productId, qty: $quantity, ref: $referenceType/$referenceId)';
}
