// lib/screens/admin/subscription_analytics_screen.dart
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class SubscriptionAnalyticsScreen extends StatefulWidget {
  const SubscriptionAnalyticsScreen({super.key});

  @override
  State<SubscriptionAnalyticsScreen> createState() =>
      _SubscriptionAnalyticsScreenState();
}

class _SubscriptionAnalyticsScreenState
    extends State<SubscriptionAnalyticsScreen> {
  final SupabaseClient _supabase = SupabaseConfig.client;
  bool _isLoading = true;
  Map<String, dynamic> _analytics = {};

  @override
  void initState() {
    super.initState();
    _loadAnalytics();
  }

  Future<void> _loadAnalytics() async {
    setState(() => _isLoading = true);
    try {
      final subscriptions = await _supabase
          .from('company_subscriptions')
          .select('status, plan_id, created_at, end_date');

      int active = 0;
      int trial = 0;
      int expired = 0;
      int pending = 0;
      int cancelled = 0;

      for (var s in subscriptions) {
        final status = s['status'] as String;
        switch (status) {
          case 'active':
            active++;
            break;
          case 'trial':
            trial++;
            break;
          case 'expired':
            expired++;
            break;
          case 'pending':
            pending++;
            break;
          case 'cancelled':
            cancelled++;
            break;
        }
      }

      // نمو الاشتراكات
      final monthlyGrowth = <String, int>{};
      final now = DateTime.now();
      for (int i = 0; i < 12; i++) {
        final date = DateTime(now.year, now.month - i, 1);
        final key = '${date.year}-${date.month.toString().padLeft(2, '0')}';
        monthlyGrowth[key] = 0;
      }

      for (var s in subscriptions) {
        final createdAt = s['created_at'] as String?;
        if (createdAt != null && createdAt.length >= 7) {
          final month = createdAt.substring(0, 7);
          if (monthlyGrowth.containsKey(month)) {
            monthlyGrowth[month] = (monthlyGrowth[month] ?? 0) + 1;
          }
        }
      }

      // توزيع الخطط
      final planDistribution = <String, int>{};

      final plans = await _supabase
          .from('subscription_plans')
          .select('id, name_ar, display_name');

      final planMap = <String, String>{};
      for (var p in plans) {
        final id = p['id'] as String;
        final name = p['display_name']?.toString() ??
            p['name_ar']?.toString() ??
            'unknown'.tr();
        planMap[id] = name;
      }

      for (var s in subscriptions) {
        final status = s['status'] as String;
        if (status == 'active' || status == 'trial') {
          final planId = s['plan_id'] as String?;
          if (planId != null) {
            final name = planMap[planId] ?? 'unknown'.tr();
            planDistribution[name] = (planDistribution[name] ?? 0) + 1;
          }
        }
      }

      // الإيرادات الشهرية
      final monthlyRevenue = <String, double>{};
      for (int i = 0; i < 12; i++) {
        final date = DateTime(now.year, now.month - i, 1);
        final key = '${date.year}-${date.month.toString().padLeft(2, '0')}';
        monthlyRevenue[key] = 0;
      }

      final payments = await _supabase
          .from('wallet_payments')
          .select('amount, approved_at')
          .eq('status', 'approved');

      for (var p in payments) {
        final approvedAt = p['approved_at'] as String?;
        if (approvedAt != null && approvedAt.length >= 7) {
          final month = approvedAt.substring(0, 7);
          final amount = (p['amount'] as num).toDouble();
          if (monthlyRevenue.containsKey(month)) {
            monthlyRevenue[month] = (monthlyRevenue[month] ?? 0) + amount;
          }
        }
      }

      // معدل الاحتفاظ
      int retained = 0;
      int totalActive = 0;

      for (var s in subscriptions) {
        final status = s['status'] as String;
        if (status == 'active' || status == 'expired') {
          totalActive++;
          final startDate = s['created_at'] as String?;
          if (startDate != null) {
            try {
              final start = DateTime.parse(startDate);
              final monthsDiff = now.difference(start).inDays / 30;
              if (monthsDiff >= 3) {
                retained++;
              }
            } catch (_) {}
          }
        }
      }

      final retentionRate =
          totalActive > 0 ? (retained / totalActive) * 100 : 0;

      // إحصائيات الشركات
      final companies = await _supabase
          .from('companies')
          .select('subscription_status, created_at');

      int totalCompanies = companies.length;
      int activeCompanies = 0;
      int trialCompanies = 0;
      int pendingCompanies = 0;

      for (var c in companies) {
        final status = c['subscription_status'] as String? ?? 'unknown';
        switch (status) {
          case 'active':
            activeCompanies++;
            break;
          case 'trial':
            trialCompanies++;
            break;
          case 'pending':
            pendingCompanies++;
            break;
        }
      }

      // متوسط الإيرادات لكل شركة
      final avgRevenue = activeCompanies > 0
          ? (monthlyRevenue.values.fold(0.0, (sum, v) => sum + v) /
              activeCompanies)
          : 0;

      if (mounted) {
        setState(() {
          _analytics = {
            'subscriptions': {
              'active': active,
              'trial': trial,
              'expired': expired,
              'pending': pending,
              'cancelled': cancelled,
              'total': subscriptions.length,
            },
            'monthly_growth': monthlyGrowth,
            'plan_distribution': planDistribution,
            'monthly_revenue': monthlyRevenue,
            'retention_rate': retentionRate,
            'companies': {
              'total': totalCompanies,
              'active': activeCompanies,
              'trial': trialCompanies,
              'pending': pendingCompanies,
            },
            'avg_revenue': avgRevenue,
          };
          _isLoading = false;
        });
      }
    } catch (e) {
      if (kDebugMode) print('Error loading analytics: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: isDark ? ThemeHelper.darkBackground : Colors.grey[50],
      appBar: AppBar(
        title: Text('subscription_analytics'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadAnalytics,
            tooltip: 'update'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : RefreshIndicator(
              onRefresh: _loadAnalytics,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSummaryCards(isDark, primaryColor),
                    const SizedBox(height: 24),
                    _buildGrowthChart(isDark, primaryColor),
                    const SizedBox(height: 24),
                    _buildPlanDistribution(isDark, primaryColor),
                    const SizedBox(height: 24),
                    _buildRevenueChart(isDark, primaryColor),
                    const SizedBox(height: 24),
                    _buildRetentionRate(isDark, primaryColor),
                    const SizedBox(height: 24),
                    _buildCompanyStats(isDark, primaryColor),
                  ],
                ),
              ),
            ),
    );
  }

  // ============================================================
  // 🎨 دوال بناء الواجهة
  // ============================================================

  Widget _buildSummaryCards(bool isDark, Color primaryColor) {
    final subs = _analytics['subscriptions'] as Map<String, dynamic>? ?? {};
    final companies = _analytics['companies'] as Map<String, dynamic>? ?? {};

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      children: [
        _summaryCard(
          'filter_active'.tr(),
          '${subs['active'] ?? 0}',
          Icons.check_circle,
          Colors.green,
          isDark,
        ),
        _summaryCard(
          'status_trial'.tr(),
          '${subs['trial'] ?? 0}',
          Icons.rocket_launch,
          Colors.blue,
          isDark,
        ),
        _summaryCard(
          '_pdf_dynamic_label_0330'.tr(),
          '${subs['pending'] ?? 0}',
          Icons.pending,
          Colors.orange,
          isDark,
        ),
        _summaryCard(
          'status_expired'.tr(),
          '${subs['expired'] ?? 0}',
          Icons.timer_off,
          Colors.red,
          isDark,
        ),
        _summaryCard(
          'tr_local_b4f45d'.tr(),
          '${companies['active'] ?? 0}',
          Icons.business,
          Colors.teal,
          isDark,
        ),
        _summaryCard(
          'tr_local_c38e1b'.tr(),
          '${(_analytics['retention_rate'] ?? 0).toStringAsFixed(1)}%',
          Icons.trending_up,
          Colors.purple,
          isDark,
        ),
      ],
    );
  }

  Widget _summaryCard(
      String title, String value, IconData icon, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrowthChart(bool isDark, Color primaryColor) {
    final growth = _analytics['monthly_growth'] as Map<String, int>? ?? {};

    final sortedKeys = growth.keys.toList()..sort();
    final values = sortedKeys.map((k) => growth[k] ?? 0).toList();
    final maxValue =
        values.isEmpty ? 1 : values.reduce((a, b) => a > b ? a : b);

    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'tr_local_f62074'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 150,
              child: Row(
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('$maxValue',
                          style:
                              TextStyle(fontSize: 10, color: Colors.grey[600])),
                      Text('${maxValue ~/ 2}',
                          style:
                              TextStyle(fontSize: 10, color: Colors.grey[600])),
                      Text('0',
                          style:
                              TextStyle(fontSize: 10, color: Colors.grey[600])),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: sortedKeys.map((key) {
                        final value = growth[key] ?? 0;

                        // ✅ إصلاح: تحديد النوع بوضوح كـ double
                        final double height =
                            maxValue > 0 ? (value / maxValue) * 120.0 : 0.0;

                        return Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (value > 0)
                              Text(
                                '$value',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                            Container(
                              width: 20,
                              height: height,
                              decoration: BoxDecoration(
                                color: primaryColor,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _formatMonthLabel(key),
                              style: TextStyle(
                                fontSize: 10,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[600],
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlanDistribution(bool isDark, Color primaryColor) {
    final distribution =
        _analytics['plan_distribution'] as Map<String, int>? ?? {};

    if (distribution.isEmpty) {
      return Card(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: Text('no_active_plans'.tr()),
          ),
        ),
      );
    }

    final sortedEntries = distribution.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final colors = [
      Colors.blue,
      Colors.green,
      Colors.orange,
      Colors.purple,
      Colors.teal,
      Colors.red,
      Colors.amber,
    ];

    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'tr_local_92dae1'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ...sortedEntries.asMap().entries.map((entry) {
              final index = entry.key;
              final item = entry.value;
              final color = colors[index % colors.length];

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.key,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                    Text(
                      'subscriber_count'.tr(args: [item.value.toString()]),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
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

  Widget _buildRevenueChart(bool isDark, Color primaryColor) {
    final revenue = _analytics['monthly_revenue'] as Map<String, double>? ?? {};

    final sortedKeys = revenue.keys.toList()..sort();
    final values = sortedKeys.map((k) => revenue[k] ?? 0).toList();
    final maxValue =
        values.isEmpty ? 1 : values.reduce((a, b) => a > b ? a : b);

    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'tr_local_5c67ba'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'total_revenue_yer'.tr(args: [revenue.values.fold(0.0, (sum, v) => sum + v).toStringAsFixed(0)]),
              style: TextStyle(
                color: Colors.green.shade700,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 150,
              child: Row(
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(maxValue.toStringAsFixed(0),
                          style:
                              TextStyle(fontSize: 10, color: Colors.grey[600])),
                      Text((maxValue / 2).toStringAsFixed(0),
                          style:
                              TextStyle(fontSize: 10, color: Colors.grey[600])),
                      Text('0',
                          style:
                              TextStyle(fontSize: 10, color: Colors.grey[600])),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: sortedKeys.map((key) {
                        final value = revenue[key] ?? 0;

                        // ✅ إصلاح: تحديد النوع بوضوح كـ double
                        final double height =
                            maxValue > 0 ? (value / maxValue) * 120.0 : 0.0;

                        return Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (value > 0)
                              Text(
                                value.toStringAsFixed(0),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                            Container(
                              width: 20,
                              height: height,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.green.shade300,
                                    Colors.green.shade700
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _formatMonthLabel(key),
                              style: TextStyle(
                                fontSize: 10,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[600],
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRetentionRate(bool isDark, Color primaryColor) {
    final retention = (_analytics['retention_rate'] ?? 0).toDouble();
    final color = retention >= 70
        ? Colors.green
        : retention >= 50
            ? Colors.orange
            : Colors.red;

    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'tr_local_fc771f'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(
                  width: 80,
                  height: 80,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: retention / 100,
                        strokeWidth: 8,
                        backgroundColor: Colors.grey[200],
                        color: color,
                      ),
                      Text(
                        '${retention.toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        retention >= 70
                            ? 'tr_local_d9397a'.tr()
                            : retention >= 50
                                ? 'tr_local_b47bac'.tr()
                                : 'tr_local_6111b5'.tr(),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'tr_local_cebc32'.tr(),
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ✅ دالة إحصائيات الشركات (كانت مفقودة)
  Widget _buildCompanyStats(bool isDark, Color primaryColor) {
    final companies = _analytics['companies'] as Map<String, dynamic>? ?? {};

    // ✅ تحويل avgRevenue إلى double بشكل آمن
    final avgRevenue = (_analytics['avg_revenue'] as num?)?.toDouble() ?? 0.0;

    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'tr_local_ea7046'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _companyStatItem(
                  '_pdf_dynamic_label_0050'.tr(),
                  '${companies['total'] ?? 0}',
                  Icons.business,
                  Colors.blue,
                  isDark,
                ),
                _companyStatItem(
                  'tr_local_2c7cd0'.tr(),
                  '${companies['active'] ?? 0}',
                  Icons.check_circle,
                  Colors.green,
                  isDark,
                ),
                _companyStatItem(
                  'tr_local_1df0d8'.tr(),
                  '${companies['trial'] ?? 0}',
                  Icons.rocket_launch,
                  Colors.orange,
                  isDark,
                ),
                _companyStatItem(
                  '_pdf_fragment_0175'.tr(),
                  '${companies['pending'] ?? 0}',
                  Icons.pending,
                  Colors.red,
                  isDark,
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.attach_money, color: Colors.teal),
                const SizedBox(width: 8),
                Text(
                  'tr_local_ad3ebe'.tr(),
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
                Text(
                  'average_revenue_yer'.tr(args: [avgRevenue.toStringAsFixed(0)]),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _companyStatItem(
      String label, String value, IconData icon, Color color, bool isDark) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: isDark ? Colors.grey[400] : Colors.grey[600],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // 🔧 دوال مساعدة
  // ============================================================

  String _formatMonthLabel(String month) {
    final parts = month.split('-');
    if (parts.length != 2) return month;

    final year = parts[0];
    final monthNum = int.parse(parts[1]);

    final monthNames = {
      1: 'tr_local_268db6'.tr(),
      2: 'tr_local_00c75a'.tr(),
      3: 'tr_local_1b4c6e'.tr(),
      4: 'tr_local_be5752'.tr(),
      5: 'tr_local_12b6fc'.tr(),
      6: 'tr_local_168bed'.tr(),
      7: 'tr_local_081d25'.tr(),
      8: 'tr_local_ad5310'.tr(),
      9: 'tr_local_827210'.tr(),
      10: 'tr_local_be1964'.tr(),
      11: 'tr_local_4f4173'.tr(),
      12: 'tr_local_fcbc1f'.tr(),
    };

    return '${monthNames[monthNum] ?? monthNum} $year';
  }
}
