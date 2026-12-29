// lib/screens/customers/customers_list_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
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
import 'add_customer_screen.dart';
import 'edit_customer_screen.dart';
import 'customer_details_screen.dart';
import '../notifications/notifications_screen.dart';

class CustomersListScreen extends StatefulWidget {
  const CustomersListScreen({super.key});

  @override
  State<CustomersListScreen> createState() => _CustomersListScreenState();
}

class _CustomersListScreenState extends State<CustomersListScreen> {
  List<PartyModel> _customers = [];
  bool _isLoading = true;  String? _error;
  String _searchQuery = '';

  final PartyService _partyService = PartyService();
  @override
  void initState() {
    super.initState();    _loadCustomers();
  }

  Future<void> _loadCustomers() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        // ✅ جلب العملاء من نظام الجهات الموحدة
        final customers = await _partyService.getCustomers(companyId);
        if (mounted) setState(() => _customers = customers);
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

  Future<void> _refreshData() async {    await _loadCustomers();
  }

  List<PartyModel> get _filteredCustomers => _searchQuery.isEmpty
      ? _customers
      : _customers
          .where((c) =>
              c.displayName
                  .toLowerCase()
                  .contains(_searchQuery.toLowerCase()) ||
              c.code.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              (c.phone?.toLowerCase().contains(_searchQuery.toLowerCase()) ??
                  false) ||
              (c.email?.toLowerCase().contains(_searchQuery.toLowerCase()) ??
                  false))
          .toList();

  void _navigateToAddCustomer() {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('customers.create')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(const AddCustomerScreen(), 'customers'.tr(),
          onClosed: () { if (mounted) _loadCustomers(); });
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddCustomerScreen())).then((_) => _loadCustomers());
  }

  void _navigateToEditCustomer(PartyModel c) {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('customers.edit')) {
      _showPermissionDeniedMessage();
      return;
    }
    final screen = EditCustomerScreen(customer: c);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'customers'.tr(), onClosed: () { if (mounted) _loadCustomers(); });
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)).then((_) => _loadCustomers());
  }

  void _navigateToCustomerDetails(PartyModel c) {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('customers.view')) {
      _showPermissionDeniedMessage();
      return;
    }
    final screen = CustomerDetailsScreen(customer: c);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'customers'.tr(), onClosed: () { if (mounted) _loadCustomers(); });
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)).then((_) => _loadCustomers());
  }

  Future<void> _deleteCustomer(PartyModel c) async {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('customers.delete')) {
      _showPermissionDeniedMessage();
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
              title: Text('delete_customer'.tr(),
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87)),
              content: Text(
                  '${'confirm_delete_customer'.tr()} "${c.displayName}"?',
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
      final ok = await _partyService.removePartyRole(c.id!, 'customer');
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'customer_deleted'.tr()}: "${c.displayName}"'),
            backgroundColor: Colors.green));
        _loadCustomers();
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
    final canView = pp.hasPermission('customers.view') || pp.isAdmin;
    final canCreate = pp.hasPermission('customers.create') || pp.isAdmin;
    final canEdit = pp.hasPermission('customers.edit') || pp.isAdmin;

    if (!canView) {
      return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: WorkspaceNavigationScope.maybeOf(context) == null ? AppBar(
              title: Text('customers'.tr()),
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
          title: Text('customers'.tr()),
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
                  onPressed: _navigateToAddCustomer,
                  tooltip: 'add_customer'.tr()),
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
              Expanded(child: Text('customers'.tr(),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
              IconButton(tooltip: 'search'.tr(), onPressed: () => _showSearchDialog(isDark), icon: const Icon(Icons.search)),
              IconButton(tooltip: 'refresh'.tr(), onPressed: _refreshData, icon: const Icon(Icons.refresh)),
              if (canCreate)
                IconButton(tooltip: 'add_customer'.tr(), onPressed: _navigateToAddCustomer,
                    icon: Icon(Icons.add, color: pc)),
            ]),
          ),
        Expanded(child: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildError(pc)
              : _filteredCustomers.isEmpty
                  ? (_customers.isEmpty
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
              onPressed: _navigateToAddCustomer,
              backgroundColor: pc,
              tooltip: 'add_customer'.tr(),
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
            onPressed: _loadCustomers,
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
        Icon(Icons.people,
            size: 64, color: dark ? Colors.grey[400] : Colors.grey),
        const SizedBox(height: 16),
        Text('no_customers'.tr(),
            style: TextStyle(
                fontSize: 18, color: dark ? Colors.white70 : Colors.black54)),
        if (canCreate) ...[
          const SizedBox(height: 16),
          ElevatedButton.icon(
              onPressed: _navigateToAddCustomer,
              icon: const Icon(Icons.add),
              label: Text('add_customer'.tr()),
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
      ResponsivePageContent(
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _filteredCustomers.length,
          itemBuilder: (_, i) {
            final c = _filteredCustomers[i];
            return Card(
                margin: const EdgeInsets.only(bottom: 12),
                elevation: dark ? 2 : 2,
                color: dark ? ThemeHelper.darkCard : Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                child: InkWell(
                    onTap: canView ? () => _navigateToCustomerDetails(c) : null,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(children: [
                          Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                  color: c.isCustomer
                                      ? Colors.blue
                                          .withValues(alpha: dark ? 0.3 : 0.1)
                                      : pc.withValues(alpha: dark ? 0.3 : 0.1),
                                  borderRadius: BorderRadius.circular(12)),
                              child: Center(
                                  child: Text(
                                      c.displayName.isNotEmpty
                                          ? c.displayName[0].toUpperCase()
                                          : 'C',
                                      style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          color: c.isCustomer
                                              ? Colors.blue
                                              : pc)))),
                          const SizedBox(width: 16),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        c.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: dark ? Colors.white : Colors.black87,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (c.isMultiRole)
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
                                    if (c.isCustomer)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.blue
                                              .withValues(alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          'customer'.tr(),
                                          style: const TextStyle(
                                              fontSize: 8,
                                              color: Colors.blue,
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text('${'code'.tr()}: ${c.code}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: dark
                                            ? Colors.grey[400]
                                            : Colors.grey)),
                                if (c.phone?.isNotEmpty == true)
                                  Text('${'phone'.tr()}: ${c.phone}',
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: dark
                                              ? Colors.grey[400]
                                              : Colors.grey)),
                                if (c.email?.isNotEmpty == true)
                                  Text('${'email'.tr()}: ${c.email}',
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
                                        color: c.isActive
                                            ? Colors.green.withValues(
                                                alpha: dark ? 0.3 : 0.1)
                                            : Colors.red.withValues(
                                                alpha: dark ? 0.3 : 0.1),
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    child: Text(
                                        c.isActive
                                            ? 'active'.tr()
                                            : 'inactive'.tr(),
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: c.isActive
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
                                if (canEdit)
                                  PopupMenuButton<String>(
                                    onSelected: (action) {
                                      if (action == 'edit') {
                                        _navigateToEditCustomer(c);
                                      } else if (action == 'delete') {
                                        _deleteCustomer(c);
                                      }
                                    },
                                    itemBuilder: (context) => [
                                      PopupMenuItem(value: 'edit', child: Text('edit'.tr())),
                                      PopupMenuItem(value: 'delete', child: Text('delete'.tr())),
                                    ],
                                  )
                              ])
                        ]))));
          }),
      );
  void _showSearchDialog(bool dark) => showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
            backgroundColor: dark ? ThemeHelper.darkCard : Colors.white,
            title: Text('search_customer'.tr(),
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
