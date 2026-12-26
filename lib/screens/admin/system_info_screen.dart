// lib/screens/admin/system_info_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class SystemInfoScreen extends StatefulWidget {
  const SystemInfoScreen({super.key});

  @override
  State<SystemInfoScreen> createState() => _SystemInfoScreenState();
}

class _SystemInfoScreenState extends State<SystemInfoScreen> {
  final SupabaseClient _supabase = SupabaseConfig.client;
  Map<String, dynamic> _info = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  Future<void> _loadInfo() async {
    setState(() => _isLoading = true);
    try {
      final companiesCount = await _supabase.from('companies').select().count();
      final usersCount = await _supabase.from('user_profiles').select().count();
      final productsCount = await _supabase.from('products').select().count();
      final invoicesCount =
          await _supabase.from('sales_invoices').select().count();
      final plansCount = await _supabase
          .from('subscription_plans')
          .select()
          .eq('is_active', true)
          .count();
      final dbSize = await _supabase
          .rpc('get_database_size')
          .catchError((_) => 'tr_local_eaec5e'.tr());

      if (mounted) {
        setState(() {
          _info = {
            'version': '1.0.0',
            'build': '2024.06',
            'companies': companiesCount.count,
            'users': usersCount.count,
            'products': productsCount.count,
            'invoices': invoicesCount.count,
            'plans': plansCount.count,
            'dbSize': dbSize?.toString() ?? 'tr_local_eaec5e'.tr(),
            'url': SupabaseConfig.supabaseUrl,
            'lastBackup': 'tr_local_eaec5e'.tr(),
          };
          _isLoading = false;
        });
      }
    } catch (e) {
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
        title: Text('system_information'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // شعار النظام
                    Center(
                      child: Column(children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                              color: primaryColor,
                              borderRadius: BorderRadius.circular(20)),
                          child: const Icon(Icons.account_balance,
                              color: Colors.white, size: 45),
                        ),
                        const SizedBox(height: 12),
                        const Text('ALQASEMYSOFT',
                            style: TextStyle(
                                fontSize: 22, fontWeight: FontWeight.bold)),
                        Text('version_build_label'.tr(args: ['${_info['version']}', '${_info['build']}']),
                            style: TextStyle(
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[600])),
                      ]),
                    ),
                    const SizedBox(height: 24),

                    // معلومات الخادم
                    _sectionTitle('tr_local_e99c9c'.tr()),
                    _infoRow('supabase_url'.tr(), _info['url']?.toString() ?? '',
                        Icons.link, isDark),
                    _infoRow(
                        'tr_local_7f4e43'.tr(),
                        _info['dbSize']?.toString() ?? '',
                        Icons.storage,
                        isDark),
                    _infoRow(
                        'tr_local_2ea385'.tr(),
                        _info['lastBackup']?.toString() ?? '',
                        Icons.backup,
                        isDark),
                    const SizedBox(height: 16),

                    // إحصائيات
                    _sectionTitle('tr_local_4cf3fc'.tr()),
                    _infoRow('companies'.tr(), '${_info['companies']}', Icons.business,
                        isDark),
                    _infoRow('users'.tr(), '${_info['users']}', Icons.people,
                        isDark),
                    _infoRow('products'.tr(), '${_info['products']}',
                        Icons.inventory, isDark),
                    _infoRow('invoices'.tr(), '${_info['invoices']}', Icons.receipt,
                        isDark),
                    _infoRow('subscription_plans'.tr(), '${_info['plans']}',
                        Icons.workspace_premium, isDark),
                    const SizedBox(height: 16),

                    // حالة النظام
                    _sectionTitle('tr_local_640a46'.tr()),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12)),
                      child: Row(children: [
                        const Icon(Icons.check_circle, color: Colors.green),
                        const SizedBox(width: 8),
                        Text('system_running_normally'.tr(),
                            style: const TextStyle(
                                color: Colors.green,
                                fontWeight: FontWeight.bold)),
                      ]),
                    ),
                    const SizedBox(height: 20),
                  ]),
            ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
    );
  }

  Widget _infoRow(String label, String value, IconData icon, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Icon(icon,
            size: 18, color: isDark ? Colors.grey[400] : Colors.grey[600]),
        const SizedBox(width: 10),
        Expanded(
            child: Text(label,
                style: TextStyle(
                    color: isDark ? Colors.grey[400] : Colors.grey[600]))),
        Text(value,
            style: TextStyle(
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : Colors.black87)),
      ]),
    );
  }
}
