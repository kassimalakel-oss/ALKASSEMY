// lib/models/customer_model.dart
class CustomerModel {
  final String? id;
  final String code;
  final String name;
  final String? phone;
  final String? email;
  final String? address;
  final String? taxNumber;
  final double creditLimit;
  final double currentBalance;
  final String companyId;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  CustomerModel({
    this.id,
    required this.code,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.taxNumber,
    this.creditLimit = 0,
    this.currentBalance = 0,
    required this.companyId,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  factory CustomerModel.fromJson(Map<String, dynamic> json) {
    return CustomerModel(
      id: json['id'],
      code: json['code'] ?? '',
      name: json['name'] ?? '',
      phone: json['phone'],
      email: json['email'],
      address: json['address'],
      taxNumber: json['tax_number'],
      creditLimit: (json['credit_limit'] ?? 0).toDouble(),
      currentBalance: (json['current_balance'] ?? 0).toDouble(),
      companyId: json['company_id'] ?? '',
      isActive: json['is_active'] ?? true,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'name': name,
      'phone': phone,
      'email': email,
      'address': address,
      'tax_number': taxNumber,
      'credit_limit': creditLimit,
      'current_balance': currentBalance,
      'company_id': companyId,
      'is_active': isActive,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  // نسخة محدثة
  CustomerModel copyWith({
    String? id,
    String? code,
    String? name,
    String? phone,
    String? email,
    String? address,
    String? taxNumber,
    double? creditLimit,
    double? currentBalance,
    String? companyId,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CustomerModel(
      id: id ?? this.id,
      code: code ?? this.code,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      address: address ?? this.address,
      taxNumber: taxNumber ?? this.taxNumber,
      creditLimit: creditLimit ?? this.creditLimit,
      currentBalance: currentBalance ?? this.currentBalance,
      companyId: companyId ?? this.companyId,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // هل الرصيد مستحق؟
  bool get hasOutstandingBalance => currentBalance > 0;

  // المبلغ المستحق
  double get outstandingBalance => currentBalance;

  // هل العميل نشط؟
  bool get isActiveCustomer => isActive;

  // الاسم الكامل للعرض
  String get displayName => name;

  // رقم العميل للتجسير
  String get displayCode => code;
}
