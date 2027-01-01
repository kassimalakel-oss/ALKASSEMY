// lib/screens/pos/close_session_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/pos_service.dart';
import '../../services/auth_service.dart';
import '../../models/pos_session_model.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../utils/theme_helper.dart';

class CloseSessionScreen extends StatefulWidget {
  const CloseSessionScreen({super.key});

  @override
  State<CloseSessionScreen> createState() => _CloseSessionScreenState();
}

class _CloseSessionScreenState extends State<CloseSessionScreen> {
  final _actualCashController = TextEditingController();
  final _notesController = TextEditingController();
  bool _isLoading = false;
  bool _isClosing = false;
  PosSessionModel? _session;
  List<Map<String, dynamic>> _paymentSummary = [];

  @override
  void initState() {
    super.initState();
    _loadSessionData();
  }

  Future<void> _loadSessionData() async {
    setState(() => _isLoading = true);
    try {
      final posService = Provider.of<PosService>(context, listen: false);
      final session = posService.currentSession;

      if (session != null) {
        final transactions =
            await posService.getSessionTransactions(sessionId: session.id!);
        double totalCash = 0, totalCard = 0, totalTransfer = 0, totalWallet = 0;

        for (var t in transactions) {
          switch (t.paymentMethod) {
            case 'cash':
              totalCash += t.totalAmount;
              break;
            case 'card':
              totalCard += t.totalAmount;
              break;
            case 'transfer':
              totalTransfer += t.totalAmount;
              break;
            case 'wallet':
            case 'bank':
              totalWallet += t.totalAmount;
              break;
          }
        }

        if (mounted) {
          setState(() {
            _session = session;
            _paymentSummary = [
              {
                'method': 'cash'.tr(),
                'key': 'cash',
                'icon': Icons.money,
                'amount': totalCash,
                'color': Colors.green
              },
              {
                'method': 'credit_card'.tr(),
                'key': 'card',
                'icon': Icons.credit_card,
                'amount': totalCard,
                'color': Colors.blue
              },
              {
                'method': 'bank_transfer'.tr(),
                'key': 'transfer',
                'icon': Icons.account_balance,
                'amount': totalTransfer,
                'color': Colors.orange
              },
              {
                'method': 'wallet'.tr(),
                'key': 'wallet',
                'icon': Icons.account_balance_wallet,
                'amount': totalWallet,
                'color': Colors.purple
              },
            ];

            final cashMethod = _paymentSummary.firstWhere(
                (p) => p['method'] == 'cash'.tr(),
                orElse: () => {'method': 'cash'.tr(), 'amount': 0.0});
            final expectedCash =
                (cashMethod['amount'] as double) + session.openingBalance;
            _actualCashController.text = expectedCash.toStringAsFixed(2);
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _closeSession() async {
    if (_session == null) return;
    final actualCash = double.tryParse(_actualCashController.text) ?? 0;
    final cashMethod = _paymentSummary.firstWhere(
        (p) => p['method'] == 'cash'.tr(),
        orElse: () => {'amount': 0.0});
    final expectedCash =
        (cashMethod['amount'] as double) + _session!.openingBalance;
    final difference = actualCash - expectedCash;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (difference.abs() > 0.01) {
      final confirmDiff = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
          title: Text('cash_difference_warning'.tr(),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    '${'expected_cash'.tr()}: ${expectedCash.toStringAsFixed(2)}',
                    style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black87)),
                Text('${'actual_cash'.tr()}: ${actualCash.toStringAsFixed(2)}',
                    style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black87)),
                Divider(color: isDark ? Colors.grey[600] : Colors.grey[300]),
                Text(
                    '${'difference_label'.tr()}: ${difference.toStringAsFixed(2)}',
                    style: TextStyle(
                        color: difference > 0 ? Colors.green : Colors.red,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                Text('confirm_close_with_difference'.tr(),
                    style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black54)),
              ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('cancel'.tr(),
                    style: TextStyle(color: isDark ? Colors.white70 : null))),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                child: Text('record_diff_close'.tr())),
          ],
        ),
      );
      if (confirmDiff != true || !mounted) return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
        title: Text('confirm_close_session'.tr(),
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        content: Text(
            '${'confirm_close_message'.tr()}\n${'actual_cash'.tr()}: ${actualCash.toStringAsFixed(2)}',
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr(),
                  style: TextStyle(color: isDark ? Colors.white70 : null))),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: Text('close_session_btn'.tr())),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _isClosing = true);
    try {
      final posService = Provider.of<PosService>(context, listen: false);
      final authService = Provider.of<AuthService>(context, listen: false);
      final userId = authService.currentUser?.id;
      final result = await posService.closeSession(
          sessionId: _session!.id!,
          actualCash: actualCash,
          userId: userId ?? '',
          notes:
              _notesController.text.isNotEmpty ? _notesController.text : null);
      if (mounted) {
        if (result.isSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('session_closed_success'.tr()),
              backgroundColor: Colors.green));
          Navigator.pop(context, true);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(result.failureOrThrow.message),
              backgroundColor: Colors.red));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isClosing = false);
    }
  }

  @override
  void dispose() {
    _actualCashController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    final canCloseSession =
        permissionProvider.hasPermission('pos.close_session') ||
            permissionProvider.hasPermission('pos.edit') ||
            permissionProvider.isAdmin;
    final canViewSessionReports =
        permissionProvider.hasPermission('pos.reports') ||
            permissionProvider.isAdmin;

    if (!canViewSessionReports && !canCloseSession) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
            title: Text('close_session'.tr()),
            backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0),
        body: Center(
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.lock_outline,
              size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
          const SizedBox(height: 16),
          Text('permission_denied_page'.tr(),
              style:
                  TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          const SizedBox(height: 8),
          Text('permission_denied_message'.tr(),
              style: TextStyle(
                  color: isDark ? Colors.grey[500] : Colors.grey[600])),
        ])),
      );
    }

    if (_isLoading) {
      return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
              title: Text('close_session'.tr()), backgroundColor: Theme.of(context).colorScheme.surface,
              foregroundColor: Theme.of(context).colorScheme.onSurface),
          body: Center(child: CircularProgressIndicator(color: primaryColor)));
    }
    if (_session == null) {
      return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
              title: Text('close_session'.tr()),
              backgroundColor: Theme.of(context).colorScheme.surface,
              foregroundColor: Theme.of(context).colorScheme.onSurface),
          body: Center(
              child: Text('no_open_session'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54))));
    }

    final cashMethod = _paymentSummary.firstWhere(
        (p) => p['method'] == 'cash'.tr(),
        orElse: () => {'amount': 0.0});
    final expectedCash =
        (cashMethod['amount'] as double) + _session!.openingBalance;
    final actualCash = double.tryParse(_actualCashController.text) ?? 0;
    final difference = actualCash - expectedCash;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
          title: Text('close_session_title'.tr()),
          backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0),
      body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Card(
              color: Theme.of(context).colorScheme.surface,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    Icon(Icons.point_of_sale, size: 48, color: primaryColor),
                    const SizedBox(height: 12),
                    Text('${'session'.tr()}: ${_session!.sessionNumber}',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface)),
                    const SizedBox(height: 8),
                    Text(
                        '${'opened_at'.tr()}: ${_formatDateTime(_session!.openedAt)}',
                        style: TextStyle(
                            color: isDark
                                ? Colors.grey[400]
                                : Colors.grey.shade600)),
                    Text(
                        '${'total_transactions'.tr()}: ${_session!.totalTransactions}',
                        style: TextStyle(
                            color: isDark
                                ? Colors.grey[400]
                                : Colors.grey.shade600)),
                  ])),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(8)),
                    child: Icon(Icons.currency_exchange,
                  color: Theme.of(context).colorScheme.onSurfaceVariant, size: 20)),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('base_currency'.tr(),
                      style:
                          TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
                  Text('${settings.currencyCode} (${settings.currencySymbol})',
                      style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 16,
                          fontWeight: FontWeight.bold)),
                ]),
              ]),
            ),
            Card(
              color: Theme.of(context).colorScheme.surface,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('payment_summary'.tr(),
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.onSurface)),
                        const SizedBox(height: 12),
                        ..._paymentSummary.map((p) => ListTile(
                              leading: Icon(p['icon'] as IconData,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant),
                              title: Text(p['method'] as String,
                                  style: TextStyle(
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87)),
                              trailing: Text(
                                  settings.formatMoney(p['amount'] as double),
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87)),
                            )),
                        Divider(
                            color:
                                isDark ? Colors.grey[600] : Colors.grey[300]),
                        ListTile(
                            leading: Icon(Icons.account_balance_wallet,
                                color: primaryColor),
                            title: Text('opening_balance'.tr(),
                                style: TextStyle(
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87)),
                            trailing: Text(
                                settings.formatMoney(_session!.openingBalance),
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold))),
                        ListTile(
                            leading: Icon(Icons.summarize,
                                color: Theme.of(context).colorScheme.onSurfaceVariant),
                            title: Text('total_sales'.tr(),
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87)),
                            trailing: Text(
                                settings.formatMoney(_session!.totalSales),
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18,
                                    color: Colors.green))),
                      ])),
            ),
            const SizedBox(height: 16),
            Card(
              color: Theme.of(context).colorScheme.surface,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('cash_details'.tr(),
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.onSurface)),
                        const SizedBox(height: 12),
                        ListTile(
                            leading:
                                Icon(Icons.calculate, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            title: Text('expected_cash'.tr(),
                                style: TextStyle(
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87)),
                            subtitle: Text('expected_cash_desc'.tr(),
                                style: TextStyle(
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey.shade600)),
                            trailing: Text(settings.formatMoney(expectedCash),
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87))),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _actualCashController,
                          enabled: canCloseSession,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface),
                          decoration: InputDecoration(
                              labelText: 'actual_cash'.tr(),
                              labelStyle: TextStyle(
                                  color: isDark ? Colors.grey[400] : null),
                              prefixIcon: Icon(Icons.money,
                                  color: isDark ? Colors.grey[400] : null),
                              suffixText: settings.currencySymbol,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                              filled: true,
                              fillColor: Theme.of(context).colorScheme.surface),
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: difference.abs() < 0.01
                                  ? Colors.green
                                      .withValues(alpha: isDark ? 0.3 : 0.1)
                                  : Colors.red
                                      .withValues(alpha: isDark ? 0.3 : 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: difference.abs() < 0.01
                                      ? Colors.green
                                      : Colors.red)),
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('difference_label'.tr(),
                                    style: TextStyle(
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black87)),
                                Text(
                                    '${difference >= 0 ? '+' : ''}${settings.formatMoney(difference)}',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 18,
                                        color: difference.abs() < 0.01
                                            ? Colors.green
                                            : Colors.red)),
                              ]),
                        ),
                      ])),
            ),
            const SizedBox(height: 16),
            TextFormField(
                controller: _notesController,
                enabled: canCloseSession,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
                decoration: InputDecoration(
                    labelText: 'notes'.tr(),
                    labelStyle:
                        TextStyle(color: isDark ? Colors.grey[400] : null),
                    prefixIcon: Icon(Icons.note,
                        color: isDark ? Colors.grey[400] : null),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surface),
                maxLines: 2),
            const SizedBox(height: 24),
            SizedBox(
              height: 55,
              child: ElevatedButton(
                onPressed:
                    (!canCloseSession || _isClosing) ? null : _closeSession,
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    disabledBackgroundColor: Colors.red.withValues(alpha: 0.4),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    elevation: isDark ? 2 : 4),
                child: _isClosing
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text('close_session_btn'.tr(),
                        style: const TextStyle(
                            fontSize: 20,
                            color: Colors.white,
                            fontWeight: FontWeight.bold)),
              ),
            ),
          ])),
    );
  }

  String _formatDateTime(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}
