// lib/models/employee_model.dart
import 'party_model.dart';

import 'package:easy_localization/easy_localization.dart';
class EmployeeModel {
  final String? id;
  final String companyId;
  final String? userId;
  final String? branchId;
  final String? partyId;

  final String? emergencyContactName;
  final String? emergencyContactPhone;

  final String code;
  final String? jobTitle;
  final String? department;
  final String? employmentType;
  final DateTime hireDate;
  final DateTime? terminationDate;

  final double? salary;
  final String? salaryCurrency;
  final double? allowances;

  final String? bankName;
  final String? bankAccountNumber;
  final String? bankIban;

  final String? notes;
  final bool isActive;

  final String? createdBy;
  final String? updatedBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  final String? salaryAccountId;
  final String? advanceAccountId;
  final String? payableAccountId;

  final String? branchName;
  final String? branchCode;
  final PartyModel? party;

  EmployeeModel({
    this.id,
    required this.companyId,
    this.userId,
    this.branchId,
    this.partyId,
    this.emergencyContactName,
    this.emergencyContactPhone,
    required this.code,
    this.jobTitle,
    this.department,
    this.employmentType,
    required this.hireDate,
    this.terminationDate,
    this.salary,
    this.salaryCurrency,
    this.allowances,
    this.bankName,
    this.bankAccountNumber,
    this.bankIban,
    this.notes,
    this.isActive = true,
    this.createdBy,
    this.updatedBy,
    required this.createdAt,
    required this.updatedAt,
    this.salaryAccountId,
    this.advanceAccountId,
    this.payableAccountId,
    this.branchName,
    this.branchCode,
    this.party,
  });

  // ============================================================
  // ✨ الخصائص - من party
  // ============================================================
  String get fullName => party?.fullName ?? code;
  String get displayName => party?.displayName ?? code;
  String get email => party?.email ?? '';
  String get phone => party?.phone ?? '';
  String get mobile => party?.mobile ?? '';
  String get address => party?.address ?? '';
  String get city => party?.city ?? '';
  String get country => party?.country ?? '';
  String get firstName => party?.firstName ?? '';
  String get lastName => party?.lastName ?? '';
  String get fullAddress => party?.fullAddress ?? '';

  bool get isTerminated =>
      terminationDate != null && terminationDate!.isBefore(DateTime.now());
  bool get isActiveEmployee => isActive && !isTerminated;
  double get totalSalary => (salary ?? 0) + (allowances ?? 0);

  String get formattedSalary {
    final total = totalSalary;
    if (total == 0) return 'not_specified'.tr();
    return '${total.toStringAsFixed(2)} ${salaryCurrency ?? 'SAR'}';
  }

  Duration get serviceDuration => DateTime.now().difference(hireDate);
  int get yearsOfService => serviceDuration.inDays ~/ 365;
  int get monthsOfService => serviceDuration.inDays ~/ 30;

  String get formattedHireDate =>
      '${hireDate.year}/${hireDate.month.toString().padLeft(2, '0')}/${hireDate.day.toString().padLeft(2, '0')}';

  String? get formattedTerminationDate {
    if (terminationDate == null) return null;
    return '${terminationDate!.year}/${terminationDate!.month.toString().padLeft(2, '0')}/${terminationDate!.day.toString().padLeft(2, '0')}';
  }

  String get formattedServiceDuration {
    final years = yearsOfService;
    final months = monthsOfService % 12;
    final days = serviceDuration.inDays % 30;
    final parts = <String>[];
    if (years > 0) parts.add('$years سنة');
    if (months > 0) parts.add('$months شهر');
    if (days > 0 || parts.isEmpty) parts.add('$days يوم');
    return parts.join(' و ');
  }

  String get employmentStatus {
    if (!isActive) return 'filter_inactive'.tr();
    if (isTerminated) return 'tr_local_84b140'.tr();
    return 'filter_active'.tr();
  }

  String get employmentTypeAr {
    switch (employmentType?.toLowerCase()) {
      case 'full_time':
      case 'دوام كامل':
        return 'full_time'.tr();
      case 'part_time':
      case 'دوام جزئي':
        return 'partTime'.tr();
      case 'contract':
      case 'عقد':
        return 'contract'.tr();
      case 'temporary':
      case 'مؤقت':
        return 'temporary'.tr();
      case 'intern':
      case 'تدريب':
        return 'intern'.tr();
      default:
        return employmentType ?? 'not_specified'.tr();
    }
  }

  bool get hasUserAccount => userId != null && userId!.isNotEmpty;
  bool get hasParty => partyId != null && partyId!.isNotEmpty;
  String get displayBranch => branchName ?? 'not_specified'.tr();

  String get bankInfo {
    if (bankName == null && bankAccountNumber == null) return 'not_specified'.tr();
    final parts = <String>[];
    if (bankName != null && bankName!.isNotEmpty) parts.add(bankName!);
    if (bankAccountNumber != null && bankAccountNumber!.isNotEmpty) {
      parts.add('حساب: $bankAccountNumber');
    }
    if (bankIban != null && bankIban!.isNotEmpty) parts.add('IBAN: $bankIban');
    return parts.join(' | ');
  }

  // ============================================================
  // 🏭 fromJson
  // ============================================================
  factory EmployeeModel.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? partyJson = json['party'] as Map<String, dynamic>?;

