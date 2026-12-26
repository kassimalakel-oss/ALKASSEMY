// lib/screens/products/smart_product_search_screen.dart
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../services/universal_product_service.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../utils/theme_helper.dart'; // ✅ استيراد ThemeHelper

class SmartProductSearchScreen extends StatefulWidget {
  const SmartProductSearchScreen({super.key});

  @override
  State<SmartProductSearchScreen> createState() =>
      _SmartProductSearchScreenState();
}

class _SmartProductSearchScreenState extends State<SmartProductSearchScreen> {
  final TextEditingController _controller = TextEditingController();
  final UniversalProductService _service = UniversalProductService();

  Timer? _debounce;
  List<Map<String, dynamic>> _results = [];
  bool _loading = false;

  void _onSearchChanged(String value) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();

    _debounce = Timer(const Duration(milliseconds: 400), () async {
      if (value.isEmpty) {
        if (mounted) setState(() => _results = []);
        return;
      }

      if (mounted) setState(() => _loading = true);
      final data = await _service.search(value);
      if (mounted) {
        setState(() {
          _results = data;
          _loading = false;
        });
      }
    });
  }

  Color _getColor(String? type) {
    switch (type) {
      case 'local':
        return Colors.green;
      case 'medicine':
        return Colors.red;
      case 'food':
        return Colors.orange;
      case 'electronics':
        return Colors.blue;
      case 'fashion':
        return Colors.purple;
      case 'cosmetics':
        return Colors.pink;
      default:
        return Colors.grey;
    }
  }

  IconData _getIcon(String? type) {
    switch (type) {
      case 'local':
        return Icons.storage;
      case 'medicine':
        return Icons.medication;
      case 'food':
        return Icons.restaurant;
      case 'electronics':
        return Icons.devices;
      case 'fashion':
        return Icons.checkroom;
      case 'cosmetics':
        return Icons.face;
      default:
        return Icons.inventory;
    }
  }

  String _getTypeName(String? type) {
    switch (type) {
      case 'local':
        return 'tr_local_45d0c2'.tr();
      case 'medicine':
        return 'tr_local_e7951f'.tr();
      case 'food':
        return 'tr_local_492a61'.tr();
      case 'electronics':
        return 'tr_local_cf59dc'.tr();
      case 'fashion':
        return 'tr_local_ec9b06'.tr();
      case 'cosmetics':
        return 'tr_local_39363b'.tr();
      default:
        return 'tr_local_bb7632'.tr();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('lbl_محرك_البحث_الذكي'.tr()),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _controller,
              onChanged: _onSearchChanged,
              autofocus: true,
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
              decoration: InputDecoration(
                hintText: 'searchProduct'.tr(),
                hintStyle:
                    TextStyle(color: isDark ? Colors.grey[500] : Colors.grey),
                prefixIcon:
                    Icon(Icons.search, color: isDark ? Colors.grey[400] : null),
                suffixIcon: _controller.text.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear,
                            color: isDark ? Colors.grey[400] : null),
                        onPressed: () {
                          _controller.clear();
                          setState(() => _results = []);
                        })
                    : null,
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                      color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: primaryColor, width: 2),
                ),
                filled: true,
                fillColor:
                    isDark ? const Color(0xFF2C2C2C) : Colors.grey.shade50,
              ),
            ),
          ),
          if (_loading) LinearProgressIndicator(color: primaryColor),
          if (_results.isEmpty && _controller.text.isNotEmpty && !_loading)
            Expanded(
                child: Center(
                    child: Text('filter_no_results'.tr(),
                        style: TextStyle(
                            color: isDark ? Colors.grey[400] : Colors.grey)))),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _results.length,
              itemBuilder: (context, index) {
                final item = _results[index];
                final type = item['type'] ?? 'general';
                final typeColor = _getColor(type);

                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  elevation: isDark ? 2 : 1,
                  color: isDark ? ThemeHelper.darkCard : Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: typeColor,
                      child:
                          Icon(_getIcon(type), color: Colors.white, size: 20),
                    ),
                    title: Text(
                      item['name'] ?? 'lbl_غير_معروف'.tr(),
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    subtitle: Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                            color:
                                typeColor.withValues(alpha: isDark ? 0.3 : 0.1),
                            borderRadius: BorderRadius.circular(4)),
                        child: Text(_getTypeName(type),
                            style: TextStyle(fontSize: 10, color: typeColor)),
                      ),
                      const SizedBox(width: 8),
                      if (item['brand'] != null)
                        Expanded(
                            child: Text(
                          item['brand'],
                          style: TextStyle(
                              fontSize: 11,
                              color: isDark
                                  ? Colors.grey[400]
                                  : Colors.grey.shade600),
                          overflow: TextOverflow.ellipsis,
                        )),
                    ]),
                    trailing: Icon(Icons.arrow_forward_ios,
                        size: 16,
                        color: isDark ? Colors.grey[500] : Colors.grey),
                    onTap: () => Navigator.pop(context, item),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
