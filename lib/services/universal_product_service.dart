// lib/services/universal_product_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

class UniversalProductService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // ============================================================
  // 🔥 محرك البحث الموحد
  // ============================================================
  Future<List<Map<String, dynamic>>> search(String query) async {
    if (query.length < 2) return [];

    final results = <Map<String, dynamic>>[];
    final seen = <String>{};

    // 1️⃣ Local
    final local = await _searchLocal(query);
    for (var item in local) {
      item['type'] = 'local';
      item['score'] = _score(query, item['name'] ?? '');
      _addUnique(results, seen, item);
    }

    // 2️⃣ Food
    final food = await _searchOpenFoodFacts(query);
    for (var item in food) {
      item['type'] = 'food';
      item['score'] = _score(query, item['name'] ?? '');
      _addUnique(results, seen, item);
    }

    // 3️⃣ Medicine
    final medicine = await _searchOpenFDA(query);
    for (var item in medicine) {
      item['type'] = 'medicine';
      item['score'] = _score(query, item['name'] ?? '');
      _addUnique(results, seen, item);
    }

    // 🔥 ترتيب نهائي بالأعلى score
    results.sort((a, b) => (b['score'] as int).compareTo(a['score'] as int));

    return results;
  }

  // ============================================================
  // 📊 حساب درجة التطابق
  // ============================================================
  int _score(String query, String text) {
    final t = text.toLowerCase().trim();
    final q = query.toLowerCase().trim();

    if (t == q) return 100;
    if (t.startsWith(q)) return 90;
    if (t.contains(q)) return 70;
    if (t.contains(q.substring(0, q.length > 2 ? q.length ~/ 2 : 1))) return 40;
    return 10;
  }

  // ============================================================
  // 🛡️ منع التكرار
  // ============================================================
  void _addUnique(List<Map<String, dynamic>> list, Set<String> seen,
      Map<String, dynamic> item) {
    final key =
        (item['barcode'] ?? item['name'] ?? '').toString().toLowerCase().trim();

    if (key.isEmpty || seen.contains(key)) return;

    seen.add(key);
    list.add(item);
  }

  // ============================================================
  // 🔍 Supabase Local
  // ============================================================
  Future<List<Map<String, dynamic>>> _searchLocal(String query) async {
    try {
      final safeQuery = query.replaceAll('%', '').trim();
      final response = await _supabase
          .from('global_products')
          .select()
          .or('name.ilike.%$safeQuery%,name_ar.ilike.%$safeQuery%,barcode.ilike.%$safeQuery%')
          .order('usage_count', ascending: false)
          .limit(10);

      return List<Map<String, dynamic>>.from(response);
    } catch (_) {
      return [];
    }
  }

  // ============================================================
  // 🍔 OpenFoodFacts API
  // ============================================================
  Future<List<Map<String, dynamic>>> _searchOpenFoodFacts(String query) async {
    try {
      final url = Uri.parse(
        'https://world.openfoodfacts.org/cgi/search.pl?search_terms=$query&search_simple=1&action=process&json=1&page_size=5',
      );

      final response = await http.get(url);

      if (response.statusCode != 200) return [];

      final data = json.decode(response.body);
      final products = data['products'] as List;

      return products.map((p) {
        return {
          'name': p['product_name'] ?? '',
          'barcode': p['code'] ?? '',
          'image_url': p['image_url'] ?? '',
          'brand': p['brands'] ?? '',
          'category': p['categories'] ?? '',
        };
      }).toList();
    } catch (_) {
      return [];
    }
  }

  // ============================================================
  // 💊 OpenFDA API
  // ============================================================
  Future<List<Map<String, dynamic>>> _searchOpenFDA(String query) async {
    try {
      final url = Uri.parse(
        'https://api.fda.gov/drug/label.json?search=openfda.brand_name:$query&limit=5',
      );

      final response = await http.get(url);

      if (response.statusCode != 200) return [];

      final data = json.decode(response.body);
      final results = data['results'] as List;

      return results.map((r) {
        final openfda = r['openfda'] ?? {};

        return {
          'name': _safeFirst(openfda['brand_name']) ??
              _safeFirst(openfda['generic_name']) ??
              'Unknown',
          'barcode': r['product_ndc'] ?? '',
          'brand': _safeFirst(openfda['manufacturer_name']),
          'category': 'medicine',
        };
      }).toList();
    } catch (_) {
      return [];
    }
  }

  // ============================================================
  // 🛠️ Helper
  // ============================================================
  String? _safeFirst(dynamic value) {
    if (value is List && value.isNotEmpty) return value.first.toString();
    if (value is String) return value;
    return null;
  }
}
