// lib/screens/dashboard/widgets/section_title.dart
import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../utils/theme_helper.dart';

class SectionTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onSeeAll;

  const SectionTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Row(children: [
      Container(
          width: 4,
          height: 24,
          decoration: BoxDecoration(
              color: primaryColor, borderRadius: BorderRadius.circular(2))),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : primaryColor)),
          if (subtitle != null)
            Text(subtitle!,
                style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey[400] : Colors.grey)),
        ]),
      ),
      if (onSeeAll != null)
        TextButton(
          onPressed: onSeeAll,
          child: Text('see_all'.tr(), style: TextStyle(color: primaryColor)),
        ),
    ]);
  }
}
