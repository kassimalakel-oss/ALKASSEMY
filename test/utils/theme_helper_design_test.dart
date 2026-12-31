import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/utils/theme_helper.dart';

void main() {
  group('ThemeHelper neutral design system', () {
    const neutralPrimary = Color(0xFF57606A);

    test('legacy accent preferences no longer recolor application chrome', () {
      for (final legacyTheme in [
        'default',
        'ocean',
        'emerald',
        'amethyst',
        'sunset',
      ]) {
        final theme = ThemeHelper.getTheme(
          brightness: Brightness.light,
          themeColor: legacyTheme,
        );

        expect(theme.primaryColor, neutralPrimary);
        expect(theme.colorScheme.primary, neutralPrimary);
        expect(theme.appBarTheme.foregroundColor, theme.colorScheme.onSurface);
      }
      expect(ThemeHelper.primaryColor, neutralPrimary);
      expect(ThemeHelper.getColorByType('asset'), neutralPrimary);
      expect(ThemeHelper.getColorByType('expense'), neutralPrimary);
    });

    test('light surfaces use the neutral workspace palette', () {
      final theme = ThemeHelper.getTheme(brightness: Brightness.light);

      expect(theme.scaffoldBackgroundColor, const Color(0xFFF6F8FA));
      expect(theme.colorScheme.surface, Colors.white);
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Cairo');
    });

    test('dark surfaces use the neutral dark workspace palette', () {
      final theme = ThemeHelper.getTheme(brightness: Brightness.dark);

      expect(theme.scaffoldBackgroundColor, const Color(0xFF0D1117));
      expect(theme.colorScheme.surface, const Color(0xFF161B22));
      expect(theme.colorScheme.primary, neutralPrimary);
    });
  });
}
