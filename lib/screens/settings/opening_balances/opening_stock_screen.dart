// lib/screens/settings/opening_balances/opening_stock_screen.dart
// ============================================================
// 🔧 نسخة مُصحَّحة:
// 1. 🆕 زر عكس الرصيد المرحّل (كانت مقبرة — لا تعديل/حذف/عكس بعده)
//    عبر reversePostedOpeningStock المضافة للخدمة
// 2. 🔧 استدعاء مباشر للخدمات بدل Provider.of (الخدمات ليست
//    ChangeNotifier — كان سيرمي استثناء إن لم تكن مسجلة)
// 3. 🆕 createdBy من الجلسة في حوار الإضافة (أثر التدقيق)
// 4. 📌 دوال الحوار المعاد بناؤها (الملف الأصلي كان مقطوعاً)
// ============================================================
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../services/auth_service.dart';
import '../../../services/opening_stock_service.dart';
import '../../../services/product_service.dart';
import '../../../services/warehouse_service.dart';
import '../../../providers/settings_provider.dart';
import '../../../models/opening_stock_model.dart';
import '../../../models/product_model.dart';
import '../../../models/warehouse_model.dart';
import '../../../utils/theme_helper.dart';

class OpeningStockScreen extends StatefulWidget {
  const OpeningStockScreen({super.key});

  @override
  State<OpeningStockScreen> createState() => _OpeningStockScreenState();
}

