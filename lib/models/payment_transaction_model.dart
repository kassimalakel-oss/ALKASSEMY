// lib/models/payment_transaction_model.dart
import 'package:material_ui/material_ui.dart';
import 'party_model.dart';
import 'period_model.dart';
import 'package:easy_localization/easy_localization.dart';
import 'cash_box_model.dart'; // 🆕 إضافة

class PaymentTransactionModel {
  final String? id;
  final String? paymentId;
  final String transactionNumber;
  final DateTime transactionDate;
  final String? partyId;
  final String paymentMethod;
  final String status;
  final double amount;
  final String currencyCode;
  final String? cardLastFour;
  final String? cardBrand;
  final String? cardHolderName;
  final String? bankName;
  final String? bankAccountNumber;
  final String? transferReference;
  final String? walletProvider;
  final String? walletAccount;
  final String? gatewayTransactionId;
  final String? gatewayResponse;
  final String? errorMessage;
  final String? ipAddress;
  final String? userAgent;
  final String? branchId;
  final DateTime createdAt;
  final DateTime updatedAt;

  // بيانات إضافية من العلاقات
  final PartyModel? party;

  // ✅ ربط الفترة المالية
  final String? periodId;
  final PeriodModel? period;
  final String? periodName;

  // 🆕 ربط الصندوق
  final String? cashBoxId;
  final CashBoxModel? cashBox;
  final String? cashBoxName;

  PaymentTransactionModel({
    this.id,
    this.paymentId,
    required this.transactionNumber,
    required this.transactionDate,
    this.partyId,
    required this.paymentMethod,
    required this.status,
    required this.amount,
    this.currencyCode = 'SAR',
    this.cardLastFour,
    this.cardBrand,
    this.cardHolderName,
    this.bankName,
    this.bankAccountNumber,
    this.transferReference,
    this.walletProvider,
    this.walletAccount,
    this.gatewayTransactionId,
    this.gatewayResponse,
    this.errorMessage,
    this.ipAddress,
    this.userAgent,
    this.branchId,
    required this.createdAt,
    required this.updatedAt,
    this.party,
    // ✅ الفترة
    this.periodId,
    this.period,
    this.periodName,
    // 🆕 الصندوق
    this.cashBoxId,
    this.cashBox,
    this.cashBoxName,
  });

  factory PaymentTransactionModel.fromJson(Map<String, dynamic> json) {
    // ✅ استخراج معلومات الفترة
    final period = json['period'] as Map<String, dynamic>?;

    // 🆕 استخراج معلومات الصندوق
    final cashBox = json['cash_box'] as Map<String, dynamic>?;

    return PaymentTransactionModel(
      id: json['id'],
      paymentId: json['payment_id'],
      transactionNumber: json['transaction_number'] ?? '',
      transactionDate:
          DateTime.tryParse(json['transaction_date'] ?? '') ?? DateTime.now(),
      partyId: json['party_id'],
      paymentMethod: json['payment_method'] ?? '',
      status: json['status'] ?? 'pending',
      amount: (json['amount'] ?? 0).toDouble(),
      currencyCode: json['currency_code'] ?? 'SAR',
      cardLastFour: json['card_last_four'],
      cardBrand: json['card_brand'],
      cardHolderName: json['card_holder_name'],
      bankName: json['bank_name'],
      bankAccountNumber: json['bank_account_number'],
      transferReference: json['transfer_reference'],
      walletProvider: json['wallet_provider'],
      walletAccount: json['wallet_account'],
      gatewayTransactionId: json['gateway_transaction_id'],
      gatewayResponse: json['gateway_response'],
      errorMessage: json['error_message'],
      ipAddress: json['ip_address'],
      userAgent: json['user_agent'],
      branchId: json['branch_id'],
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      party: json['party'] != null ? PartyModel.fromJson(json['party']) : null,
      // ✅ الفترة
      periodId: json['period_id'] ?? period?['id'],
      period: period != null ? PeriodModel.fromJson(period) : null,
      periodName: json['period_name'] ?? period?['period_name'],
      // 🆕 الصندوق
      cashBoxId: json['cash_box_id'] ?? cashBox?['id'],
      cashBoxName: cashBox?['name_ar'] ?? cashBox?['name'],
      cashBox: cashBox != null ? CashBoxModel.fromJson(cashBox) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'payment_id': paymentId,
      'transaction_number': transactionNumber,
      'transaction_date': transactionDate.toIso8601String(),
      if (partyId != null) 'party_id': partyId,
      'payment_method': paymentMethod,
      'status': status,
      'amount': amount,
      'currency_code': currencyCode,
      'card_last_four': cardLastFour,
      'card_brand': cardBrand,
      'card_holder_name': cardHolderName,
      'bank_name': bankName,
      'bank_account_number': bankAccountNumber,
      'transfer_reference': transferReference,
      'wallet_provider': walletProvider,
      'wallet_account': walletAccount,
      'gateway_transaction_id': gatewayTransactionId,
      'gateway_response': gatewayResponse,
      'error_message': errorMessage,
      'ip_address': ipAddress,
      'user_agent': userAgent,
      'branch_id': branchId,
      'updated_at': DateTime.now().toIso8601String(),
      // ✅ الفترة
      if (periodId != null) 'period_id': periodId,
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
    };
  }

