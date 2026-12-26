// lib/screens/admin/manage_subscriptions_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class ManageSubscriptionsScreen extends StatefulWidget {
  const ManageSubscriptionsScreen({super.key});

  @override
  State<ManageSubscriptionsScreen> createState() =>
      _ManageSubscriptionsScreenState();
}

class _ManageSubscriptionsScreenState extends State<ManageSubscriptionsScreen> {
  final SupabaseClient _supabase = SupabaseConfig.client;
  List<Map<String, dynamic>> _subscriptions = [];
  bool _isLoading = true;
  String _statusFilter = 'all';
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadSubscriptions();
  }

  // ============================================================
  // 📊 تحميل الاشتراكات مع تفاصيل الدفع
  // ============================================================
  Future<void> _loadSubscriptions() async {
    setState(() => _isLoading = true);
    try {
      // ✅ جلب الاشتراكات مع تفاصيل الشركة والخطة والدفع
      String query = '''
        *,
        company:company_id(id, name, email, phone, subscription_status),
        plan:plan_id(id, name_ar, display_name, type, price),
        payments:wallet_payments(
          id,
          amount,
          status,
          created_at,
          transaction_reference,
          sender_name,
          sender_phone
        )
      ''';

      dynamic result;
      if (_statusFilter == 'all') {
        result = await _supabase
            .from('company_subscriptions')
            .select(query)
            .order('created_at', ascending: false);
      } else {
        result = await _supabase
            .from('company_subscriptions')
            .select(query)
            .eq('status', _statusFilter)
            .order('created_at', ascending: false);
      }

      var response = List<Map<String, dynamic>>.from(result);

      // ✅ تصفية حسب البحث
      if (_searchQuery.isNotEmpty) {
        final queryLower = _searchQuery.toLowerCase();
        response = response.where((s) {
          final company = s['company'] as Map<String, dynamic>?;
          final plan = s['plan'] as Map<String, dynamic>?;
          final companyName = (company?['name'] ?? '').toString().toLowerCase();
          final planName = (plan?['display_name'] ?? plan?['name_ar'] ?? '')
              .toString()
              .toLowerCase();
          return companyName.contains(queryLower) ||
              planName.contains(queryLower);
        }).toList();
      }

      if (mounted) {
        setState(() {
          _subscriptions = response;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading subscriptions: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ============================================================
  // 🔄 تحديث حالة الاشتراك
  // ============================================================
  Future<void> _updateStatus(String subId, String status) async {
    try {
      await _supabase.from('company_subscriptions').update({
        'status': status,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', subId);

      // تحديث حالة الشركة إذا كان الاشتراك نشطاً
      if (status == 'active') {
        final sub = _subscriptions.firstWhere((s) => s['id'] == subId);
        await _supabase.from('companies').update({
          'subscription_status': 'active',
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', sub['company_id']);
      } else if (status == 'expired' || status == 'cancelled') {
        final sub = _subscriptions.firstWhere((s) => s['id'] == subId);
        await _supabase.from('companies').update({
          'subscription_status': status,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', sub['company_id']);
      }

      _loadSubscriptions();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('subscription_status_updated'.tr(args: [_getStatusName(status)])),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error updating subscription: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('subscription_status_update_failed'.tr(args: [e.toString()])),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ============================================================
  // 📄 عرض تفاصيل الاشتراك
  // ============================================================
  void _showSubscriptionDetails(Map<String, dynamic> subscription) {
    final company = subscription['company'] as Map<String, dynamic>?;
    final plan = subscription['plan'] as Map<String, dynamic>?;
    final payments = subscription['payments'] as List<dynamic>?;

    final status = subscription['status'] as String;
    final startDate = subscription['start_date'] as String?;
    final endDate = subscription['end_date'] as String?;
    final autoRenew = subscription['auto_renew'] as bool? ?? false;
    final amountPaid = (subscription['amount_paid'] as num?)?.toDouble() ?? 0;
    final paymentMethod =
        subscription['payment_method'] as String? ?? 'unknown'.tr();
    final notes = subscription['notes'] as String?;

    // حساب عدد الأيام المتبقية
    int daysRemaining = 0;
    if (endDate != null) {
      try {
        final end = DateTime.parse(endDate);
        final now = DateTime.now();
        daysRemaining = end.difference(now).inDays;
      } catch (_) {}
    }

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 500, maxHeight: 600),
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // رأس التفاصيل
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _getStatusColor(status).withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.subscriptions,
                        color: _getStatusColor(status),
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            company?['name'] ?? 'unknown_company'.tr(),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'status_label'.tr(args: [_getStatusName(status)]),
                            style: TextStyle(
                              color: _getStatusColor(status),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),

                // 📋 تفاصيل الخطة
                _detailSection('tr_local_0bd24d'.tr(), [
                  'name_label'.tr(args: [plan?['display_name'] ?? plan?['name_ar'] ?? 'unknown'.tr()]),
                  'type_label'.tr(args: [plan?['type'] ?? 'unknown'.tr()]),
                  'price_yer_label'.tr(args: [(plan?['price'] ?? 0).toString()]),
                ]),
                const Divider(height: 16),

                // 📅 معلومات الاشتراك
                _detailSection('tr_local_f32407'.tr(), [
                  if (startDate != null) 'start_date_label'.tr(args: [startDate]),
                  if (endDate != null) 'end_date_label'.tr(args: [endDate]),
                  if (daysRemaining > 0) 'days_remaining_label'.tr(args: [daysRemaining.toString()]),
                  if (daysRemaining == 0 && status == 'active')
                    'tr_local_14324b'.tr(),
                  if (daysRemaining < 0 && status == 'active')
                    'expired_since_days'.tr(args: [(-daysRemaining).toString()]),
                  'auto_renew_label'.tr(args: [autoRenew ? 'enabled'.tr() : 'tr_local_62f905'.tr()]),
                  'amount_paid_yer_label'.tr(args: [amountPaid.toStringAsFixed(0)]),
                  'payment_method_label'.tr(args: [paymentMethod]),
                  if (notes != null && notes.isNotEmpty) 'notes_label'.tr(args: [notes]),
                ]),
                const Divider(height: 16),

                // 💳 الدفعات المرتبطة
                if (payments != null && payments.isNotEmpty)
                  _detailSection('tr_local_808a28'.tr(), [
                    ...payments.map((p) {
                      final pAmount = (p['amount'] as num?)?.toDouble() ?? 0;
                      final pStatus = p['status'] as String? ?? 'unknown';
                      final pRef =
                          p['transaction_reference'] as String? ?? '---';
                      return 'subscription_payment_summary'.tr(args: [pAmount.toStringAsFixed(0), _getPaymentStatusText(pStatus), pRef]);
                    }),
                  ]),
                if (payments != null && payments.isNotEmpty)
                  const Divider(height: 16),

                // حالة الدفع الإجمالية
                _buildPaymentSummary(payments),

                const SizedBox(height: 16),

                // أزرار الإجراءات
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text('close'.tr()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (status != 'active')
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _updateStatus(subscription['id'], 'active');
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                          ),
                          child: Text('activate'.tr()),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 📊 ملخص الدفعات
  // ============================================================
  Widget _buildPaymentSummary(List<dynamic>? payments) {
    if (payments == null || payments.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'tr_local_3cc592'.tr(),
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }

    int pending = 0;
    int approved = 0;
    int rejected = 0;
    double total = 0;

    for (var p in payments) {
      final status = p['status'] as String? ?? 'unknown';
      final amount = (p['amount'] as num?)?.toDouble() ?? 0;
      total += amount;
      switch (status) {
        case 'pending':
          pending++;
          break;
        case 'approved':
          approved++;
          break;
        case 'rejected':
          rejected++;
          break;
      }
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'tr_local_fbd627'.tr(),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _summaryChip('tr_local_7512af'.tr(), '${payments.length}', Colors.blue),
              _summaryChip('tr_local_ef9a10'.tr(), '$approved', Colors.green),
              _summaryChip('_pdf_fragment_0175'.tr(), '$pending', Colors.orange),
              _summaryChip('_pdf_fragment_0169'.tr(), '$rejected', Colors.red),
              _summaryChip(
                  '_pdf_dynamic_label_0124'.tr(), 'price_yer_label'.tr(args: [total.toStringAsFixed(0)]), Colors.teal),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryChip(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  // ============================================================
  // 🎨 دوال مساعدة
  // ============================================================

  Widget _detailSection(String title, List<String> lines) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        ...lines.where((line) => line.isNotEmpty).map((line) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                line,
                style: const TextStyle(fontSize: 13),
              ),
            )),
      ],
    );
  }

  Color _getStatusColor(String? status) {
    switch (status) {
      case 'active':
        return Colors.green;
      case 'trial':
        return Colors.blue;
      case 'expired':
        return Colors.red;
      case 'cancelled':
        return Colors.grey;
      case 'suspended':
        return Colors.orange;
      case 'pending':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  String _getStatusName(String? status) {
    switch (status) {
      case 'active':
        return 'filter_active'.tr();
      case 'trial':
        return 'status_trial'.tr();
      case 'expired':
        return 'status_expired'.tr();
      case 'cancelled':
        return '_pdf_fragment_0191'.tr();
      case 'suspended':
        return '_pdf_dynamic_label_0330'.tr();
      case 'pending':
        return 'pending_review'.tr();
      default:
        return status ?? '---';
    }
  }

  String _getPaymentStatusText(String? status) {
    switch (status) {
      case 'pending':
        return 'pending_review'.tr();
      case 'approved':
        return 'tr_local_ef9a10'.tr();
      case 'rejected':
        return '_pdf_fragment_0169'.tr();
      default:
        return status ?? 'unknown'.tr();
    }
  }

  // ============================================================
  // 🎨 بناء الواجهة
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: isDark ? ThemeHelper.darkBackground : Colors.grey[50],
      appBar: AppBar(
        title: Text('manage_subscriptions_count'.tr(args: [_subscriptions.length.toString()])),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadSubscriptions,
            tooltip: 'update'.tr(),
          ),
        ],
      ),
      body: Column(
        children: [
          // ============================================================
          // 🔍 فلتر الحالة وبحث
          // ============================================================
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    _filterChip('all', 'allNotifications'.tr()),
                    const SizedBox(width: 8),
                    _filterChip('active', 'filter_active'.tr()),
                    const SizedBox(width: 8),
                    _filterChip('trial', 'status_trial'.tr()),
                    const SizedBox(width: 8),
                    _filterChip('pending', 'pending_review'.tr()),
                    const SizedBox(width: 8),
                    _filterChip('expired', 'status_expired'.tr()),
                  ],
                ),
                const SizedBox(height: 8),
                // 🆕 حقل البحث
                TextField(
                  decoration: InputDecoration(
                    hintText: 'search_company_or_plan'.tr(),
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: isDark ? Colors.grey[800] : Colors.grey[100],
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onChanged: (value) {
                    setState(() => _searchQuery = value);
                    _loadSubscriptions();
                  },
                ),
              ],
            ),
          ),

          // ============================================================
          // 📋 قائمة الاشتراكات
          // ============================================================
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: primaryColor))
                : _subscriptions.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.subscriptions,
                              size: 64,
                              color: Colors.grey[400],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'tr_local_234bc2'.tr(),
                              style: TextStyle(
                                color: isDark ? Colors.white70 : Colors.black54,
                                fontSize: 16,
                              ),
                            ),
                            if (_statusFilter != 'all' ||
                                _searchQuery.isNotEmpty)
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    _statusFilter = 'all';
                                    _searchQuery = '';
                                  });
                                  _loadSubscriptions();
                                },
                                child: Text('view_all'.tr()),
                              ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: _subscriptions.length,
                        itemBuilder: (_, i) {
                          final s = _subscriptions[i];
                          final statusColor = _getStatusColor(s['status']);
                          final company = s['company'] as Map<String, dynamic>?;
                          final plan = s['plan'] as Map<String, dynamic>?;
                          final payments = s['payments'] as List<dynamic>?;

                          // حساب عدد الدفعات المعلقة
                          final pendingPayments = payments
                                  ?.where((p) => p['status'] == 'pending')
                                  .length ??
                              0;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            color: isDark ? ThemeHelper.darkCard : Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: statusColor.withValues(alpha: 0.1),
                                child: Icon(
                                  Icons.subscriptions,
                                  color: statusColor,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                company?['name'] ?? 'unknown_company'.tr(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'plan_label'.tr(args: [plan?['display_name'] ?? plan?['name_ar'] ?? 'unknown'.tr()]),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.grey[400]
                                          : Colors.grey[600],
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      Text(
                                        'amount_yer_label'.tr(args: [(s['amount_paid'] ?? 0).toString()]),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isDark
                                              ? Colors.grey[500]
                                              : Colors.grey[500],
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      if (pendingPayments > 0)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                Colors.orange.withValues(alpha: 0.2),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            'pending_payment_count'.tr(args: [pendingPayments.toString()]),
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: Colors.orange.shade800,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // زر عرض التفاصيل
                                  IconButton(
                                    icon: const Icon(
                                      Icons.info_outline,
                                      size: 20,
                                    ),
                                    onPressed: () =>
                                        _showSubscriptionDetails(s),
                                    tooltip: 'details'.tr(),
                                  ),
                                  // قائمة الحالة
                                  PopupMenuButton<String>(
                                    onSelected: (v) =>
                                        _updateStatus(s['id'], v),
                                    itemBuilder: (_) => [
                                      PopupMenuItem(
                                        value: 'active',
                                        child: Row(
                                          children: [
                                            const Icon(Icons.check_circle,
                                                color: Colors.green),
                                            const SizedBox(width: 8),
                                            Text('filter_active'.tr()),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'trial',
                                        child: Row(
                                          children: [
                                            const Icon(Icons.rocket_launch,
                                                color: Colors.blue),
                                            const SizedBox(width: 8),
                                            Text('status_trial'.tr()),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'suspended',
                                        child: Row(
                                          children: [
                                            const Icon(Icons.pause_circle,
                                                color: Colors.orange),
                                            const SizedBox(width: 8),
                                            Text('_pdf_dynamic_label_0330'.tr()),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'cancelled',
                                        child: Row(
                                          children: [
                                            const Icon(Icons.cancel,
                                                color: Colors.grey),
                                            const SizedBox(width: 8),
                                            Text('_pdf_fragment_0191'.tr()),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'expired',
                                        child: Row(
                                          children: [
                                            const Icon(Icons.timer_off,
                                                color: Colors.red),
                                            const SizedBox(width: 8),
                                            Text('status_expired'.tr()),
                                          ],
                                        ),
                                      ),
                                    ],
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: statusColor.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            _getStatusName(s['status']),
                                            style: TextStyle(
                                              color: statusColor,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          const Icon(
                                            Icons.arrow_drop_down,
                                            size: 16,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () => _showSubscriptionDetails(s),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 🎨 دوال بناء الواجهة المساعدة
  // ============================================================

  Widget _filterChip(String value, String label) {
    final isSelected = _statusFilter == value;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (v) {
        setState(() => _statusFilter = value);
        _loadSubscriptions();
      },
      selectedColor: ThemeHelper.primaryColor.withValues(alpha: 0.2),
      checkmarkColor: ThemeHelper.primaryColor,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? Colors.grey[800]
          : Colors.grey[100],
      labelStyle: TextStyle(
        color: isSelected
            ? ThemeHelper.primaryColor
            : Theme.of(context).brightness == Brightness.dark
                ? Colors.white70
                : Colors.black87,
      ),
    );
  }
}
