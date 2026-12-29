// lib/screens/parties/parties_list_screen.dart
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
import 'add_party_screen.dart';
import 'edit_party_screen.dart';
import 'party_details_screen.dart';
import '../notifications/notifications_screen.dart';
import '../../widgets/common/responsive_page_content.dart';

class PartiesListScreen extends StatefulWidget {
  final String? filterRole; // customer, supplier, employee

  const PartiesListScreen({super.key, this.filterRole});

  @override
  State<PartiesListScreen> createState() => _PartiesListScreenState();
}

class _PartiesListScreenState extends State<PartiesListScreen> {
  List<PartyModel> _parties = [];
  bool _isLoading = true;  String? _error;
  String _searchQuery = '';

  final PartyService _partyService = PartyService();
  @override
  void initState() {
    super.initState();    _loadParties();
  }

  Future<void> _loadParties() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        List<PartyModel> parties;

        // ✅ تصفية حسب الدور إذا تم تحديده
        if (widget.filterRole == 'customer') {
          parties = await _partyService.getCustomers(companyId);
        } else if (widget.filterRole == 'supplier') {
          parties = await _partyService.getSuppliers(companyId);
        } else if (widget.filterRole == 'employee') {
          parties = await _partyService.getEmployees(companyId);
        } else {
          // جلب جميع الجهات
          parties = await _partyService.getPartiesForSales(companyId);
        }

        if (mounted) setState(() => _parties = parties);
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

  Future<void> _refreshData() async {    await _loadParties();
  }

  List<PartyModel> get _filteredParties {
    if (_searchQuery.isEmpty) return _parties;
    return _parties.where((p) {
      final query = _searchQuery.toLowerCase();
      return p.displayName.toLowerCase().contains(query) ||
          p.code.toLowerCase().contains(query) ||
          (p.phone?.toLowerCase().contains(query) ?? false) ||
          (p.email?.toLowerCase().contains(query) ?? false);
    }).toList();
  }

  String _getTitle() {
    switch (widget.filterRole) {
      case 'customer':
        return 'customers'.tr();
      case 'supplier':
        return 'suppliers'.tr();
      case 'employee':
        return 'employees'.tr();
      default:
        return 'parties'.tr();
    }
  }

  String _getAddTitle() {
    switch (widget.filterRole) {
      case 'customer':
        return 'add_customer'.tr();
      case 'supplier':
        return 'add_supplier'.tr();
      case 'employee':
        return 'add_employee'.tr();
      default:
        return 'add_party'.tr();
    }
  }