  // ============================================================
  // 📋 نسخة للتحديث
  // ============================================================

  Map<String, dynamic> toUpdateJson() {
    return {
      'payment_id': paymentId,
      'transaction_number': transactionNumber,
      'transaction_date': transactionDate.toIso8601String(),
      if (partyId != null) 'party_id': partyId,
      'payment_method': paymentMethod,
      'status': status,
      'amount': amount,
      'currency_code': currencyCode,
      'card_last_four': cardLastFour,
      'card_brand': cardBrand,
      'card_holder_name': cardHolderName,
      'bank_name': bankName,
      'bank_account_number': bankAccountNumber,
      'transfer_reference': transferReference,
      'wallet_provider': walletProvider,
      'wallet_account': walletAccount,
      'gateway_transaction_id': gatewayTransactionId,
      'gateway_response': gatewayResponse,
      'error_message': errorMessage,
      'ip_address': ipAddress,
      'user_agent': userAgent,
      'branch_id': branchId,
      'updated_at': DateTime.now().toIso8601String(),
      // ✅ الفترة
      if (periodId != null) 'period_id': periodId,
      // 🆕 الصندوق
      if (cashBoxId != null) 'cash_box_id': cashBoxId,
    };
  }

  // ============================================================
  // ✨ خصائص مساعدة
  // ============================================================

  /// هل لديه جهة مرتبطة؟
  bool get hasParty => partyId != null && partyId!.isNotEmpty;

  /// هل لديه فترة مرتبطة؟
  bool get hasPeriod => periodId != null && periodId!.isNotEmpty;

  /// 🆕 هل لديه صندوق مرتبط؟
  bool get hasCashBox => cashBoxId != null && cashBoxId!.isNotEmpty;

  /// اسم الجهة للعرض
  String get displayPartyName => party?.displayName ?? 'not_specified'.tr();

