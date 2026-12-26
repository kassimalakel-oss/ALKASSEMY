import 'package:easy_localization/easy_localization.dart';
// lib/models/fiscal_period_model.dart
// ============================================================
// 📅 نموذج الفترة المالية
// ============================================================

class FiscalPeriodModel {
  final String? id;
  final String companyId;
  final int periodNumber;
  final String periodName;
  final DateTime startDate;
  final DateTime endDate;
  final bool isClosed;
  final int year;
  final String? periodType; // 'monthly', 'quarterly', 'yearly'
  final String? parentPeriodId;
  final String? closingEntryId;
  final String? closedBy;
  final DateTime? closedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  FiscalPeriodModel({
    this.id,
    required this.companyId,
    required this.periodNumber,
    required this.periodName,
    required this.startDate,
    required this.endDate,
    this.isClosed = false,
    required this.year,
    this.periodType,
    this.parentPeriodId,
    this.closingEntryId,
    this.closedBy,
    this.closedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  // ============================================================
  // 📥 من JSON
  // ============================================================

  factory FiscalPeriodModel.fromJson(Map<String, dynamic> json) {
    return FiscalPeriodModel(
      id: json['id'],
      companyId: json['company_id'],
      periodNumber: json['period_number'] ?? 0,
      periodName: json['period_name'] ?? '',
      startDate: json['start_date'] != null
          ? DateTime.parse(json['start_date'])
          : DateTime.now(),
      endDate: json['end_date'] != null
          ? DateTime.parse(json['end_date'])
          : DateTime.now(),
      isClosed: json['is_closed'] ?? false,
      year: json['year'] ?? DateTime.now().year,
      periodType: json['period_type'],
      parentPeriodId: json['parent_period_id'],
      closingEntryId: json['closing_entry_id'],
      closedBy: json['closed_by'],
      closedAt:
          json['closed_at'] != null ? DateTime.parse(json['closed_at']) : null,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'])
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'])
          : DateTime.now(),
    );
  }

  // ============================================================
  // 📤 إلى JSON
  // ============================================================

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'company_id': companyId,
      'period_number': periodNumber,
      'period_name': periodName,
      'start_date': startDate.toIso8601String().split('T').first,
      'end_date': endDate.toIso8601String().split('T').first,
      'is_closed': isClosed,
      'year': year,
      'period_type': periodType,
      'parent_period_id': parentPeriodId,
      'closing_entry_id': closingEntryId,
      'closed_by': closedBy,
      'closed_at': closedAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  // ============================================================
  // 📋 نسخة للتحديث
  // ============================================================

  Map<String, dynamic> toUpdateJson() {
    return {
      'period_name': periodName,
      'start_date': startDate.toIso8601String().split('T').first,
      'end_date': endDate.toIso8601String().split('T').first,
      'is_closed': isClosed,
      'period_type': periodType,
      'parent_period_id': parentPeriodId,
      'closing_entry_id': closingEntryId,
      'closed_by': closedBy,
      'closed_at': closedAt?.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  // ============================================================
  // 💡 الخصائص المحسوبة
  // ============================================================

  /// هل الفترة مفتوحة؟
  bool get isOpen => !isClosed;

  /// هل الفترة شهرية؟
  bool get isMonthly => periodType == 'monthly' || periodType == null;

  /// هل الفترة ربع سنوية؟
  bool get isQuarterly => periodType == 'quarterly';

  /// هل الفترة سنوية؟
  bool get isYearly => periodType == 'yearly';

  /// اسم الشهر العربي
  String get monthName {
    final months = [
      'tr_local_268db6'.tr(),
      'tr_local_00c75a'.tr(),
      'tr_local_1b4c6e'.tr(),
      'tr_local_be5752'.tr(),
      'tr_local_12b6fc'.tr(),
      'tr_local_168bed'.tr(),
      'tr_local_081d25'.tr(),
      'tr_local_ad5310'.tr(),
      'tr_local_827210'.tr(),
      'tr_local_be1964'.tr(),
      'tr_local_4f4173'.tr(),
      'tr_local_fcbc1f'.tr()
    ];
    return months[startDate.month - 1];
  }

  /// عدد أيام الفترة
  int get daysCount {
    return endDate.difference(startDate).inDays + 1;
  }

  /// هل التاريخ داخل الفترة؟
  bool containsDate(DateTime date) {
    final dateOnly = DateTime(date.year, date.month, date.day);
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    return dateOnly.isAfter(start) && dateOnly.isBefore(end) ||
        dateOnly == start ||
        dateOnly == end;
  }

  /// نطاق الفترة كنص
  String get dateRangeText {
    return '${_formatDate(startDate)} - ${_formatDate(endDate)}';
  }

  /// تنسيق التاريخ
  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  /// اسم الفترة الكامل
  String get fullName {
    if (isYearly) {
      return 'السنة المالية $year';
    } else if (isQuarterly) {
      final quarter = ((startDate.month - 1) ~/ 3) + 1;
      return 'الربع $quarter $year';
    } else {
      return 'شهر $monthName $year';
    }
  }

  // ============================================================
  // 🏗️ دوال مساعدة للإنشاء
  // ============================================================

  /// إنشاء فترة شهرية
  static FiscalPeriodModel createMonthly({
    required String companyId,
    required int year,
    required int month,
  }) {
    final startDate = DateTime(year, month, 1);
    final endDate =
        month == 12 ? DateTime(year, month, 31) : DateTime(year, month + 1, 0);

    final months = [
      'tr_local_268db6'.tr(),
      'tr_local_00c75a'.tr(),
      'tr_local_1b4c6e'.tr(),
      'tr_local_be5752'.tr(),
      'tr_local_12b6fc'.tr(),
      'tr_local_168bed'.tr(),
      'tr_local_081d25'.tr(),
      'tr_local_ad5310'.tr(),
      'tr_local_827210'.tr(),
      'tr_local_be1964'.tr(),
      'tr_local_4f4173'.tr(),
      'tr_local_fcbc1f'.tr()
    ];

    return FiscalPeriodModel(
      companyId: companyId,
      periodNumber: month,
      periodName: 'شهر ${months[month - 1]} $year',
      startDate: startDate,
      endDate: endDate,
      year: year,
      periodType: 'monthly',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  /// إنشاء فترة ربع سنوية
  static FiscalPeriodModel createQuarterly({
    required String companyId,
    required int year,
    required int quarter, // 1-4
  }) {
    final startMonth = (quarter - 1) * 3 + 1;
    final startDate = DateTime(year, startMonth, 1);
    final endMonth = startMonth + 2;
    final endDate = endMonth == 12
        ? DateTime(year, endMonth, 31)
        : DateTime(year, endMonth + 1, 0);

    return FiscalPeriodModel(
      companyId: companyId,
      periodNumber: quarter,
      periodName: 'الربع $quarter $year',
      startDate: startDate,
      endDate: endDate,
      year: year,
      periodType: 'quarterly',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  /// إنشاء فترة سنوية
  static FiscalPeriodModel createYearly({
    required String companyId,
    required int year,
  }) {
    return FiscalPeriodModel(
      companyId: companyId,
      periodNumber: 0,
      periodName: 'السنة المالية $year',
      startDate: DateTime(year, 1, 1),
      endDate: DateTime(year, 12, 31),
      year: year,
      periodType: 'yearly',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  // ============================================================
  // 🔄 نسخ مع تعديلات
  // ============================================================

  FiscalPeriodModel copyWith({
    String? id,
    String? companyId,
    int? periodNumber,
    String? periodName,
    DateTime? startDate,
    DateTime? endDate,
    bool? isClosed,
    int? year,
    String? periodType,
    String? parentPeriodId,
    String? closingEntryId,
    String? closedBy,
    DateTime? closedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return FiscalPeriodModel(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      periodNumber: periodNumber ?? this.periodNumber,
      periodName: periodName ?? this.periodName,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isClosed: isClosed ?? this.isClosed,
      year: year ?? this.year,
      periodType: periodType ?? this.periodType,
      parentPeriodId: parentPeriodId ?? this.parentPeriodId,
      closingEntryId: closingEntryId ?? this.closingEntryId,
      closedBy: closedBy ?? this.closedBy,
      closedAt: closedAt ?? this.closedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // ============================================================
  // 📊 التحويل إلى Map مبسط للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'periodNumber': periodNumber,
      'periodName': periodName,
      'startDate': _formatDate(startDate),
      'endDate': _formatDate(endDate),
      'isClosed': isClosed,
      'isOpen': isOpen,
      'year': year,
      'periodType': periodType ?? 'monthly',
      'monthName': monthName,
      'daysCount': daysCount,
      'fullName': fullName,
      'dateRange': dateRangeText,
    };
  }

  // ============================================================
  // 🎯 المساواة والهاش
  // ============================================================

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FiscalPeriodModel &&
        other.id == id &&
        other.companyId == companyId &&
        other.periodNumber == periodNumber;
  }

  @override
  int get hashCode {
    return id.hashCode ^ companyId.hashCode ^ periodNumber.hashCode;
  }

  @override
  String toString() {
    return 'FiscalPeriodModel(id: $id, periodNumber: $periodNumber, periodName: $periodName, startDate: $startDate, endDate: $endDate, isClosed: $isClosed)';
  }
}

// ============================================================
// 📦 قائمة الفترات - فئة مساعدة
// ============================================================

class FiscalPeriodList {
  final List<FiscalPeriodModel> periods;

  FiscalPeriodList(this.periods);

  // ============================================================
  // 📊 التصفية والبحث
  // ============================================================

  /// جلب الفترات المفتوحة
  List<FiscalPeriodModel> get openPeriods {
    return periods.where((p) => p.isOpen).toList();
  }

  /// جلب الفترات المغلقة
  List<FiscalPeriodModel> get closedPeriods {
    return periods.where((p) => p.isClosed).toList();
  }

  /// جلب الفترات حسب السنة
  List<FiscalPeriodModel> getByYear(int year) {
    return periods.where((p) => p.year == year).toList();
  }

  /// جلب الفترات حسب النوع
  List<FiscalPeriodModel> getByType(String type) {
    return periods.where((p) => p.periodType == type).toList();
  }

  /// جلب الفترات الشهرية
  List<FiscalPeriodModel> get monthlyPeriods {
    return periods.where((p) => p.isMonthly).toList();
  }

  /// جلب الفترات ربع السنوية
  List<FiscalPeriodModel> get quarterlyPeriods {
    return periods.where((p) => p.isQuarterly).toList();
  }

  /// جلب الفترات السنوية
  List<FiscalPeriodModel> get yearlyPeriods {
    return periods.where((p) => p.isYearly).toList();
  }

  /// جلب الفترة الحالية
  FiscalPeriodModel? get currentPeriod {
    final now = DateTime.now();
    try {
      return periods.firstWhere((p) => p.containsDate(now));
    } catch (e) {
      return null;
    }
  }

  /// جلب الفترة حسب الرقم
  FiscalPeriodModel? getByNumber(int periodNumber) {
    try {
      return periods.firstWhere((p) => p.periodNumber == periodNumber);
    } catch (e) {
      return null;
    }
  }

  /// جلب الفترة حسب المعرف
  FiscalPeriodModel? getById(String id) {
    try {
      return periods.firstWhere((p) => p.id == id);
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // 📊 إحصائيات
  // ============================================================

  /// عدد الفترات الكلي
  int get totalCount => periods.length;

  /// عدد الفترات المفتوحة
  int get openCount => openPeriods.length;

  /// عدد الفترات المغلقة
  int get closedCount => closedPeriods.length;

  /// السنوات المتاحة
  List<int> get availableYears {
    return periods.map((p) => p.year).toSet().toList()..sort();
  }

  /// الفترات مرتبة تنازلياً
  List<FiscalPeriodModel> get sortedDescending {
    final list = List<FiscalPeriodModel>.from(periods);
    list.sort((a, b) => b.periodNumber.compareTo(a.periodNumber));
    return list;
  }

  /// الفترات مرتبة تصاعدياً
  List<FiscalPeriodModel> get sortedAscending {
    final list = List<FiscalPeriodModel>.from(periods);
    list.sort((a, b) => a.periodNumber.compareTo(b.periodNumber));
    return list;
  }

  // ============================================================
  // 🔍 التحقق
  // ============================================================

  /// هل توجد فترة مفتوحة؟
  bool get hasOpenPeriod => openPeriods.isNotEmpty;

  /// هل توجد فترة مغلقة؟
  bool get hasClosedPeriod => closedPeriods.isNotEmpty;

  /// هل توجد فترة في السنة المحددة؟
  bool hasYear(int year) {
    return periods.any((p) => p.year == year);
  }

  // ============================================================
  // 📥 من JSON
  // ============================================================

  factory FiscalPeriodList.fromJson(List<Map<String, dynamic>> json) {
    final periods = json.map((j) => FiscalPeriodModel.fromJson(j)).toList();
    return FiscalPeriodList(periods);
  }

  // ============================================================
  // 📤 إلى JSON
  // ============================================================

  List<Map<String, dynamic>> toJson() {
    return periods.map((p) => p.toJson()).toList();
  }
}
