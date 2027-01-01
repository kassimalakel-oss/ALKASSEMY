// lib/screens/journal/journal_entries_list_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:alqasemysoft/providers/settings_provider.dart';
import 'package:alqasemysoft/providers/permission_provider.dart';
import 'package:alqasemysoft/providers/accounting_provider.dart';
import 'package:alqasemysoft/services/auth_service.dart';
import 'package:alqasemysoft/services/notification_service.dart';
import 'package:alqasemysoft/models/journal_entry_model.dart';
import 'package:alqasemysoft/utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'package:alqasemysoft/widgets/currency_selector.dart';
import 'package:alqasemysoft/widgets/currency_display_badge.dart';
import 'add_journal_entry_screen.dart';
import 'journal_entry_details_screen.dart';
import '../notifications/notifications_screen.dart';

class JournalEntriesListScreen extends StatefulWidget {
  const JournalEntriesListScreen({super.key});

  @override
  State<JournalEntriesListScreen> createState() =>
      _JournalEntriesListScreenState();
}

class _JournalEntriesListScreenState extends State<JournalEntriesListScreen>
    with WidgetsBindingObserver {
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // ✅ التحميل الآمن بعد بناء الشاشة
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadEntries();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  // ✅ دالة التحميل (تستخدم البيانات المخزنة مؤقتاً أو تفرض التحديث)
  Future<void> _loadEntries({bool forceRefresh = false}) async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final accountingProvider =
        Provider.of<AccountingProvider>(context, listen: false);
    final companyId = await authService.getCurrentCompanyId();

    if (!mounted || companyId == null) return;

    await accountingProvider.loadCompleteEntries(
      companyId: companyId,
      forceRefresh: forceRefresh,
    );
  }

  // ✅ دالة التحديث (عند السحب للتحديث)
  Future<void> _refreshData() async {
    await _loadEntries(forceRefresh: true);
  }

  // ✅ الحصول على القيود من الـ Provider والتصفية
  List<CompleteJournalEntry> get _filteredEntries {
    final accountingProvider =
        Provider.of<AccountingProvider>(context, listen: false);
    final completeEntries = accountingProvider.completeEntries;

    if (_searchQuery.isEmpty) return completeEntries;

    return completeEntries
        .where((c) =>
            c.entry.description
                .toLowerCase()
                .contains(_searchQuery.toLowerCase()) ||
            c.entry.entryNumber.toString().contains(_searchQuery))
        .toList();
  }

  void _navigateToAddEntry() {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('journals.create')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(const AddJournalEntryScreen(), 'journal_entries'.tr(), onClosed: () {
        if (mounted) _refreshData();
      });
      return;
    }
    Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AddJournalEntryScreen()))
        .then((_) => _refreshData()); // تحديث القائمة بعد العودة
  }

  void _navigateToEntryDetails(JournalEntryModel entry) {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('journals.view')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    final screen = JournalEntryDetailsScreen(entryId: entry.id!);
    if (workspace != null) {
      workspace.openPage(screen, 'journal_entries'.tr(), onClosed: () {
        if (mounted) _loadEntries();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadEntries());
  }

  void _printEntry(JournalEntryModel entry) {
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('journals.view')) {
      _showPermissionDeniedMessage();
      return;
    }
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    final screen = JournalEntryDetailsScreen(
        entryId: entry.id!, printOnLoad: true);
    if (workspace != null) {
      workspace.openPage(screen, 'journal_entries'.tr());
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('permission_denied_action'.tr()),
        backgroundColor: Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final accountingProvider = context.watch<AccountingProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    final permissionProvider = context.watch<PermissionProvider>();
    final canViewJournals = permissionProvider.hasPermission('journals.view') ||
        permissionProvider.isAdmin;
    final canCreateJournal =
        permissionProvider.hasPermission('journals.create') ||
            permissionProvider.isAdmin;

    // ✅ حالة التحميل والأخطاء من المزود
    final isLoading = accountingProvider.isLoadingEntries;
    final error = accountingProvider.entriesError;
    final entries = _filteredEntries;

    if (!canViewJournals) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: WorkspaceNavigationScope.maybeOf(context) == null ? AppBar(
          title: Text('journal_entries'.tr()),
          centerTitle: false,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
          actions: const [
            CurrencySelector(),
            CurrencyDisplayBadge(),
          ],
        ) : null,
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
                      color: isDark ? Colors.grey[500] : Colors.grey[600])),
            ],
          ),
        ),
      );
    }

    final inWorkspace = WorkspaceNavigationScope.maybeOf(context) != null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: !inWorkspace ? AppBar(
        title: Text('journal_entries'.tr()),
        centerTitle: false,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          const CurrencySelector(),
          const CurrencyDisplayBadge(),
          Consumer<NotificationService>(
            builder: (context, ns, _) => Stack(
              children: [
                IconButton(
                  icon: Icon(
                    ns.unreadCount > 0
                        ? Icons.notifications_active
                        : Icons.notifications_outlined,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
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
                          constraints:
                              const BoxConstraints(minWidth: 18, minHeight: 18),
                          child: Text(
                              ns.unreadCount > 99
                                  ? '99+'
                                  : ns.unreadCount.toString(),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold),
                              textAlign: TextAlign.center))),
              ],
            ),
          ),
          IconButton(
              icon: Icon(Icons.search, color: Theme.of(context).colorScheme.onSurfaceVariant),
              onPressed: () => _showSearchDialog(isDark),
              tooltip: 'search'.tr()),
          IconButton(
              icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
              onPressed: _refreshData,
              tooltip: 'refresh'.tr()),
        ],
      ) : null,
      body: ResponsivePageContent(
        child: Column(
          children: [
            if (inWorkspace)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'journal_entries'.tr(),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => _showSearchDialog(isDark),
                      tooltip: 'search'.tr(),
                      icon: const Icon(Icons.search),
                    ),
                    IconButton(
                      onPressed: _refreshData,
                      tooltip: 'refresh'.tr(),
                      icon: const Icon(Icons.refresh),
                    ),
                    if (canCreateJournal)
                      FilledButton.icon(
                        onPressed: _navigateToAddEntry,
                        icon: const Icon(Icons.add, size: 18),
                        label: Text('add_journal_entry'.tr()),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: isLoading && accountingProvider.completeEntries.isEmpty
                  ? Center(child: CircularProgressIndicator(color: primaryColor))
                  : error != null && accountingProvider.completeEntries.isEmpty
                      ? _buildErrorWidget(primaryColor, error)
                      : entries.isEmpty
                          ? (accountingProvider.completeEntries.isEmpty
                              ? _buildEmptyWidget(canCreateJournal, isDark, primaryColor)
                              : _buildNoResultsWidget(isDark))
                          : RefreshIndicator(
                              onRefresh: _refreshData,
                              color: primaryColor,
                              backgroundColor:
                                  isDark ? ThemeHelper.darkCard : Colors.white,
                              child: _buildEntriesList(
                                settings, entries, canViewJournals, isDark, primaryColor,
                              ),
                            ),
            ),
          ],
        ),
      ),
      floatingActionButton: inWorkspace || !canCreateJournal
          ? null
          : FloatingActionButton(
              onPressed: _navigateToAddEntry,
              backgroundColor: primaryColor,
              tooltip: 'add_journal_entry'.tr(),
              child: const Icon(Icons.add, color: Colors.white),
            ),
    );
  }

  Widget _buildErrorWidget(Color primaryColor, String error) {
    return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      const Icon(Icons.error_outline, size: 64, color: Colors.red),
      const SizedBox(height: 16),
      Text(error, style: const TextStyle(color: Colors.red)),
      const SizedBox(height: 16),
      ElevatedButton(
        onPressed: () => _loadEntries(forceRefresh: true),
        style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
        child: Text('retry'.tr(), style: const TextStyle(color: Colors.white)),
      ),
    ]));
  }

  Widget _buildNoResultsWidget(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'no_results_found'.tr(),
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => setState(() => _searchQuery = ''),
            icon: const Icon(Icons.clear),
            label: Text('clear'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyWidget(
      bool canCreateJournal, bool isDark, Color primaryColor) {
    return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(Icons.receipt,
          size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
      const SizedBox(height: 16),
      Text('no_entries'.tr(),
          style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white70 : Colors.black54)),
      if (canCreateJournal) ...[
        const SizedBox(height: 24),
        ElevatedButton.icon(
            onPressed: _navigateToAddEntry,
            icon: const Icon(Icons.add),
            label: Text('add_journal_entry'.tr()),
            style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)))),
      ],
    ]));
  }

  Widget _buildEntriesList(
      SettingsProvider settings,
      List<CompleteJournalEntry> entries,
      bool canViewJournals,
      bool isDark,
      Color primaryColor) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final complete = entries[index];
        final entry = complete.entry;
        final detailsCount = complete.details.length;

        final displayTotal =
            settings.convertToDisplayCurrency(complete.totalDebit);

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          child: InkWell(
            onTap:
                canViewJournals ? () => _navigateToEntryDetails(entry) : null,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(children: [
                    Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12)),
                        child: Center(
                            child: Text('#${entry.displayNumber}',
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context).colorScheme.onSurfaceVariant)))),
                    const SizedBox(width: 16),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(entry.description,
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      isDark ? Colors.white : Colors.black87),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.calendar_today,
                                      size: 14,
                                      color: isDark
                                          ? Colors.grey[400]
                                          : Colors.grey.shade500),
                                  const SizedBox(width: 4),
                                  Text(entry.formattedDate,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: isDark
                                              ? Colors.grey[400]
                                              : Colors.grey.shade600)),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.list_alt,
                                      size: 14,
                                      color: isDark
                                          ? Colors.grey[400]
                                          : Colors.grey.shade500),
                                  const SizedBox(width: 4),
                                  Text(
                                      'lines_count'
                                          .tr(args: [detailsCount.toString()]),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: isDark
                                              ? Colors.grey[400]
                                              : Colors.grey.shade600)),
                                ],
                              ),
                              if (entry.isPosted)
                                Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                        color: Colors.green.withValues(
                                            alpha: isDark ? 0.3 : 0.1),
                                        borderRadius: BorderRadius.circular(4)),
                                    child: Text('posted'.tr(),
                                        style: const TextStyle(
                                            fontSize: 10,
                                            color: Colors.green))),
                            ],
                          ),
                        ])),
                  ]),
                  const SizedBox(height: 12),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                        color: isDark ? Colors.grey[800] : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(8)),
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('entry_total'.tr(),
                              style: TextStyle(
                                  fontSize: 12,
                                  color:
                                      isDark ? Colors.grey[400] : Colors.grey)),
                          Text(
                            settings.formatMoney(displayTotal),
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: primaryColor),
                          ),
                        ]),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      if (canViewJournals)
                        TextButton.icon(
                            onPressed: () => _printEntry(entry),
                            icon: const Icon(Icons.print, size: 18),
                            label: Text('print'.tr()),
                            style: TextButton.styleFrom(
                                foregroundColor: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey.shade700)),
                      if (canViewJournals)
                        TextButton.icon(
                            onPressed: () => _navigateToEntryDetails(entry),
                            icon: const Icon(Icons.visibility, size: 18),
                            label: Text('entry_details'.tr()),
                            style: TextButton.styleFrom(
                                foregroundColor: Colors.blue)),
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
        builder: (ctx) => AlertDialog(
              backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
              title: Text(
                'search_entries'.tr(),
                style: TextStyle(color: isDark ? Colors.white : Colors.black87),
              ),
              content: TextField(
                  autofocus: true,
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87),
                  decoration: InputDecoration(
                    hintText: 'search_by_entry_number_or_desc'.tr(),
                    hintStyle: TextStyle(
                        color: isDark ? Colors.grey[500] : Colors.grey),
                    prefixIcon: Icon(Icons.search,
                        color: isDark ? Colors.grey[400] : null),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                          color:
                              isDark ? Colors.grey[700]! : Colors.grey[300]!),
                    ),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v)),
              actions: [
                TextButton(
                    onPressed: () {
                      setState(() => _searchQuery = '');
                      Navigator.pop(ctx);
                    },
                    child: Text('clear'.tr(),
                        style:
                            TextStyle(color: isDark ? Colors.white70 : null))),
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text('close'.tr(),
                        style:
                            TextStyle(color: isDark ? Colors.white70 : null))),
              ],
            ));
  }
}