  /// اسم الفترة للعرض
  String get displayPeriodName {
    if (period != null) return period!.fullName;
    if (periodName != null && periodName!.isNotEmpty) return periodName!;
    return 'lbl_بدون_فترة'.tr();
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

  /// المبلغ منسق
  String get formattedAmount => amount.toStringAsFixed(2);

  // طرق الدفع
  static const String methodCash = 'cash';
  static const String methodCard = 'card';
  static const String methodBankTransfer = 'bank_transfer';
  static const String methodMobileWallet = 'mobile_wallet';

  // حالات الدفع
  static const String statusPending = 'pending';
  static const String statusSuccess = 'success';
  static const String statusFailed = 'failed';
  static const String statusRefunded = 'refunded';

  String get paymentMethodName {
    switch (paymentMethod) {
      case methodCash:
        return 'cash'.tr();
      case methodCard:
        return 'creditCard'.tr();
      case methodBankTransfer:
        return '_pdf_dynamic_label_0172'.tr();
      case methodMobileWallet:
        return 'tr_local_52d3cb'.tr();
      default:
        return paymentMethod;
    }
  }

  String get statusName {
    switch (status) {
      case statusPending:
        return '_pdf_dynamic_label_0330'.tr();
      case statusSuccess:
        return 'tr_local_655b17'.tr();
      case statusFailed:
        return 'tr_local_200fd0'.tr();
      case statusRefunded:
        return 'tr_local_96404b'.tr();
      default:
        return status;
    }
  }

  Color get statusColor {
    switch (status) {
      case statusPending:
        return Colors.orange;
      case statusSuccess:
        return Colors.green;
      case statusFailed:
        return Colors.red;
      case statusRefunded:
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  IconData get paymentMethodIcon {
    switch (paymentMethod) {
      case methodCash:
        return Icons.money;
      case methodCard:
        return Icons.credit_card;
      case methodBankTransfer:
        return Icons.account_balance;
      case methodMobileWallet:
        return Icons.phone_android;
      default:
        return Icons.payment;
    }
  }

  bool get isSuccess => status == statusSuccess;
  bool get isPending => status == statusPending;
  bool get isFailed => status == statusFailed;

  // ============================================================
  // 📅 تنسيق التاريخ
  // ============================================================

  String get formattedDate {
    return '${transactionDate.year}-${transactionDate.month.toString().padLeft(2, '0')}-${transactionDate.day.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // 📝 نسخة من المعاملة
  // ============================================================

  PaymentTransactionModel copyWith({
    String? id,
    String? paymentId,
    String? transactionNumber,
    DateTime? transactionDate,
    String? partyId,
    String? paymentMethod,
    String? status,
    double? amount,
    String? currencyCode,
    String? cardLastFour,
    String? cardBrand,
    String? cardHolderName,
    String? bankName,
    String? bankAccountNumber,
    String? transferReference,
    String? walletProvider,
    String? walletAccount,
    String? gatewayTransactionId,
    String? gatewayResponse,
    String? errorMessage,
    String? ipAddress,
    String? userAgent,
    String? branchId,
    DateTime? createdAt,
    DateTime? updatedAt,
    PartyModel? party,
    // ✅ الفترة
    String? periodId,
    PeriodModel? period,
    String? periodName,
    // 🆕 الصندوق
    String? cashBoxId,
    CashBoxModel? cashBox,
    String? cashBoxName,
  }) {
    return PaymentTransactionModel(
      id: id ?? this.id,
      paymentId: paymentId ?? this.paymentId,
      transactionNumber: transactionNumber ?? this.transactionNumber,
      transactionDate: transactionDate ?? this.transactionDate,
      partyId: partyId ?? this.partyId,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      status: status ?? this.status,
      amount: amount ?? this.amount,
      currencyCode: currencyCode ?? this.currencyCode,
      cardLastFour: cardLastFour ?? this.cardLastFour,
      cardBrand: cardBrand ?? this.cardBrand,
      cardHolderName: cardHolderName ?? this.cardHolderName,
      bankName: bankName ?? this.bankName,
      bankAccountNumber: bankAccountNumber ?? this.bankAccountNumber,
      transferReference: transferReference ?? this.transferReference,
      walletProvider: walletProvider ?? this.walletProvider,
      walletAccount: walletAccount ?? this.walletAccount,
      gatewayTransactionId: gatewayTransactionId ?? this.gatewayTransactionId,
      gatewayResponse: gatewayResponse ?? this.gatewayResponse,
      errorMessage: errorMessage ?? this.errorMessage,
      ipAddress: ipAddress ?? this.ipAddress,
      userAgent: userAgent ?? this.userAgent,
      branchId: branchId ?? this.branchId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      party: party ?? this.party,
      periodId: periodId ?? this.periodId,
      period: period ?? this.period,
      periodName: periodName ?? this.periodName,
      cashBoxId: cashBoxId ?? this.cashBoxId,
      cashBox: cashBox ?? this.cashBox,
      cashBoxName: cashBoxName ?? this.cashBoxName,
    );
  }

  // ============================================================
  // 📊 التحويل إلى Map للعرض
  // ============================================================

  Map<String, dynamic> toDisplayMap() {
    return {
      'id': id,
      'transactionNumber': transactionNumber,
      'transactionDate': formattedDate,
      'partyName': displayPartyName,
      'paymentMethod': paymentMethodName,
      'status': statusName,
      'amount': formattedAmount,
      'periodName': displayPeriodName,
      'hasPeriod': hasPeriod,
      // 🆕 الصندوق
      'cashBoxId': cashBoxId,
      'cashBoxName': displayCashBoxName,
      'hasCashBox': hasCashBox,
    };
  }

  @override
  String toString() {
    return 'PaymentTransactionModel(id: $id, number: $transactionNumber, partyId: $partyId, amount: $amount, status: $status, periodId: $periodId, cashBoxId: $cashBoxId)';
  }
}
