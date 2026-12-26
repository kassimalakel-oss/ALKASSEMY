class BranchModel {
  final String? id;
  final String companyId;
  final String code;
  final String name;
  final String? nameAr;
  final String? address;
  final String? city;
  final String? phone;
  final String? email;
  final String? managerName;
  final bool isHeadquarters;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? parentBranchId;
  final String? branchType;
  final String? taxRegionId;
  final String? taxNumber;
  final String? currencyCode;
  final String? timezone;
  final String? printerIP;
  final String? cashDrawerIP;
  final String? invoicePrefix;
  final int? lastInvoiceNumber;
  final int? serialNumber; // 🆕
  final Map<String, dynamic>? settings;

  BranchModel({
    this.id,
    required this.companyId,
    required this.code,
    required this.name,
    this.nameAr,
    this.address,
    this.city,
    this.phone,
    this.email,
    this.managerName,
    this.isHeadquarters = false,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
    this.parentBranchId,
    this.branchType,
    this.taxRegionId,
    this.taxNumber,
    this.currencyCode,
    this.timezone,
    this.printerIP,
    this.cashDrawerIP,
    this.invoicePrefix,
    this.lastInvoiceNumber,
    this.serialNumber, // 🆕
    this.settings,
  });

  factory BranchModel.fromJson(Map<String, dynamic> json) {
    return BranchModel(
      id: json['id'],
      companyId: json['company_id'] ?? '',
      code: json['code'] ?? '',
      name: json['name'] ?? '',
      nameAr: json['name_ar'],
      address: json['address'],
      city: json['city'],
      phone: json['phone'],
      email: json['email'],
      managerName: json['manager_name'],
      isHeadquarters: json['is_headquarters'] ?? false,
      isActive: json['is_active'] ?? true,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      parentBranchId: json['parent_branch_id'],
      branchType: json['branch_type'],
      taxRegionId: json['tax_region_id'],
      taxNumber: json['tax_number'],
      currencyCode: json['currency_code'],
      timezone: json['timezone'],
      printerIP: json['printer_ip'],
      cashDrawerIP: json['cash_drawer_ip'],
      invoicePrefix: json['invoice_prefix'],
      lastInvoiceNumber: json['last_invoice_number'],
      serialNumber: json['serial_number'], // 🆕
      settings: json['settings'] != null
          ? Map<String, dynamic>.from(json['settings'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'code': code,
      'name': name,
      'name_ar': nameAr,
      'address': address,
      'city': city,
      'phone': phone,
      'email': email,
      'manager_name': managerName,
      'is_headquarters': isHeadquarters,
      'is_active': isActive,
      'updated_at': DateTime.now().toIso8601String(),
      'parent_branch_id': parentBranchId,
      'branch_type': branchType,
      'tax_region_id': taxRegionId,
      'tax_number': taxNumber,
      'currency_code': currencyCode,
      'timezone': timezone,
      'printer_ip': printerIP,
      'cash_drawer_ip': cashDrawerIP,
      'invoice_prefix': invoicePrefix,
      'last_invoice_number': lastInvoiceNumber,
      'serial_number': serialNumber, // 🆕
      'settings': settings,
    };
  }

  String get displayName => nameAr?.isNotEmpty == true ? nameAr! : name;
  bool get isActiveBranch => isActive;
  bool get isStore => branchType == 'store';
  bool get isWarehouse => branchType == 'warehouse';
  bool get isOffice => branchType == 'office';

  String getNextInvoiceNumber(int nextNumber) {
    final prefix = invoicePrefix ?? 'INV-';
    return '$prefix${nextNumber.toString().padLeft(5, '0')}';
  }

  BranchModel copyWith({
    String? id,
    String? companyId,
    String? code,
    String? name,
    String? nameAr,
    String? address,
    String? city,
    String? phone,
    String? email,
    String? managerName,
    bool? isHeadquarters,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? parentBranchId,
    String? branchType,
    String? taxRegionId,
    String? taxNumber,
    String? currencyCode,
    String? timezone,
    String? printerIP,
    String? cashDrawerIP,
    String? invoicePrefix,
    int? lastInvoiceNumber,
    int? serialNumber,
    Map<String, dynamic>? settings,
  }) {
    return BranchModel(
      id: id ?? this.id, companyId: companyId ?? this.companyId,
      code: code ?? this.code,
      name: name ?? this.name, nameAr: nameAr ?? this.nameAr,
      address: address ?? this.address,
      city: city ?? this.city, phone: phone ?? this.phone,
      email: email ?? this.email,
      managerName: managerName ?? this.managerName,
      isHeadquarters: isHeadquarters ?? this.isHeadquarters,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      parentBranchId: parentBranchId ?? this.parentBranchId,
      branchType: branchType ?? this.branchType,
      taxRegionId: taxRegionId ?? this.taxRegionId,
      taxNumber: taxNumber ?? this.taxNumber,
      currencyCode: currencyCode ?? this.currencyCode,
      timezone: timezone ?? this.timezone,
      printerIP: printerIP ?? this.printerIP,
      cashDrawerIP: cashDrawerIP ?? this.cashDrawerIP,
      invoicePrefix: invoicePrefix ?? this.invoicePrefix,
      lastInvoiceNumber: lastInvoiceNumber ?? this.lastInvoiceNumber,
      serialNumber: serialNumber ?? this.serialNumber, // 🆕
      settings: settings ?? this.settings,
    );
  }
}
