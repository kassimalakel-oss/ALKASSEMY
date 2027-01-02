import 'package:supabase_flutter/supabase_flutter.dart';

/// Company-scoped hierarchical product category directory.
class ProductCategoryService {
  ProductCategoryService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> getCategories(String companyId) async {
    final rows = await _client.from('product_categories')
      .select('id, company_id, parent_id, name, description, is_active, created_at, updated_at')
      .eq('company_id', companyId).eq('is_active', true).order('name');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<Map<String, dynamic>> createCategory({
    required String companyId, required String name, String? parentId,
  }) async {
    final normalized = name.trim().replaceAll(RegExp(r'\\s+'), ' ');
    if (normalized.isEmpty) throw ArgumentError('اسم المجموعة مطلوب');
    final row = await _client.from('product_categories').insert({
      'company_id': companyId, 'parent_id': parentId, 'name': normalized,
    }).select().single();
    return Map<String, dynamic>.from(row);
  }
}
