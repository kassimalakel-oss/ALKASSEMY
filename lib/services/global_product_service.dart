// lib/services/global_product_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

class GlobalProductService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // ============================================================
  // 🔍 البحث المتقدم
  // ============================================================

  /// بحث عام في المنتجات العالمية
  Future<List<Map<String, dynamic>>> search({
    required String query,
    String? companyId,
    String? category,
    String? brand,
    int limit = 20,
  }) async {
    if (query.isEmpty) return [];

    try {
      // ✅ استخدام dynamic لتجنب مشاكل الأنواع مع PostgrestTransformBuilder
      dynamic dbQuery = _supabase
          .from('global_products')
          .select()
          .or('name.ilike.%$query%,name_ar.ilike.%$query%,barcode.ilike.%$query%,brand.ilike.%$query%')
          .order('usage_count', ascending: false)
          .limit(limit);

      if (category != null && category.isNotEmpty) {
        dbQuery = (dbQuery as dynamic).eq('category', category);
      }
      if (brand != null && brand.isNotEmpty) {
        dbQuery = (dbQuery as dynamic).eq('brand', brand);
      }

      final response = await dbQuery;
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      if (kDebugMode) print('❌ Global search error: $e');
      return [];
    }
  }

  /// بحث بالباركود
  Future<Map<String, dynamic>?> searchByBarcode(String barcode) async {
    try {
      final response = await _supabase
          .from('global_products')
          .select()
          .eq('barcode', barcode)
          .maybeSingle();

      return response;
    } catch (e) {
      if (kDebugMode) print('❌ Barcode search error: $e');
      return null;
    }
  }

  /// جلب المنتجات الأكثر استخداماً
  Future<List<Map<String, dynamic>>> getPopularProducts(
      {int limit = 10}) async {
    try {
      final response = await _supabase
          .from('global_products')
          .select()
          .order('usage_count', ascending: false)
          .limit(limit);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// جلب الفئات المتاحة
  Future<List<String>> getCategories() async {
    try {
      final response =
          await _supabase.from('global_products').select('category');

      final categories = <String>{};
      for (var item in response) {
        if (item['category'] != null &&
            item['category'].toString().isNotEmpty) {
          categories.add(item['category'].toString());
        }
      }
      return categories.toList()..sort();
    } catch (e) {
      return [];
    }
  }

  /// جلب العلامات التجارية
  Future<List<String>> getBrands() async {
    try {
      final response = await _supabase.from('global_products').select('brand');

      final brands = <String>{};
      for (var item in response) {
        if (item['brand'] != null && item['brand'].toString().isNotEmpty) {
          brands.add(item['brand'].toString());
        }
      }
      return brands.toList()..sort();
    } catch (e) {
      return [];
    }
  }

  // ============================================================
  // 💾 حفظ وتحديث
  // ============================================================

  /// إضافة منتج للقاعدة العالمية
  Future<Map<String, dynamic>?> addProduct({
    required String name,
    String? nameAr,
    String? barcode,
    String? description,
    String? category,
    String? brand,
    String? imageUrl,
    String? unit,
    double? avgPurchasePrice,
    double? avgSellingPrice,
    String? companyId,
    String? userId,
  }) async {
    try {
      if (barcode != null && barcode.isNotEmpty) {
        final existing = await searchByBarcode(barcode);
        if (existing != null) {
          await _incrementUsage(existing['id']);
          return existing;
        }
      }

      final response = await _supabase
          .from('global_products')
          .insert({
            'name': name,
            'name_ar': nameAr,
            'barcode': barcode,
            'description': description,
            'category': category,
            'brand': brand,
            'image_url': imageUrl,
            'unit': unit ?? 'piece',
            'avg_purchase_price': avgPurchasePrice ?? 0,
            'avg_selling_price': avgSellingPrice ?? 0,
            'source': 'manual',
            'usage_count': 1,
            'company_id': companyId,
            'created_by': userId,
          })
          .select()
          .single();

      return response;
    } catch (e) {
      if (kDebugMode) print('❌ Add global product error: $e');
      return null;
    }
  }

  /// زيادة عداد الاستخدام
  Future<void> _incrementUsage(String productId) async {
    try {
      await _supabase.rpc('increment_product_usage', params: {
        'p_product_id': productId,
      });
    } catch (e) {
      if (kDebugMode) print('❌ Increment usage error: $e');
    }
  }

  // ============================================================
  // 📊 سجل البحث
  // ============================================================

  /// تسجيل عملية بحث
  Future<void> logSearch({
    required String query,
    required String companyId,
    required String userId,
    int resultCount = 0,
    String? selectedProductId,
  }) async {
    try {
      await _supabase.from('search_history').insert({
        'query': query,
        'company_id': companyId,
        'user_id': userId,
        'result_count': resultCount,
        'selected_product_id': selectedProductId,
        'source': 'manual',
      });
    } catch (e) {
      if (kDebugMode) print('❌ Log search error: $e');
    }
  }

  /// جلب سجل البحث
  Future<List<Map<String, dynamic>>> getSearchHistory({
    required String companyId,
    int limit = 10,
  }) async {
    try {
      final response = await _supabase
          .from('search_history')
          .select('*, selected_product:selected_product_id(*)')
          .eq('company_id', companyId)
          .order('created_at', ascending: false)
          .limit(limit);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// جلب أكثر الكلمات بحثاً
  Future<List<Map<String, dynamic>>> getPopularSearches({
    required String companyId,
    int limit = 5,
  }) async {
    try {
      final response = await _supabase
          .from('search_history')
          .select('query')
          .eq('company_id', companyId)
          .order('created_at', ascending: false)
          .limit(100);

      final Map<String, int> queryCounts = {};
      for (var item in response) {
        final query = item['query'] as String;
        queryCounts[query] = (queryCounts[query] ?? 0) + 1;
      }

      final sorted = queryCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      return sorted
          .take(limit)
          .map((e) => {'query': e.key, 'count': e.value})
          .toList();
    } catch (e) {
      return [];
    }
  }
}