class _OpeningStockScreenState extends State<OpeningStockScreen>
    with WidgetsBindingObserver {
  // قائمة الأرصدة
  List<OpeningStockModel> _stocks = [];
  List<ProductModel> _products = [];
  List<WarehouseModel> _warehouses = [];

  // متغيرات التحميل
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _companyId;
  String? _error;

  // متغيرات الإحصائيات
  double _totalValue = 0;
  int _postedCount = 0;
  int _unpostedCount = 0;

  // ============= متغيرات الترحيل =============
  int _currentPage = 1;
  int _pageSize = 20;
  bool _hasMore = true;
  int _totalPages = 0;
  int _totalRecords = 0;
  late ScrollController _scrollController;

  // ============= متغيرات الفلترة والبحث =============
  String? _searchQuery;
  bool _showOnlyUnposted = false;
  String? _filterWarehouseId;
  String? _filterProductId;

  // 🔧 خدمات مباشرة (ليست ChangeNotifier — لا Provider.of)
  final OpeningStockService _stockService = OpeningStockService();
  final ProductService _productService = ProductService();
  final WarehouseService _warehouseService = WarehouseService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollController = ScrollController();
    _scrollController.addListener(_onScroll);
    _loadData();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  // ============= دالة التمرير للترحيل =============
  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  // ============= تحميل البيانات الأولية =============
  Future<void> _loadData() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
      _currentPage = 1;
      _stocks = [];
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();

      if (_companyId == null || _companyId!.isEmpty) {
        if (mounted) {
          setState(() {
            _error = 'company_not_found'.tr();
            _isLoading = false;
          });
        }
        return;
      }

      // 🔧 استدعاء مباشر بدل Provider.of (الخدمات ليست ChangeNotifier)
      final results = await Future.wait([
        _stockService.getOpeningStockPaginated(
          _companyId!,
          page: 1,
          limit: _pageSize,
          search: _searchQuery,
          onlyUnposted: _showOnlyUnposted,
          warehouseId: _filterWarehouseId,
          productId: _filterProductId,
        ),
        _productService.getProducts(_companyId!),
        _warehouseService.getWarehouses(_companyId!),
        _stockService.getOpeningStockStats(_companyId!),
      ]);

      if (mounted) {
        setState(() {
          final paginatedData = results[0] as Map<String, dynamic>;
          _stocks = (paginatedData['data'] as List?)?.cast<OpeningStockModel>() ?? [];
          _currentPage = paginatedData['currentPage'] ?? 1;
          _totalPages = paginatedData['totalPages'] ?? 0;
          _totalRecords = paginatedData['totalRecords'] ?? 0;
          _hasMore = paginatedData['hasMore'] ?? false;

          _products = results[1] as List<ProductModel>;
          _warehouses = results[2] as List<WarehouseModel>;

          final stats = results[3] as Map<String, dynamic>;
          _totalValue = (stats['totalValue'] ?? 0).toDouble();
          _postedCount = (stats['postedCount'] ?? 0).toInt();
          _unpostedCount = (stats['unpostedCount'] ?? 0).toInt();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  // ============= تحميل المزيد من البيانات =============
  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore || _isLoading) return;

    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      final result = await _stockService.getOpeningStockPaginated(
        _companyId!,
        page: nextPage,
        limit: _pageSize,
        search: _searchQuery,
        onlyUnposted: _showOnlyUnposted,
        warehouseId: _filterWarehouseId,
        productId: _filterProductId,
      );

      if (mounted) {
        setState(() {
          final newStocks = (result['data'] as List?)?.cast<OpeningStockModel>() ?? [];
          _stocks.addAll(newStocks);
          _currentPage = result['currentPage'] ?? nextPage;
          _totalPages = result['totalPages'] ?? 0;
          _totalRecords = result['totalRecords'] ?? 0;
          _hasMore = result['hasMore'] ?? false;
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingMore = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('error_loading_more'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ============= تطبيق الفلاتر =============
  void _applyFilters({
    String? search,
    bool? onlyUnposted,
    String? warehouseId,
    String? productId,
  }) {
    setState(() {
      _searchQuery = search;
      _showOnlyUnposted = onlyUnposted ?? false;
      _filterWarehouseId = warehouseId;
      _filterProductId = productId;
      _currentPage = 1;
      _stocks = [];
      _hasMore = true;
    });
    _loadData();
  }

  // ============= عرض حوار الفلاتر =============
  void _showFilterDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (_) => FilterDialog(
        isDark: isDark,
        warehouses: _warehouses,
        products: _products,
        currentSearch: _searchQuery,
        currentOnlyUnposted: _showOnlyUnposted,
        currentWarehouseId: _filterWarehouseId,
        currentProductId: _filterProductId,
        onApply: _applyFilters,
        onReset: () {
          _applyFilters(
            search: null,
            onlyUnposted: false,
            warehouseId: null,
            productId: null,
          );
        },
      ),
    );
  }

  // ============= دوال مساعدة =============
  String _getStatusText(bool isPosted) {
    return isPosted ? 'posted'.tr() : 'unposted'.tr();
  }

  Color _getStatusColor(bool isPosted) {
    return isPosted ? Colors.green : Colors.orange;
  }

  IconData _getStatusIcon(bool isPosted) {
    return isPosted ? Icons.check_circle : Icons.pending;
  }

  // ============= إضافة رصيد =============
  void _addStock() async {
    if (_products.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('no_products'.tr()),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    if (_warehouses.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('no_warehouses'.tr()),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final result = await showDialog<OpeningStockModel>(
      context: context,
      builder: (_) => AddOpeningStockDialog(
        companyId: _companyId!,
        products: _products,
        warehouses: _warehouses,
        isDark: isDark,
      ),
    );

    if (result != null && mounted) {
      // 🔧 createdBy من الجلسة (أثر التدقيق — كان 'system' دائماً)
      final userId = Supabase.instance.client.auth.currentUser?.id;
      final withUser = result.copyWith(createdBy: userId);

      await _stockService.addOpeningStock(withUser);
      await _loadData();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('added_successfully'.tr()),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  // ============= ترحيل الرصيد =============
  Future<void> _postStock(OpeningStockModel stock) async {
    if (stock.isPosted) return;

    if (!mounted) return;

    final userId =
        Provider.of<AuthService>(context, listen: false).currentUser?.id;
    if (userId == null) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.green),
            const SizedBox(width: 8),
            Text(
              'confirm_post'.tr(),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            ),
          ],
        ),
        content: Text(
          '${'confirm_post_stock'.tr()}: ${stock.product?.displayName ?? 'product'.tr()}?',
          style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'cancel'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.check, size: 18),
            label: Text('post'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final ok = await _stockService.postOpeningStock(stock.id!, userId);

      if (ok && mounted) {
        await _loadData();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('posted_successfully'.tr()),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  // ============= 🆕 عكس رصيد مرحّل (كانت المقبرة) =============
  Future<void> _reverseStock(OpeningStockModel stock) async {
    if (!stock.isPosted) return;
    if (!mounted) return;

    final userId =
        Provider.of<AuthService>(context, listen: false).currentUser?.id;
    if (userId == null) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            const Icon(Icons.history, color: Colors.deepOrange),
            const SizedBox(width: 8),
            Text(
              'reverse_posted_stock'.tr(),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${'reverse_stock_confirm'.tr()}: ${stock.product?.displayName ?? 'product'.tr()}?',
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.deepOrange.withValues(alpha: isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline,
                      color: Colors.deepOrange, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'reverse_stock_warning'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? Colors.deepOrange[200]
                            : Colors.deepOrange[800],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'cancel'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.history, size: 18),
            label: Text('reverse'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepOrange,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirm == true && stock.id != null) {
      final ok = await _stockService.reversePostedOpeningStock(
        id: stock.id!,
        userId: userId,
      );

      if (mounted) {
        await _loadData();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ok
                ? 'reversed_successfully'.tr()
                : 'reverse_failed'.tr()),
            backgroundColor: ok ? Colors.green : Colors.red,
          ),
        );
      }
    }
  }

  // ============= حذف الرصيد =============
  Future<void> _deleteStock(OpeningStockModel stock) async {
    if (stock.isPosted) return;

    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Row(
          children: [
            const Icon(Icons.warning_amber, color: Colors.red, size: 28),
            const SizedBox(width: 8),
            Text(
              'confirm_delete'.tr(),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${'delete_stock_confirm'.tr()}: ${stock.product?.displayName ?? 'product'.tr()}?',
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Colors.red, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'delete_stock_warning'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.red[200] : Colors.red[800],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'cancel'.tr(),
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.delete, size: 18),
            label: Text('delete'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirm == true && stock.id != null && mounted) {
      await _stockService.deleteOpeningStock(stock.id!);
      await _loadData();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('deleted_successfully'.tr()),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  // ============= بناء الواجهة الرئيسية =============
  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    const sc = ThemeHelper.secondaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('opening_stock_title'.tr()),
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: Stack(
              children: [
                const Icon(Icons.filter_list, color: Colors.white),
                if (_searchQuery != null ||
                    _showOnlyUnposted ||
                    _filterWarehouseId != null ||
                    _filterProductId != null)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            onPressed: _showFilterDialog,
            tooltip: 'filter'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildErrorWidget(pc)
              : Column(
                  children: [
                    _buildStatsCard(settings, isDark, pc, sc),
                    Expanded(
                      child: _stocks.isEmpty
                          ? _buildEmptyWidget(isDark, pc)
                          : _buildStockList(settings, isDark, pc),
                    ),
                    if (_totalRecords > 0)
                      _buildPaginationFooter(settings, isDark, pc),
                  ],
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addStock,
        backgroundColor: pc,
        tooltip: 'add_stock'.tr(),
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  // ============= قائمة الأرصدة =============
  Widget _buildStockList(SettingsProvider settings, bool isDark, Color pc) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
      itemCount: _stocks.length + (_hasMore ? 1 : 0),
      itemBuilder: (_, i) {
        if (i >= _stocks.length) {
          return _buildLoadingMoreIndicator(isDark);
        }
        return _buildStockCard(_stocks[i], settings, isDark, pc);
      },
    );
  }

  // ============= مؤشر تحميل المزيد =============
  Widget _buildLoadingMoreIndicator(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Column(
          children: [
            const CircularProgressIndicator(strokeWidth: 2),
            const SizedBox(height: 8),
            Text(
              'loading_more'.tr(),
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============= شريط الترحيل السفلي =============
  Widget _buildPaginationFooter(
    SettingsProvider settings,
    bool isDark,
    Color pc,
  ) {
    final startIndex = ((_currentPage - 1) * _pageSize) + 1;
    final endIndex = (_currentPage * _pageSize) > _totalRecords
        ? _totalRecords
        : (_currentPage * _pageSize);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black26 : Colors.grey[200]!,
            blurRadius: 4,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              '${'showing'.tr()} $startIndex-$endIndex ${'of'.tr()} $_totalRecords',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: Icon(
                  Icons.chevron_left,
                  color: _currentPage > 1 ? pc : Colors.grey[400],
                ),
                onPressed: _currentPage > 1 ? _loadPreviousPage : null,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: pc.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: pc.withValues(alpha: 0.3)),
                ),
                child: Text(
                  '$_currentPage / $_totalPages',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: pc,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.chevron_right,
                  color: _hasMore ? pc : Colors.grey[400],
                ),
                onPressed: _hasMore ? _loadNextPage : null,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          Expanded(
            flex: 2,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _buildPageSizeDropdown(isDark, pc),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============= قائمة حجم الصفحة =============
  Widget _buildPageSizeDropdown(bool isDark, Color pc) {
    final List<int> pageSizes = [10, 20, 50, 100];

    return DropdownButton<int>(
      value: _pageSize,
      dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
      style: TextStyle(
        fontSize: 12,
        color: isDark ? Colors.white : Colors.black87,
      ),
      underline: Container(),
      icon: Icon(Icons.arrow_drop_down,
          color: isDark ? Colors.grey[400] : Colors.grey[600]),
      items: pageSizes.map((size) {
        return DropdownMenuItem<int>(
          value: size,
          child: Text('$size'),
        );
      }).toList(),
      onChanged: (newSize) {
        if (newSize != null && newSize != _pageSize) {
          setState(() {
            _pageSize = newSize;
            _currentPage = 1;
            _stocks = [];
            _hasMore = true;
          });
          _loadData();
        }
      },
    );
  }

  // ============= التنقل بين الصفحات =============
  Future<void> _loadPreviousPage() async {
    if (_currentPage <= 1) return;

    setState(() => _isLoading = true);

    try {
      final result = await _stockService.getOpeningStockPaginated(
        _companyId!,
        page: _currentPage - 1,
        limit: _pageSize,
        search: _searchQuery,
        onlyUnposted: _showOnlyUnposted,
        warehouseId: _filterWarehouseId,
        productId: _filterProductId,
      );

      if (mounted) {
        setState(() {
          _stocks = (result['data'] as List?)?.cast<OpeningStockModel>() ?? [];
          _currentPage = result['currentPage'] ?? (_currentPage - 1);
          _totalPages = result['totalPages'] ?? 0;
          _totalRecords = result['totalRecords'] ?? 0;
          _hasMore = result['hasMore'] ?? false;
          _isLoading = false;
        });
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('error_loading_page'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _loadNextPage() async {
    if (!_hasMore) return;

    if (_currentPage < _totalPages) {
      setState(() => _isLoading = true);

      try {
        final result = await _stockService.getOpeningStockPaginated(
          _companyId!,
          page: _currentPage + 1,
          limit: _pageSize,
          search: _searchQuery,
          onlyUnposted: _showOnlyUnposted,
          warehouseId: _filterWarehouseId,
          productId: _filterProductId,
        );

        if (mounted) {
          setState(() {
            _stocks = (result['data'] as List?)?.cast<OpeningStockModel>() ?? [];
            _currentPage = result['currentPage'] ?? (_currentPage + 1);
            _totalPages = result['totalPages'] ?? 0;
            _totalRecords = result['totalRecords'] ?? 0;
            _hasMore = result['hasMore'] ?? false;
            _isLoading = false;
          });
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('error_loading_page'.tr()),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } else {
      _loadMore();
    }
  }

  // ============= باقي دوال الواجهة =============
  Widget _buildErrorWidget(Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.red.shade300),
            const SizedBox(height: 16),
            Text(
              _error!,
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh),
              label: Text('retry'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: pc,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsCard(
    SettingsProvider settings,
    bool isDark,
    Color pc,
    Color sc,
  ) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [pc.withValues(alpha: 0.9), sc.withValues(alpha: 0.9)]
              : [pc, sc],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: pc.withValues(alpha: isDark ? 0.3 : 0.2),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatsItem(
            label: 'total_value'.tr(),
            value: settings.formatMoney(_totalValue),
          ),
          Container(
            width: 1,
            height: 40,
            color: Colors.white.withValues(alpha: 0.3),
          ),
          _buildStatsItem(
            label: 'posted'.tr(),
            value: _postedCount.toString(),
            icon: Icons.check_circle,
          ),
          Container(
            width: 1,
            height: 40,
            color: Colors.white.withValues(alpha: 0.3),
          ),
          _buildStatsItem(
            label: 'unposted'.tr(),
            value: _unpostedCount.toString(),
            icon: Icons.pending,
          ),
        ],
      ),
    );
  }

  Widget _buildStatsItem({
    required String label,
    required String value,
    IconData? icon,
  }) {
    return Expanded(
      child: Column(
        children: [
          if (icon != null) Icon(icon, color: Colors.white70, size: 20),
          if (icon != null) const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStockCard(
    OpeningStockModel stock,
    SettingsProvider settings,
    bool isDark,
    Color pc,
  ) {
    final isPosted = stock.isPosted;
    final statusColor = _getStatusColor(isPosted);
    final statusIcon = _getStatusIcon(isPosted);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: isDark ? 2 : 2,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: isDark ? 0.3 : 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                statusIcon,
                color: statusColor,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stock.product?.displayName ?? 'product'.tr(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${stock.warehouse?.name ?? 'warehouse'.tr()} | ${stock.formattedQuantity} ${'piece'.tr()}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${'unit_price'.tr()}: ${settings.formatMoney(stock.unitCost)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: isDark ? 0.2 : 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      _getStatusText(isPosted),
                      style: TextStyle(
                        fontSize: 10,
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  settings.formatMoney(stock.totalCost),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!isPosted) ...[
                      // ترحيل
                      IconButton(
                        icon: const Icon(Icons.check,
                            color: Colors.green, size: 20),
                        onPressed: () => _postStock(stock),
                        tooltip: 'post'.tr(),
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                      ),
                      // حذف (غير مرحل فقط)
                      IconButton(
                        icon: const Icon(Icons.delete,
                            color: Colors.red, size: 20),
                        onPressed: () => _deleteStock(stock),
                        tooltip: 'delete'.tr(),
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                      ),
                    ],
                    // 🆕 عكس (مرحّل فقط — كانت المقبرة)
                    if (isPosted)
                      IconButton(
                        icon: const Icon(Icons.history,
                            color: Colors.deepOrange, size: 20),
                        onPressed: () => _reverseStock(stock),
                        tooltip: 'reverse_posted_stock'.tr(),
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyWidget(bool isDark, Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.inventory,
              size: 64,
              color: isDark ? Colors.grey[400] : Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              'no_opening_stock'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'no_opening_stock_message'.tr(),
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.grey[500] : Colors.grey[600],
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _addStock,
              icon: const Icon(Icons.add),
              label: Text('add_stock'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: pc,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// ============= حوار الفلاتر =============
// ============================================================
class FilterDialog extends StatefulWidget {
  final bool isDark;
  final List<WarehouseModel> warehouses;
  final List<ProductModel> products;
  final String? currentSearch;
  final bool currentOnlyUnposted;
  final String? currentWarehouseId;
  final String? currentProductId;
  final Function({
    String? search,
    bool? onlyUnposted,
    String? warehouseId,
    String? productId,
  }) onApply;
  final VoidCallback onReset;

  const FilterDialog({
    super.key,
    required this.isDark,
    required this.warehouses,
    required this.products,
    this.currentSearch,
    this.currentOnlyUnposted = false,
    this.currentWarehouseId,
    this.currentProductId,
    required this.onApply,
    required this.onReset,
  });

  @override
  State<FilterDialog> createState() => _FilterDialogState();
}

class _FilterDialogState extends State<FilterDialog> {
  final TextEditingController _searchController = TextEditingController();
  bool _onlyUnposted = false;
  String? _selectedWarehouseId;
  String? _selectedProductId;

  @override
  void initState() {
    super.initState();
    _searchController.text = widget.currentSearch ?? '';
    _onlyUnposted = widget.currentOnlyUnposted;
    _selectedWarehouseId = widget.currentWarehouseId;
    _selectedProductId = widget.currentProductId;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.isDark;
    final pc = ThemeHelper.primaryColor;

    return AlertDialog(
      backgroundColor: dark ? ThemeHelper.darkCard : Colors.white,
      title: Row(
        children: [
          Icon(Icons.filter_list, color: pc),
          const SizedBox(width: 8),
          Text(
            'filter'.tr(),
            style: TextStyle(color: dark ? Colors.white : Colors.black87),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _searchController,
              style: TextStyle(color: dark ? Colors.white : Colors.black87),
              decoration: InputDecoration(
                labelText: 'search'.tr(),
                labelStyle: TextStyle(
                  color: dark ? Colors.grey[400] : Colors.grey[600],
                ),
                prefixIcon: Icon(
                  Icons.search,
                  color: dark ? Colors.grey[400] : Colors.grey[600],
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: dark ? Colors.grey[700]! : Colors.grey[300]!,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: pc, width: 2),
                ),
                filled: true,
                fillColor: dark ? const Color(0xFF2C2C2C) : Colors.white,
              ),
            ),
            const SizedBox(height: 16),

            SwitchListTile(
              title: Text(
                'show_unposted_only'.tr(),
                style: TextStyle(color: dark ? Colors.white : Colors.black87),
              ),
              value: _onlyUnposted,
              onChanged: (value) => setState(() => _onlyUnposted = value),
              activeThumbColor: pc,
              tileColor: Colors.transparent,
              dense: true,
              contentPadding: EdgeInsets.zero,
            ),

            const SizedBox(height: 8),

            if (widget.warehouses.isNotEmpty) ...[
              _buildFilterDropdown<String>(
                value: _selectedWarehouseId,
                label: 'warehouse'.tr(),
                icon: Icons.warehouse,
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text('all_warehouses'.tr()),
                  ),
                  ...widget.warehouses.map(
                    (w) => DropdownMenuItem(
                      value: w.id,
                      child: Text(w.name),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _selectedWarehouseId = v),
              ),
              const SizedBox(height: 16),
            ],

            if (widget.products.isNotEmpty) ...[
              _buildFilterDropdown<String>(
                value: _selectedProductId,
                label: 'product'.tr(),
                icon: Icons.inventory_2,
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text('all_products'.tr()),
                  ),
                  ...widget.products.map(
                    (p) => DropdownMenuItem(
                      value: p.id,
                      child: Text(p.displayName),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _selectedProductId = v),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            _searchController.clear();
            setState(() {
              _onlyUnposted = false;
              _selectedWarehouseId = null;
              _selectedProductId = null;
            });
            widget.onReset();
            Navigator.pop(context);
          },
          child: Text(
            'reset'.tr(),
            style: TextStyle(color: dark ? Colors.white70 : Colors.black54),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'cancel'.tr(),
            style: TextStyle(color: dark ? Colors.white70 : Colors.black54),
          ),
        ),
        ElevatedButton.icon(
          onPressed: () {
            widget.onApply(
              search: _searchController.text.isNotEmpty
                  ? _searchController.text
                  : null,
              onlyUnposted: _onlyUnposted,
              warehouseId: _selectedWarehouseId,
              productId: _selectedProductId,
            );
            Navigator.pop(context);
          },
          icon: const Icon(Icons.check, size: 18),
          label: Text('apply'.tr()),
          style: ElevatedButton.styleFrom(
            backgroundColor: pc,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _buildFilterDropdown<T>({
    required T? value,
    required String label,
    required IconData icon,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
  }) {
    final dark = widget.isDark;
    return DropdownButtonFormField<T>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: dark ? Colors.grey[400] : Colors.grey[600],
        ),
        prefixIcon: Icon(
          icon,
          color: dark ? Colors.grey[400] : Colors.grey[600],
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: dark ? Colors.grey[700]! : Colors.grey[300]!,
          ),
        ),
        filled: true,
        fillColor: dark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      dropdownColor: dark ? ThemeHelper.darkCard : Colors.white,
      style: TextStyle(color: dark ? Colors.white : Colors.black87),
      items: items,
      onChanged: onChanged,
      isExpanded: true,
    );
  }
}

// ============================================================
// ============= حوار إضافة رصيد =============
// ============================================================
class AddOpeningStockDialog extends StatefulWidget {
  final String companyId;
  final List<ProductModel> products;
  final List<WarehouseModel> warehouses;
  final bool isDark;

  const AddOpeningStockDialog({
    super.key,
    required this.companyId,
    required this.products,
    required this.warehouses,
    required this.isDark,
  });

  @override
  State<AddOpeningStockDialog> createState() => _AddOpeningStockDialogState();
}

class _AddOpeningStockDialogState extends State<AddOpeningStockDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController();
  final _unitCostController = TextEditingController();
  String? _selectedProductId;
  String? _selectedWarehouseId;
  bool _isSaving = false;

  @override
  void dispose() {
    _quantityController.dispose();
    _unitCostController.dispose();
    super.dispose();
  }

  double _calculateTotal() {
    final quantity = double.tryParse(_quantityController.text) ?? 0;
    final unitCost = double.tryParse(_unitCostController.text) ?? 0;
    return quantity * unitCost;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    final quantity = double.parse(_quantityController.text);
    final unitCost = double.parse(_unitCostController.text);

    // 🔧 createdBy من الجلسة (أثر التدقيق — كان يضيع)
    final userId = Supabase.instance.client.auth.currentUser?.id;

    Navigator.pop(
      context,
      OpeningStockModel(
        companyId: widget.companyId,
        productId: _selectedProductId!,
        warehouseId: _selectedWarehouseId!,
        quantity: quantity,
        unitCost: unitCost,
        totalCost: quantity * unitCost,
        entryDate: DateTime.now(),
        createdAt: DateTime.now(),
        createdBy: userId, // 🆕
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final dark = widget.isDark;
    final pc = ThemeHelper.primaryColor;
    final total = _calculateTotal();

    return AlertDialog(
      backgroundColor: dark ? ThemeHelper.darkCard : Colors.white,
      title: Row(
        children: [
          Icon(Icons.add_circle_outline, color: pc),
          const SizedBox(width: 8),
          Text(
            'add_opening_stock'.tr(),
            style: TextStyle(color: dark ? Colors.white : Colors.black87),
          ),
        ],
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDropdown<String>(
                value: _selectedProductId,
                label: 'product'.tr(),
                icon: Icons.inventory_2,
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(
                      'select_product'.tr(),
                      style: TextStyle(
                        color: dark ? Colors.grey[500] : Colors.grey,
                      ),
                    ),
                  ),
                  ...widget.products.map(
                    (p) => DropdownMenuItem(
                      value: p.id,
                      child: Text(p.displayName),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _selectedProductId = v),
                validator: (v) => v == null ? 'required'.tr() : null,
              ),
              const SizedBox(height: 16),
              _buildDropdown<String>(
                value: _selectedWarehouseId,
                label: 'warehouse'.tr(),
                icon: Icons.warehouse,
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(
                      'select_warehouse'.tr(),
                      style: TextStyle(
                        color: dark ? Colors.grey[500] : Colors.grey,
                      ),
                    ),
                  ),
                  ...widget.warehouses.map(
                    (w) => DropdownMenuItem(
                      value: w.id,
                      child: Text(w.name),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _selectedWarehouseId = v),
                validator: (v) => v == null ? 'required'.tr() : null,
              ),
              const SizedBox(height: 16),
              _buildTextField(
                controller: _quantityController,
                label: 'quantity'.tr(),
                icon: Icons.numbers,
                keyboardType: TextInputType.number,
                validator: (v) {
                  if (v == null || v.isEmpty) return 'required'.tr();
                  if (double.tryParse(v) == null) return 'invalid_number'.tr();
                  if (double.parse(v) <= 0) return 'must_be_positive'.tr();
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _buildTextField(
                controller: _unitCostController,
                label: 'unit_price'.tr(),
                icon: Icons.attach_money,
                suffixText: settings.currencySymbol,
                keyboardType: TextInputType.number,
                validator: (v) {
                  if (v == null || v.isEmpty) return 'required'.tr();
                  if (double.tryParse(v) == null) return 'invalid_number'.tr();
                  if (double.parse(v) < 0) return 'must_be_positive'.tr();
                  return null;
                },
                onChanged: (_) => setState(() {}),
              ),
              if (_quantityController.text.isNotEmpty &&
                  _unitCostController.text.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: pc.withValues(alpha: dark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: pc.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'total_cost'.tr(),
                        style: TextStyle(
                          fontSize: 13,
                          color: dark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                      Text(
                        settings.formatMoney(total),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: pc,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'cancel'.tr(),
            style: TextStyle(color: dark ? Colors.white70 : Colors.black54),
          ),
        ),
        ElevatedButton.icon(
          onPressed: _isSaving ? null : _save,
          icon: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check, size: 18),
          label: Text('save'.tr()),
          style: ElevatedButton.styleFrom(
            backgroundColor: pc,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }

  // 📌 (معاد بناؤها — الملف الأصلي كان مقطوعاً)
  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? suffixText,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
    void Function(String)? onChanged,
  }) {
    final dark = widget.isDark;
    final pc = ThemeHelper.primaryColor;

    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      style: TextStyle(color: dark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: dark ? Colors.grey[400] : Colors.grey[600]),
        prefixIcon: Icon(icon, color: dark ? Colors.grey[400] : Colors.grey[600]),
        suffixText: suffixText,
        suffixStyle:
            TextStyle(color: dark ? Colors.grey[400] : Colors.grey[600]),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: dark ? Colors.grey[700]! : Colors.grey[300]!,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: pc, width: 2),
        ),
        filled: true,
        fillColor: dark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      validator: validator,
      onChanged: onChanged,
    );
  }

  // 📌 (معاد بناؤها)
  Widget _buildDropdown<T>({
    required T? value,
    required String label,
    required IconData icon,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
    String? Function(T?)? validator,
  }) {
    final dark = widget.isDark;
    final pc = ThemeHelper.primaryColor;

    return DropdownButtonFormField<T>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: dark ? Colors.grey[400] : Colors.grey[600]),
        prefixIcon: Icon(icon, color: dark ? Colors.grey[400] : Colors.grey[600]),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: dark ? Colors.grey[700]! : Colors.grey[300]!,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: pc, width: 2),
        ),
        filled: true,
        fillColor: dark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      dropdownColor: dark ? ThemeHelper.darkCard : Colors.white,
      style: TextStyle(color: dark ? Colors.white : Colors.black87),
      items: items,
      onChanged: onChanged,
      validator: validator,
      isExpanded: true,
    );
  }
}