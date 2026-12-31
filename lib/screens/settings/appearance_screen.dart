// lib/screens/settings/appearance_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../utils/theme_helper.dart';

class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({super.key});

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen>
    with WidgetsBindingObserver {
  bool _isDarkMode = false;
  String _selectedThemeColor = 'default';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCurrentSettings();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  void _loadCurrentSettings() {
    if (!mounted) return;

    setState(() {
      _isDarkMode = ThemeHelper.currentBrightness == Brightness.dark;
      _selectedThemeColor = ThemeHelper.currentThemeColorName;
    });
  }

  // ✅ الألوان والسمات العصرية الجديدة (بدون استخدام fallback)
  Map<String, Map<String, dynamic>> _getThemeOptions() {
    // دالة مساعدة لتعويض عدم وجود fallback
    String getName(String key, String defaultName) {
      final translated = key.tr();
      return translated == key ? defaultName : translated;
    }

    return {
      'default': {
        'name': getName('theme_default', 'Default (Odoo Purple)'),
        'color': const ThemeHelper.secondaryColor,
        'icon': Icons.auto_awesome_rounded,
      },
      'ocean': {
        'name': getName('theme_ocean', 'theme_ocean'.tr()),
        'color': const ThemeHelper.secondaryColor,
        'icon': Icons.water_drop_rounded,
      },
      'emerald': {
        'name': getName('theme_emerald', 'theme_emerald'.tr()),
        'color': const ThemeHelper.secondaryColor,
        'icon': Icons.diamond_rounded,
      },
      'amethyst': {
        'name': getName('theme_amethyst', 'theme_amethyst'.tr()),
        'color': const ThemeHelper.secondaryColor,
        'icon': Icons.auto_awesome_rounded,
      },
      'sunset': {
        'name': getName('theme_sunset', 'theme_sunset'.tr()),
        'color': const ThemeHelper.secondaryColor,
        'icon': Icons.wb_twilight_rounded,
      },
    };
  }

  String _getDarkModeSubtitle() {
    return _isDarkMode ? 'dark_mode_enabled'.tr() : 'dark_mode_disabled'.tr();
  }

  IconData _getDarkModeIcon() {
    return _isDarkMode ? Icons.dark_mode_rounded : Icons.light_mode_rounded;
  }

  Future<void> _updateTheme() async {
    // حفظ الإعدادات
    await ThemeHelper.saveTheme(_selectedThemeColor, _isDarkMode);
    if (mounted) {
      // إغلاق الشاشة لكي يعيد التطبيق بناء نفسه بالثيم الجديد
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final themeOptions = _getThemeOptions();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('appearance'.tr()),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SingleChildScrollView(
        padding: EdgeInsets.all(
          MediaQuery.of(context).size.width < 600 ? 16 : 28,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // بطاقة وضع الظلام
            _buildDarkModeCard(isDark, pc),
            const SizedBox(height: 24),
            // بطاقة ألوان السمات
            _buildThemeColorsCard(isDark, pc, themeOptions),
            const SizedBox(height: 24),
            // معلومات إضافية
            _buildInfoCard(isDark, pc),
            const SizedBox(height: 40),
          ],
        ),
          ),
        ),
      ),
    );
  }

  Widget _buildDarkModeCard(bool isDark, Color pc) {
    return Card(
      elevation: 0,
      color: isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isDark
              ? const Color(0xFF3B3540)
              : const Color(0xFFE7E3E8),
          width: 0.8,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(_getDarkModeIcon(), color: pc, size: 24),
                ),
                const SizedBox(width: 16),
                Text(
                  'dark_mode'.tr(),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'enable_dark_mode'.tr(),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              subtitle: Text(
                _getDarkModeSubtitle(),
                style: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  fontSize: 13,
                ),
              ),
              value: _isDarkMode,
              onChanged: (value) {
                setState(() => _isDarkMode = value);
                _updateTheme();
              },
              activeThumbColor: pc,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color:
                    isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'dark_mode_description'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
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

  Widget _buildThemeColorsCard(
      bool isDark, Color pc, Map<String, Map<String, dynamic>> themeOptions) {
    return Card(
      elevation: 0,
      color: isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isDark
              ? const Color(0xFF3B3540)
              : const Color(0xFFE7E3E8),
          width: 0.8,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.color_lens_rounded, color: pc, size: 24),
                ),
                const SizedBox(width: 16),
                Text(
                  'theme_colors'.tr(),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ...themeOptions.entries.map((entry) {
              final isSelected = _selectedThemeColor == entry.key;
              final themeColor = entry.value['color'] as Color;

              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: isSelected
                      ? themeColor.withValues(alpha: isDark ? 0.15 : 0.08)
                      : (isDark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF8FAFC)),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isSelected
                        ? themeColor.withValues(alpha: 0.5)
                        : (isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE2E8F0)),
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: InkWell(
                  onTap: () {
                    setState(() => _selectedThemeColor = entry.key);
                    _updateTheme();
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: themeColor,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: themeColor.withValues(alpha: 0.4),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Icon(
                            entry.value['icon'] as IconData,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            entry.value['name'] as String,
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.black87,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (isSelected)
                          Icon(
                            Icons.check_circle_rounded,
                            color: themeColor,
                            size: 24,
                          )
                        else
                          Icon(
                            Icons.circle_outlined,
                            color: isDark ? Colors.grey[600] : Colors.grey[400],
                            size: 24,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard(bool isDark, Color pc) {
    return Card(
      elevation: 0,
      color: isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isDark
              ? const Color(0xFF3B3540)
              : const Color(0xFFE7E3E8),
          width: 0.8,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: pc.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child:
                      Icon(Icons.tips_and_updates_rounded, color: pc, size: 24),
                ),
                const SizedBox(width: 16),
                Text(
                  'theme_info'.tr(),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _buildInfoRow(
              isDark,
              Icons.bolt_rounded,
              'theme_changes_immediate'.tr(),
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              isDark,
              Icons.format_paint_rounded,
              'theme_customizable'.tr(),
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              isDark,
              Icons.remove_red_eye_rounded,
              'theme_eye_comfort'.tr(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(bool isDark, IconData icon, String text) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 14,
            color: isDark ? Colors.grey[300] : Colors.grey[700],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.grey[400] : Colors.grey[700],
            ),
          ),
        ),
      ],
    );
  }
}
