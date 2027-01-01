// lib/screens/stock_movements/stock_movements_list_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/stock_movement_service.dart';
import '../../models/stock_movement_model.dart';
import '../../utils/theme_helper.dart';
import 'add_stock_movement_screen.dart';
import 'stock_movement_details_screen.dart';

class StockMovementsListScreen extends StatefulWidget {
  const StockMovementsListScreen({super.key});

  @override
  State<StockMovementsListScreen> createState() =>
      _StockMovementsListScreenState();
}

class _StockMovementsListScreenState extends State<StockMovementsListScreen>
    with WidgetsBindingObserver {
  List<StockMovementModel> _movements = [];
  bool _isLoading = true;  String? _error;
  String _searchQuery = '';
  String _selectedType = 'all';

  final StockMovementService _stockMovementService = StockMovementService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadMovements();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    // إعادة بناء الواجهة عند تغيير اللغة
    if (mounted) {    }
  }

  Future<void> _loadMovements() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId != null) {
        final movements =
            await _stockMovementService.getStockMovements(companyId);
        if (mounted) {
          setState(() {
            _movements = movements;
            _isLoading = false;          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;        });
      }
    }
  }

  Future<void> _refreshData() async {    await _loadMovements();
  }

  // دوال مساعدة للحصول على النصوص المترجمة
  String _getProductName(StockMovementModel movement) {
    return movement.product?.displayName ??
        movement.product?.name ??
        'no_product'.tr();
  }

  String _getMovementNumber(StockMovementModel movement) {
    if (movement.movementNumber.isNotEmpty) {
      return movement.movementNumber;
    }
    return movement.id
            ?.substring(0, movement.id!.length > 8 ? 8 : movement.id!.length) ??
        'no_number'.tr();
  }

  List<StockMovementModel> get _filteredMovements {
    var filtered = _movements;

    if (_selectedType != 'all') {
      filtered =
          filtered.where((m) => m.movementType == _selectedType).toList();
    }

    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((m) {
        final movementNumber =
            m.movementNumber.isNotEmpty ? m.movementNumber : m.id ?? '';
        final productName = _getProductName(m);
        return movementNumber
                .toLowerCase()
                .contains(_searchQuery.toLowerCase()) ||
            productName.toLowerCase().contains(_searchQuery.toLowerCase());
      }).toList();
    }

    return filtered;
  }

  String _formatDate(DateTime d) {
    final locale = context.locale.languageCode;
    final year = d.year;
    final month = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    final hour = d.hour.toString().padLeft(2, '0');
    final minute = d.minute.toString().padLeft(2, '0');

    if (locale == 'ar') {
      return '$year-$month-$day $hour:$minute';
    }
    return '$day-$month-$year $hour:$minute';
  }

  void _navigateToAddMovement() {
    Navigator.of(context)
        .push(
      MaterialPageRoute(builder: (_) => const AddStockMovementScreen()),
    )
        .then((_) {
      if (mounted) {
        _loadMovements();
      }
    });
  }

  void _navigateToDetails(StockMovementModel movement) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StockMovementDetailsScreen(movement: movement),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // هذا السطر مهم جداً - يجعل الواجهة تستمع لتغييرات اللغة
    final _ = context.locale;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('stock_movements'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.filter_list, color: Theme.of(context).colorScheme.onSurface),
            onPressed: () => _showFilterDialog(isDark),
            tooltip: 'filter'.tr(),
          ),
          IconButton(
            icon: Icon(Icons.search, color: Theme.of(context).colorScheme.onSurface),
            onPressed: () => _showSearchDialog(isDark),
            tooltip: 'search'.tr(),
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurface),
            onPressed: _refreshData,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: ResponsivePageContent(child: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : _error != null
              ? _buildErrorWidget(primaryColor)
              : _movements.isEmpty
                  ? _buildEmptyWidget(isDark, primaryColor)
                  : RefreshIndicator(
                      onRefresh: _refreshData,
                      color: primaryColor,
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      child: _buildMovementsList(isDark, primaryColor),
                    )),
      floatingActionButton: FloatingActionButton(
        onPressed: _navigateToAddMovement,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
        tooltip: 'add_movement'.tr(),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildErrorWidget(Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              _error!,
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadMovements,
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

  Widget _buildEmptyWidget(bool isDark, Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.move_to_inbox,
              size: 64,
              color: isDark ? Colors.grey[400] : Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              'no_stock_movements'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'add_movement_hint'.tr(),
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.grey[500] : Colors.grey[600],
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _navigateToAddMovement,
              icon: const Icon(Icons.add),
              label: Text('add_movement'.tr()),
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

  Widget _buildMovementsList(bool isDark, Color pc) {
    if (_filteredMovements.isEmpty &&
        (_searchQuery.isNotEmpty || _selectedType != 'all')) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.search_off,
                size: 64,
                color: isDark ? Colors.grey[600] : Colors.grey,
              ),
              const SizedBox(height: 16),
              Text(
                'no_results_found'.tr(),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    _searchQuery = '';
                    _selectedType = 'all';
                  });
                },
                icon: const Icon(Icons.clear_all),
                label: Text('reset_filter'.tr()),
                style: TextButton.styleFrom(foregroundColor: pc),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      itemCount: _filteredMovements.length,
      itemBuilder: (_, i) {
        final movement = _filteredMovements[i];
        final typeColor = movement.getMovementTypeColor();
        final typeIcon = movement.getMovementTypeIcon();
        final typeName = movement.getMovementTypeName();

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: InkWell(
            onTap: () => _navigateToDetails(movement),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: typeColor.withValues(alpha: isDark ? 0.3 : 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      typeIcon,
                      color: typeColor,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _getMovementNumber(movement),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                typeColor.withValues(alpha: isDark ? 0.2 : 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            typeName,
                            style: TextStyle(
                              fontSize: 11,
                              color: typeColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _getProductName(movement),
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.grey[400] : Colors.grey,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        movement.formattedQuantity,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: movement.quantityColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatDate(movement.createdAt),
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.grey[400] : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showSearchDialog(bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Row(
            children: [
              Icon(Icons.search, color: ThemeHelper.primaryColor),
              const SizedBox(width: 8),
              Text(
                'search_movement'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          content: TextField(
            autofocus: true,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              hintText: 'search_by_number_product'.tr(),
              hintStyle: TextStyle(
                color: isDark ? Colors.grey[500] : Colors.grey,
              ),
              prefixIcon: Icon(
                Icons.search,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                ),
              ),
              filled: true,
              fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
            ),
            onChanged: (v) {
              _searchQuery = v;
              setDialogState(() {});            },
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                setState(() => _searchQuery = '');
                Navigator.pop(ctx);
              },
              icon: const Icon(Icons.clear, size: 18),
              label: Text(
                'clear'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54),
              ),
            ),
            TextButton.icon(
              onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close, size: 18),
              label: Text(
                'close'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showFilterDialog(bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Row(
            children: [
              Icon(Icons.filter_list, color: ThemeHelper.primaryColor),
              const SizedBox(width: 8),
              Text(
                'filter_movements'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          content: DropdownButtonFormField<String>(
            initialValue: _selectedType,
            decoration: InputDecoration(
              labelText: 'movement_type'.tr(),
              labelStyle: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                ),
              ),
              filled: true,
              fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
            ),
            dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            items: [
              DropdownMenuItem(
                value: 'all',
                child: Text('all'.tr()),
              ),
              ...StockMovementModel.movementTypes
                  .map((type) => DropdownMenuItem(
                        value: type['value'],
                        child: Text(type['label'] ?? ''),
                      )),
            ],
            onChanged: (v) {
              setState(() => _selectedType = v ?? 'all');
              Navigator.pop(ctx);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'close'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
