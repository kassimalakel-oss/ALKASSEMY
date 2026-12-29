// lib/utils/theme_helper.dart

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:easy_localization/easy_localization.dart';
enum AppTheme {
  system,
  light,
  dark,
  ocean,
  emerald,
  amethyst,
  sunset,
}

class ThemeHelper {
  // ============================================================
  // Theme Colors
  // ============================================================

  static const Map<String, Color> _themeColors = {
    'ocean': Color(0xFF3B82F6),
    'emerald': Color(0xFF0F9D78),
    'amethyst': Color(0xFF8B5CF6),
    'sunset': Color(0xFFDA6B55),
    'default': Color(0xFF714B67),
  };

  static String _currentThemeColor = 'default';

  // Rebuilds MaterialApp when the user changes appearance preferences.
  static final ValueNotifier<int> themeRevision = ValueNotifier<int>(0);

  static Brightness _brightness = Brightness.light;

  // ============================================================
  // Background / Surface
  // ============================================================

  static const Color darkBackground = Color(0xFF17151B);

  static const Color darkCard = Color(0xFF24212A);

  static const Color lightBackground = Color(0xFFF6F5F7);

  static const Color lightCard = Colors.white;

  // ============================================================
  // Semantic Colors
  // ============================================================

  static const Color secondaryColor = Color(0xFF3F3540);

  static const Color accentColor = Color(0xFF017E84);

  static const Color successColor = Color(0xFF10B981);

  static const Color errorColor = Color(0xFFEF4444);

  static const Color warningColor = Color(0xFFF59E0B);

  static const Color infoColor = Color(0xFF3B82F6);

  // ============================================================
  // Theme Persistence
  // ============================================================

  static Future<void> loadTheme() async {
    final prefs = await SharedPreferences.getInstance();

    final savedTheme = prefs.getString('themeColor') ?? 'default';

    // حماية من أي قيمة قديمة أو غير صحيحة
    _currentThemeColor =
        _themeColors.containsKey(savedTheme) ? savedTheme : 'default';

    final isDark = prefs.getBool('isDarkMode') ?? false;

    _brightness = isDark ? Brightness.dark : Brightness.light;
  }

  static Future<void> saveTheme(
    String themeColor,
    bool isDark,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    final safeTheme =
        _themeColors.containsKey(themeColor) ? themeColor : 'default';

    await prefs.setString(
      'themeColor',
      safeTheme,
    );

    await prefs.setBool(
      'isDarkMode',
      isDark,
    );

    _currentThemeColor = safeTheme;

    _brightness = isDark ? Brightness.dark : Brightness.light;
    themeRevision.value++;
  }

  // ============================================================
  // Current Theme
  // ============================================================

  static Color get primaryColor =>
      _themeColors[_currentThemeColor] ?? _themeColors['default']!;

  static String get currentThemeColorName => _currentThemeColor;

  static Brightness get currentBrightness => _brightness;

  // ============================================================
  // Shadows
  // ============================================================

  static List<BoxShadow> get defaultShadow => [
        BoxShadow(
          color: Colors.black.withValues(
            alpha: 0.04,
          ),
          blurRadius: 24,
          spreadRadius: 0,
          offset: const Offset(0, 8),
        ),
      ];

  static List<BoxShadow> get strongShadow => [
        BoxShadow(
          color: primaryColor.withValues(
            alpha: 0.15,
          ),
          blurRadius: 32,
          spreadRadius: 0,
          offset: const Offset(0, 12),
        ),
      ];

  // ============================================================
  // Theme Builder
  // ============================================================

  static ThemeData getTheme({
    required Brightness brightness,
    String? themeColor,
  }) {
    /*
     * لا نستخدم ! هنا.
     * إذا وصل اسم ثيم غير موجود نعود إلى اللون الحالي
     * ثم إلى default.
     */
    final Color color = themeColor != null
        ? (_themeColors[themeColor] ?? primaryColor)
        : primaryColor;

    final bool isDark = brightness == Brightness.dark;

    final Color backgroundColor = isDark ? darkBackground : lightBackground;

    final Color surfaceColor = isDark ? darkCard : lightCard;

    final Color borderColor =
        isDark ? const Color(0xFF3B3540) : const Color(0xFFE7E3E8);

    final Color primaryTextColor =
        isDark ? const Color(0xFFF5F2F6) : const Color(0xFF27232A);

    final Color secondaryTextColor =
        isDark ? const Color(0xFFB7AFBA) : const Color(0xFF6E6670);

    final Color inputFillColor =
        isDark ? const Color(0xFF1E1B23) : const Color(0xFFF8F7F9);

    final ColorScheme colorScheme = ColorScheme.fromSeed(
      seedColor: color,
      brightness: brightness,
      surface: surfaceColor,
    );

    return ThemeData(
      useMaterial3: true,

      brightness: brightness,

      primaryColor: color,

      scaffoldBackgroundColor: backgroundColor,

      colorScheme: colorScheme,

      textTheme: ThemeData(brightness: brightness).textTheme.apply(
        fontFamily: 'Cairo',
        bodyColor: primaryTextColor,
        displayColor: primaryTextColor,
      ),

      // ========================================================
      // AppBar
      // ========================================================

      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        backgroundColor: surfaceColor,
        foregroundColor: primaryTextColor,
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(
          color: primaryTextColor,
        ),
        actionsIconTheme: IconThemeData(
          color: primaryTextColor,
        ),
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          fontFamily: 'Cairo',
          color: primaryTextColor,
        ),
      ),

