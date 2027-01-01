// lib/screens/journal/journal_entry_details_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:alqasemysoft/providers/settings_provider.dart';
import 'package:alqasemysoft/services/accounting_service.dart';
import 'package:alqasemysoft/services/auth_service.dart';
import 'package:alqasemysoft/models/journal_entry_model.dart';
import 'package:alqasemysoft/utils/theme_helper.dart';
import 'package:alqasemysoft/widgets/currency_selector.dart';
import 'package:alqasemysoft/widgets/currency_display_badge.dart';
import 'journal_entry_print_screen.dart';
import 'edit_journal_entry_screen.dart';
import 'package:alqasemysoft/config/supabase_config.dart';
import 'package:alqasemysoft/data/offline/offline_document_repository.dart';
import '../dashboard/workspace_navigation_scope.dart';

class JournalEntryDetailsScreen extends StatefulWidget {
  final String entryId;
  final bool printOnLoad;
  final String? userId;
  final String? companyId;
  final String? branchId;

  const JournalEntryDetailsScreen({
    super.key,
    required this.entryId,
    this.printOnLoad = false,
    this.userId,
    this.companyId,
    this.branchId,
  });

  @override
  State<JournalEntryDetailsScreen> createState() =>
      _JournalEntryDetailsScreenState();
}

