import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../../models/zakat/zakat_profile.dart';

class ZakatService {
  final SupabaseClient _client = SupabaseConfig.client;
  Future<List<ZakatProfile>> getProfiles(String companyId) async {
    final response = await _client.rpc('get_company_zakat_profiles', params: {'p_company_id': companyId});
    if (response is! List) return const [];
    return response.whereType<Map>().map((row) => ZakatProfile.fromJson(Map<String, dynamic>.from(row))).toList(growable: false);
  }
  Future<String> createProfile(ZakatProfile profile) async {
    final response = await _client.rpc('create_company_zakat_profile', params: {'p_profile': profile.toJson()});
    if (response == null || response.toString().isEmpty) throw StateError('zakat_profile_create_failed');
    return response.toString();
  }
  Future<List<Map<String, dynamic>>> getCalculations(String companyId) async {
    final response = await _client.rpc('get_company_zakat_calculations', params: {'p_company_id': companyId});
    if (response is! List) return const [];
    return response.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList(growable: false);
  }
  Future<void> reviewProfile({required String companyId, required String profileId, required String decision, required String notes}) async {
    await _client.rpc('review_company_zakat_profile', params: {
      'p_company_id': companyId,
      'p_profile_id': profileId,
      'p_decision': decision,
      'p_notes': notes,
    });
  }

  Future<void> reviewCalculation({required String companyId, required String calculationId, required String notes}) async {
    await _client.rpc('review_company_zakat_calculation', params: {
      'p_company_id': companyId,
      'p_calculation_id': calculationId,
      'p_notes': notes,
    });
  }

  Future<void> approveCalculation({required String companyId, required String calculationId, required String notes}) async {
    await _client.rpc('approve_company_zakat_calculation', params: {
      'p_company_id': companyId,
      'p_calculation_id': calculationId,
      'p_notes': notes,
    });
  }

  Future<Map<String, dynamic>> getSourceCatalog({
    required String companyId,
    required String profileId,
    required DateTime asOf,
  }) async {
    final response = await _client.rpc('get_company_zakat_source_catalog', params: {
      'p_company_id': companyId,
      'p_profile_id': profileId,
      'p_as_of': asOf.toIso8601String().split('T').first,
    });
    if (response is! Map) throw StateError('zakat_source_catalog_invalid');
    return Map<String, dynamic>.from(response);
  }

  Future<int> saveSourceClassifications({
    required String companyId,
    required String profileId,
    required List<Map<String, dynamic>> items,
  }) async {
    final response = await _client.rpc('save_company_zakat_source_classifications', params: {
      'p_company_id': companyId,
      'p_profile_id': profileId,
      'p_items': items,
    });
    return (response as num).toInt();
  }

  Future<Map<String, dynamic>> getSourceSnapshot({
    required String companyId,
    required String profileId,
    required DateTime asOf,
  }) async {
    final response = await _client.rpc('get_company_zakat_source_snapshot', params: {
      'p_company_id': companyId,
      'p_profile_id': profileId,
      'p_as_of': asOf.toIso8601String().split('T').first,
    });
    if (response is! Map) throw StateError('zakat_source_snapshot_invalid');
    return Map<String, dynamic>.from(response);
  }

  Future<List<Map<String, dynamic>>> getUnassignedPartyLines({
    required String companyId,
    required DateTime asOf,
  }) async {
    final response = await _client.rpc('get_company_zakat_unassigned_party_lines', params: {
      'p_company_id': companyId,
      'p_as_of': asOf.toIso8601String().split('T').first,
    });
    if (response is! List) return const [];
    return response.whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<void> assignPartyToJournalLine({
    required String companyId,
    required String journalDetailId,
    required String partyId,
    required String partyType,
    required String reason,
  }) async {
    await _client.rpc('assign_company_zakat_journal_party', params: {
      'p_company_id': companyId,
      'p_journal_detail_id': journalDetailId,
      'p_party_id': partyId,
      'p_party_type': partyType,
      'p_reason': reason,
    });
  }

  Future<List<Map<String, dynamic>>> getPayments(String companyId) async {
    final response = await _client.rpc('get_company_zakat_payments', params: {
      'p_company_id': companyId,
      'p_calculation_id': null,
    });
    if (response is! List) return const [];
    return response.whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> getAvailablePaymentVouchers(String companyId) async {
    final response = await _client.rpc(
      'get_company_zakat_available_payment_vouchers',
      params: {'p_company_id': companyId},
    );
    if (response is! List) return const [];
    return response.whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<String> recordPayment({
    required String companyId,
    required String calculationId,
    required String voucherId,
    String? notes,
  }) async {
    final response = await _client.rpc('record_company_zakat_payment', params: {
      'p_company_id': companyId,
      'p_calculation_id': calculationId,
      'p_voucher_id': voucherId,
      'p_notes': notes,
    });
    if (response == null || response.toString().isEmpty) {
      throw StateError('zakat_payment_record_failed');
    }
    return response.toString();
  }

  Future<String> createCalculationFromSources({
    required String companyId,
    required String profileId,
    required DateTime periodStart,
    required DateTime periodEnd,
    required DateTime calculationDate,
    required bool isHawlComplete,
    double? nisabExchangeRate,
  }) async {
    final response = await _client.rpc('create_company_zakat_calculation_from_sources', params: {
      'p_company_id': companyId,
      'p_profile_id': profileId,
      'p_period_start': periodStart.toIso8601String().split('T').first,
      'p_period_end': periodEnd.toIso8601String().split('T').first,
      'p_calculation_date': calculationDate.toIso8601String().split('T').first,
      'p_nisab_exchange_rate': nisabExchangeRate,
      'p_is_hawl_complete': isHawlComplete,
    });
    if (response == null || response.toString().isEmpty) {
      throw StateError('zakat_calculation_create_failed');
    }
    return response.toString();
  }


}