      // ========================================================
      // Bottom Navigation
      // ========================================================

      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surfaceColor,
        selectedItemColor: color,
        unselectedItemColor:
            isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),

      // ========================================================
      // Navigation Bar - Material 3
      // ========================================================

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceColor,
        indicatorColor: color.withValues(
          alpha: 0.12,
        ),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) {
            if (states.contains(
              WidgetState.selected,
            )) {
              return IconThemeData(
                color: color,
              );
            }

            return IconThemeData(
              color: secondaryTextColor,
            );
          },
        ),
      ),

      // ========================================================
      // Cards
      // ========================================================

      cardTheme: CardThemeData(
        elevation: 0,
        color: surfaceColor,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: borderColor,
            width: 0.8,
          ),
        ),
      ),

      // ========================================================
      // Inputs
      // ========================================================

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFillColor,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: borderColor,
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: color,
            width: 1.6,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: errorColor,
            width: 1.5,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: errorColor,
            width: 1.6,
          ),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: borderColor.withValues(
              alpha: 0.60,
            ),
          ),
        ),
        labelStyle: TextStyle(
          color: secondaryTextColor,
          fontWeight: FontWeight.w500,
        ),
        floatingLabelStyle: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
        ),
        hintStyle: TextStyle(
          color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
        ),
        errorStyle: const TextStyle(
          color: errorColor,
          fontSize: 11,
        ),
        prefixIconColor: secondaryTextColor,
        suffixIconColor: secondaryTextColor,
      ),

      // ========================================================
      // Elevated Button
      // ========================================================
      //
      // مهم:
      // لا نستخدم double.infinity هنا.
      //
      // الثيم العالمي يجب أن يفرض الارتفاع فقط،
      // وليس عرض الزر.
      //
      // إذا أردنا زر بعرض كامل داخل شاشة نستخدم:
      //
      // SizedBox(
      //   width: double.infinity,
      //   child: ElevatedButton(...),
      // )
      //
      // هذا يمنع:
      // BoxConstraints forces an infinite width
      // ========================================================

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,

          // الإصلاح الأساسي
          minimumSize: const Size(0, 44),

          padding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 12,
          ),

          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),

          elevation: 0,

          disabledBackgroundColor: color.withValues(
            alpha: 0.40,
          ),

          disabledForegroundColor: Colors.white.withValues(
            alpha: 0.75,
          ),

          textStyle: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),

      // ========================================================
      // Outlined Button
      // ========================================================

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: color,

          // الإصلاح الأساسي
          minimumSize: const Size(0, 44),

          padding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 14,
          ),

          side: BorderSide(
            color: borderColor,
            width: 1,
          ),

          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),

          textStyle: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),

      // ========================================================
      // Text Button
      // ========================================================

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: color,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),

      // ========================================================
      // Data Tables
      // ========================================================

      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(
          isDark ? const Color(0xFF302B35) : const Color(0xFFF1EEF2),
        ),
        headingTextStyle: TextStyle(
          fontFamily: 'Cairo',
          color: primaryTextColor,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        dataTextStyle: TextStyle(
          fontFamily: 'Cairo',
          color: primaryTextColor,
          fontSize: 12,
        ),
        dividerThickness: 0.7,
        horizontalMargin: 16,
        columnSpacing: 22,
      ),

      // ========================================================
      // Chips
      // ========================================================

      chipTheme: ChipThemeData(
        backgroundColor: inputFillColor,
        selectedColor: color.withValues(alpha: 0.14),
        secondarySelectedColor: color.withValues(alpha: 0.14),
        labelStyle: TextStyle(
          fontFamily: 'Cairo',
          color: primaryTextColor,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      ),

      // ========================================================
      // Icon Button
      // ========================================================

      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: secondaryTextColor,
        ),
      ),

      // ========================================================
      // Divider
      // ========================================================

      dividerTheme: DividerThemeData(
        color: borderColor,
        thickness: 1,
        space: 24,
      ),

      // ========================================================
      // Dialog
      // ========================================================

      dialogTheme: DialogThemeData(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        elevation: 24,
        titleTextStyle: TextStyle(
          fontFamily: 'Cairo',
          color: primaryTextColor,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(
          fontFamily: 'Cairo',
          color: secondaryTextColor,
          fontSize: 14,
        ),
      ),

      // ========================================================
      // Bottom Sheet
      // ========================================================

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: surfaceColor,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(24),
          ),
        ),
      ),

      // ========================================================
      // SnackBar
      // ========================================================

      snackBarTheme: SnackBarThemeData(
        backgroundColor:
            isDark ? const Color(0xFF334155) : const Color(0xFF1E293B),
        contentTextStyle: const TextStyle(
          fontFamily: 'Cairo',
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: const Color(0xFF7DD3FC),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        elevation: 8,
      ),

      // ========================================================
      // List Tile
      // ========================================================

      listTileTheme: ListTileThemeData(
        tileColor: Colors.transparent,
        textColor: primaryTextColor,
        iconColor: secondaryTextColor,
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: 16,
          vertical: 2,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),

      // ========================================================
      // Floating Action Button
      // ========================================================

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: color,
        foregroundColor: Colors.white,
        elevation: 4,
        focusElevation: 5,
        hoverElevation: 5,
        highlightElevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),

      // ========================================================
      // Switch
      // ========================================================

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) {
            if (states.contains(
              WidgetState.selected,
            )) {
              return Colors.white;
            }

            return isDark ? const Color(0xFF94A3B8) : Colors.white;
          },
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) {
            if (states.contains(
              WidgetState.selected,
            )) {
              return color;
            }

            return isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
          },
        ),
        trackOutlineColor: WidgetStateProperty.all(
          Colors.transparent,
        ),
      ),

      // ========================================================
      // Checkbox
      // ========================================================

      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) {
            if (states.contains(
              WidgetState.selected,
            )) {
              return color;
            }

            return Colors.transparent;
          },
        ),
        checkColor: WidgetStateProperty.all(
          Colors.white,
        ),
        side: BorderSide(
          color: secondaryTextColor,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
        ),
      ),

      // ========================================================
      // Radio
      // ========================================================

      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) {
            if (states.contains(
              WidgetState.selected,
            )) {
              return color;
            }

            return secondaryTextColor;
          },
        ),
      ),

      // ========================================================
      // Progress Indicator
      // ========================================================

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: color,
        linearTrackColor: borderColor,
      ),

      // ========================================================
      // TabBar
      // ========================================================

      tabBarTheme: TabBarThemeData(
        labelColor: color,
        unselectedLabelColor:
            isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
        indicatorColor: color,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: borderColor,
        labelStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),

      // ========================================================
      // Popup Menu
      // ========================================================

      popupMenuTheme: PopupMenuThemeData(
        color: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),

      // ========================================================
      // Dropdown
      // ========================================================

      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: TextStyle(
          color: primaryTextColor,
        ),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStateProperty.all(
            surfaceColor,
          ),
          surfaceTintColor: WidgetStateProperty.all(
            Colors.transparent,
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),

      // ========================================================
      // Tooltip
      // ========================================================

      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF334155) : const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: const TextStyle(
          fontFamily: 'Cairo',
          color: Colors.white,
          fontSize: 12,
        ),
      ),

      // ========================================================
      // Text Selection
      // ========================================================

      textSelectionTheme: TextSelectionThemeData(
        cursorColor: color,
        selectionColor: color.withValues(
          alpha: 0.25,
        ),
        selectionHandleColor: color,
      ),
    );
  }

  // ============================================================
  // Accounting Type Colors
  // ============================================================

  static Color getColorByType(
    String type,
  ) {
    switch (type.toLowerCase()) {
      case 'asset':
        return successColor;

      case 'liability':
        return errorColor;

      case 'equity':
        return infoColor;

      case 'revenue':
        return const Color(
          0xFF8B5CF6,
        );

      case 'expense':
        return warningColor;

      default:
        return const Color(
          0xFF64748B,
        );
    }
  }

  // ============================================================
  // Accounting Type Icons
  // ============================================================

  static IconData getIconByType(
    String type,
  ) {
    switch (type.toLowerCase()) {
      case 'asset':
        return Icons.account_balance_wallet_rounded;

      case 'liability':
        return Icons.credit_card_rounded;

      case 'equity':
        return Icons.pie_chart_rounded;

      case 'revenue':
        return Icons.trending_up_rounded;

      case 'expense':
        return Icons.trending_down_rounded;

      default:
        return Icons.category_rounded;
    }
  }

  // ============================================================
  // Currency
  // ============================================================

  static String formatCurrency(
    double amount, {
    String? currency,
  }) {
    final effectiveCurrency = currency ?? '_pdf_fragment_0130'.tr();
    final formatter = NumberFormat('#,##0.00');

    return '${formatter.format(amount)} '
        '$effectiveCurrency';
  }

  // ============================================================
  // Date
  // ============================================================

  static String formatDate(
    DateTime date,
  ) {
    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  static String formatDateTime(
    DateTime date,
  ) {
    return '${formatDate(date)} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // Errors
  // ============================================================

  static String getErrorMessage(
    dynamic error,
  ) {
    if (error is String) {
      return error;
    }

    if (error is Exception) {
      return error.toString().replaceFirst(
            'Exception: ',
            '',
          );
    }

    return 'tr_local_201cac'.tr();
  }
}