class _JournalEntryDetailsScreenState extends State<JournalEntryDetailsScreen>
    with WidgetsBindingObserver {
  CompleteJournalEntry? _entry;
  bool _isLoading = true;
  bool _isLocalOfflineEntry = false;
  String? _error;
  late final AccountingService _accountingService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _accountingService = AccountingService();
    _loadEntry();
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

  Future<void> _loadEntry() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = widget.companyId ?? await authService.getCurrentCompanyId();
      if (companyId != null) {
        final local = await OfflineDocumentRepository().getById(
          companyId: companyId, documentId: widget.entryId);
        _isLocalOfflineEntry = local != null && local.documentType == 'journal_entry';
      }
      final entry = await _accountingService.getCompleteJournalEntry(
        widget.entryId, companyId: companyId);
      if (mounted) setState(() => _entry = entry);
      if (widget.printOnLoad && entry != null && mounted) {
        _navigateToPrintScreen();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateToPrintScreen() {
    if (_entry == null) return;
    final screen = JournalEntryPrintScreen(
      entry: _entry!,
      userId: widget.userId,
      companyId: widget.companyId,
      branchId: widget.branchId,
    );
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'journal_entries'.tr());
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  void _navigateToEditEntry() {
    if (_entry == null) return;
    final screen = EditJournalEntryScreen(entry: _entry!);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'journal_entries'.tr(), onClosed: () {
        if (mounted) _loadEntry();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadEntry());
  }

  Future<void> _postEntry() async {
    if (_entry == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('post_entry'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Text('confirm_post_entry'.tr(),
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('cancel'.tr(),
                style:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green, foregroundColor: Colors.white),
            child: Text('post_entry'.tr()),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      setState(() => _isLoading = true);
      try {
        final success = await _postJournalEntryToDatabase(widget.entryId);
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(success
                  ? 'entry_posted_success'.tr()
                  : 'entry_post_failed'.tr()),
              backgroundColor: success ? Colors.green : Colors.red));
          if (success) _loadEntry();
        }
      } catch (e) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<bool> _postJournalEntryToDatabase(String entryId) async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final userId = widget.userId ?? authService.currentUser?.id;
      await SupabaseConfig.client
          .from(SupabaseConfig.tableJournalEntries)
          .update({
        'is_posted': true,
        'posted_at': DateTime.now().toIso8601String(),
        'posted_by': userId,
      }).eq('id', entryId);
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<void> _deleteEntry() async {
    if (_entry == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('delete_entry'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Text('confirm_delete_entry'.tr(),
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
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
    if (confirm == true && mounted) {
      setState(() => _isLoading = true);
      try {
        await SupabaseConfig.client
            .from(SupabaseConfig.tableJournalEntries)
            .delete()
            .eq('id', widget.entryId);
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('entry_deleted_success'.tr()),
              backgroundColor: Colors.green));
          final workspace = WorkspaceNavigationScope.maybeOf(context);
          if (workspace != null) {
            workspace.closeCurrentPage();
          } else {
            Navigator.pop(context);
          }
        }
      } catch (e) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('entry_delete_failed'.tr()),
            backgroundColor: Colors.red));
      }
    }
  }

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

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;

    final displayCurrency = settings.displayCurrencyCode;
    final displaySymbol = settings.currencySymbol;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface),
          tooltip: 'back'.tr(),
          onPressed: () {
            final workspace = WorkspaceNavigationScope.maybeOf(context);
            if (workspace != null) {
              workspace.closeCurrentPage();
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: Text(
            '${'entry_number'.tr()} #${_entry?.entry.displayNumber ?? ''}'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          const CurrencySelector(),
          const CurrencyDisplayBadge(),
          if (!_isLoading && _entry != null) ...[
            IconButton(
              icon: Icon(Icons.print, color: Theme.of(context).colorScheme.onSurface),
              onPressed: _navigateToPrintScreen,
              tooltip: 'print'.tr(),
            ),
            if (!_entry!.entry.isPosted && !_isLocalOfflineEntry) ...[
              IconButton(
                icon: Icon(Icons.edit, color: Theme.of(context).colorScheme.onSurface),
                onPressed: _navigateToEditEntry,
                tooltip: 'edit'.tr(),
              ),
              IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: _deleteEntry,
                tooltip: 'delete'.tr(),
              ),
            ],
          ],
        ],
      ),
      body: ResponsivePageContent(child: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : _error != null
              ? _buildErrorWidget(primaryColor)
              : _entry == null
                  ? _buildNotFoundWidget(isDark)
                  : _buildEntryDetails(settings, displayCurrency, displaySymbol,
                      isDark, primaryColor, secondaryColor)),
    );
  }

  Widget _buildErrorWidget(Color primaryColor) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(_error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _loadEntry,
            style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
            child: Text('retry'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildNotFoundWidget(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.receipt,
              size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
          const SizedBox(height: 16),
          Text('entry_not_found'.tr(),
              style:
                  TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
        ],
      ),
    );
  }

  Widget _buildEntryDetails(
      SettingsProvider settings,
      String displayCurrency,
      String displaySymbol,
      bool isDark,
      Color primaryColor,
      Color secondaryColor) {
    final displayTotalDebit =
        settings.convertToDisplayCurrency(_entry!.totalDebit);
    final displayTotalCredit =
        settings.convertToDisplayCurrency(_entry!.totalCredit);
    final displayDifference =
        settings.convertToDisplayCurrency(_entry!.difference);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // بطاقة العملة
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [
                        primaryColor.withValues(alpha: 0.9),
                        secondaryColor.withValues(alpha: 0.9)
                      ]
                    : [
                        primaryColor.withValues(alpha: 0.8),
                        secondaryColor.withValues(alpha: 0.8)
                      ],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.currency_exchange,
                      color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('base_currency'.tr(),
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12)),
                    Text('$displayCurrency ($displaySymbol)',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                  ],
                ),
                const Spacer(),
                if (settings.isDisplayCurrencyDifferent)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '1 ${settings.currencyCode} = ${settings.displayExchangeRate.toStringAsFixed(2)} $displayCurrency',
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 10),
                    ),
                  ),
              ],
            ),
          ),

          // بطاقة المعلومات الأساسية والتوجيه المحاسبي
          Card(
            elevation: isDark ? 2 : 4,
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildInfoRow('entry_number'.tr(),
                      '#${_entry!.entry.displayNumber}', isDark),
                  Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
                  _buildInfoRow(
                      'date'.tr(), _formatDate(_entry!.entry.date), isDark),
                  Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
                  _buildInfoRow('entry_description'.tr(),
                      _entry!.entry.description, isDark),
                  Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
                  _buildInfoRow(
                      'status'.tr(),
                      _entry!.entry.isPosted ? 'posted'.tr() : 'draft'.tr(),
                      isDark),
                  Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
                  // ✅ الكود الجديد الخاص بالصندوق المالي
                  _buildInfoRow(
                    'lbl_الصندوق_المالي'.tr(),
                    _entry!.entry.cashBoxId != null
                        ? (_entry!.entry.cashBoxName ?? 'tr_local_e5c9f3'.tr())
                        : 'tr_local_695fcf'.tr(),
                    isDark,
                  ),
                  Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
                  _buildInfoRow(
                    'filter_report_period'.tr(),
                    _entry!.entry.periodId != null
                        ? 'tr_local_60656d'.tr()
                        : 'current_period'.tr(),
                    isDark,
                  ),
                  Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
                  _buildInfoRow('created_at'.tr(),
                      _formatDate(_entry!.entry.createdAt), isDark),
                  if (_entry!.entry.reference != null &&
                      _entry!.entry.reference!.isNotEmpty) ...[
                    Divider(
                        color: isDark ? Colors.grey[700] : Colors.grey[300]),
                    _buildInfoRow('entry_reference'.tr(),
                        _entry!.entry.reference!, isDark),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // بطاقة تفاصيل القيد
          Card(
            elevation: isDark ? 2 : 4,
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('entry_details'.tr(),
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87)),
                  const SizedBox(height: 16),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey[800] : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 1,
                          child: Text('account_code'.tr(),
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black87)),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text('account_name'.tr(),
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black87)),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text('entry_description'.tr(),
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black87)),
                        ),
                        Expanded(
                          flex: 1,
                          child: Text('debit'.tr(),
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color:
                                      isDark ? Colors.white70 : Colors.black87),
                              textAlign: TextAlign.center),
                        ),
                        Expanded(
                          flex: 1,
                          child: Text('credit'.tr(),
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color:
                                      isDark ? Colors.white70 : Colors.black87),
                              textAlign: TextAlign.center),
                        ),
                      ],
                    ),
                  ),
                  ..._entry!.details.map((d) {
                    final displayDebit =
                        settings.convertToDisplayCurrency(d.debit);
                    final displayCredit =
                        settings.convertToDisplayCurrency(d.credit);

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 1,
                            child: Text(d.account?.code ?? d.accountId,
                                style: TextStyle(
                                    fontSize: 13,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black87)),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              d.account?.getDisplayName(context) ?? '',
                              style: TextStyle(
                                  fontSize: 13,
                                  color:
                                      isDark ? Colors.white : Colors.black87),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              d.displayDescription,
                              style: TextStyle(
                                  fontSize: 13,
                                  color:
                                      isDark ? Colors.white70 : Colors.black87),
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Expanded(
                            flex: 1,
                            child: Text(
                              d.debit > 0
                                  ? settings.formatMoney(displayDebit)
                                  : '',
                              style: const TextStyle(
                                  color: Colors.red, fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          Expanded(
                            flex: 1,
                            child: Text(
                              d.credit > 0
                                  ? settings.formatMoney(displayCredit)
                                  : '',
                              style: const TextStyle(
                                  color: Colors.green, fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  Divider(
                      thickness: 1.5,
                      color: isDark ? Colors.grey[600] : Colors.grey[300]),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: isDark ? 0.2 : 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Expanded(flex: 3, child: SizedBox()),
                        Expanded(
                          flex: 2,
                          child: Text('total'.tr(),
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color:
                                      isDark ? Colors.white : Colors.black87)),
                        ),
                        Expanded(
                          flex: 1,
                          child: Text(settings.formatMoney(displayTotalDebit),
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.red,
                                  fontSize: 14),
                              textAlign: TextAlign.center),
                        ),
                        Expanded(
                          flex: 1,
                          child: Text(settings.formatMoney(displayTotalCredit),
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                  fontSize: 14),
                              textAlign: TextAlign.center),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: (_entry!.isBalanced ? Colors.green : Colors.red)
                            .withValues(alpha: isDark ? 0.3 : 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color:
                                (_entry!.isBalanced ? Colors.green : Colors.red)
                                    .withValues(alpha: isDark ? 0.5 : 0.3)),
                      ),
                      child: Text(
                        _entry!.isBalanced
                            ? 'balanced'.tr()
                            : '${'unbalanced'.tr()} - ${'difference'.tr()}: ${settings.formatMoney(displayDifference)}',
                        style: TextStyle(
                          color: _entry!.isBalanced ? Colors.green : Colors.red,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _buildPrintButton(primaryColor, isDark),
          const SizedBox(height: 12),
          if (!_entry!.entry.isPosted && !_isLocalOfflineEntry) _buildPostButton(),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildPrintButton(Color primaryColor, bool isDark) {
    return ElevatedButton.icon(
      onPressed: _navigateToPrintScreen,
      icon: const Icon(Icons.print),
      label: Text('print_entry'.tr()),
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: isDark ? 2 : 4,
      ),
    );
  }

  Widget _buildPostButton() {
    return ElevatedButton.icon(
      onPressed: _postEntry,
      icon: const Icon(Icons.check_circle),
      label: Text('post_entry'.tr()),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, bool isDark) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 110,
              child: Text(label,
                  style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey,
                      fontSize: 14)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(value,
                  style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                      color: isDark ? Colors.white : Colors.black87)),
            ),
          ],
        ),
      );
}
