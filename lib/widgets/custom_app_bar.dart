// lib/widgets/custom_app_bar.dart
// ============================================================
// 📱 شريط علوي مخصص للتطبيق
// ============================================================

import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool showBackButton;
  final VoidCallback? onBackPressed;
  final PreferredSizeWidget? bottom;
  final double elevation;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final bool centerTitle;

  const CustomAppBar({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.showBackButton = true,
    this.onBackPressed,
    this.bottom,
    this.elevation = 0,
    this.backgroundColor,
    this.foregroundColor,
    this.centerTitle = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AppBar(
      title: Text(
        title,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: foregroundColor ?? theme.textTheme.titleLarge?.color,
        ),
      ),
      centerTitle: centerTitle,
      elevation: elevation,
      backgroundColor: backgroundColor ?? theme.appBarTheme.backgroundColor,
      foregroundColor: foregroundColor ?? theme.appBarTheme.foregroundColor,
      leading: leading ??
          (showBackButton
              ? IconButton(
                  icon: Icon(
                    isDark ? Icons.arrow_back_ios : Icons.arrow_back,
                    color: foregroundColor,
                  ),
                  onPressed: onBackPressed ?? () => Navigator.pop(context),
                )
              : null),
      actions: actions,
      bottom: bottom,
      flexibleSpace: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              backgroundColor ?? theme.primaryColor,
              (backgroundColor ?? theme.primaryColor).withValues(alpha: 0.8),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));
}

// ============================================================
// 📱 شريط علوي مع زر العودة إلى الصفحة الرئيسية
// ============================================================

class CustomAppBarWithHome extends StatelessWidget
    implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final VoidCallback? onHomePressed;
  final PreferredSizeWidget? bottom;
  final double elevation;
  final Color? backgroundColor;

  const CustomAppBarWithHome({
    super.key,
    required this.title,
    this.actions,
    this.onHomePressed,
    this.bottom,
    this.elevation = 0,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppBar(
      title: Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      centerTitle: true,
      elevation: elevation,
      backgroundColor: backgroundColor ?? theme.primaryColor,
      leading: IconButton(
        icon: const Icon(Icons.home),
        onPressed: onHomePressed ??
            () => Navigator.popUntil(context, (route) => route.isFirst),
        tooltip: 'home'.tr(),
      ),
      actions: actions,
      bottom: bottom,
    );
  }

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));
}

// ============================================================
// 📱 شريط علوي مع قائمة منسدلة
// ============================================================

class CustomAppBarWithDropdown extends StatefulWidget
    implements PreferredSizeWidget {
  final String title;
  final String selectedValue;
  final List<DropdownMenuItem<String>> items;
  final ValueChanged<String?> onChanged;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;

  const CustomAppBarWithDropdown({
    super.key,
    required this.title,
    required this.selectedValue,
    required this.items,
    required this.onChanged,
    this.actions,
    this.bottom,
  });

  @override
  State<CustomAppBarWithDropdown> createState() =>
      _CustomAppBarWithDropdownState();

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0) + 8);
}

class _CustomAppBarWithDropdownState extends State<CustomAppBarWithDropdown> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppBar(
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            widget.title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.normal),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: DropdownButton<String>(
              value: widget.selectedValue,
              underline: const SizedBox(),
              dropdownColor: theme.cardColor,
              icon: const Icon(Icons.arrow_drop_down, color: Colors.white),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
              items: widget.items,
              onChanged: widget.onChanged,
            ),
          ),
        ],
      ),
      centerTitle: true,
      elevation: 0,
      backgroundColor: theme.primaryColor,
      actions: widget.actions,
      bottom: widget.bottom,
    );
  }
}
