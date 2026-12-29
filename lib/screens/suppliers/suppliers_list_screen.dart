// lib/screens/suppliers/suppliers_list_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../services/party_service.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../models/party_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'add_supplier_screen.dart';
import 'edit_supplier_screen.dart';
import 'supplier_details_screen.dart';
import '../notifications/notifications_screen.dart';

class SuppliersListScreen extends StatefulWidget {
  const SuppliersListScreen({super.key});

  @override
  State<SuppliersListScreen> createState() => _SuppliersListScreenState();
}

class _SuppliersListScreenState extends State<SuppliersListScreen> {
  List<PartyModel> _suppliers = [];
  bool _isLoading = true;  String? _error;
  String _searchQuery = '';

  final PartyService _partyService = PartyService();
  @override
  void initState() {
    super.initState();    _loadSuppliers();
  }

  Future<void> _loadSuppliers() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        // ✅ جلب الموردين من نظام الجهات الموحدة
        final suppliers = await _partyService.getSuppliers(companyId);
        if (mounted) setState(() => _suppliers = suppliers);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;        });
      }
    }
  }

  Future<void> _refreshData() async {    await _loadSuppliers();
  }

  List<PartyModel> get _filteredSuppliers => _searchQuery.isEmpty
      ? _suppliers
      : _suppliers
          .where((s) =>
              s.displayName
                  .toLowerCase()
                  .contains(_searchQuery.toLowerCase()) ||
              s.code.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              (s.phone?.toLowerCase().contains(_searchQuery.toLowerCase()) ??
                  false) ||
              (s.email?.toLowerCase().contains(_searchQuery.toLowerCase()) ??
                  false))
          .toList();

  void _navigateToAddSupplier() {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('suppliers.create')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(const AddSupplierScreen(), 'suppliers'.tr(), onClosed: () { if (mounted) _loadSuppliers(); });
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddSupplierScreen())).then((_) => _loadSuppliers());
  }

  void _navigateToEditSupplier(PartyModel s) {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('suppliers.edit')) {
      _showPermissionDeniedMessage();
      return;
    }
    final screen = EditSupplierScreen(supplier: s);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'suppliers'.tr(), onClosed: () { if (mounted) _loadSuppliers(); });
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)).then((_) => _loadSuppliers());
  }

  void _navigateToSupplierDetails(PartyModel s) {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('suppliers.view')) {
      _showPermissionDeniedMessage();
      return;
    }
    final screen = SupplierDetailsScreen(supplier: s);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'suppliers'.tr(), onClosed: () { if (mounted) _loadSuppliers(); });
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)).then((_) => _loadSuppliers());
  }

  Future<void> _deleteSupplier(PartyModel s) async {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('suppliers.delete')) {
      _showPermissionDeniedMessage();
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
              title: Text('delete_supplier'.tr(),
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87)),
              content: Text(
                  '${'confirm_delete_supplier'.tr()} "${s.displayName}"?',
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text('cancel'.tr(),
                        style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black54))),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                    child: Text('delete'.tr()))
              ],
            ));
    if (confirm == true) {
      final ok = await _partyService.removePartyRole(s.id!, 'supplier');
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'supplier_deleted'.tr()}: "${s.displayName}"'),
            backgroundColor: Colors.green));
        _loadSuppliers();
      }
    }
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('permission_denied_action'.tr()),
        backgroundColor: Colors.red));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    final pp = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final inWorkspace = WorkspaceNavigationScope.maybeOf(context) != null;
    final canView = pp.hasPermission('suppliers.view') || pp.isAdmin;
    final canCreate = pp.hasPermission('suppliers.create') || pp.isAdmin;
    final canEdit = pp.hasPermission('suppliers.edit') || pp.isAdmin;

    if (!canView) {
      return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: WorkspaceNavigationScope.maybeOf(context) == null ? AppBar(
              title: Text('suppliers'.tr()),
              centerTitle: false,
              backgroundColor: pc,
              foregroundColor: Colors.white,
              elevation: 0) : null,
      body: Center(
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                Icon(Icons.lock_outline,
                    size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
                const SizedBox(height: 16),
                Text('permission_denied_page'.tr(),
                    style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black54)),
                const SizedBox(height: 8),
                Text('permission_denied_message'.tr(),
                    style: TextStyle(
                        color: isDark ? Colors.grey[500] : Colors.grey[600]))
              ])));
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: WorkspaceNavigationScope.maybeOf(context) == null ? AppBar(
          title: Text('suppliers'.tr()),
          centerTitle: false,
          backgroundColor: pc,
          foregroundColor: Colors.white,
          elevation: 0,
          actions: [
            Consumer<NotificationService>(
                builder: (_, ns, __) => Stack(children: [
                      IconButton(
                          icon: Icon(
                              ns.unreadCount > 0
                                  ? Icons.notifications_active
                                  : Icons.notifications_outlined,
                              color: Colors.white),
                          onPressed: () => Navigator.of(context)
                              .push(MaterialPageRoute(
                                  builder: (_) => const NotificationsScreen()))
                              .then((_) => ns.getUnreadCount())),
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
                                    textAlign: TextAlign.center)))
                    ])),
            if (canCreate)
              IconButton(
                  icon: const Icon(Icons.add, color: Colors.white),
                  onPressed: _navigateToAddSupplier,
                  tooltip: 'add_supplier'.tr()),
            IconButton(
                icon: const Icon(Icons.search, color: Colors.white),
                onPressed: () => _showSearchDialog(isDark),
                tooltip: 'search'.tr()),
            IconButton(
                icon: const Icon(Icons.refresh, color: Colors.white),
                onPressed: _refreshData,
                tooltip: 'refresh'.tr()),
          ]) : null,
      body: Column(children: [
        if (inWorkspace)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 4),
            child: Row(children: [
              Expanded(child: Text('suppliers'.tr(),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
              IconButton(tooltip: 'search'.tr(), onPressed: () => _showSearchDialog(isDark), icon: const Icon(Icons.search)),
              IconButton(tooltip: 'refresh'.tr(), onPressed: _refreshData, icon: const Icon(Icons.refresh)),
              if (canCreate)
                IconButton(tooltip: 'add_supplier'.tr(), onPressed: _navigateToAddSupplier,
                    icon: Icon(Icons.add, color: pc)),
            ]),
          ),
        Expanded(child: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildError(pc)
              : _filteredSuppliers.isEmpty
                  ? (_suppliers.isEmpty
                      ? _buildEmpty(canCreate, pc, isDark)
                      : _buildNoSearchResults(isDark))
                  : RefreshIndicator(
                      onRefresh: _refreshData,
                      color: pc,
                      backgroundColor:
                          isDark ? ThemeHelper.darkCard : Colors.white,
                      child: _buildList(s, canView, canEdit, isDark, pc))),
      ]),
      floatingActionButton: canCreate && !inWorkspace
          ? FloatingActionButton(
              onPressed: _navigateToAddSupplier,
              backgroundColor: pc,
              tooltip: 'add_supplier'.tr(),
              child: const Icon(Icons.add, color: Colors.white))
          : null,
    );
  }

  Widget _buildError(Color pc) => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.error_outline, size: 64, color: Colors.red),
        const SizedBox(height: 16),
        Text(_error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 16),
        ElevatedButton(
            onPressed: _loadSuppliers,
            style: ElevatedButton.styleFrom(backgroundColor: pc),
            child: Text('retry'.tr()))
      ]));

  Widget _buildNoSearchResults(bool dark) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off,
                size: 52, color: dark ? Colors.grey[500] : Colors.grey[400]),
            const SizedBox(height: 12),
            Text('no_results_found'.tr(),
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: dark ? Colors.white70 : Colors.black54)),
            const SizedBox(height: 6),
            Text('try_different_search'.tr(),
                style: TextStyle(
                    color: dark ? Colors.grey[500] : Colors.grey[600])),
          ],
        ),
      );

  Widget _buildEmpty(bool canCreate, Color pc, bool dark) => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.local_shipping,
            size: 64, color: dark ? Colors.grey[400] : Colors.grey),
        const SizedBox(height: 16),
        Text('no_suppliers'.tr(),
            style: TextStyle(
                fontSize: 18, color: dark ? Colors.white70 : Colors.black54)),
        if (canCreate) ...[
          const SizedBox(height: 16),
          ElevatedButton.icon(
              onPressed: _navigateToAddSupplier,
              icon: const Icon(Icons.add),
              label: Text('add_supplier'.tr()),
              style: ElevatedButton.styleFrom(
                  backgroundColor: pc, foregroundColor: Colors.white))
        ]
      ]));

  Widget _buildList(
    SettingsProvider s,
    bool canView,
    bool canEdit,
    bool dark,
    Color pc,
  ) =>
      ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _filteredSuppliers.length,
          itemBuilder: (_, i) {
            final sup = _filteredSuppliers[i];
            // ✅ حساب الرصيد المستحق
            return Card(
                margin: const EdgeInsets.only(bottom: 12),
                elevation: dark ? 2 : 2,
                color: dark ? ThemeHelper.darkCard : Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                child: InkWell(
                    onTap:
                        canView ? () => _navigateToSupplierDetails(sup) : null,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(children: [
                          Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                  color: sup.isSupplier
                                      ? Colors.orange
                                          .withValues(alpha: dark ? 0.3 : 0.1)
                                      : pc.withValues(alpha: dark ? 0.3 : 0.1),
                                  borderRadius: BorderRadius.circular(12)),
                              child: Center(
                                  child: Text(
                                      sup.displayName.isNotEmpty
                                          ? sup.displayName[0].toUpperCase()
                                          : 'S',
                                      style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          color: sup.isSupplier
                                              ? Colors.orange
                                              : pc)))),
                          const SizedBox(width: 16),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Row(
                                  children: [
                                    Text(sup.displayName,
                                        style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: dark
                                                ? Colors.white
                                                : Colors.black87)),
                                    const SizedBox(width: 8),
                                    if (sup.isMultiRole)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.purple
                                              .withValues(alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          'multi_role'.tr(),
                                          style: const TextStyle(
                                              fontSize: 8,
                                              color: Colors.purple,
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    if (sup.isSupplier)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.orange
                                              .withValues(alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          'supplier'.tr(),
                                          style: const TextStyle(
                                              fontSize: 8,
                                              color: Colors.orange,
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text('${'code'.tr()}: ${sup.code}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: dark
                                            ? Colors.grey[400]
                                            : Colors.grey)),
                                if (sup.phone?.isNotEmpty == true)
                                  Text('${'phone'.tr()}: ${sup.phone}',
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: dark
                                              ? Colors.grey[400]
                                              : Colors.grey)),
                                if (sup.email?.isNotEmpty == true)
                                  Text('${'email'.tr()}: ${sup.email}',
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: dark
                                              ? Colors.grey[400]
                                              : Colors.grey)),
                              ])),
                          Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                // ✅ حالة النشاط
                                Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                        color: sup.isActive
                                            ? Colors.green.withValues(
                                                alpha: dark ? 0.3 : 0.1)
                                            : Colors.red.withValues(
                                                alpha: dark ? 0.3 : 0.1),
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    child: Text(
                                        sup.isActive
                                            ? 'active'.tr()
                                            : 'inactive'.tr(),
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: sup.isActive
                                                ? Colors.green
                                                : Colors.red,
                                            fontWeight: FontWeight.bold))),
                                const SizedBox(height: 8),
                                // ✅ الرصيد
                                Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                        color: Colors.green.withValues(alpha: dark ? 0.3 : 0.1),
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    child: Text(
                                        'paid'.tr(),
                                        style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.green))),
                                const SizedBox(height: 8),
                                Row(mainAxisSize: MainAxisSize.min, children: [
                                  if (canEdit)
                                    IconButton(
                                        icon: const Icon(Icons.edit,
                                            size: 20, color: Colors.blue),
                                        onPressed: () =>
                                            _navigateToEditSupplier(sup),
                                        tooltip: 'edit'.tr()),
                                  if (canEdit)
                                    IconButton(
                                        icon: const Icon(Icons.delete,
                                            size: 20, color: Colors.red),
                                        onPressed: () => _deleteSupplier(sup),
                                        tooltip: 'delete'.tr())
                                ])
                              ])
                        ]))));
          });

  void _showSearchDialog(bool dark) => showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
            backgroundColor: dark ? ThemeHelper.darkCard : Colors.white,
            title: Text('search_supplier'.tr(),
                style: TextStyle(color: dark ? Colors.white : Colors.black87)),
            content: TextField(
                autofocus: true,
                style: TextStyle(color: dark ? Colors.white : Colors.black87),
                decoration: InputDecoration(
                    hintText: 'search_by_name_code_phone_email'.tr(),
                    hintStyle:
                        TextStyle(color: dark ? Colors.grey[500] : Colors.grey),
                    prefixIcon: Icon(Icons.search,
                        color: dark ? Colors.grey[400] : null),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color:
                                dark ? Colors.grey[700]! : Colors.grey[300]!)),
                    filled: true,
                    fillColor: dark ? const Color(0xFF2C2C2C) : Colors.white),
                onChanged: (v) => setState(() => _searchQuery = v)),
            actions: [
              TextButton(
                  onPressed: () {
                    setState(() => _searchQuery = '');
                    Navigator.pop(ctx);
                  },
                  child: Text('clear'.tr(),
                      style: TextStyle(color: dark ? Colors.white70 : null))),
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('close'.tr(),
                      style: TextStyle(color: dark ? Colors.white70 : null)))
            ],
          ));
}
