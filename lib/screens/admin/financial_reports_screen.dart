// lib/screens/admin/financial_reports_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../../utils/theme_helper.dart';
import 'package:flutter/foundation.dart';

import 'package:easy_localization/easy_localization.dart';
class FinancialReportsScreen extends StatefulWidget {
  const FinancialReportsScreen({super.key});

  @override
  State<FinancialReportsScreen> createState() => _FinancialReportsScreenState();
}

class _FinancialReportsScreenState extends State<FinancialReportsScreen> {
  final SupabaseClient _supabase = SupabaseConfig.client;
  Map<String, dynamic> _report = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  // ============================================================
  // 📊 تحميل التقرير
  // ============================================================
  Future<void> _loadReport() async {
    setState(() => _isLoading = true);
    try {
      // ============================================================
      // 1. إحصائيات الدفعات عبر المحفظة (الجزء الأهم)
      // ============================================================
      final walletPayments = await _supabase
          .from('wallet_payments')
          .select('amount, status, created_at, approved_at, payment_type');

      // الإيرادات الكلية (المدفوعات المعتمدة فقط)
      final approvedPayments =
          walletPayments.where((p) => p['status'] == 'approved').toList();

      double totalRevenue = 0;
      for (var p in approvedPayments) {
        totalRevenue += (p['amount'] as num).toDouble();
      }

      // الإيرادات الشهرية (بناءً على تاريخ الموافقة)
      final now = DateTime.now();
      final firstOfMonth = DateTime(now.year, now.month, 1);
      final firstOfMonthStr = firstOfMonth.toIso8601String();

      double thisMonthRevenue = 0;
      int thisMonthPayments = 0;
      for (var p in approvedPayments) {
        final approvedAt = p['approved_at'] as String?;
        if (approvedAt != null && approvedAt.compareTo(firstOfMonthStr) >= 0) {
          thisMonthRevenue += (p['amount'] as num).toDouble();
          thisMonthPayments++;
        }
      }

      // إحصائيات حالات الدفع
      final pendingCount =
          walletPayments.where((p) => p['status'] == 'pending').length;
      final approvedCount = approvedPayments.length;
      final rejectedCount =
          walletPayments.where((p) => p['status'] == 'rejected').length;

      // ============================================================
      // 2. إحصائيات الاشتراكات
      // ============================================================
      final subscriptions = await _supabase
          .from('company_subscriptions')
          .select('status, plan_id, subscription_plans(name_ar, price)');

      final activeSubs =
          subscriptions.where((s) => s['status'] == 'active').length;
      final trialSubs =
          subscriptions.where((s) => s['status'] == 'trial').length;
      final expiredSubs =
          subscriptions.where((s) => s['status'] == 'expired').length;
      final pendingSubs =
          subscriptions.where((s) => s['status'] == 'pending').length;

      // ============================================================
      // 3. الخطط الأكثر مبيعاً
      // ============================================================
      final planCount = <String, int>{};
      final planRevenue = <String, double>{};

      for (var s in subscriptions) {
        if (s['status'] == 'active' || s['status'] == 'trial') {
          final planName = s['subscription_plans']?['name_ar'] ?? 'lbl_غير_معروف'.tr();
          planCount[planName] = (planCount[planName] ?? 0) + 1;
        }
      }

      // ============================================================
      // 4. الإيرادات الشهرية (آخر 12 شهر)
      // ============================================================
      final monthlyRevenue = <String, double>{};
      final monthlyPayments = <String, int>{};

      for (var p in approvedPayments) {
        final approvedAt = p['approved_at'] as String?;
        if (approvedAt != null && approvedAt.length >= 7) {
          final month = approvedAt.substring(0, 7);
          monthlyRevenue[month] =
              (monthlyRevenue[month] ?? 0) + (p['amount'] as num).toDouble();
          monthlyPayments[month] = (monthlyPayments[month] ?? 0) + 1;
        }
      }

      // ============================================================
      // 5. متوسط قيمة الدفعة
      // ============================================================
      final avgPayment = approvedPayments.isNotEmpty
          ? totalRevenue / approvedPayments.length
          : 0;

      // ============================================================
      // 6. إحصائيات حسب نوع الدفع
      // ============================================================
      final subscriptionPayments = walletPayments
          .where((p) =>
              p['payment_type'] == 'subscription' && p['status'] == 'approved')
          .length;
      final renewalPayments = walletPayments
          .where((p) =>
              p['payment_type'] == 'renewal' && p['status'] == 'approved')
          .length;
      final upgradePayments = walletPayments
          .where((p) =>
              p['payment_type'] == 'upgrade' && p['status'] == 'approved')
          .length;

      // ============================================================
      // 7. الشركات حسب الحالة
      // ============================================================
      final companies =
          await _supabase.from('companies').select('subscription_status');

      final companyStatus = <String, int>{};
      for (var c in companies) {
        final status = c['subscription_status'] ?? 'unknown';
        companyStatus[status] = (companyStatus[status] ?? 0) + 1;
      }

      if (mounted) {
        setState(() {
          _report = {
            'totalRevenue': totalRevenue,
            'thisMonthRevenue': thisMonthRevenue,
            'thisMonthPayments': thisMonthPayments,
            'avgPayment': avgPayment,
            'pendingCount': pendingCount,
            'approvedCount': approvedCount,
            'rejectedCount': rejectedCount,
            'totalPayments': walletPayments.length,
            'activeSubs': activeSubs,
            'trialSubs': trialSubs,
            'expiredSubs': expiredSubs,
            'pendingSubs': pendingSubs,
            'planCount': planCount,
            'planRevenue': planRevenue,
            'monthlyRevenue': monthlyRevenue,
            'monthlyPayments': monthlyPayments,
            'subscriptionPayments': subscriptionPayments,
            'renewalPayments': renewalPayments,
            'upgradePayments': upgradePayments,
            'companyStatus': companyStatus,
          };
          _isLoading = false;
        });
      }
    } catch (e) {
      if (kDebugMode) print('Error loading report: $e');
      if (mounted) setState(() => _isLoading = false);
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
        title: Text('reportsHub'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadReport,
            tooltip: 'update'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : RefreshIndicator(
              onRefresh: _loadReport,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ============================================================
                    // 💰 ملخص الإيرادات
                    // ============================================================
                    Text('revenue_summary'.tr(),
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _revenueCard(
                            '_pdf_dynamic_label_0017'.tr(),
                            _report['totalRevenue'] ?? 0,
                            Colors.teal,
                            isDark,
                            icon: Icons.attach_money,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _revenueCard(
                            'tr_local_b32ab7'.tr(),
                            _report['thisMonthRevenue'] ?? 0,
                            Colors.green,
                            isDark,
                            icon: Icons.calendar_month,
                            subtitle:
                                'operations_count'.tr(args: [(_report['thisMonthPayments'] ?? 0).toString()]),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _revenueCard(
                            'tr_local_5328bc'.tr(),
                            _report['avgPayment'] ?? 0,
                            Colors.blue,
                            isDark,
                            icon: Icons.trending_up,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _revenueCard(
                            'tr_local_37efe5'.tr(),
                            _report['totalPayments'] ?? 0,
                            Colors.purple,
                            isDark,
                            icon: Icons.payments,
                            isCount: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ============================================================
                    // 📊 حالة الدفعات
                    // ============================================================
                    Text('payments_status'.tr(),
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _statusCard('pending_feminine'.tr(), _report['pendingCount'] ?? 0,
                            Colors.orange, isDark),
                        const SizedBox(width: 8),
                        _statusCard('approved_feminine'.tr(), _report['approvedCount'] ?? 0,
                            Colors.green, isDark),
                        const SizedBox(width: 8),
                        _statusCard('rejected_feminine'.tr(), _report['rejectedCount'] ?? 0,
                            Colors.red, isDark),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ============================================================
                    // 📈 أنواع الدفعات
                    // ============================================================
                    Text('payment_types'.tr(),
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _typeCard(
                            'tr_local_f23f51'.tr(),
                            _report['subscriptionPayments'] ?? 0,
                            Icons.subscriptions,
                            Colors.blue,
                            isDark),
                        const SizedBox(width: 8),
                        _typeCard('renewal'.tr(), _report['renewalPayments'] ?? 0,
                            Icons.refresh, Colors.green, isDark),
                        const SizedBox(width: 8),
                        _typeCard('upgrade'.tr(), _report['upgradePayments'] ?? 0,
                            Icons.trending_up, Colors.purple, isDark),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ============================================================
                    // 🏢 حالة الاشتراكات
                    // ============================================================
                    Text('subscriptions_status'.tr(),
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _statusCard('active'.tr(), _report['activeSubs'] ?? 0,
                            Colors.green, isDark),
                        const SizedBox(width: 8),
                        _statusCard('trial'.tr(), _report['trialSubs'] ?? 0,
                            Colors.blue, isDark),
                        const SizedBox(width: 8),
                        _statusCard('pending'.tr(), _report['pendingSubs'] ?? 0,
                            Colors.orange, isDark),
                        const SizedBox(width: 8),
                        _statusCard('expired'.tr(), _report['expiredSubs'] ?? 0,
                            Colors.red, isDark),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ============================================================
                    // 🏢 حالة الشركات
                    // ============================================================
                    Text('companies_status'.tr(),
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: (_report['companyStatus'] as Map<String, int>?)
                              ?.entries
                              .map((e) =>
                                  _companyStatusChip(e.key, e.value, isDark))
                              .toList() ??
                          [],
                    ),
                    const SizedBox(height: 24),

                    // ============================================================
                    // 🏆 الخطط الأكثر مبيعاً
                    // ============================================================
                    Text('top_selling_plans'.tr(),
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87)),
                    const SizedBox(height: 12),
                    ...(_report['planCount'] as Map<String, int>)
                        .entries
                        .map((e) => _planRow(e.key, e.value, isDark))
                        ,
                    const SizedBox(height: 24),

                    // ============================================================
                    // 📅 الإيرادات الشهرية (آخر 6 أشهر)
                    // ============================================================
                    Text('monthly_revenue_last_6_months'.tr(),
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87)),
                    const SizedBox(height: 12),
                    ...(_report['monthlyRevenue'] as Map<String, double>)
                        .entries
                        .take(6)
                        .map((e) => _revenueRow(e.key, e.value, isDark)),
                    const SizedBox(height: 24),

                    // ============================================================
                    // 📋 ملخص سريع
                    // ============================================================
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark ? ThemeHelper.darkCard : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: Colors.grey.shade300.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('quick_summary'.tr(),
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          _summaryItem(
                              '_pdf_dynamic_label_0017'.tr(),
                              '\$${(_report['totalRevenue'] as double).toStringAsFixed(0)}',
                              Colors.teal,
                              isDark),
                          _summaryItem(
                              'tr_local_af5e65'.tr(),
                              '\$${(_report['thisMonthRevenue'] as double).toStringAsFixed(0)}',
                              Colors.green,
                              isDark),
                          _summaryItem(
                              'tr_local_5328bc'.tr(),
                              '\$${(_report['avgPayment'] as double).toStringAsFixed(2)}',
                              Colors.blue,
                              isDark),
                          _summaryItem(
                              'tr_local_8cd395'.tr(),
                              '${_report['approvedCount'] ?? 0}',
                              Colors.green,
                              isDark),
                          _summaryItem(
                              'tr_local_0e18c7'.tr(),
                              '${_report['pendingCount'] ?? 0}',
                              Colors.orange,
                              isDark),
                          _summaryItem(
                              'tr_local_44c17a'.tr(),
                              '${_report['activeSubs'] ?? 0}',
                              Colors.green,
                              isDark),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
    );
  }

  // ============================================================
  // 🎨 دوال بناء الواجهة
  // ============================================================

  Widget _revenueCard(String title, double amount, Color color, bool isDark,
      {IconData? icon, String? subtitle, bool isCount = false}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) Icon(icon, size: 16, color: color),
              if (icon != null) const SizedBox(width: 4),
              Text(title,
                  style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600])),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            isCount
                ? amount.toStringAsFixed(0)
                : '\$${amount.toStringAsFixed(0)}',
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.bold, color: color),
          ),
          if (subtitle != null)
            Text(subtitle,
                style: TextStyle(
                    fontSize: 10,
                    color: isDark ? Colors.grey[500] : Colors.grey[500])),
        ],
      ),
    );
  }

  Widget _statusCard(String title, int count, Color color, bool isDark) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.3))),
        child: Column(children: [
          Text('$count',
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 2),
          Text(title,
              style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey[400] : Colors.grey[600])),
        ]),
      ),
    );
  }

  Widget _typeCard(
      String title, int count, IconData icon, Color color, bool isDark) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.3))),
        child: Column(children: [
          Icon(icon, size: 24, color: color),
          const SizedBox(height: 2),
          Text('$count',
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold, color: color)),
          Text(title,
              style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey[400] : Colors.grey[600])),
        ]),
      ),
    );
  }

  Widget _companyStatusChip(String status, int count, bool isDark) {
    Color color;
    switch (status) {
      case 'active':
        color = Colors.green;
        break;
      case 'trial':
        color = Colors.blue;
        break;
      case 'pending':
        color = Colors.orange;
        break;
      case 'expired':
        color = Colors.red;
        break;
      default:
        color = Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$status: $count',
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black87,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _planRow(String plan, int count, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        const Icon(Icons.workspace_premium, size: 18, color: Colors.amber),
        const SizedBox(width: 8),
        Expanded(
            child: Text(plan,
                style:
                    TextStyle(color: isDark ? Colors.white : Colors.black87))),
        Text('subscribers_count'.tr(args: [count.toString()]),
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white70 : Colors.black54)),
      ]),
    );
  }

  Widget _revenueRow(String month, double amount, bool isDark) {
    final months = {
      '01': 'tr_local_268db6'.tr(),
      '02': 'tr_local_00c75a'.tr(),
      '03': 'tr_local_1b4c6e'.tr(),
      '04': 'tr_local_be5752'.tr(),
      '05': 'tr_local_12b6fc'.tr(),
      '06': 'tr_local_168bed'.tr(),
      '07': 'tr_local_081d25'.tr(),
      '08': 'tr_local_ad5310'.tr(),
      '09': 'tr_local_827210'.tr(),
      '10': 'tr_local_be1964'.tr(),
      '11': 'tr_local_4f4173'.tr(),
      '12': 'tr_local_fcbc1f'.tr()
    };
    final m = month.substring(5);
    final monthName = months[m] ?? month;
    final count =
        (_report['monthlyPayments'] as Map<String, int>?)?[month] ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        const Icon(Icons.calendar_today, size: 16, color: Colors.teal),
        const SizedBox(width: 8),
        Expanded(
            child: Text('$monthName ${month.substring(0, 4)}',
                style:
                    TextStyle(color: isDark ? Colors.white : Colors.black87))),
        Text(
          '\${amount.toStringAsFixed(0)} ($count ${'lbl_دفعة'.tr()})',
          style: TextStyle(
              fontWeight: FontWeight.bold, color: Colors.green.shade700),
        ),
      ]),
    );
  }

  Widget _summaryItem(String label, String value, Color color, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[600],
                fontSize: 13,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
