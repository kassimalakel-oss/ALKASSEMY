// lib/screens/subscriptions/subscription_plans_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/subscription_provider.dart';
import '../../models/subscription_plan_model.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/wallet_payment_dialog.dart';

class SubscriptionPlansScreen extends StatefulWidget {
  final String companyId;
  final String userId;

  const SubscriptionPlansScreen({
    super.key,
    required this.companyId,
    required this.userId,
  });

  @override
  State<SubscriptionPlansScreen> createState() =>
      _SubscriptionPlansScreenState();
}

class _SubscriptionPlansScreenState extends State<SubscriptionPlansScreen>
    with WidgetsBindingObserver {
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadData();
      }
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
      Future.microtask(() => setState(() {}));
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final provider =
          Provider.of<SubscriptionProvider>(context, listen: false);
      await provider.loadPlans();
      await provider.loadCurrentSubscription(widget.companyId);
      await provider.loadWalletPayments(widget.companyId);
      if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _requestSubscription(SubscriptionPlanModel plan) async {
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

    final provider = Provider.of<SubscriptionProvider>(context, listen: false);

    final success = await provider.requestWalletSubscription(
      companyId: widget.companyId,
      planId: plan.id!,
      userId: widget.userId,
      walletAccountId: result['walletAccountId']!,
      senderName: result['senderName']!,
      senderPhone: result['senderPhone']!,
      transactionReference: result['transactionReference']!,
      notes: result['notes'],
    );

    if (mounted) {
      setState(() => _isLoading = false);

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
    }
  }

  void _showPendingPaymentDetails(Map<String, dynamic> payment) {
    final status = payment['status'] as String;
    final amount = payment['amount'] as num;
    final createdAt = DateTime.parse(payment['created_at'] as String);
    final transactionRef = payment['transaction_reference'] as String;

    String statusText;
    Color statusColor;
    IconData statusIcon;

    switch (status) {
      case 'pending':
        statusText = 'pending_review'.tr();
        statusColor = Colors.orange;
        statusIcon = Icons.pending;
        break;
      case 'approved':
        statusText = 'approved'.tr();
        statusColor = Colors.green;
        statusIcon = Icons.check_circle;
        break;
      case 'rejected':
        statusText = 'rejected'.tr();
        statusColor = Colors.red;
        statusIcon = Icons.cancel;
        break;
      default:
        statusText = status;
        statusColor = Colors.grey;
        statusIcon = Icons.info;
    }


    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(statusIcon, color: statusColor),
            const SizedBox(width: 8),
            Text('payment_details'.tr()),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _detailRow('status'.tr(), statusText, statusColor),
            const Divider(),
            _detailRow('amount'.tr(), _formatUsd(amount), Colors.black),
            _detailRow('transaction_number'.tr(), transactionRef, Colors.black),
            _detailRow(
                'request_date'.tr(),
                createdAt.toLocal().toString().substring(0, 16),
                Colors.grey[600]!),
            if (payment['sender_name'] != null)
              _detailRow(
                  'sender_name'.tr(), payment['sender_name'], Colors.black),
            if (payment['sender_phone'] != null)
              _detailRow(
                  'phone_number'.tr(), payment['sender_phone'], Colors.black),
            if (payment['rejection_reason'] != null)
              _detailRow('rejection_reason'.tr(), payment['rejection_reason'],
                  Colors.red),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('ok'.tr()),
          ),
        ],
      ),
    );
  }

  String _formatUsd(num amount) => String.fromCharCode(36) + amount.toStringAsFixed(0);

  Widget _detailRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label: ', style: const TextStyle(fontWeight: FontWeight.bold)),
          Expanded(
            child: Text(value, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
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

    final provider = Provider.of<SubscriptionProvider>(context, listen: false);
    final success = await provider.startTrial(
      companyId: widget.companyId,
      planId: plan.id!,
      userId: widget.userId,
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
  }

  void _showPendingPaymentsList() {
    final provider = Provider.of<SubscriptionProvider>(context, listen: false);
    final pendingPayments = provider.pendingPayments;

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
                                    '${'amount'.tr()}: ${_formatUsd(amount)}'),
                                Text(
                                  '${'date'.tr()}: ${createdAt.toLocal().toString().substring(0, 16)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                            trailing:
                                const Icon(Icons.arrow_forward_ios, size: 16),
                            onTap: () {
                              Navigator.pop(ctx);
                              _showPendingPaymentDetails(payment);
                            },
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
    final primaryColor = ThemeHelper.primaryColor;
    final provider = Provider.of<SubscriptionProvider>(context);

    final plans = provider.plans;
    final currentSubscription = provider.currentSubscription;
    final pendingPayments = provider.pendingPayments;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('subscription_plans'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (pendingPayments.isNotEmpty)
            Stack(
              children: [
                IconButton(
                  icon: const Icon(Icons.pending_actions),
                  onPressed: _showPendingPaymentsList,
                ),
                Positioned(
                  right: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${pendingPayments.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: _isLoading || provider.isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : plans.isEmpty
              ? Center(child: Text('no_plans_available'.tr()))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: plans.length,
                  itemBuilder: (_, i) {
                    final plan = plans[i];
                    final isCurrent =
                        currentSubscription?['plan_id'] == plan.id;

                    bool isPending = false;
                    Map<String, dynamic> pendingPayment = {};

                    for (var p in pendingPayments) {
                      final sub = p['subscription'];
                      if (sub != null &&
                          sub is Map &&
                          sub['plan_id'] == plan.id) {
                        isPending = true;
                        pendingPayment = p;
                        break;
                      }
                    }

                    return Card(
                      margin: const EdgeInsets.only(bottom: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              _getPlanIcon(plan.code),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(plan.displayName,
                                        style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.bold)),
                                    Text(plan.typeName,
                                        style:
                                            TextStyle(color: Colors.grey[600])),
                                  ],
                                ),
                              ),
                              if (isPending)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                      color: Colors.orange,
                                      borderRadius: BorderRadius.circular(20)),
                                  child: InkWell(
                                    onTap: () => _showPendingPaymentDetails(
                                        pendingPayment),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.pending,
                                            color: Colors.white, size: 16),
                                        const SizedBox(width: 4),
                                        Text('pending_review'.tr(),
                                            style: const TextStyle(
                                                color: Colors.white)),
                                      ],
                                    ),
                                  ),
                                ),
                              if (isCurrent && !isPending)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                      color: Colors.green,
                                      borderRadius: BorderRadius.circular(20)),
                                  child: Text('active'.tr(),
                                      style:
                                          const TextStyle(color: Colors.white)),
                                ),
                            ]),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Text(
                                  plan.formattedPrice,
                                  style: TextStyle(
                                      fontSize: 36,
                                      fontWeight: FontWeight.bold,
                                      color: primaryColor),
                                ),
                                if (plan.trialDays > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade100,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        'trial_days_free'.tr(
                                            args: [plan.trialDays.toString()]),
                                        style: TextStyle(
                                          color: Colors.green.shade800,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _featureRow(Icons.business, 'branches'.tr(),
                                '${plan.maxBranches}'),
                            _featureRow(
                                Icons.people, 'users'.tr(), '${plan.maxUsers}'),
                            _featureRow(Icons.inventory, 'products'.tr(),
                                '${plan.maxProducts}'),
                            _featureRow(Icons.receipt, 'invoices'.tr(),
                                '${plan.maxInvoices}'),
                            const SizedBox(height: 16),

                            // ✅ أزرار تفعيل مخصصة بالكامل تمنع انهيار الشاشة وتضمن ظهور الأيقونات
                            Row(
                              children: [
                                Expanded(
                                  child: Material(
                                    color: isCurrent || isPending
                                        ? Colors.grey.shade400
                                        : (plan.isFree
                                            ? Colors.blueAccent
                                            : primaryColor),
                                    borderRadius: BorderRadius.circular(12),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: isCurrent || isPending
                                          ? null
                                          : () => _requestSubscription(plan),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 14, horizontal: 8),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              isCurrent
                                                  ? Icons.check_circle
                                                  : isPending
                                                      ? Icons.hourglass_empty
                                                      : Icons.task_alt,
                                              color: Colors.white,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                isCurrent
                                                    ? 'currently_subscribed'
                                                        .tr()
                                                    : isPending
                                                        ? 'pending_review'.tr()
                                                        : 'subscribe_now'.tr(),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (plan.trialDays > 0 &&
                                    !isCurrent &&
                                    !isPending) ...[
                                  const SizedBox(width: 8),
                                  Material(
                                    color: Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: BorderSide(
                                          color: Colors.green.shade400),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => _startTrial(plan),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 14, horizontal: 16),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.card_giftcard,
                                                color: Colors.green.shade600,
                                                size: 18),
                                            const SizedBox(width: 6),
                                            Text(
                                              'try_free'.tr(),
                                              style: TextStyle(
                                                color: Colors.green.shade600,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }

  // ✅ استخدام Expanded في الـ label لمنع انهيار الشاشة عندما يكون النص طويلاً
  Widget _featureRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Icon(icon, size: 18, color: Colors.grey[600]),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: TextStyle(color: Colors.grey[600]))),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
      ]),
    );
  }

  Widget _getPlanIcon(String? code) {
    IconData icon;
    Color color;
    switch (code?.toLowerCase() ?? '') {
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
    return Icon(icon, size: 40, color: color);
  }
}
 + amount.toStringAsFixed(0);

  Widget _detailRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label: ', style: const TextStyle(fontWeight: FontWeight.bold)),
          Expanded(
            child: Text(value, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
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

    final provider = Provider.of<SubscriptionProvider>(context, listen: false);
    final success = await provider.startTrial(
      companyId: widget.companyId,
      planId: plan.id!,
      userId: widget.userId,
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
  }

  void _showPendingPaymentsList() {
    final provider = Provider.of<SubscriptionProvider>(context, listen: false);
    final pendingPayments = provider.pendingPayments;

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
                                    '${'amount'.tr()}: ${_formatUsd(amount)}'),
                                Text(
                                  '${'date'.tr()}: ${createdAt.toLocal().toString().substring(0, 16)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                            trailing:
                                const Icon(Icons.arrow_forward_ios, size: 16),
                            onTap: () {
                              Navigator.pop(ctx);
                              _showPendingPaymentDetails(payment);
                            },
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
    final primaryColor = ThemeHelper.primaryColor;
    final provider = Provider.of<SubscriptionProvider>(context);

    final plans = provider.plans;
    final currentSubscription = provider.currentSubscription;
    final pendingPayments = provider.pendingPayments;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('subscription_plans'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (pendingPayments.isNotEmpty)
            Stack(
              children: [
                IconButton(
                  icon: const Icon(Icons.pending_actions),
                  onPressed: _showPendingPaymentsList,
                ),
                Positioned(
                  right: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${pendingPayments.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: _isLoading || provider.isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : plans.isEmpty
              ? Center(child: Text('no_plans_available'.tr()))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: plans.length,
                  itemBuilder: (_, i) {
                    final plan = plans[i];
                    final isCurrent =
                        currentSubscription?['plan_id'] == plan.id;

                    bool isPending = false;
                    Map<String, dynamic> pendingPayment = {};

                    for (var p in pendingPayments) {
                      final sub = p['subscription'];
                      if (sub != null &&
                          sub is Map &&
                          sub['plan_id'] == plan.id) {
                        isPending = true;
                        pendingPayment = p;
                        break;
                      }
                    }

                    return Card(
                      margin: const EdgeInsets.only(bottom: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              _getPlanIcon(plan.code),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(plan.displayName,
                                        style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.bold)),
                                    Text(plan.typeName,
                                        style:
                                            TextStyle(color: Colors.grey[600])),
                                  ],
                                ),
                              ),
                              if (isPending)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                      color: Colors.orange,
                                      borderRadius: BorderRadius.circular(20)),
                                  child: InkWell(
                                    onTap: () => _showPendingPaymentDetails(
                                        pendingPayment),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.pending,
                                            color: Colors.white, size: 16),
                                        const SizedBox(width: 4),
                                        Text('pending_review'.tr(),
                                            style: const TextStyle(
                                                color: Colors.white)),
                                      ],
                                    ),
                                  ),
                                ),
                              if (isCurrent && !isPending)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                      color: Colors.green,
                                      borderRadius: BorderRadius.circular(20)),
                                  child: Text('active'.tr(),
                                      style:
                                          const TextStyle(color: Colors.white)),
                                ),
                            ]),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Text(
                                  plan.formattedPrice,
                                  style: TextStyle(
                                      fontSize: 36,
                                      fontWeight: FontWeight.bold,
                                      color: primaryColor),
                                ),
                                if (plan.trialDays > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade100,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        'trial_days_free'.tr(
                                            args: [plan.trialDays.toString()]),
                                        style: TextStyle(
                                          color: Colors.green.shade800,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _featureRow(Icons.business, 'branches'.tr(),
                                '${plan.maxBranches}'),
                            _featureRow(
                                Icons.people, 'users'.tr(), '${plan.maxUsers}'),
                            _featureRow(Icons.inventory, 'products'.tr(),
                                '${plan.maxProducts}'),
                            _featureRow(Icons.receipt, 'invoices'.tr(),
                                '${plan.maxInvoices}'),
                            const SizedBox(height: 16),

                            // ✅ أزرار تفعيل مخصصة بالكامل تمنع انهيار الشاشة وتضمن ظهور الأيقونات
                            Row(
                              children: [
                                Expanded(
                                  child: Material(
                                    color: isCurrent || isPending
                                        ? Colors.grey.shade400
                                        : (plan.isFree
                                            ? Colors.blueAccent
                                            : primaryColor),
                                    borderRadius: BorderRadius.circular(12),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: isCurrent || isPending
                                          ? null
                                          : () => _requestSubscription(plan),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 14, horizontal: 8),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              isCurrent
                                                  ? Icons.check_circle
                                                  : isPending
                                                      ? Icons.hourglass_empty
                                                      : Icons.task_alt,
                                              color: Colors.white,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                isCurrent
                                                    ? 'currently_subscribed'
                                                        .tr()
                                                    : isPending
                                                        ? 'pending_review'.tr()
                                                        : 'subscribe_now'.tr(),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (plan.trialDays > 0 &&
                                    !isCurrent &&
                                    !isPending) ...[
                                  const SizedBox(width: 8),
                                  Material(
                                    color: Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: BorderSide(
                                          color: Colors.green.shade400),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => _startTrial(plan),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 14, horizontal: 16),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.card_giftcard,
                                                color: Colors.green.shade600,
                                                size: 18),
                                            const SizedBox(width: 6),
                                            Text(
                                              'try_free'.tr(),
                                              style: TextStyle(
                                                color: Colors.green.shade600,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }

  // ✅ استخدام Expanded في الـ label لمنع انهيار الشاشة عندما يكون النص طويلاً
  Widget _featureRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Icon(icon, size: 18, color: Colors.grey[600]),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: TextStyle(color: Colors.grey[600]))),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
      ]),
    );
  }

  Widget _getPlanIcon(String? code) {
    IconData icon;
    Color color;
    switch (code?.toLowerCase() ?? '') {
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
    return Icon(icon, size: 40, color: color);
  }
}