    if (partyJson == null) {
      final firstName = json['first_name'] as String? ?? 'موظف';
      final lastName = json['last_name'] as String?;
      partyJson = {
        'id': json['party_id'] ?? '',
        'company_id': json['company_id'] ?? '',
        'party_type': 'employee',
        'roles': ['employee'],
        'code': 'EMP-${json['code'] ?? ''}',
        'first_name': firstName,
        'last_name': lastName,
        'full_name': '$firstName ${lastName ?? ''}'.trim(),
        'email': json['email'],
        'phone': json['phone'],
        'mobile': json['mobile'],
        'address': json['address'],
        'city': json['city'],
        'country': json['country'],
        'is_active': json['is_active'] ?? true,
        'created_at': json['created_at'] ?? DateTime.now().toIso8601String(),
        'updated_at': json['updated_at'] ?? DateTime.now().toIso8601String(),
      };
    }

    return EmployeeModel(
      id: json['id'],
      companyId: json['company_id'] ?? '',
      userId: json['user_id'],
      branchId: json['branch_id'],
      partyId: json['party_id'],
      emergencyContactName: json['emergency_contact_name'],
      emergencyContactPhone: json['emergency_contact_phone'],
      code: json['code'] ?? '',
      jobTitle: json['job_title'],
      department: json['department'],
      employmentType: json['employment_type'],
      hireDate: DateTime.tryParse(json['hire_date'] ?? '') ?? DateTime.now(),
      terminationDate: json['termination_date'] != null
          ? DateTime.tryParse(json['termination_date'])
          : null,
      salary: (json['salary'] as num?)?.toDouble(),
      salaryCurrency: json['salary_currency'],
      allowances: (json['allowances'] as num?)?.toDouble(),
      bankName: json['bank_name'],
      bankAccountNumber: json['bank_account_number'],
      bankIban: json['bank_iban'],
      notes: json['notes'],
      isActive: json['is_active'] ?? true,
      createdBy: json['created_by'],
      updatedBy: json['updated_by'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      salaryAccountId: json['salary_account_id'],
      advanceAccountId: json['advance_account_id'],
      payableAccountId: json['payable_account_id'],
      branchName: json['branch_name'] ?? json['company_branches']?['name'],
      branchCode: json['branch_code'] ?? json['company_branches']?['code'],
      party: PartyModel.fromJson(partyJson),
    );
  }

  // ============================================================
  // 📦 toJson
  // ============================================================
  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'user_id': userId,
      'branch_id': branchId,
      'party_id': partyId,
      'emergency_contact_name': emergencyContactName,
      'emergency_contact_phone': emergencyContactPhone,
      'code': code,
      'job_title': jobTitle,
      'department': department,
      'employment_type': employmentType,
      'hire_date': hireDate.toIso8601String(),
      'termination_date': terminationDate?.toIso8601String(),
      'salary': salary,
      'salary_currency': salaryCurrency,
      'allowances': allowances,
      'bank_name': bankName,
      'bank_account_number': bankAccountNumber,
      'bank_iban': bankIban,
      'notes': notes,
      'is_active': isActive,
      'created_by': createdBy,
      'updated_by': updatedBy,
      'created_at': createdAt.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
      'salary_account_id': salaryAccountId,
      'advance_account_id': advanceAccountId,
      'payable_account_id': payableAccountId,
    };
  }

  // ============================================================
  // 📝 copyWith
  // ============================================================
  EmployeeModel copyWith({
    String? id,
    String? companyId,
    String? userId,
    String? branchId,
    String? partyId,
    String? emergencyContactName,
    String? emergencyContactPhone,
    String? code,
    String? jobTitle,
    String? department,
    String? employmentType,
    DateTime? hireDate,
    DateTime? terminationDate,
    double? salary,
    String? salaryCurrency,
    double? allowances,
    String? bankName,
    String? bankAccountNumber,
    String? bankIban,
    String? notes,
    bool? isActive,
    String? createdBy,
    String? updatedBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? salaryAccountId,
    String? advanceAccountId,
    String? payableAccountId,
    String? branchName,
    String? branchCode,
    PartyModel? party,
  }) {
    return EmployeeModel(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      userId: userId ?? this.userId,
      branchId: branchId ?? this.branchId,
      partyId: partyId ?? this.partyId,
      emergencyContactName: emergencyContactName ?? this.emergencyContactName,
      emergencyContactPhone:
          emergencyContactPhone ?? this.emergencyContactPhone,
      code: code ?? this.code,
      jobTitle: jobTitle ?? this.jobTitle,
      department: department ?? this.department,
      employmentType: employmentType ?? this.employmentType,
      hireDate: hireDate ?? this.hireDate,
      terminationDate: terminationDate ?? this.terminationDate,
      salary: salary ?? this.salary,
      salaryCurrency: salaryCurrency ?? this.salaryCurrency,
      allowances: allowances ?? this.allowances,
      bankName: bankName ?? this.bankName,
      bankAccountNumber: bankAccountNumber ?? this.bankAccountNumber,
      bankIban: bankIban ?? this.bankIban,
      notes: notes ?? this.notes,
      isActive: isActive ?? this.isActive,
      createdBy: createdBy ?? this.createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      salaryAccountId: salaryAccountId ?? this.salaryAccountId,
      advanceAccountId: advanceAccountId ?? this.advanceAccountId,
      payableAccountId: payableAccountId ?? this.payableAccountId,
      branchName: branchName ?? this.branchName,
      branchCode: branchCode ?? this.branchCode,
      party: party ?? this.party,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is EmployeeModel && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'EmployeeModel(id: $id, code: $code, name: $fullName, partyId: $partyId)';
}
