// lib/screens/admin/admin_dashboard_screen.dart
import 'package:flutter/foundation.dart'; // ✅ تم إضافة هذا import
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../../utils/theme_helper.dart';
import 'manage_companies_screen.dart';
import 'manage_subscriptions_screen.dart';
import 'manage_plans_screen.dart';
import 'subscription_invoices_screen.dart';
import 'financial_reports_screen.dart';
import 'system_info_screen.dart';
import 'wallet_payments_screen.dart';
import 'subscription_analytics_screen.dart';

import 'package:easy_localization/easy_localization.dart';
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final SupabaseClient _supabase = SupabaseConfig.client;
  Map<String, dynamic> _stats = {};
  bool _isLoading = true;
  int _pendingPayments = 0;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    try {
      // ✅ الإحصائيات الأساسية
      final totalCompanies = await _supabase.from('companies').select().count();
      final activeSubs = await _supabase
          .from('company_subscriptions')
          .select()
          .eq('status', 'active')
          .count();
      final totalUsers = await _supabase.from('user_profiles').select().count();
      final totalPlans = await _supabase
          .from('subscription_plans')
          .select()
          .eq('is_active', true)
          .count();

      // ✅ إحصائيات الدفعات عبر المحفظة
      final totalRevenue = await _supabase
          .from('wallet_payments')
          .select('amount')
          .eq('status', 'approved')
          .then((data) => data.fold(
              0.0, (sum, item) => sum + (item['amount'] as num).toDouble()));

      final pendingPayments = await _supabase
          .from('wallet_payments')
          .select()
          .eq('status', 'pending')
          .count();

      // ✅ الشركات في الفترة التجريبية
      final trialCompanies = await _supabase
          .from('companies')
          .select()
          .eq('subscription_status', 'trial')
          .count();

      // ✅ الإيرادات الشهرية
      final startOfMonth =
          DateTime(DateTime.now().year, DateTime.now().month, 1);
      final monthlyRevenue = await _supabase
          .from('wallet_payments')
          .select('amount')
          .eq('status', 'approved')
          .gte('approved_at', startOfMonth.toIso8601String())
          .then((data) => data.fold(
              0.0, (sum, item) => sum + (item['amount'] as num).toDouble()));

      if (mounted) {
        setState(() {
          _stats = {
            'companies': totalCompanies.count,
            'subscriptions': activeSubs.count,
            'users': totalUsers.count,
            'plans': totalPlans.count,
            'revenue': totalRevenue,
            'monthly_revenue': monthlyRevenue,
            'trial_companies': trialCompanies.count,
          };
          _pendingPayments = pendingPayments.count;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error loading stats: $e'); // ✅ kDebugMode معرف الآن
      }
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;

    return Scaffold(
      backgroundColor: isDark ? ThemeHelper.darkBackground : Colors.grey[50],
      appBar: AppBar(
        title: Text('admin_dashboard'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          // ✅ زر تحديث البيانات
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadStats,
            tooltip: 'update'.tr(),
          ),
          // ✅ إشعار الطلبات المعلقة
          if (_pendingPayments > 0)
            Stack(
              children: [
                IconButton(
                  icon: const Icon(Icons.notifications),
                  onPressed: () => _navigateToPendingPayments(),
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
                      '$_pendingPayments',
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
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : RefreshIndicator(
              onRefresh: _loadStats,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ============================================================
                    // 🏠 رأس الصفحة
                    // ============================================================
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isDark
                              ? [
                                  primaryColor.withValues(alpha: 0.9),
                                  secondaryColor.withValues(alpha: 0.9)
                                ]
                              : [primaryColor, secondaryColor],
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('role_owner'.tr(),
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 14)),
                          const SizedBox(height: 4),
                          Text('admin_dashboard'.tr(),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          // ✅ عدد الطلبات المعلقة (تم إصلاح الخطأ الإملائي)
                          if (_pendingPayments > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.pending_actions,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'pending_payment_review'.tr(args: [_pendingPayments.toString()]), // ✅ تم إصلاح _pendingPayning إلى _pendingPayments
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ============================================================
                    // 📊 الإحصائيات
                    // ============================================================
                    GridView.count(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      mainAxisExtent: 156,
                      children: [
                        _statCard(
                            '🏢',
                            'companies'.tr(),
                            '${_stats['companies'] ?? 0}', // ✅ إضافة ?? 0
                            Colors.blue,
                            isDark),
                        _statCard(
                            '💳',
                            'tr_local_44c17a'.tr(),
                            '${_stats['subscriptions'] ?? 0}',
                            Colors.green,
                            isDark), // ✅ إضافة ?? 0
                        _statCard('👥', 'users'.tr(), '${_stats['users'] ?? 0}',
                            Colors.orange, isDark), // ✅ إضافة ?? 0
                        _statCard('📦', 'plans'.tr(), '${_stats['plans'] ?? 0}',
                            Colors.purple, isDark), // ✅ إضافة ?? 0
                        _statCard(
                            '💰',
                            'tr_local_a9effa'.tr(),
                            'currency_amount'.tr(args: [(_stats['revenue'] ?? 0).toStringAsFixed(0)]), // ✅ إضافة ?? 0 وتغيير العملة
                            Colors.teal,
                            isDark),
                        _statCard(
                            '📊',
                            'tr_local_1307bf'.tr(),
                            'currency_amount'.tr(args: [(_stats['monthly_revenue'] ?? 0).toStringAsFixed(0)]), // ✅ إضافة ?? 0 وتغيير العملة
                            Colors.cyan,
                            isDark),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ============================================================
                    // 🆕 طلبات الدفع المعلقة (قسم خاص)
                    // ============================================================
                    if (_pendingPayments > 0) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: Colors.orange.shade200, width: 2),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.orange.shade200,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.pending_actions,
                                color: Colors.orange.shade800,
                                size: 28,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'pending_payment_review'.tr(args: [_pendingPayments.toString()]),
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.orange.shade800,
                                    ),
                                  ),
                                  Text(
                                    'tr_local_07574f'.tr(),
                                    style: TextStyle(
                                      color: Colors.orange.shade600,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: _navigateToPendingPayments,
                              icon: const Icon(Icons.arrow_forward),
                              label: Text('review'.tr()),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.orange,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],

                    // ============================================================
                    // ⚙️ قائمة الإدارة
                    // ============================================================
                    Text('administration'.tr(),
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87)),
                    const SizedBox(height: 12),

                    // ✅ إدارة طلبات الدفع (أولاً لأنها الأهم)
                    _menuItem(
                      Icons.pending_actions,
                      'tr_local_c1432b'.tr(),
                      'tr_local_3a4e0b'.tr(),
                      () => _navigateToPendingPayments(),
                      isDark,
                      primaryColor,
                      badge: _pendingPayments > 0 ? '$_pendingPayments' : null,
                    ),

                    _menuItem(
                        Icons.business, 'manage_companies'.tr(), 'tr_local_444e43'.tr(),
                        () {
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const ManageCompaniesScreen()));
                    }, isDark, primaryColor),

                    _menuItem(Icons.subscriptions, 'manage_subscriptions'.tr(),
                        'tr_local_93f880'.tr(), () {
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  const ManageSubscriptionsScreen()));
                    }, isDark, primaryColor),

                    _menuItem(Icons.workspace_premium, 'manage_plans'.tr(),
                        'tr_local_9c0306'.tr(), () {
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const ManagePlansScreen()));
                    }, isDark, primaryColor),

                    // ✅ تحليلات الاشتراكات
                    _menuItem(Icons.analytics, 'subscription_analytics'.tr(),
                        'tr_local_011f77'.tr(), () {
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  const SubscriptionAnalyticsScreen()));
                    }, isDark, primaryColor),

                    _menuItem(Icons.receipt, 'subscription_invoices'.tr(),
                        'tr_local_e02e8e'.tr(), () {
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  const SubscriptionInvoicesScreen()));
                    }, isDark, primaryColor),

                    _menuItem(
                        Icons.report, 'reportsHub'.tr(), 'tr_local_3d96bd'.tr(),
                        () {
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const FinancialReportsScreen()));
                    }, isDark, primaryColor),

                    _menuItem(
                        Icons.settings, 'tr_local_16b243'.tr(), 'general_settings'.tr(),
                        () {
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const SystemInfoScreen()));
                    }, isDark, primaryColor),

                    const SizedBox(height: 16),

                    // ============================================================
                    // 📌 تذكير بأهمية مراجعة الطلبات
                    // ============================================================
                    if (_pendingPayments > 0)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: Colors.red.shade200, width: 1),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline,
                                color: Colors.red.shade700),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'pending_payments_alert'.tr(args: [_pendingPayments.toString()]),
                                style: TextStyle(
                                  color: Colors.red.shade700,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  // ============================================================
  // 🧭 دوال الملاحة
  // ============================================================

  void _navigateToPendingPayments() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const WalletPaymentsScreen(
          initialTab: 0,
        ),
      ),
    ).then((_) => _loadStats());
  }

  // ============================================================
  // 🎨 دوال بناء الواجهة
  // ============================================================

  Widget _statCard(
      String emoji, String title, String value, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(emoji, style: const TextStyle(fontSize: 28)),
        const SizedBox(height: 8),
        Text(title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[400] : Colors.grey[600])),
        const SizedBox(height: 4),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value,
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: color)),
          ),
        ),
      ]),
    );
  }

  Widget _menuItem(IconData icon, String title, String subtitle,
      VoidCallback onTap, bool isDark, Color primaryColor,
      {String? badge}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, color: primaryColor)),
        title: Row(
          children: [
            Expanded(
              child: Text(title,
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87)),
            ),
            if (badge != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Text(subtitle,
            style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[400] : Colors.grey[600])),
        trailing: Icon(Icons.arrow_forward_ios,
            size: 16, color: isDark ? Colors.grey[400] : Colors.grey),
        onTap: onTap,
      ),
    );
  }
}
