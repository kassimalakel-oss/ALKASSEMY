import '../../models/product_model.dart';
import '../../services/product_service.dart';

class AIProductResolution {
  final ProductModel? product;
  final String? error;
  final List<Map<String, dynamic>> candidates;

  const AIProductResolution({
    this.product,
    this.error,
    this.candidates = const [],
  });

  bool get success => product?.id != null && product!.id!.isNotEmpty;
}

class AIProductResolver {
  static String _normalize(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  static Future<AIProductResolution> resolve({
    required ProductService service,
    required String companyId,
    required String query,
  }) async {
    final normalizedQuery = _normalize(query);
    if (normalizedQuery.isEmpty) {
      return const AIProductResolution(error: 'اسم المنتج أو رمزه مطلوب.');
    }

    final matches = await service.searchProducts(companyId, query.trim());
    if (matches.isEmpty) {
      return AIProductResolution(
        error: 'لم أعثر على منتج باسم "$query". لم يتم تنفيذ العملية.',
      );
    }
    if (matches.length == 1) {
      return AIProductResolution(product: matches.single);
    }

    final exactMatches = matches.where((product) {
      return _normalize(product.displayName) == normalizedQuery ||
          _normalize(product.code) == normalizedQuery;
    }).toList();
    if (exactMatches.length == 1) {
      return AIProductResolution(product: exactMatches.single);
    }

    return AIProductResolution(
      error: 'يوجد أكثر من منتج مطابق. حدّد الاسم الكامل أو رمز المنتج.',
      candidates: matches.take(8).map((product) => {
        'id': product.id,
        'name': product.displayName,
        'code': product.code,
      }).toList(),
    );
  }
}
