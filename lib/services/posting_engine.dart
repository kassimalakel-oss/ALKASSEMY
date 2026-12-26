// lib/services/posting_engine.dart

import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import 'period_service.dart';

import 'package:easy_localization/easy_localization.dart';
/// نموذج سطر القيد
class PostingLine {
  final String accountId;
  final double debit;
  final double credit;
  final String? description;
  final String? cashBoxId;
  final String? partyId;
  final String? partyType;
  final String? currencyCode;
  final double? exchangeRate;

  PostingLine({
    required this.accountId,
    this.debit = 0,
    this.credit = 0,
    this.description,
    this.cashBoxId,
    this.partyId,
    this.partyType,
    this.currencyCode,
    this.exchangeRate,
  });

  Map<String, dynamic> toJson() => {
        'account_id': accountId,
        'debit': debit,
        'credit': credit,
        'description': description,
        'cash_box_id': cashBoxId,
        'party_id': partyId,
        'party_type': partyType,
        if (currencyCode != null) 'currency_code': currencyCode,
        if (exchangeRate != null) 'exchange_rate': exchangeRate,
      };
}

/// طلب ترحيل قيد
class PostingRequest {
  final String companyId;
  final DateTime date;
  final String description;
  final String? reference;
  final String createdBy;
  final List<PostingLine> lines;
  final String entryType;
  final String? periodId;
  final String currencyCode;
  final double exchangeRate;
  final String? cashBoxId;
  final String? costCenterId;
  final String? branchId;
  final String? partyId;
  final String idempotencyKey;

  PostingRequest({
    required this.companyId,
    required this.date,
    required this.description,
    this.reference,
    required this.createdBy,
    required this.lines,
    this.entryType = 'MANUAL',
    this.periodId,
    this.currencyCode = 'YER',
    this.exchangeRate = 1.0,
    this.cashBoxId,
    this.costCenterId,
    this.branchId,
    this.partyId,
    required this.idempotencyKey,
  });

  void validate() {
    if (lines.isEmpty) {
      throw ArgumentError('tr_local_1acc2f'.tr());
    }
    double d = 0, c = 0;
    for (final line in lines) {
      if (line.debit > 0 && line.credit > 0) {
        throw ArgumentError('tr_local_d33e6a'.tr());
      }
      d += line.debit;
      c += line.credit;
    }
    if ((d - c).abs() > 0.01) {
      throw ArgumentError(
        'القيد غير متوازن: مدين=$d دائن=$c',
      );
    }
    if (idempotencyKey.isEmpty) {
      throw ArgumentError('tr_local_f8744b'.tr());
    }
  }
}

/// نتيجة الترحيل
class PostingResult {
  final bool success;
  final String? entryId;
  final int? entryNumber;
  final bool duplicate;
  final String? error;

  PostingResult({
    required this.success,
    this.entryId,
    this.entryNumber,
    this.duplicate = false,
    this.error,
  });

  factory PostingResult.fromJson(Map<String, dynamic> json) => PostingResult(
        success: json['success'] == true,
        entryId: json['entry_id'],
        entryNumber: json['entry_number'],
        duplicate: json['duplicate'] == true,
        error: json['error'],
      );

  factory PostingResult.failure(String error) =>
      PostingResult(success: false, error: error);
}

/// المحرك المركزي للترحيل
class PostingEngine {
  final SupabaseClient _supabase = SupabaseConfig.client;

  static final PostingEngine _instance = PostingEngine._internal();
  factory PostingEngine() => _instance;
  PostingEngine._internal();

  Future<PostingResult> post(PostingRequest request) async {
    try {
      request.validate();

      // Resolve the accounting period centrally for every posting path.
      // Never reopen a closed period automatically; the database revalidates
      // company ownership, date coverage, and open status atomically.
      String? periodId = request.periodId;
      if (periodId == null || periodId.trim().isEmpty) {
        final periodService = PeriodService();
        // Reuse an existing period even when closed so the database can reject
        // the posting explicitly; never create an overlapping replacement.
        final existingPeriod = await periodService.getPeriodByDate(
          request.companyId,
          request.date,
          includeClosed: true,
        );
        if (existingPeriod != null) {
          periodId = existingPeriod.id;
        } else {
          final period = await periodService.getOrCreatePeriod(
            companyId: request.companyId,
            date: request.date,
            autoCreate: true,
            autoOpenClosed: false,
          );
          periodId = period?.id;
        }
      }

      final result = await _supabase.rpc('post_manual_journal_entry_v1', params: {
        'p_company_id': request.companyId,
        'p_period_id': periodId,
        'p_date': _dateStr(request.date),
        'p_description': request.description,
        'p_reference': request.reference,
        'p_created_by': request.createdBy.isEmpty || request.createdBy == 'system'
            ? _supabase.auth.currentUser?.id
            : request.createdBy,
        'p_entry_type': request.entryType,
        'p_details': request.lines.map((l) => l.toJson()).toList(),
        'p_currency_code': request.currencyCode,
        'p_exchange_rate': request.exchangeRate,
        'p_cash_box_id': request.cashBoxId,
        'p_cost_center_id': request.costCenterId,
        'p_branch_id': request.branchId,
        'p_party_id': request.partyId,
        'p_idempotency_key': request.idempotencyKey,
      });

      return PostingResult.fromJson(result as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      return PostingResult.failure(e.message);
    } catch (e) {
      return PostingResult.failure(e.toString());
    }
  }

  String _dateStr(DateTime d) => d.toIso8601String().split('T').first;
}
