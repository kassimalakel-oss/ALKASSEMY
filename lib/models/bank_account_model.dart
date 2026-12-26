import 'package:easy_localization/easy_localization.dart';
class BankAccount {
  int? id;
  String accountName;
  String bankName;
  String accountNumber;
  String iban;
  String currency;
  double openingBalance;
  double currentBalance;
  String accountType; // checking, savings, credit_card
  bool isActive;
  Map<String, dynamic>? integrationSettings; // API keys, webhook URL, etc
  DateTime? lastSyncedAt;
  DateTime createdAt;
  DateTime? updatedAt;

  BankAccount({
    this.id,
    required this.accountName,
    required this.bankName,
    required this.accountNumber,
    required this.iban,
    required this.currency,
    this.openingBalance = 0,
    this.currentBalance = 0,
    this.accountType = 'checking',
    this.isActive = true,
    this.integrationSettings,
    this.lastSyncedAt,
    required this.createdAt,
    this.updatedAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'accountName': accountName,
      'bankName': bankName,
      'accountNumber': accountNumber,
      'iban': iban,
      'currency': currency,
      'openingBalance': openingBalance,
      'currentBalance': currentBalance,
      'accountType': accountType,
      'isActive': isActive,
      'integrationSettings': integrationSettings,
      'lastSyncedAt': lastSyncedAt?.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  String get accountTypeAr {
    switch (accountType) {
      case 'checking':
        return 'tr_local_9cd648'.tr();
      case 'savings':
        return 'tr_local_651744'.tr();
      case 'credit_card':
        return 'creditCard'.tr();
      default:
        return accountType;
    }
  }
}
