// lib/screens/settings/opening_balances/opening_balances_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/theme_helper.dart';
import 'opening_stock_screen.dart';
import 'opening_accounts_screen.dart';
import 'opening_customers_screen.dart';
import 'opening_suppliers_screen.dart';

class OpeningBalancesScreen extends StatelessWidget {
  const OpeningBalancesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('opening_balances'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (s.currencyCode.isNotEmpty)
            Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12)),
                child: Text(s.currencyCode,
                    style: const TextStyle(fontSize: 12, color: Colors.white))),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(children: [
          const SizedBox(height: 16),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [
                            primaryColor.withValues(alpha: 0.9),
                            secondaryColor.withValues(alpha: 0.9)
                          ]
                        : [primaryColor, secondaryColor]),
                borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              const Icon(Icons.info_outline, color: Colors.white, size: 40),
              const SizedBox(width: 16),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('opening_balances'.tr(),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('opening_balances_description'.tr(),
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 13)),
                  ])),
            ]),
          ),
          const SizedBox(height: 24),
          _section(context,
              title: 'inventory'.tr(),
              icon: Icons.inventory,
              color: Colors.green,
              isDark: isDark,
              items: [
                _item(context,
                    title: 'opening_stock'.tr(),
                    subtitle: 'opening_stock_desc'.tr(),
                    icon: Icons.inventory_2_outlined,
                    isDark: isDark,
                    primaryColor: primaryColor,
                    onTap: () => _nav(context, const OpeningStockScreen())),
              ]),
          const SizedBox(height: 16),
          _section(context,
              title: 'accounting'.tr(),
              icon: Icons.account_balance,
              color: Colors.blue,
              isDark: isDark,
              items: [
                _item(context,
                    title: 'opening_accounts'.tr(),
                    subtitle: 'opening_accounts_desc'.tr(),
                    icon: Icons.account_balance_wallet_outlined,
                    isDark: isDark,
                    primaryColor: primaryColor,
                    onTap: () => _nav(context, const OpeningAccountsScreen())),
              ]),
          const SizedBox(height: 16),
          _section(context,
              title: 'parties'.tr(),
              icon: Icons.people,
              color: Colors.orange,
              isDark: isDark,
              items: [
                _item(context,
                    title: 'opening_customers'.tr(),
                    subtitle: 'opening_customers_desc'.tr(),
                    icon: Icons.people_outline,
                    isDark: isDark,
                    primaryColor: primaryColor,
                    onTap: () => _nav(context, const OpeningCustomersScreen())),
                Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
                _item(context,
                    title: 'opening_suppliers'.tr(),
                    subtitle: 'opening_suppliers_desc'.tr(),
                    icon: Icons.business_outlined,
                    isDark: isDark,
                    primaryColor: primaryColor,
                    onTap: () => _nav(context, const OpeningSuppliersScreen())),
              ]),
          const SizedBox(height: 24),
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: Colors.amber.withValues(alpha: isDark ? 0.4 : 0.2))),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.warning_amber, color: Colors.amber, size: 24),
                const SizedBox(width: 12),
                Text('opening_notes'.tr(),
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.amber.shade300 : Colors.amber))
              ]),
              const SizedBox(height: 12),
              Text('opening_notes_content'.tr(),
                  style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white70 : Colors.black87,
                      height: 1.5)),
            ]),
          ),
          const SizedBox(height: 20),
        ]),
      ),
    );
  }

  Widget _section(BuildContext ctx,
          {required String title,
          required IconData icon,
          required Color color,
          required bool isDark,
          required List<Widget> items}) =>
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4))
            ]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: color.withValues(alpha: isDark ? 0.2 : 0.1),
                        borderRadius: BorderRadius.circular(12)),
                    child: Icon(icon, color: color, size: 24)),
                const SizedBox(width: 12),
                Text(title,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87))
              ])),
          Divider(
              height: 0, color: isDark ? Colors.grey[700] : Colors.grey[300]),
          ...items,
        ]),
      );

  Widget _item(BuildContext ctx,
          {required String title,
          required String subtitle,
          required IconData icon,
          required bool isDark,
          required Color primaryColor,
          required VoidCallback onTap}) =>
      ListTile(
        leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: isDark ? 0.2 : 0.05),
                borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, color: primaryColor, size: 22)),
        title: Text(title,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : Colors.black87)),
        subtitle: Text(subtitle,
            style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[400] : Colors.grey.shade600)),
        trailing: Icon(Icons.chevron_right,
            color: isDark ? Colors.grey[500] : Colors.grey),
        onTap: onTap,
      );

  void _nav(BuildContext ctx, Widget screen) =>
      Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => screen));
}
