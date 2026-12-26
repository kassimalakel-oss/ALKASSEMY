// lib/screens/subscriptions/subscription_expired_screen.dart
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../providers/settings_provider.dart';
import '../../providers/subscription_provider.dart';
import '../../models/subscription_plan_model.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/wallet_payment_dialog.dart'; // ✅ أُضيف
import 'subscription_plans_screen.dart';
// ❌ تم حذف: import 'subscription_checkout_screen.dart';

class SubscriptionExpiredScreen extends StatefulWidget {
  final String companyId;
  final String? expiredPlanId;
  final String? expiredPlanName;

  const SubscriptionExpiredScreen({
    super.key,
    required this.companyId,
    this.expiredPlanId,
    this.expiredPlanName,
  });

  @override
  State<SubscriptionExpiredScreen> createState() =>
      _SubscriptionExpiredScreenState();
}

class _SubscriptionExpiredScreenState extends State<SubscriptionExpiredScreen>
    with WidgetsBindingObserver {
  bool _isLoading = true;
  List<SubscriptionPlanModel> _plans = [];
  SubscriptionPlanModel? _recommendedPlan;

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
      await provider.loadPlans();

      _plans = provider.plans;

      if (widget.expiredPlanId != null && _plans.isNotEmpty) {
        try {
          _recommendedPlan = _plans.firstWhere(
            (p) => p.id == widget.expiredPlanId,
          );
        } catch (_) {
          _recommendedPlan = _plans.isNotEmpty ? _plans.first : null;
        }
      } else {
        _recommendedPlan = _plans.isNotEmpty ? _plans.first : null;
      }

      await provider.loadCurrentSubscription(widget.companyId);
      await provider.loadWalletPayments(widget.companyId); // ✅ أُضيف
    } catch (e) {
      if (kDebugMode) print('Error loading data: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ============================================================
  // ✅ استدعاء WalletPaymentDialog مباشرة (نفس نمط SubscriptionPlansScreen)
  // ============================================================
  Future<void> _navigateToCheckout(SubscriptionPlanModel plan) async {
    final result = await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => WalletPaymentDialog(
        plan: plan,
        companyId: widget.companyId,
      ),
    );

    if (result == null || !mounted) return;

    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final userId = authService.currentUser?.id ?? '';
      final provider =
          Provider.of<SubscriptionProvider>(context, listen: false);

      final success = await provider.requestWalletSubscription(
        companyId: widget.companyId,
        planId: plan.id!,
        userId: userId,
        walletAccountId: result['walletAccountId']!,
        senderName: result['senderName']!,
        senderPhone: result['senderPhone']!,
        transactionReference: result['transactionReference']!,
        notes: result['notes'],
      );

      if (!mounted) return;

      if (success) {
        _showSuccessDialog(
          'subscription_request_sent'.tr(),
          'subscription_request_review'.tr(),
        );
        await _loadData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.error ?? 'request_failed'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _startTrial(SubscriptionPlanModel plan) async {
    if (plan.trialDays <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_trial_support'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('start_trial'.tr()),
        content: Text(
          'confirm_trial_start'.tr(args: [plan.trialDays.toString()]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: Text('start_trial'.tr()),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final userId = authService.currentUser?.id ?? '';
      final provider =
          Provider.of<SubscriptionProvider>(context, listen: false);

      final success = await provider.startTrial(
        companyId: widget.companyId,
        planId: plan.id!,
        userId: userId,
      );

      if (mounted) {
        setState(() => _isLoading = false);
        if (success) {
          _showSuccessDialog(
            'trial_started'.tr(),
            'trial_started_message'.tr(args: [plan.trialDays.toString()]),
          );
          await _loadData();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(provider.error ?? 'trial_start_failed'.tr()),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showAllPlans() {
    final authService = Provider.of<AuthService>(context, listen: false);
    final userId = authService.currentUser?.id ?? '';

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SubscriptionPlansScreen(
          companyId: widget.companyId,
          userId: userId,
        ),
      ),
    ).then((_) => _loadData());
  }

  void _showSuccessDialog(String title, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: Colors.green, size: 60),
        title: Text(title, textAlign: TextAlign.center),
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
              child: Text('ok'.tr()),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ عرض قائمة الطلبات المعلقة (نفس نمط SubscriptionPlansScreen)
  // ============================================================
  void _showPendingPaymentsList() {
    final provider = Provider.of<SubscriptionProvider>(context, listen: false);
    final pendingPayments = provider.pendingPayments;
    final settings = _settings;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'pending_requests'.tr(),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'pending_requests_desc'.tr(),
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: pendingPayments.isEmpty
                  ? Center(child: Text('no_pending_requests'.tr()))
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.all(16),
                      itemCount: pendingPayments.length,
                      itemBuilder: (_, i) {
                        final payment = pendingPayments[i];
                        final sub =
                            payment['subscription'] as Map<String, dynamic>?;
                        final plan = sub?['plan'] as Map<String, dynamic>?;
                        final amount = payment['amount'] as num;
                        final createdAt =
                            DateTime.parse(payment['created_at'] as String);

                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: ListTile(
                            leading:
                                const Icon(Icons.pending, color: Colors.orange),
                            title: Text(
                                plan?['display_name'] ?? 'unknown_plan'.tr()),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    '${'amount'.tr()}: ${settings.formatMoney(amount.toDouble())}'),
                                Text(
                                  '${'date'.tr()}: ${createdAt.toLocal().toString().substring(0, 16)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: isDark ? ThemeHelper.darkBackground : Colors.grey[50],
      body: SafeArea(
        child: _isLoading
            ? Center(
                child: CircularProgressIndicator(
                  color: primaryColor,
                ),
              )
            : Consumer<SubscriptionProvider>(
                builder: (context, provider, _) {
                  final pendingPayments = provider.pendingPayments;

                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // ============================================================
                        // 🚨 أيقونة انتهاء الاشتراك
                        // ============================================================
                        Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            color: Colors.red
                                .withValues(alpha: isDark ? 0.2 : 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.warning_amber_rounded,
                            size: 64,
                            color: Colors.red,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // ============================================================
                        // 📝 النصوص التوضيحية
                        // ============================================================
                        Text(
                          'subscription_expired_title'.tr(),
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          widget.expiredPlanName != null
                              ? 'subscription_expired_plan'
                                  .tr(args: [widget.expiredPlanName!])
                              : 'subscription_expired_generic'.tr(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'renew_subscription_to_continue'.tr(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: isDark ? Colors.grey[500] : Colors.grey[500],
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 32),

                        // ============================================================
                        // 📋 الخطة الموصى بها
                        // ============================================================
                        if (_recommendedPlan != null) ...[
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.grey[800] : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: primaryColor.withValues(alpha: 0.3),
                                width: 2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    _getPlanIcon(_recommendedPlan!.code),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _recommendedPlan!.displayName,
                                            style: const TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Text(
                                            _recommendedPlan!.typeName,
                                            style: TextStyle(
                                              color: Colors.grey[600],
                                              fontSize: 14,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (_recommendedPlan!.trialDays > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.green.shade100,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          '${'trial_days'.tr()} ${_recommendedPlan!.trialDays}',
                                          style: TextStyle(
                                            color: Colors.green.shade800,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Text(
                                      settings
                                          .formatMoney(_recommendedPlan!.price),
                                      style: TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                        color: primaryColor,
                                      ),
                                    ),
                                    const Spacer(),
                                    if (_recommendedPlan!.trialDays > 0)
                                      OutlinedButton.icon(
                                        onPressed: () =>
                                            _startTrial(_recommendedPlan!),
                                        icon: const Icon(Icons.rocket_launch,
                                            size: 18),
                                        label: Text('try_free'.tr()),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.green,
                                          side: BorderSide(
                                              color: Colors.green.shade300),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                      ),
                                    const SizedBox(width: 8),
                                    ElevatedButton.icon(
                                      onPressed: () => _navigateToCheckout(
                                          _recommendedPlan!),
                                      icon: const Icon(Icons.refresh, size: 18),
                                      label: Text('renew'.tr()),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: primaryColor,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 24),

                        // ============================================================
                        // 🔔 زر الطلبات المعلقة (إن وجدت)
                        // ============================================================
                        if (pendingPayments.isNotEmpty) ...[
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _showPendingPaymentsList,
                              icon: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  const Icon(Icons.pending_actions),
                                  Positioned(
                                    right: -6,
                                    top: -6,
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(
                                        color: Colors.orange,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Text(
                                        '${pendingPayments.length}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              label: Text('pending_requests'.tr()),
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        // ============================================================
                        // 🔄 خيارات إضافية
                        // ============================================================
                        if (_plans.length > 1) ...[
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _showAllPlans,
                              icon: const Icon(Icons.view_list),
                              label: Text('view_all_plans'.tr()),
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        // ============================================================
                        // 🚪 تسجيل الخروج
                        // ============================================================
                        TextButton(
                          onPressed: () {
                            Navigator.pushNamedAndRemoveUntil(
                              context,
                              '/login',
                              (route) => false,
                            );
                          },
                          child: Text(
                            'logout'.tr(),
                            style: TextStyle(
                              color:
                                  isDark ? Colors.grey[400] : Colors.grey[600],
                            ),
                          ),
                        ),

                        // ============================================================
                        // 📞 زر الاتصال بالدعم
                        // ============================================================
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('lbl_اتصل_بنا_على_773902584'.tr()),
                                backgroundColor: Colors.blue,
                              ),
                            );
                          },
                          icon: Icon(
                            Icons.support_agent,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                            size: 18,
                          ),
                          label: Text(
                            'need_help_contact_support'.tr(),
                            style: TextStyle(
                              color:
                                  isDark ? Colors.grey[400] : Colors.grey[600],
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }

  // ============================================================
  // 🎨 دوال مساعدة
  // ============================================================

  Widget _getPlanIcon(String code) {
    IconData icon;
    Color color;
    switch (code.toLowerCase()) {
      case 'bronze':
        icon = Icons.workspace_premium;
        color = const Color(0xFFCD7F32);
        break;
      case 'silver':
        icon = Icons.workspace_premium;
        color = const Color(0xFFC0C0C0);
        break;
      case 'gold':
        icon = Icons.workspace_premium;
        color = const Color(0xFFFFD700);
        break;
      case 'diamond':
        icon = Icons.diamond;
        color = const Color(0xFFB9F2FF);
        break;
      default:
        icon = Icons.auto_awesome;
        color = Colors.grey;
    }
    return Icon(icon, size: 32, color: color);
  }
}
