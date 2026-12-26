// lib/screens/dashboard/widgets/dashboard_app_bar.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../providers/company_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class DashboardAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final bool showCompanyInfo;
  final bool showCurrency;
  final bool showNotifications;
  final bool showSearch;
  final bool showProfile;
  final VoidCallback? onNotificationTap;
  final VoidCallback? onSearchTap;
  final VoidCallback? onProfileTap;
  final List<Widget>? additionalActions;
  final GlobalKey<ScaffoldState>? scaffoldKey;

  const DashboardAppBar({
    super.key,
    required this.title,
    this.showCompanyInfo = true,
    this.showCurrency = true,
    this.showNotifications = true,
    this.showSearch = true,
    this.showProfile = true,
    this.onNotificationTap,
    this.onSearchTap,
    this.onProfileTap,
    this.additionalActions,
    this.scaffoldKey,
  });

  @override
  Widget build(BuildContext context) {
    final companyProvider = Provider.of<CompanyProvider>(context);
    final settings = context.watch<SettingsProvider>();
    final primaryColor = ThemeHelper.primaryColor;

    return AppBar(
      leading: scaffoldKey != null
          ? IconButton(
              icon: const Icon(Icons.menu, color: Colors.white),
              onPressed: () => scaffoldKey!.currentState?.openDrawer(),
            )
          : null,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: const TextStyle(color: Colors.white),
          ),
          if (showCompanyInfo && companyProvider.companyName.isNotEmpty) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                companyProvider.companyName,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ),
          ],
        ],
      ),
      centerTitle: true,
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
      elevation: 0,
      actions: [
        if (showCurrency && settings.currencyCode.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              settings.currencyCode,
              style: const TextStyle(fontSize: 12, color: Colors.white),
            ),
          ),
        if (additionalActions != null) ...additionalActions!,
        if (showNotifications)
          IconButton(
            icon: const Icon(Icons.notifications_outlined, color: Colors.white),
            onPressed: onNotificationTap ?? () {},
            tooltip: 'notifications'.tr(),
          ),
        if (showSearch)
          IconButton(
            icon: const Icon(Icons.search, color: Colors.white),
            onPressed: onSearchTap ?? () {},
            tooltip: 'search_tooltip'.tr(),
          ),
        if (showProfile)
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 8),
            child: InkWell(
              onTap: onProfileTap,
              borderRadius: BorderRadius.circular(20),
              child: const CircleAvatar(
                radius: 16,
                backgroundColor: Colors.white24,
                child: Icon(
                  Icons.person,
                  size: 18,
                  color: Colors.white,
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}