  void _navigateToAddParty() {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('parties.create')) {
      _showPermissionDeniedMessage();
      return;
    }
    final screen = AddPartyScreen(initialRole: widget.filterRole);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, _getAddTitle(), onClosed: () {
        if (mounted) _loadParties();
      });
      return;
    }
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadParties());
  }

  void _navigateToEditParty(PartyModel party) {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('parties.update')) {
      _showPermissionDeniedMessage();
      return;
    }
    final screen = EditPartyScreen(party: party);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'edit'.tr(), onClosed: () {
        if (mounted) _loadParties();
      });
      return;
    }
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadParties());
  }

  void _navigateToPartyDetails(PartyModel party) {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('parties.view')) {
      _showPermissionDeniedMessage();
      return;
    }
    final screen = PartyDetailsScreen(
      party: party,
      initialTab: widget.filterRole != null ? 1 : 0,
    );
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, party.displayName, onClosed: () {
        if (mounted) _loadParties();
      });
      return;
    }
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadParties());
  }

  Future<void> _deleteParty(PartyModel party) async {
    final p = Provider.of<PermissionProvider>(context, listen: false);
    if (!p.hasPermission('parties.delete')) {
      _showPermissionDeniedMessage();
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('delete_party'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Text(
          '${'confirm_delete_party'.tr()} "${party.displayName}"?',
          style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('cancel'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text('delete'.tr()),
          ),
        ],
      ),
    );
    if (confirm == true) {
      final ok = await _partyService.deleteParty(party.id!);
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'party_deleted'.tr()}: "${party.displayName}"'),
            backgroundColor: Colors.green,
          ),
        );
        _loadParties();
      }
    }
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('permission_denied_action'.tr()),
        backgroundColor: Colors.red,
      ),
    );
  }

  Color _getRoleColor(PartyModel party) {
    if (party.isMultiRole) return Colors.purple;
    if (party.isCustomer) return Colors.blue;
    if (party.isSupplier) return Colors.orange;
    if (party.isEmployee) return Colors.teal;
    return Colors.grey;
  }

  IconData _getRoleIcon(PartyModel party) {
    if (party.isMultiRole) return Icons.star;
    if (party.isCustomer) return Icons.person;
    if (party.isSupplier) return Icons.business;
    if (party.isEmployee) return Icons.badge;
    return Icons.help;
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final pp = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final canView = pp.hasPermission('parties.view') || pp.isAdmin;
    final canCreate = pp.hasPermission('parties.create') || pp.isAdmin;
    final canEdit = pp.hasPermission('parties.update') || pp.isAdmin;

    if (!canView) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: WorkspaceNavigationScope.maybeOf(context) == null
            ? AppBar(
                title: Text(_getTitle()),
                backgroundColor: pc,
                foregroundColor: Colors.white,
              )
            : null,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline,
                  size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
              const SizedBox(height: 16),
              Text('permission_denied_page'.tr()),
              const SizedBox(height: 8),
              Text('permission_denied_message'.tr()),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: WorkspaceNavigationScope.maybeOf(context) == null
          ? AppBar(
              title: Text(_getTitle()),
              centerTitle: false,
              backgroundColor: pc,
              foregroundColor: Colors.white,
              elevation: 0,
              actions: [
                Consumer<NotificationService>(
                  builder: (_, ns, __) => Stack(
                    children: [
                      IconButton(
                        icon: Icon(
                          ns.unreadCount > 0
                              ? Icons.notifications_active
                              : Icons.notifications_outlined,
                          color: Colors.white,
                        ),
                        onPressed: () => Navigator.of(context)
                            .push(MaterialPageRoute(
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
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                            constraints: const BoxConstraints(
                                minWidth: 18, minHeight: 18),
                            child: Text(
                              ns.unreadCount > 99
                                  ? '99+'
                                  : ns.unreadCount.toString(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (canCreate)
                  IconButton(
                    icon: const Icon(Icons.add, color: Colors.white),
                    onPressed: _navigateToAddParty,
                    tooltip: _getAddTitle(),
                  ),
                IconButton(
                  icon: const Icon(Icons.search, color: Colors.white),
                  onPressed: () => _showSearchDialog(isDark),
                  tooltip: 'search'.tr(),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  onPressed: _refreshData,
                  tooltip: 'refresh'.tr(),
                ),
              ],
            )
          : null,
      body: ResponsivePageContent(
        maxWidth: 1200,
        child: Column(
          children: [
            if (WorkspaceNavigationScope.maybeOf(context) != null)
              _workspaceActions(pc, canCreate, isDark),
            Expanded(
              child: _isLoading
                  ? Center(child: CircularProgressIndicator(color: pc))
                  : _error != null
                      ? _buildError(pc)
                      : _parties.isEmpty
                          ? _buildEmpty(canCreate, pc, isDark)
                          : RefreshIndicator(
                              onRefresh: _refreshData,
                              color: pc,
                              backgroundColor:
                                  isDark ? ThemeHelper.darkCard : Colors.white,
                              child: _buildList(
                                  settings, canView, canEdit, isDark, pc),
                            ),
            ),
          ],
        ),
      ),
      floatingActionButton: canCreate &&
              WorkspaceNavigationScope.maybeOf(context) == null
          ? FloatingActionButton(
              onPressed: _navigateToAddParty,
              backgroundColor: pc,
              tooltip: _getAddTitle(),
              child: const Icon(Icons.add, color: Colors.white),
            )
          : null,
    );
  }

  Widget _workspaceActions(Color color, bool canCreate, bool isDark) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          Expanded(child: Text(_getTitle(), style: const TextStyle(fontWeight: FontWeight.w600))),
          IconButton(tooltip: 'search'.tr(), onPressed: () => _showSearchDialog(isDark), icon: const Icon(Icons.search)),
          IconButton(tooltip: 'refresh'.tr(), onPressed: _refreshData, icon: const Icon(Icons.refresh)),
          if (canCreate) IconButton(tooltip: _getAddTitle(), onPressed: _navigateToAddParty, icon: Icon(Icons.add, color: color)),
        ]),
      );

  Widget _buildError(Color pc) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadParties,
              style: ElevatedButton.styleFrom(backgroundColor: pc),
              child: Text('retry'.tr()),
            ),
          ],
        ),
      );

  Widget _buildEmpty(bool canCreate, Color pc, bool dark) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people,
                size: 64, color: dark ? Colors.grey[400] : Colors.grey),
            const SizedBox(height: 16),
            Text('no_parties'.tr(),
                style: TextStyle(
                    fontSize: 18,
                    color: dark ? Colors.white70 : Colors.black54)),
            if (canCreate) ...[
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _navigateToAddParty,
                icon: const Icon(Icons.add),
                label: Text(_getAddTitle()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ],
        ),
      );

  Widget _buildList(
    SettingsProvider settings,
    bool canView,
    bool canEdit,
    bool dark,
    Color pc,
  ) =>
      ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _filteredParties.length,
        itemBuilder: (_, i) {
          final party = _filteredParties[i];
          final roleColor = _getRoleColor(party);
          final roleIcon = _getRoleIcon(party);

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            elevation: dark ? 2 : 2,
            color: dark ? ThemeHelper.darkCard : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: InkWell(
              onTap: canView ? () => _navigateToPartyDetails(party) : null,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: roleColor.withValues(alpha: dark ? 0.3 : 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Icon(
                          roleIcon,
                          size: 28,
                          color: roleColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                party.displayName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: dark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const SizedBox(width: 8),
                              // ✅ عرض شارة الأدوار
                              if (party.isMultiRole)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.purple.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'multi_role'.tr(),
                                    style: const TextStyle(
                                      fontSize: 8,
                                      color: Colors.purple,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              if (party.isCustomer)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'customer'.tr(),
                                    style: const TextStyle(
                                      fontSize: 8,
                                      color: Colors.blue,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              if (party.isSupplier)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.orange.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'supplier'.tr(),
                                    style: const TextStyle(
                                      fontSize: 8,
                                      color: Colors.orange,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              if (party.isEmployee)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.teal.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'employee'.tr(),
                                    style: const TextStyle(
                                      fontSize: 8,
                                      color: Colors.teal,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${'code'.tr()}: ${party.code}',
                            style: TextStyle(
                              fontSize: 12,
                              color: dark ? Colors.grey[400] : Colors.grey,
                            ),
                          ),
                          if (party.phone != null && party.phone!.isNotEmpty)
                            Text(
                              '${'phone'.tr()}: ${party.phone}',
                              style: TextStyle(
                                fontSize: 12,
                                color: dark ? Colors.grey[400] : Colors.grey,
                              ),
                            ),
                          if (party.email != null && party.email!.isNotEmpty)
                            Text(
                              '${'email'.tr()}: ${party.email}',
                              style: TextStyle(
                                fontSize: 12,
                                color: dark ? Colors.grey[400] : Colors.grey,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // ✅ حالة النشاط
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: party.isActive
                                ? Colors.green
                                    .withValues(alpha: dark ? 0.3 : 0.1)
                                : Colors.red
                                    .withValues(alpha: dark ? 0.3 : 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            party.isActive ? 'active'.tr() : 'inactive'.tr(),
                            style: TextStyle(
                              fontSize: 11,
                              color: party.isActive ? Colors.green : Colors.red,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (canEdit)
                              IconButton(
                                icon: const Icon(Icons.edit,
                                    size: 20, color: Colors.blue),
                                onPressed: () => _navigateToEditParty(party),
                                tooltip: 'edit'.tr(),
                              ),
                            if (canEdit)
                              IconButton(
                                icon: const Icon(Icons.delete,
                                    size: 20, color: Colors.red),
                                onPressed: () => _deleteParty(party),
                                tooltip: 'delete'.tr(),
                              ),
                          ],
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

  void _showSearchDialog(bool dark) => showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: dark ? ThemeHelper.darkCard : Colors.white,
          title: Text(
            'search_party'.tr(),
            style: TextStyle(color: dark ? Colors.white : Colors.black87),
          ),
          content: TextField(
            autofocus: true,
            style: TextStyle(color: dark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              hintText: 'search_by_name_code_phone_email'.tr(),
              hintStyle:
                  TextStyle(color: dark ? Colors.grey[500] : Colors.grey),
              prefixIcon: Icon(
                Icons.search,
                color: dark ? Colors.grey[400] : null,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: dark ? Colors.grey[700]! : Colors.grey[300]!,
                ),
              ),
              filled: true,
              fillColor: dark ? const Color(0xFF2C2C2C) : Colors.white,
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
          actions: [
            TextButton(
              onPressed: () {
                setState(() => _searchQuery = '');
                Navigator.pop(ctx);
              },
              child: Text(
                'clear'.tr(),
                style: TextStyle(color: dark ? Colors.white70 : null),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'close'.tr(),
                style: TextStyle(color: dark ? Colors.white70 : null),
              ),
            ),
          ],
        ),
      );
}  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final pp = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final canView = pp.hasPermission('parties.view') || pp.isAdmin;
    final canCreate = pp.hasPermission('parties.create') || pp.isAdmin;
    final canEdit = pp.hasPermission('parties.update') || pp.isAdmin;

    if (!canView) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: WorkspaceNavigationScope.maybeOf(context) == null
            ? AppBar(
                title: Text(_getTitle()),
                backgroundColor: pc,
                foregroundColor: Colors.white,
              )
            : null,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline,
                  size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
              const SizedBox(height: 16),
              Text('permission_denied_page'.tr()),
              const SizedBox(height: 8),
              Text('permission_denied_message'.tr()),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: WorkspaceNavigationScope.maybeOf(context) == null
          ? AppBar(
              title: Text(_getTitle()),
              centerTitle: false,
              backgroundColor: pc,
              foregroundColor: Colors.white,
              elevation: 0,
              actions: [
                Consumer<NotificationService>(
                  builder: (_, ns, __) => Stack(
                    children: [
                      IconButton(
                        icon: Icon(
                          ns.unreadCount > 0
                              ? Icons.notifications_active
                              : Icons.notifications_outlined,
                          color: Colors.white,
                        ),
                        onPressed: () => Navigator.of(context)
                            .push(MaterialPageRoute(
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
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                            constraints: const BoxConstraints(
                                minWidth: 18, minHeight: 18),
                            child: Text(
                              ns.unreadCount > 99
                                  ? '99+'
                                  : ns.unreadCount.toString(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (canCreate)
                  IconButton(
                    icon: const Icon(Icons.add, color: Colors.white),
                    onPressed: _navigateToAddParty,
                    tooltip: _getAddTitle(),
                  ),
                IconButton(
                  icon: const Icon(Icons.search, color: Colors.white),
                  onPressed: () => _showSearchDialog(isDark),
                  tooltip: 'search'.tr(),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  onPressed: _refreshData,
                  tooltip: 'refresh'.tr(),
                ),
              ],
            )
          : null,
      body: ResponsivePageContent(
        maxWidth: 1200,
        child: Column(
          children: [
            if (WorkspaceNavigationScope.maybeOf(context) != null)
              _workspaceActions(pc, canCreate, isDark),
            Expanded(
              child: _isLoading
                  ? Center(child: CircularProgressIndicator(color: pc))
                  : _error != null
                      ? _buildError(pc)
                      : _parties.isEmpty
                          ? _buildEmpty(canCreate, pc, isDark)
                          : RefreshIndicator(
                              onRefresh: _refreshData,
                              color: pc,
                              backgroundColor:
                                  isDark ? ThemeHelper.darkCard : Colors.white,
                              child: _buildList(
                                  settings, canView, canEdit, isDark, pc),
                            ),
            ),
          ],
        ),
      ),
      floatingActionButton: canCreate &&
              WorkspaceNavigationScope.maybeOf(context) == null
          ? FloatingActionButton(
              onPressed: _navigateToAddParty,
              backgroundColor: pc,
              tooltip: _getAddTitle(),
              child: const Icon(Icons.add, color: Colors.white),
            )
          : null,
    );
  }

  Widget _workspaceActions(Color color, bool canCreate, bool isDark) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          Expanded(child: Text(_getTitle(), style: const TextStyle(fontWeight: FontWeight.w600))),
          IconButton(tooltip: 'search'.tr(), onPressed: () => _showSearchDialog(isDark), icon: const Icon(Icons.search)),
          IconButton(tooltip: 'refresh'.tr(), onPressed: _refreshData, icon: const Icon(Icons.refresh)),
          if (canCreate) IconButton(tooltip: _getAddTitle(), onPressed: _navigateToAddParty, icon: Icon(Icons.add, color: color)),
        ]),
      );

  Widget _buildError(Color pc) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadParties,
              style: ElevatedButton.styleFrom(backgroundColor: pc),
              child: Text('retry'.tr()),
            ),
          ],
        ),
      );

  Widget _buildEmpty(bool canCreate, Color pc, bool dark) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people,
                size: 64, color: dark ? Colors.grey[400] : Colors.grey),
            const SizedBox(height: 16),
            Text('no_parties'.tr(),
                style: TextStyle(
                    fontSize: 18,
                    color: dark ? Colors.white70 : Colors.black54)),
            if (canCreate) ...[
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _navigateToAddParty,
                icon: const Icon(Icons.add),
                label: Text(_getAddTitle()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ],
        ),
      );

  Widget _buildList(
    SettingsProvider settings,
    bool canView,
    bool canEdit,
    bool dark,
    Color pc,
  ) =>
      ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _filteredParties.length,
        itemBuilder: (_, i) {
          final party = _filteredParties[i];
          final roleColor = _getRoleColor(party);
          final roleIcon = _getRoleIcon(party);

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            elevation: dark ? 2 : 2,
            color: dark ? ThemeHelper.darkCard : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: InkWell(
              onTap: canView ? () => _navigateToPartyDetails(party) : null,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: roleColor.withValues(alpha: dark ? 0.3 : 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Icon(
                          roleIcon,
                          size: 28,
                          color: roleColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                party.displayName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: dark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const SizedBox(width: 8),
                              // ✅ عرض شارة الأدوار
                              if (party.isMultiRole)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.purple.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'multi_role'.tr(),
                                    style: const TextStyle(
                                      fontSize: 8,
                                      color: Colors.purple,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              if (party.isCustomer)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'customer'.tr(),
                                    style: const TextStyle(
                                      fontSize: 8,
                                      color: Colors.blue,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              if (party.isSupplier)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.orange.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'supplier'.tr(),
                                    style: const TextStyle(
                                      fontSize: 8,
                                      color: Colors.orange,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              if (party.isEmployee)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.teal.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'employee'.tr(),
                                    style: const TextStyle(
                                      fontSize: 8,
                                      color: Colors.teal,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${'code'.tr()}: ${party.code}',
                            style: TextStyle(
                              fontSize: 12,
                              color: dark ? Colors.grey[400] : Colors.grey,
                            ),
                          ),
                          if (party.phone != null && party.phone!.isNotEmpty)
                            Text(
                              '${'phone'.tr()}: ${party.phone}',
                              style: TextStyle(
                                fontSize: 12,
                                color: dark ? Colors.grey[400] : Colors.grey,
                              ),
                            ),
                          if (party.email != null && party.email!.isNotEmpty)
                            Text(
                              '${'email'.tr()}: ${party.email}',
                              style: TextStyle(
                                fontSize: 12,
                                color: dark ? Colors.grey[400] : Colors.grey,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // ✅ حالة النشاط
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: party.isActive
                                ? Colors.green
                                    .withValues(alpha: dark ? 0.3 : 0.1)
                                : Colors.red
                                    .withValues(alpha: dark ? 0.3 : 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            party.isActive ? 'active'.tr() : 'inactive'.tr(),
                            style: TextStyle(
                              fontSize: 11,
                              color: party.isActive ? Colors.green : Colors.red,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (canEdit)
                              IconButton(
                                icon: const Icon(Icons.edit,
                                    size: 20, color: Colors.blue),
                                onPressed: () => _navigateToEditParty(party),
                                tooltip: 'edit'.tr(),
                              ),
                            if (canEdit)
                              IconButton(
                                icon: const Icon(Icons.delete,
                                    size: 20, color: Colors.red),
                                onPressed: () => _deleteParty(party),
                                tooltip: 'delete'.tr(),
                              ),
                          ],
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

  void _showSearchDialog(bool dark) => showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: dark ? ThemeHelper.darkCard : Colors.white,
          title: Text(
            'search_party'.tr(),
            style: TextStyle(color: dark ? Colors.white : Colors.black87),
          ),
          content: TextField(
            autofocus: true,
            style: TextStyle(color: dark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              hintText: 'search_by_name_code_phone_email'.tr(),
              hintStyle:
                  TextStyle(color: dark ? Colors.grey[500] : Colors.grey),
              prefixIcon: Icon(
                Icons.search,
                color: dark ? Colors.grey[400] : null,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: dark ? Colors.grey[700]! : Colors.grey[300]!,
                ),
              ),
              filled: true,
              fillColor: dark ? const Color(0xFF2C2C2C) : Colors.white,
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
          actions: [
            TextButton(
              onPressed: () {
                setState(() => _searchQuery = '');
                Navigator.pop(ctx);
              },
              child: Text(
                'clear'.tr(),
                style: TextStyle(color: dark ? Colors.white70 : null),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'close'.tr(),
                style: TextStyle(color: dark ? Colors.white70 : null),
              ),
            ),
          ],
        ),
      );
}
