// lib/screens/subscriptions/subscription_status_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/subscription_provider.dart';
import '../../utils/theme_helper.dart';
import 'package:flutter/foundation.dart';
import 'subscription_plans_screen.dart';

class SubscriptionStatusScreen extends StatefulWidget {
  final String companyId;

  const SubscriptionStatusScreen({super.key, required this.companyId});

  @override
  State<SubscriptionStatusScreen> createState() =>
      _SubscriptionStatusScreenState();
}

class _SubscriptionStatusScreenState extends State<SubscriptionStatusScreen>
    with WidgetsBindingObserver {
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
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

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final provider =
          Provider.of<SubscriptionProvider>(context, listen: false);
      await provider.loadCurrentSubscription(widget.companyId);
      await provider.loadWalletPayments(widget.companyId);
    } catch (e) {
      if (kDebugMode) print('Error loading subscription status: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    final provider = Provider.of<SubscriptionProvider>(context);
    final subscription = provider.currentSubscription;
    final pendingPayments = provider.pendingPayments;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('subscription_status'.tr()),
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
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ============================================================
                  // حالة الاشتراك
                  // ============================================================
                  _buildSubscriptionStatus(
                      subscription, isDark, primaryColor, settings),

                  const SizedBox(height: 24),

                  // ============================================================
                  // طلبات الدفع المعلقة
                  // ============================================================
                  if (pendingPayments.isNotEmpty)
                    _buildPendingPayments(
                        pendingPayments, isDark, primaryColor, settings),

                  const SizedBox(height: 24),

                  // ============================================================
                  // خطط الاشتراك
                  // ============================================================
                  _buildSubscriptionPlansCard(isDark, primaryColor),
                ],
              ),
            ),
    );
  }

  Widget _buildSubscriptionStatus(
    Map<String, dynamic>? subscription,
    bool isDark,
    Color primaryColor,
    SettingsProvider settings,
  ) {
    if (subscription == null) {
      return Card(
        color: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  size: 64, color: Colors.orange),
              const SizedBox(height: 16),
              Text(
                'no_active_subscription'.tr(),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'choose_plan_to_subscribe'.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SubscriptionPlansScreen(
                        companyId: widget.companyId,
                        userId: '',
                      ),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                ),
                child: Text('view_plans'.tr()),
              ),
            ],
          ),
        ),
      );
    }

    final plan = subscription['plan'] as Map<String, dynamic>?;
    final status = subscription['status'] as String;
    final endDate = subscription['end_date'] as String?;
    final startDate = subscription['start_date'] as String?;

    Color statusColor;
    String statusText;
    IconData statusIcon;

    switch (status) {
      case 'active':
        statusColor = Colors.green;
        statusText = 'active'.tr();
        statusIcon = Icons.check_circle;
        break;
      case 'trial':
        statusColor = Colors.blue;
        statusText = 'trial_period'.tr();
        statusIcon = Icons.rocket_launch;
        break;
      case 'pending':
        statusColor = Colors.orange;
        statusText = 'pending_review'.tr();
        statusIcon = Icons.pending;
        break;
      case 'expired':
        statusColor = Colors.red;
        statusText = 'expired'.tr();
        statusIcon = Icons.timer_off;
        break;
      default:
        statusColor = Colors.grey;
        statusText = status;
        statusIcon = Icons.info;
    }

    final amountPaid = (subscription['amount_paid'] as num?)?.toDouble() ?? 0;

    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(statusIcon, color: statusColor, size: 28),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan?['display_name'] ??
                            plan?['name_ar'] ??
                            'unknown_plan'.tr(),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      Text(
                        '${'status'.tr()}: $statusText',
                        style: TextStyle(color: statusColor),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(
                        color: statusColor, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: _infoItem(
                    'start_date'.tr(),
                    startDate?.split('T').first ?? '---',
                    Icons.calendar_today,
                    isDark,
                  ),
                ),
                Expanded(
                  child: _infoItem(
                    'end_date'.tr(),
                    endDate?.split('T').first ?? '---',
                    Icons.calendar_month,
                    isDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _infoItem(
                    'amount_paid'.tr(),
                    // ✅ استخدام formatMoney
                    settings.formatMoney(amountPaid),
                    Icons.attach_money,
                    isDark,
                  ),
                ),
                Expanded(
                  child: _infoItem(
                    'payment_method'.tr(),
                    subscription['payment_method'] ?? '---',
                    Icons.payment,
                    isDark,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoItem(String label, String value, IconData icon, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon,
                size: 14, color: isDark ? Colors.grey[400] : Colors.grey[600]),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _buildPendingPayments(
    List<Map<String, dynamic>> payments,
    bool isDark,
    Color primaryColor,
    SettingsProvider settings,
  ) {
    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'pending_payments'.tr(),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...payments.map((payment) {
              final amount = (payment['amount'] as num).toDouble();
              final date = payment['created_at'] as String;
              final ref = payment['transaction_reference'] as String;

              return Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: const BoxDecoration(
                  border: Border(
                      bottom: BorderSide(color: Colors.grey, width: 0.1)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.pending, color: Colors.orange),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ✅ استخدام formatMoney
                          Text(
                            settings.formatMoney(amount),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            '${'transaction_number'.tr()}: $ref',
                            style: TextStyle(
                              fontSize: 12,
                              color:
                                  isDark ? Colors.grey[400] : Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      date.split('T').first,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildSubscriptionPlansCard(bool isDark, Color primaryColor) {
    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.workspace_premium, color: primaryColor),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'other_subscription_plans'.tr(),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'browse_compare_plans'.tr(),
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SubscriptionPlansScreen(
                      companyId: widget.companyId,
                      userId: '',
                    ),
                  ),
                ).then((_) => _loadData());
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
              ),
              child: Text('view'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
