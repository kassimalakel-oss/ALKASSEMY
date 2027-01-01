// lib/screens/parties/party_details_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/party_service.dart';
import '../../services/reports_service.dart';
import '../../models/party_model.dart';
import '../../models/ledger_entry.dart';
import '../reports/party_statement_screen.dart';
import '../../utils/theme_helper.dart';
import 'edit_party_screen.dart';
import '../dashboard/workspace_navigation_scope.dart';

class PartyDetailsScreen extends StatefulWidget {
  final PartyModel party;
  final int initialTab;

  const PartyDetailsScreen({
    super.key,
    required this.party,
    this.initialTab = 0,
  });

  @override
  State<PartyDetailsScreen> createState() => _PartyDetailsScreenState();
}

class _PartyDetailsScreenState extends State<PartyDetailsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late PartyModel _party;
  bool _isLoading = false;
  String? _ledgerRole;
  bool _ledgerLoading = false;
  String? _ledgerError;
  List<LedgerEntry> _ledgerLines = [];
  PartyModel? _parentParty;
  List<PartyModel> _childParties = [];

  final PartyService _partyService = PartyService();
  final ReportsService _reportsService = ReportsService();

  @override
  void initState() {
    super.initState();
    _party = widget.party;
    _ledgerRole = _party.roles.length == 1 ? _party.roles.first : null;
    _tabController = TabController(
      length: 3,
      initialIndex: widget.initialTab.clamp(0, 2),
      vsync: this,
    );
    _loadRelationships();
    if (_ledgerRole != null) _loadLedger(_ledgerRole!);
  }

  Future<void> _loadRelationships() async {
    if (_party.id == null) return;
    final hierarchy = await _partyService.getPartyHierarchy(
      companyId: _party.companyId,
      partyId: _party.id!,
    );
    if (!mounted) return;
    setState(() {
      _parentParty = hierarchy['parent'] as PartyModel?;
      _childParties = (hierarchy['children'] as List<PartyModel>? ?? []);
    });
  }

  Future<void> _loadLedger(String role) async {
    if (role == 'customer' && !_party.isCustomer) return;
    if (role == 'supplier' && !_party.isSupplier) return;
    if (role == 'employee' && !_party.isEmployee) return;
    if (!['customer', 'supplier', 'employee'].contains(role)) return;
    setState(() {
      _ledgerLoading = true;
      _ledgerError = null;
      _ledgerRole = role;
    });
    try {
      final entries = await _reportsService.getPartyLedger(
        partyId: _party.id!,
        partyType: role,
      );
      if (_reportsService.error != null) {
        throw StateError(_reportsService.error!);
      }
      double runningBalance = 0;
      final lines = entries.map((entry) {
        runningBalance += role == 'customer'
            ? entry.debit - entry.credit
            : entry.credit - entry.debit;
        return entry.copyWith(balance: runningBalance);
      }).toList();
      if (mounted) setState(() => _ledgerLines = lines);
    } catch (e) {
      if (mounted) {
        setState(() {
          _ledgerLines = [];
          _ledgerError = e.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _ledgerLoading = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _reportsService.dispose();
    super.dispose();
  }

  Future<void> _refreshData() async {
    setState(() => _isLoading = true);
    try {
      final updated = await _partyService.getPartyById(_party.id!);
      if (updated != null && mounted) {
        setState(() => _party = updated);
        await _loadRelationships();
        if (_ledgerRole != null) await _loadLedger(_ledgerRole!);
      }
    } catch (e) {
      debugPrint('Error refreshing party: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateToEdit() {
    final pp = Provider.of<PermissionProvider>(context, listen: false);
    if (!pp.hasPermission('parties.update')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('permission_denied_action'.tr()),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    final screen = EditPartyScreen(party: _party);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'edit'.tr(), onClosed: _refreshData);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    ).then((_) => _refreshData());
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
    context.watch<SettingsProvider>();
    final pp = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final canView = pp.hasPermission('parties.view') || pp.isAdmin;

    if (!canView) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'back'.tr(),
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              final workspace = WorkspaceNavigationScope.maybeOf(context);
              if (workspace != null) {
                workspace.closeCurrentPage();
              } else {
                Navigator.pop(context);
              }
            },
          ),
          title: Text(_party.displayName),
          centerTitle: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.lock_outline,
                size: 64,
                color: isDark ? Colors.grey[400] : Colors.grey,
              ),
              const SizedBox(height: 16),
              Text(
                'permission_denied_page'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'permission_denied_message'.tr(),
                style: TextStyle(
                  color: isDark ? Colors.grey[500] : Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(_party.displayName),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: _navigateToEdit,
            tooltip: 'edit'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshData,
            tooltip: 'refresh'.tr(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(
              icon: const Icon(Icons.info, color: Colors.white),
              text: 'info'.tr(),
            ),
            Tab(
              icon: const Icon(Icons.assignment, color: Colors.white),
              text: 'transactions'.tr(),
            ),
            Tab(
              icon: const Icon(Icons.settings, color: Colors.white),
              text: 'settings'.tr(),
            ),
          ],
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildInfoTab(),
                _buildTransactionsTab(),
                _buildSettingsTab(),
              ],
            ),
    );
  }

  Widget _buildInfoTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final roleColor = _getRoleColor(_party);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ✅ بطاقة الهوية
          Card(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 70,
                        height: 70,
                        decoration: BoxDecoration(
                          color: roleColor.withValues(
                            alpha: isDark ? 0.3 : 0.1,
                          ),
                          borderRadius: BorderRadius.circular(35),
                        ),
                        child: Center(
                          child: Icon(
                            _getRoleIcon(_party),
                            size: 36,
                            color: roleColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _party.displayName,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${'code'.tr()}: ${_party.code}',
                              style: TextStyle(
                                fontSize: 14,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[600],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _party.isActive
                                        ? Colors.green.withValues(alpha: 0.1)
                                        : Colors.red.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    _party.isActive
                                        ? 'active'.tr()
                                        : 'inactive'.tr(),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: _party.isActive
                                          ? Colors.green
                                          : Colors.red,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                if (_party.isMultiRole)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.purple.withValues(
                                        alpha: 0.1,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'multi_role'.tr(),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.purple,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                if (_party.isCustomer)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.blue.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'customer'.tr(),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.blue,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                if (_party.isSupplier)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.withValues(
                                        alpha: 0.1,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'supplier'.tr(),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.orange,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                if (_party.isEmployee)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.teal.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'employee'.tr(),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.teal,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          Card(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'relationships'.tr(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_parentParty == null)
                    _buildInfoTile(
                      Icons.apartment,
                      'parent_company'.tr(),
                      'no_parent_company'.tr(),
                      isDark,
                    )
                  else
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.apartment),
                      title: Text('parent_company'.tr()),
                      subtitle: Text(_parentParty!.displayName),
                      trailing: const Icon(Icons.open_in_new),
                      onTap: () {
                        final screen = PartyDetailsScreen(party: _parentParty!);
                        final workspace = WorkspaceNavigationScope.maybeOf(
                          context,
                        );
                        if (workspace != null) {
                          workspace.openPage(screen, _parentParty!.displayName);
                        } else {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => screen),
                          );
                        }
                      },
                    ),
                  if (_childParties.isNotEmpty) ...[
                    const Divider(),
                    Text(
                      'related_contacts'.tr(),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    ..._childParties.map(
                      (child) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_outline),
                        title: Text(child.displayName),
                        subtitle: Text(child.contactType.tr()),
                        trailing: Text(child.code),
                        onTap: () {
                          final screen = PartyDetailsScreen(party: child);
                          final workspace = WorkspaceNavigationScope.maybeOf(
                            context,
                          );
                          if (workspace != null) {
                            workspace.openPage(screen, child.displayName);
                          } else {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => screen),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ✅ معلومات الاتصال
          Card(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'contact_info'.tr(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildInfoTile(
                    Icons.phone,
                    'phone'.tr(),
                    _party.phone ?? '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.email,
                    'email'.tr(),
                    _party.email ?? '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.location_on,
                    'address'.tr(),
                    _party.address ?? '-',
                    isDark,
                  ),
                ],
              ),
            ),
          ),

          // ✅ معلومات إضافية
          Card(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'additional_info'.tr(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildInfoTile(
                    Icons.badge_outlined,
                    'entity_kind'.tr(),
                    _party.entityKind.tr(),
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.category_outlined,
                    'contact_type'.tr(),
                    _party.contactType.tr(),
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.apartment,
                    'company_name'.tr(),
                    _party.companyName ?? '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.phone_android,
                    'mobile'.tr(),
                    _party.mobile ?? '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.location_city,
                    'city'.tr(),
                    _party.city ?? '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.public,
                    'country'.tr(),
                    _party.country ?? '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.markunread_mailbox,
                    'postal_code'.tr(),
                    _party.postalCode ?? '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.receipt,
                    'tax_number'.tr(),
                    _party.taxNumber ?? '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.receipt_long,
                    'vat_number'.tr(),
                    _party.vatNumber ?? '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.business_center,
                    'commercial_register'.tr(),
                    _party.commercialRegister ?? '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.language,
                    'website'.tr(),
                    _party.website ?? '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.currency_exchange,
                    'preferred_currency'.tr(),
                    _party.preferredCurrency,
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.event,
                    'credit_days'.tr(),
                    _party.creditDays.toString(),
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.credit_card,
                    'credit_limit'.tr(),
                    _party.creditLimit != null
                        ? '${_party.creditLimit!.toStringAsFixed(2)} ${context.watch<SettingsProvider>().currencySymbol}'
                        : '-',
                    isDark,
                  ),
                  _buildInfoTile(
                    Icons.calendar_today,
                    'created_at'.tr(),
                    _party.createdAt.toLocal().toString().split('.').first,
                    isDark,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoTile(
    IconData icon,
    String label,
    String value,
    bool isDark,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 18,
            color: isDark ? Colors.grey[400] : Colors.grey[600],
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionsTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final role = _ledgerRole;
    final balance = _ledgerLines.isEmpty ? 0.0 : _ledgerLines.last.balance;
    final ledgerRoles = <String>[
      if (_party.isCustomer) 'customer',
      if (_party.isSupplier) 'supplier',
      if (_party.isEmployee) 'employee',
    ];

    if (role == null) {
      if (ledgerRoles.isEmpty) {
        return Center(child: Text('no_party_ledger_role'.tr()));
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.account_balance_outlined,
                size: 42,
                color: ThemeHelper.primaryColor,
              ),
              const SizedBox(height: 12),
              Text(
                'statement_type'.tr(),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              DropdownButton<String>(
                hint: Text('statement_type'.tr()),
                value: null,
                items: ledgerRoles
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(switch (value) {
                          'customer' => 'customer_statement'.tr(),
                          'supplier' => 'supplier_statement'.tr(),
                          _ => 'employee_statement'.tr(),
                        }),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) _loadLedger(value);
                },
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadLedger(role),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (ledgerRoles.length > 1)
            DropdownButtonFormField<String>(
              initialValue: role,
              decoration: InputDecoration(
                labelText: 'statement_type'.tr(),
                border: const OutlineInputBorder(),
              ),
              items: ledgerRoles
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(switch (value) {
                        'customer' => 'customer_statement'.tr(),
                        'supplier' => 'supplier_statement'.tr(),
                        _ => 'employee_statement'.tr(),
                      }),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) _loadLedger(value);
              },
            ),
          const SizedBox(height: 12),
          Card(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          role == 'customer'
                              ? 'customer_balance'.tr()
                              : (role == 'supplier'
                                    ? 'supplier_balance'.tr()
                                    : 'employee_balance'.tr()),
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          balance.toStringAsFixed(2),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    color: ThemeHelper.primaryColor,
                    size: 30,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (role != 'employee')
            OutlinedButton.icon(
              onPressed: () {
                final type = role == 'customer'
                    ? StatementType.customer
                    : StatementType.supplier;
                final screen = PartyStatementScreen(
                  initialType: type,
                  initialPartyId: _party.id,
                );
                final workspace = WorkspaceNavigationScope.maybeOf(context);
                if (workspace != null) {
                  workspace.openPage(screen, 'open_full_statement'.tr());
                } else {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => screen),
                  );
                }
              },
              icon: const Icon(Icons.open_in_new),
              label: Text('open_full_statement'.tr()),
            ),
          if (_ledgerLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            ),
          if (_ledgerError != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _ledgerError!,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          if (!_ledgerLoading && _ledgerLines.isEmpty && _ledgerError == null)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text('no_transactions'.tr())),
            ),
          ..._ledgerLines.reversed.map((entry) {
            final date = entry.formattedDate;
            final reference =
                entry.reference ?? entry.entryType ?? 'journal_entry'.tr();
            final debit = entry.debit;
            final credit = entry.credit;
            final running = entry.balance;
            return Card(
              color: isDark ? ThemeHelper.darkCard : Colors.white,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(
                  entry.isOpening ? Icons.flag_outlined : Icons.receipt_long,
                ),
                title: Text(reference),
                subtitle: Text(
                  '$date\n${entry.description}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: true,
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${'debit'.tr()} ${debit.toStringAsFixed(2)}',
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                    ),
                    Text(
                      '${'credit'.tr()} ${credit.toStringAsFixed(2)}',
                      style: const TextStyle(color: Colors.green, fontSize: 12),
                    ),
                    Text(
                      '${'balance'.tr()} ${running.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSettingsTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pp = Provider.of<PermissionProvider>(context);
    final canEdit = pp.hasPermission('parties.update') || pp.isAdmin;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'settings'.tr(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    title: Text(
                      'active'.tr(),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    subtitle: Text(
                      'activate_deactivate_party'.tr(),
                      style: TextStyle(
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                    value: _party.isActive,
                    onChanged: canEdit
                        ? (v) async {
                            final updated = await _partyService.updateParty(
                              _party.id!,
                              {'is_active': v},
                            );
                            if (updated != null && mounted) {
                              setState(() => _party = updated);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    v
                                        ? 'party_activated'.tr()
                                        : 'party_deactivated'.tr(),
                                  ),
                                  backgroundColor: v
                                      ? Colors.green
                                      : Colors.orange,
                                ),
                              );
                            }
                          }
                        : null,
                    activeThumbColor: ThemeHelper.primaryColor,
                  ),
                  if (!canEdit)
                    const Padding(
                      padding: EdgeInsets.all(8.0),
                      child: Text(
                        'permission_denied_action',
                        style: TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
