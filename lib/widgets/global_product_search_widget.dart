// lib/widgets/global_product_search_widget.dart
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../services/global_product_service.dart';

import 'package:easy_localization/easy_localization.dart';
class GlobalProductSearchWidget extends StatefulWidget {
  final Function(Map<String, dynamic>) onProductSelected;

  const GlobalProductSearchWidget({super.key, required this.onProductSelected});

  @override
  State<GlobalProductSearchWidget> createState() =>
      _GlobalProductSearchWidgetState();
}

class _GlobalProductSearchWidgetState extends State<GlobalProductSearchWidget> {
  final TextEditingController _searchController = TextEditingController();
  final GlobalProductService _globalService = GlobalProductService();

  List<Map<String, dynamic>> _results = [];
  bool _isSearching = false;
  Timer? _debounce;

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();

    _debounce = Timer(const Duration(milliseconds: 400), () async {
      if (query.isEmpty) {
        if (mounted) {
          setState(() {
            _results = [];
            _isSearching = false;
          });
        }
        return;
      }

      if (mounted) setState(() => _isSearching = true);

      try {
        final results = await _globalService.search(query: query);
        if (mounted) setState(() => _results = results);
      } catch (e) {
        debugPrint('Search error: $e');
      } finally {
        if (mounted) setState(() => _isSearching = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SettingsProvider>(
      builder: (context, sp, child) {
        return Column(children: [
          TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: 'lbl_بحث_عالمي_عن_منتج'.tr(),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _isSearching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2)))
                  : _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _results = []);
                          })
                      : null,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          if (_results.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10)
                ],
              ),
              constraints: const BoxConstraints(maxHeight: 300),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _results.length,
                itemBuilder: (context, index) {
                  final product = _results[index];
                  return ListTile(
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8)),
                      child: product['image_url'] != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(product['image_url'],
                                  fit: BoxFit.cover))
                          : Icon(Icons.inventory_2,
                              color: Colors.blue.shade700, size: 22),
                    ),
                    title: Text(product['name'] ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w500)),
                    subtitle: Row(children: [
                      if (product['brand'] != null)
                        Text(product['brand'],
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey.shade600)),
                      if (product['brand'] != null &&
                          product['category'] != null)
                        const Text(' • ', style: TextStyle(color: Colors.grey)),
                      if (product['category'] != null)
                        Text(product['category'],
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey.shade600)),
                    ]),
                    trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (product['avg_selling_price'] != null)
                            Text(
                                sp.formatMoney(
                                    (product['avg_selling_price'] as num)
                                        .toDouble()),
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green.shade700)),
                          if (product['usage_count'] != null)
                            Text('usage_count_label'.tr(args: [product['usage_count'].toString()]),
                                style: TextStyle(
                                    fontSize: 9, color: Colors.grey.shade500)),
                        ]),
                    onTap: () {
                      widget.onProductSelected(product);
                      _searchController.clear();
                      setState(() => _results = []);
                    },
                  );
                },
              ),
            ),
        ]);
      },
    );
  }
}
