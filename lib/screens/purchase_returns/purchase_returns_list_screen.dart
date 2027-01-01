// lib/screens/purchase_returns/purchase_returns_list_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../services/purchase_return_service.dart';
import '../../providers/settings_provider.dart';
import '../../models/purchase_return_model.dart';
import '../../utils/theme_helper.dart';
import 'add_purchase_return_screen.dart';
import 'purchase_return_details_screen.dart';
import '../notifications/notifications_screen.dart';

class PurchaseReturnsListScreen extends StatefulWidget {
  const PurchaseReturnsListScreen({super.key});

  @override
  State<PurchaseReturnsListScreen> createState() =>
      _PurchaseReturnsListScreenState();
}

class _PurchaseReturnsListScreenState extends State<PurchaseReturnsListScreen>
    with WidgetsBindingObserver {
  List<PurchaseReturnModel> _returns = [];
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';

  final PurchaseReturnService _purchaseReturnService = PurchaseReturnService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);    _loadReturns();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) setState(() {});
  }

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  // ✅ تنسيق التاريخ حسب اللغة
  String _formatDate(DateTime d) {
    final locale = context.locale;
    if (locale.languageCode == 'ar') {
      final months = [
        'tr_local_268db6'.tr(),
        'tr_local_00c75a'.tr(),
        'tr_local_1b4c6e'.tr(),
        'tr_local_be5752'.tr(),
        'tr_local_12b6fc'.tr(),
        'tr_local_168bed'.tr(),
        'tr_local_081d25'.tr(),
        'tr_local_ad5310'.tr(),
        'tr_local_827210'.tr(),
        'tr_local_be1964'.tr(),
        'tr_local_4f4173'.tr(),
        'tr_local_fcbc1f'.tr()
      ];
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  // ✅ استخدام party.displayName
  String _getSupplierName(PurchaseReturnModel r) {
    return r.party?.displayName ?? 'no_supplier'.tr();
  }

  Future<void> _loadReturns() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final returns =
            await _purchaseReturnService.getPurchaseReturns(companyId);
        if (mounted) {
          setState(() {
            _returns = returns;
            _isLoading = false;
          });
        }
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

  Future<void> _refreshData() async {
    await _loadReturns();
  }

  List<PurchaseReturnModel> get _filteredReturns {
    if (_searchQuery.isEmpty) return _returns;
    return _returns
        .where((r) =>
            r.returnNumber.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            (r.party?.displayName
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()) ??
                false))
        .toList();
  }

  void _navigateToAddReturn() {
    Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AddPurchaseReturnScreen()))
        .then((_) => _loadReturns());
  }

  void _navigateToDetails(PurchaseReturnModel r) {
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => PurchaseReturnDetailsScreen(returnId: r.id!)));
  }

  Map<String, double> _calcStats() => {
        'total': _returns
            .where((r) => r.status != PurchaseReturnModel.statusCancelled)
            .fold(0.0, (sum, r) => sum + r.baseAmount),
      };

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final stats = _calcStats();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('purchase_returns'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        // ✅ عرض العملة في AppBar
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          Consumer<NotificationService>(
              builder: (_, ns, __) => Stack(children: [
                    IconButton(
                      icon: Icon(
                          ns.unreadCount > 0
                              ? Icons.notifications_active
                              : Icons.notifications_outlined,
                          color: Theme.of(context).colorScheme.onSurface),
                      onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const NotificationsScreen()))
                          .then((_) => ns.getUnreadCount()),
                    ),
                    if (ns.unreadCount > 0)
                      Positioned(
                          right: 6,
                          top: 6,
                          child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                  color: Colors.red, shape: BoxShape.circle),
                              constraints: const BoxConstraints(
                                  minWidth: 18, minHeight: 18),
                              child: Text(
                                  ns.unreadCount > 99
                                      ? '99+'
                                      : ns.unreadCount.toString(),
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold),
                                  textAlign: TextAlign.center))),
                  ])),
          IconButton(
              icon: Icon(Icons.search, color: Theme.of(context).colorScheme.onSurface),
              onPressed: () => _showSearchDialog(isDark, pc),
              tooltip: 'search'.tr()),
          IconButton(
              icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurface),
              onPressed: _refreshData,
              tooltip: 'refresh'.tr()),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildError(pc)
              : _returns.isEmpty
                  ? _buildEmpty(pc, isDark)
                  : RefreshIndicator(
                      onRefresh: _refreshData,
                      color: pc,
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      child: Column(children: [
                        _buildStats(stats, settings, isDark, pc),
                        Expanded(child: _buildList(settings, isDark, pc)),
                      ]),
                    ),
      floatingActionButton: FloatingActionButton(
        onPressed: _navigateToAddReturn,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
        tooltip: 'add_return'.tr(),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildStats(
          Map<String, double> s, SettingsProvider sp, bool isDark, Color pc) =>
      Container(
        height: 70,
        margin: const EdgeInsets.all(12),
        child: ListView(scrollDirection: Axis.horizontal, children: [
          _stat('total_returns'.tr(), '${_returns.length}', Icons.undo,
              Colors.blue, isDark),
          const SizedBox(width: 8),
          // ✅ استخدام sp.formatMoney
          _stat('total_amount'.tr(), sp.formatMoney(s['total']!), Icons.money,
              Colors.deepOrange, isDark),
        ]),
      );

  Widget _stat(String l, String v, IconData i, Color c, bool isDark) =>
      Container(
        width: 150,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                  blurRadius: 5)
            ]),
        child: Row(children: [
          Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: c.withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(8)),
              child: Icon(i, color: c, size: 18)),
          const SizedBox(width: 8),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                Text(l,
                    style: TextStyle(
                        fontSize: 10,
                        color: isDark ? Colors.grey[400] : Colors.grey)),
                Text(v,
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold, color: c),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ])),
        ]),
      );

  Widget _buildError(Color pc) => Center(
      child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(_error!,
                style: const TextStyle(color: Colors.red),
                textAlign: TextAlign.center),
            const SizedBox(height: 24),
            ElevatedButton.icon(
                onPressed: _loadReturns,
                icon: const Icon(Icons.refresh),
                label: Text('retry'.tr()),
                style: ElevatedButton.styleFrom(
                    backgroundColor: pc, foregroundColor: Colors.white)),
          ])));

  Widget _buildEmpty(Color pc, bool isDark) => Center(
      child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.undo,
                size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
            const SizedBox(height: 16),
            Text('no_purchase_returns'.tr(),
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white70 : Colors.black54)),
            const SizedBox(height: 8),
            Text('add_return_hint'.tr(),
                style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.grey[500] : Colors.grey[600])),
            const SizedBox(height: 24),
            ElevatedButton.icon(
                onPressed: _navigateToAddReturn,
                icon: const Icon(Icons.add),
                label: Text('add_return'.tr()),
                style: ElevatedButton.styleFrom(
                    backgroundColor: pc,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12))),
          ])));

  Widget _buildList(SettingsProvider s, bool isDark, Color pc) =>
      ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
        itemCount: _filteredReturns.length,
        itemBuilder: (_, i) {
          final r = _filteredReturns[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            elevation: 0,
            color: Theme.of(context).colorScheme.surface,
            shape:
                RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
            child: InkWell(
              onTap: () => _navigateToDetails(r),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                        color:
                            r.statusColor.withValues(alpha: isDark ? 0.3 : 0.1),
                        borderRadius: BorderRadius.circular(12)),
                    child: Icon(Icons.undo, color: pc, size: 28),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Row(children: [
                          Expanded(
                              child: Text(r.returnNumber,
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87))),
                          if (!r.isBaseCurrency)
                            Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                    color: Colors.orange
                                        .withValues(alpha: isDark ? 0.3 : 0.1),
                                    borderRadius: BorderRadius.circular(8)),
                                child: Text(r.currency,
                                    style: const TextStyle(
                                        fontSize: 10,
                                        color: Colors.orange,
                                        fontWeight: FontWeight.bold))),
                        ]),
                        const SizedBox(height: 4),
                        // ✅ استخدام _getSupplierName
                        Text(_getSupplierName(r),
                            style: TextStyle(
                                fontSize: 14,
                                color:
                                    isDark ? Colors.white70 : Colors.black87)),
                        const SizedBox(height: 4),
                        // ✅ استخدام _formatDate
                        Text(_formatDate(r.returnDate),
                            style: TextStyle(
                                fontSize: 12,
                                color:
                                    isDark ? Colors.grey[400] : Colors.grey)),
                      ])),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(r.formattedTotal,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87)),
                    if (!r.isBaseCurrency)
                      Text(r.formattedBaseAmount,
                          style: TextStyle(
                              fontSize: 10,
                              color: isDark ? Colors.grey[500] : Colors.grey)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                          color: r.statusColor
                              .withValues(alpha: isDark ? 0.3 : 0.1),
                          borderRadius: BorderRadius.circular(12)),
                      child: Text(r.statusName,
                          style: TextStyle(fontSize: 12, color: r.statusColor)),
                    ),
                  ]),
                ]),
              ),
            ),
          );
        },
      );

  void _showSearchDialog(bool isDark, Color pc) => showDialog(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            backgroundColor: Theme.of(context).colorScheme.surface,
            title: Row(children: [
              Icon(Icons.search, color: pc),
              const SizedBox(width: 8),
              Text('search_return'.tr(),
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87))
            ]),
            content: TextField(
              autofocus: true,
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
              decoration: InputDecoration(
                hintText: 'search_return_hint'.tr(),
                hintStyle:
                    TextStyle(color: isDark ? Colors.grey[500] : Colors.grey),
                prefixIcon: Icon(Icons.search,
                    color: isDark ? Colors.grey[400] : Colors.grey[600]),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                        color: isDark ? Colors.grey[700]! : Colors.grey[300]!)),
                filled: true,
                fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
              ),
              onChanged: (v) {
                _searchQuery = v;
                setDialogState(() {});
              },
            ),
            actions: [
              TextButton.icon(
                  onPressed: () {
                    setState(() => _searchQuery = '');
                    Navigator.pop(ctx);
                  },
                  icon: const Icon(Icons.clear, size: 18),
                  label: Text('clear'.tr(),
                      style: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black54))),
              TextButton.icon(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close, size: 18),
                  label: Text('close'.tr(),
                      style: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black54))),
            ],
          ),
        ),
      );
}
