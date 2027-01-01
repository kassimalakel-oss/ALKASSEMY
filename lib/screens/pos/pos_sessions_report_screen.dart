// lib/screens/pos/pos_sessions_report_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/pos_service.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../models/pos_session_model.dart';
import '../../providers/settings_provider.dart';
import '../../utils/theme_helper.dart';
import '../notifications/notifications_screen.dart';

class PosSessionsReportScreen extends StatefulWidget {
  const PosSessionsReportScreen({super.key});

  @override
  State<PosSessionsReportScreen> createState() =>
      _PosSessionsReportScreenState();
}

class _PosSessionsReportScreenState extends State<PosSessionsReportScreen>
    with WidgetsBindingObserver {
  List<PosSessionModel> _sessions = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSessions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ✅ الاستماع لتغييرات اللغة
  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadSessions() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final posService = Provider.of<PosService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;
      if (companyId != null) {
        final sessions = await posService.getSessions(
            companyId: companyId, limit: 100, offset: 0);
        if (mounted) setState(() => _sessions = sessions);
      } else {
        if (mounted) setState(() => _error = 'company_not_found'.tr());
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  @override
  Widget build(BuildContext context) {
    // ✅ استخدام settingsProvider بدلاً من watch
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('sessions_report'.tr()),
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
                            color: Theme.of(context).colorScheme.onSurfaceVariant),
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
                                  textAlign: TextAlign.center))),
                  ])),
          IconButton(
              icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
              onPressed: _loadSessions,
              tooltip: 'refresh'.tr()),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : _error != null
              ? Center(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                      const Icon(Icons.error_outline,
                          size: 48, color: Colors.red),
                      const SizedBox(height: 16),
                      Text('${'error'.tr()}: $_error',
                          style: TextStyle(
                              color: isDark ? Colors.white70 : Colors.black87)),
                      const SizedBox(height: 16),
                      ElevatedButton(
                          onPressed: _loadSessions,
                          style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor),
                          child: Text('retry'.tr())),
                    ]))
              : _sessions.isEmpty
                  ? Center(
                      child: Text('no_sessions'.tr(),
                          style: TextStyle(
                              color: isDark ? Colors.white70 : Colors.black54)))
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _sessions.length,
                      itemBuilder: (_, i) {
                        final s = _sessions[i];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          color: Theme.of(context).colorScheme.surface,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: BorderSide(
                                color: Theme.of(context).colorScheme.outlineVariant,
                              ),
                            ),
                          child: ExpansionTile(
                            leading: Icon(
                                s.isOpen ? Icons.lock_open : Icons.lock,
                                color: Theme.of(context).colorScheme.onSurfaceVariant),
                            title: Text(s.sessionNumber,
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87)),
                            subtitle: Text(
                                '${s.totalTransactions} ${'transactions'.tr()} - ${s.isOpen ? 'open_status'.tr() : 'closed_status'.tr()}',
                                style: TextStyle(
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey.shade600)),
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(children: [
                                  _row('session_number'.tr(), s.sessionNumber,
                                      isDark),
                                  _row(
                                      'cashier'.tr(),
                                      s.cashierName ?? 'unspecified'.tr(),
                                      isDark),
                                  _row(
                                      'warehouse'.tr(),
                                      s.warehouseName ?? 'unspecified'.tr(),
                                      isDark),
                                  // ✅ التاريخ المنسق
                                  _row('opened_at'.tr(),
                                      _formatDateTime(s.openedAt), isDark),
                                  if (s.closedAt != null)
                                    _row('closed_at'.tr(),
                                        _formatDateTime(s.closedAt!), isDark),
                                  // ✅ استخدام formatMoney لجميع المبالغ
                                  _row(
                                      'opening_balance'.tr(),
                                      settings.formatMoney(s.openingBalance),
                                      isDark),
                                  _row(
                                      'total_sales'.tr(),
                                      settings.formatMoney(s.totalSales),
                                      isDark),
                                  _row(
                                      'cash'.tr(),
                                      settings.formatMoney(s.totalCash),
                                      isDark),
                                  _row(
                                      'credit_card'.tr(),
                                      settings.formatMoney(s.totalCard),
                                      isDark),
                                  _row(
                                      'bank_transfer'.tr(),
                                      settings.formatMoney(s.totalTransfer),
                                      isDark),
                                  _row(
                                      'wallet'.tr(),
                                      settings.formatMoney(s.totalWallet),
                                      isDark),
                                  Divider(
                                      color: isDark
                                          ? Colors.grey[600]
                                          : Colors.grey[300]),
                                  _row(
                                      'expected_cash'.tr(),
                                      settings.formatMoney(s.expectedCash),
                                      isDark),
                                  _row(
                                      'actual_cash'.tr(),
                                      settings.formatMoney(s.actualCash),
                                      isDark),
                                  // ✅ الفرق النقدي مع تنسيق العملة
                                  if (s.cashDifference != 0)
                                    _row(
                                        'cash_difference'.tr(),
                                        settings.formatMoney(s.cashDifference),
                                        isDark,
                                        isNeg: s.cashDifference < 0),
                                  const SizedBox(height: 8),
                                  if (s.closingNotes != null)
                                    _row('closing_notes'.tr(), s.closingNotes!,
                                        isDark),
                                ]),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
    );
  }

  Widget _row(String l, String v, bool isDark, {bool isNeg = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child:
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(l,
              style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey.shade600)),
          Text(v,
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isNeg ? Colors.red : (isDark ? Colors.white : null))),
        ]),
      );

  // ✅ تنسيق التاريخ والوقت حسب اللغة
  String _formatDateTime(DateTime d) {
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
      return '${d.day} ${months[d.month - 1]} ${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }
}
