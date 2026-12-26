// lib/screens/admin/wallet_payments_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/subscription_provider.dart';
import '../../services/auth_service.dart';
import '../../utils/theme_helper.dart';
import 'package:flutter/foundation.dart';

import 'package:easy_localization/easy_localization.dart';
class WalletPaymentsScreen extends StatefulWidget {
  final int initialTab;

  const WalletPaymentsScreen({super.key, this.initialTab = 0});

  @override
  State<WalletPaymentsScreen> createState() => _WalletPaymentsScreenState();
}

class _WalletPaymentsScreenState extends State<WalletPaymentsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  List<Map<String, dynamic>> _pendingPayments = [];
  List<Map<String, dynamic>> _approvedPayments = [];
  List<Map<String, dynamic>> _rejectedPayments = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    _loadPayments();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadPayments() async {
    setState(() => _isLoading = true);

    try {
      // نستخدم خدمة جديدة لجلب جميع الدفعات (للمشرف)
      final response = await _fetchAllWalletPayments();

      setState(() {
        _pendingPayments =
            response.where((p) => p['status'] == 'pending').toList();
        _approvedPayments =
            response.where((p) => p['status'] == 'approved').toList();
        _rejectedPayments =
            response.where((p) => p['status'] == 'rejected').toList();
        _isLoading = false;
      });
    } catch (e) {
      if (kDebugMode) print('Error loading payments: $e');
      setState(() => _isLoading = false);
    }
  }

  Future<List<Map<String, dynamic>>> _fetchAllWalletPayments() async {
    // سيتم استدعاء الخدمة من SubscriptionService
    final provider = Provider.of<SubscriptionProvider>(context, listen: false);
    // إضافة دالة جديدة في الخدمة لجلب جميع الدفعات
    return await provider.getAllWalletPayments();
  }

  Future<void> _approvePayment(String paymentId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('confirm_approval'.tr()),
        content: Text('confirm_approval_msg'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('unlink'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: Text('approve'.tr()),
          ),
        ],
      ),
    );

    if (!mounted || confirm != true) return;

    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final adminId = authService.currentUser?.id ?? '';
      final provider =
          Provider.of<SubscriptionProvider>(context, listen: false);

      final result = await provider.approveWalletPayment(
        paymentId: paymentId,
        adminId: adminId,
        notes: 'tr_local_657da1'.tr(),
      );

      if (mounted) {
        setState(() => _isLoading = false);
        if (result.success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('subscription_activated_success'.tr()),
              backgroundColor: Colors.green,
            ),
          );
          _loadPayments();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('❌ ${result.message}'),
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
            content: Text('lbl_حدث_خطأ'.tr(args: [e.toString()])),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _rejectPayment(String paymentId) async {
    final reasonController = TextEditingController();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('reject_request'.tr()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('enter_rejection_reason'.tr()),
            const SizedBox(height: 8),
            TextField(
              controller: reasonController,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                hintText: 'rejection_reason_hint'.tr(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('unlink'.tr()),
          ),
          ElevatedButton(
            onPressed: () {
              if (reasonController.text.isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(
                    content: Text('rejection_reason_required'.tr()),
                    backgroundColor: Colors.orange,
                  ),
                );
                return;
              }
              Navigator.pop(ctx, true);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text('reject'.tr()),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final adminId = authService.currentUser?.id ?? '';
      final provider =
          Provider.of<SubscriptionProvider>(context, listen: false);

      final success = await provider.rejectWalletPayment(
        paymentId: paymentId,
        adminId: adminId,
        reason: reasonController.text,
      );

      if (mounted) {
        setState(() => _isLoading = false);
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('lbl_تم_رفض_الطلب'.tr()),
              backgroundColor: Colors.orange,
            ),
          );
          _loadPayments();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('lbl_فشل_رفض_الطلب'.tr()),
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
            content: Text('lbl_حدث_خطأ'.tr(args: [e.toString()])),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: isDark ? ThemeHelper.darkBackground : Colors.grey[50],
      appBar: AppBar(
        title: Text('lbl_إدارة_طلبات_الدفع'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          tabs: [
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.pending, size: 16),
                  const SizedBox(width: 4),
                  Text('${'lbl_معلقة'.tr()} (${_pendingPayments.length})'),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.check_circle, size: 16),
                  const SizedBox(width: 4),
                  Text('${'lbl_مقبولة'.tr()} (${_approvedPayments.length})'),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cancel, size: 16),
                  const SizedBox(width: 4),
                  Text('${'lbl_مرفوضة'.tr()} (${_rejectedPayments.length})'),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadPayments,
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildPaymentList(_pendingPayments, isDark, primaryColor),
                _buildPaymentList(_approvedPayments, isDark, primaryColor,
                    showActions: false),
                _buildPaymentList(_rejectedPayments, isDark, primaryColor,
                    showActions: false),
              ],
            ),
    );
  }

  Widget _buildPaymentList(
    List<Map<String, dynamic>> payments,
    bool isDark,
    Color primaryColor, {
    bool showActions = true,
  }) {
    if (payments.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 64,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              'tr_local_c821e6'.tr(),
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 16,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: payments.length,
      itemBuilder: (context, index) {
        final payment = payments[index];
        final subscription = payment['subscription'] as Map<String, dynamic>?;
        final plan = subscription?['plan'] as Map<String, dynamic>?;
        final company = payment['company'] as Map<String, dynamic>?;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _getStatusColor(payment['status'] as String)
                            .withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _getStatusIcon(payment['status'] as String),
                        color: _getStatusColor(payment['status'] as String),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            plan?['display_name'] ?? 'lbl_خطة_غير_معروفة'.tr(),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            company?['name'] ?? 'lbl_شركة_غير_معروفة'.tr(),
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _getStatusColor(payment['status'] as String)
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _getStatusText(payment['status'] as String),
                        style: TextStyle(
                          color: _getStatusColor(payment['status'] as String),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _detailRow('lbl_المبلغ'.tr(), '${payment['amount']} ${'lbl_ريال'.tr()}', isDark),
                _detailRow(
                    'lbl_رقم_العملية'.tr(), payment['transaction_reference'], isDark),
                _detailRow('lbl_المرسل'.tr(), payment['sender_name'] ?? '-', isDark),
                _detailRow('lbl_الجوال'.tr(), payment['sender_phone'] ?? '-', isDark),
                if (payment['rejection_reason'] != null)
                  _detailRow('lbl_سبب_الرفض'.tr(), payment['rejection_reason'], isDark,
                      isError: true),
                const SizedBox(height: 12),
                if (showActions && payment['status'] == 'pending')
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _approvePayment(payment['id']),
                          icon: const Icon(Icons.check, size: 18),
                          label: Text('approve'.tr()),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _rejectPayment(payment['id']),
                          icon: const Icon(Icons.close, size: 18),
                          label: Text('reject'.tr()),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: const BorderSide(color: Colors.red),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(String label, String value, bool isDark,
      {bool isError = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
              fontSize: 13,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: isError
                    ? Colors.red
                    : isDark
                        ? Colors.white
                        : Colors.black87,
                fontSize: 13,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'pending':
        return Icons.pending;
      case 'approved':
        return Icons.check_circle;
      case 'rejected':
        return Icons.cancel;
      default:
        return Icons.info;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'pending':
        return 'tr_local_a51129'.tr();
      case 'approved':
        return 'tr_local_19837e'.tr();
      case 'rejected':
        return 'rejected'.tr();
      default:
        return status;
    }
  }
}
