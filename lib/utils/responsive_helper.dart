// lib/utils/responsive_helper.dart
import 'package:material_ui/material_ui.dart';

class ResponsiveHelper {
  // التحقق من نوع الجهاز
  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < 650;

  static bool isTablet(BuildContext context) =>
      MediaQuery.of(context).size.width >= 650 &&
      MediaQuery.of(context).size.width < 1100;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= 1100;

  // الحصول على أبعاد الشاشة
  static double screenWidth(BuildContext context) =>
      MediaQuery.of(context).size.width;

  static double screenHeight(BuildContext context) =>
      MediaQuery.of(context).size.height;

  // الحصول على عدد الأعمدة المناسب للشبكة
  static int getCrossAxisCount(BuildContext context) {
    double width = screenWidth(context);
    if (width < 600) return 2; // موبايل
    if (width < 900) return 3; // تابلت صغير
    if (width < 1200) return 4; // تابلت كبير
    return 6; // سطح مكتب
  }

  // الحصول على عدد بطاقات الإحصائيات
  static int getStatCardsCount(BuildContext context) {
    double width = screenWidth(context);
    if (width < 600) return 2;
    if (width < 900) return 4;
    return 4;
  }

  // الحصول على المسافات الأفقية المناسبة
  static double getHorizontalPadding(BuildContext context) {
    double width = screenWidth(context);
    if (width < 600) return 16;
    if (width < 900) return 24;
    return 32;
  }

  // الحصول على حجم الخط المناسب
  static double getFontSize(BuildContext context, double baseSize) {
    double width = screenWidth(context);
    if (width < 600) return baseSize;
    if (width < 900) return baseSize * 1.1;
    return baseSize * 1.2;
  }

  // الحصول على حجم الأيقونة المناسب
  static double getIconSize(BuildContext context, double baseSize) {
    double width = screenWidth(context);
    if (width < 600) return baseSize;
    if (width < 900) return baseSize * 1.15;
    return baseSize * 1.3;
  }

  // الحصول على المسافات الداخلية المناسبة للشاشة
  static EdgeInsets getScreenPadding(BuildContext context) {
    double width = screenWidth(context);
    if (width < 600) return const EdgeInsets.all(16);
    if (width < 900) return const EdgeInsets.all(24);
    return const EdgeInsets.all(32);
  }

  // الحصول على نصف قطر تدوير البطاقات
  static double getCardBorderRadius(BuildContext context) {
    double width = screenWidth(context);
    if (width < 600) return 12;
    if (width < 900) return 16;
    return 20;
  }

  // الحصول على المسافات بين العناصر
  static double getSpacing(BuildContext context, double baseSpacing) {
    double width = screenWidth(context);
    if (width < 600) return baseSpacing;
    if (width < 900) return baseSpacing * 1.25;
    return baseSpacing * 1.5;
  }

  // التحقق مما إذا كانت الشاشة في الوضع الأفقي
  static bool isLandscape(BuildContext context) =>
      MediaQuery.of(context).orientation == Orientation.landscape;

  // التحقق مما إذا كانت الشاشة في الوضع العمودي
  static bool isPortrait(BuildContext context) =>
      MediaQuery.of(context).orientation == Orientation.portrait;

  // الحصول على نسبة العرض إلى الارتفاع للعناصر
  static double getAspectRatio(BuildContext context, double baseRatio) {
    if (isMobile(context)) return baseRatio;
    if (isTablet(context)) return baseRatio * 0.9;
    return baseRatio * 0.8;
  }

  // الحصول على الحد الأقصى لعرض المحتوى
  static double getMaxContentWidth(BuildContext context) {
    double width = screenWidth(context);
    if (width < 600) return width;
    if (width < 900) return width * 0.9;
    if (width < 1200) return 1000;
    return 1200;
  }
}
