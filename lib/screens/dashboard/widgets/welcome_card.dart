// lib/screens/dashboard/widgets/welcome_card.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../services/auth_service.dart';
import '../../../utils/theme_helper.dart';

class WelcomeCard extends StatelessWidget {
  final String lastLoginDate;

  const WelcomeCard({super.key, required this.lastLoginDate});

  String _getFormattedDate() {
    final now = DateTime.now();
    final locale = Intl.getCurrentLocale();
    final formatter = DateFormat('EEEE, d MMMM yyyy', locale);
    return formatter.format(now);
  }

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;
    final isMobile = MediaQuery.of(context).size.width < 600;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: isDark
              ? [
                  primaryColor.withValues(alpha: 0.9),
                  secondaryColor.withValues(alpha: 0.9)
                ]
              : [primaryColor, secondaryColor],
        ),
        borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(30), bottomRight: Radius.circular(30)),
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal: isMobile ? 16 : 24, vertical: isMobile ? 16 : 20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.account_balance, color: Colors.white, size: 28),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('ALQASEMYSOFT',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold)),
                Text('system_description'.tr(),
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12)),
              ]),
              const Spacer(),
              Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.notifications_outlined,
                      color: Colors.white, size: 22)),
              const SizedBox(width: 10),
              Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12)),
                  child:
                      const Icon(Icons.search, color: Colors.white, size: 22)),
            ]),
            const SizedBox(height: 16),
            FutureBuilder<Map<String, dynamic>?>(
              future: authService.getUserProfile(),
              builder: (context, snapshot) {
                final data = snapshot.data;
                final fullName = data?['full_name'] ?? 'user'.tr();
                final role = data?['role'] ?? 'user';

                return Row(children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    child: Text(fullName.isNotEmpty ? fullName[0] : 'U',
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text(fullName,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600),
                                    overflow: TextOverflow.ellipsis)),
                            const SizedBox(width: 8),
                            Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(12)),
                                child: Text(_getRoleText(role),
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 10))),
                          ]),
                          const SizedBox(height: 4),
                          Row(children: [
                            const Icon(Icons.calendar_today,
                                color: Colors.white70, size: 14),
                            const SizedBox(width: 4),
                            Text(_getFormattedDate(),
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 12)),
                          ]),
                        ]),
                  ),
                ]);
              },
            ),
          ]),
        ),
      ),
    );
  }

  String _getRoleText(String role) {
    switch (role) {
      case 'admin':
        return 'admin'.tr();
      case 'accountant':
        return 'accountant'.tr();
      case 'manager':
        return 'manager'.tr();
      default:
        return 'viewer'.tr();
    }
  }
}
