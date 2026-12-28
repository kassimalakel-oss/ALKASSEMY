import '../../models/party_model.dart';
import '../../services/party_service.dart';

class AIPartyResolution {
  final PartyModel? party;
  final String? error;
  final List<Map<String, dynamic>> candidates;

  const AIPartyResolution({
    this.party,
    this.error,
    this.candidates = const [],
  });

  bool get success => party?.id != null && party!.id!.isNotEmpty;
  String? get id => party?.id;
  String? get name => party?.fullName;
}

class AIPartyResolver {
  static String _normalize(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  static Future<AIPartyResolution> resolve({
    required PartyService service,
    required String companyId,
    required String query,
    required String entityLabel,
    String? role,
  }) async {
    final normalizedQuery = _normalize(query);
    if (normalizedQuery.isEmpty) {
      return AIPartyResolution(error: 'اسم $entityLabel مطلوب.');
    }

    final matches = await service.searchParties(
      companyId,
      query.trim(),
      role: role,
    );
    if (matches.isEmpty) {
      return AIPartyResolution(
        error: 'لم أعثر على $entityLabel باسم "$query". لم يتم تنفيذ العملية.',
      );
    }

    if (matches.length == 1) {
      return AIPartyResolution(party: matches.single);
    }

    final exactMatches = matches.where((party) {
      return _normalize(party.fullName) == normalizedQuery ||
          _normalize(party.code) == normalizedQuery;
    }).toList();

    if (exactMatches.length == 1) {
      return AIPartyResolution(party: exactMatches.single);
    }

    return AIPartyResolution(
      error: 'يوجد أكثر من $entityLabel مطابق. حدّد الاسم الكامل أو رمز الجهة.',
      candidates: matches.take(8).map((party) => {
        'id': party.id,
        'name': party.fullName,
        'code': party.code,
      }).toList(),
    );
  }
}
