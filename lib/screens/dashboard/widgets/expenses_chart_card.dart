// lib/screens/dashboard/widgets/expenses_chart_card.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/theme_helper.dart';

class ExpensesChartCard extends StatelessWidget {
  final Map<String, double> weeklyExpenses;

  // 🆕 مفاتيح إنجليزية ثابتة (متطابقة مع ChartService)
  static const List<String> _dayKeys = [
    'saturday',
    'sunday',
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
  ];

  const ExpensesChartCard({
    super.key,
    required this.weeklyExpenses,
  });

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 🆕 استخدام المفاتيح الإنجليزية للبيانات
    final hasData = _dayKeys.any((key) => (weeklyExpenses[key] ?? 0) > 0);
    final total = weeklyExpenses.values.fold(0.0, (a, b) => a + b);
    final maxValue =
        hasData ? weeklyExpenses.values.reduce((a, b) => a > b ? a : b) : 1.0;

    // ✅ تحويل المجموع للعملة المعروضة
    final displayTotal = settings.convertToDisplayCurrency(total);

    String formatShortValue(double v) {
      // ✅ تحويل القيمة للعملة المعروضة
      final displayValue = settings.convertToDisplayCurrency(v);
      if (displayValue >= 1000000) {
        return '${(displayValue / 1000000).toStringAsFixed(1)}M';
      }
      if (displayValue >= 1000) {
        return '${(displayValue / 1000).toStringAsFixed(1)}K';
      }
      return displayValue.toStringAsFixed(0);
    }

    return Card(
      elevation: isDark ? 2 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.trending_down,
                    color: Theme.of(context).colorScheme.onSurfaceVariant, size: 18)),
            const SizedBox(width: 8),
            Expanded(
              child: Text('expenses_chart'.tr(),
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: isDark ? Colors.white : Colors.black87)),
            ),
            // ✅ عرض العملة المعروضة
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(8)),
              child: Text(
                settings.displayCurrencyCode,
                style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ]),
          const SizedBox(height: 20),
          if (!hasData)
            SizedBox(
              height: 160,
              child: Center(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.bar_chart,
                          size: 48,
                          color: isDark ? Colors.grey[600] : Colors.grey[400]),
                      const SizedBox(height: 8),
                      Text('no_expenses_data'.tr(),
                          style: TextStyle(
                              color: isDark
                                  ? Colors.grey[500]
                                  : Colors.grey[600])),
                    ]),
              ),
            )
          else
            SizedBox(
              height: 160,
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: _dayKeys.map((key) {
                    final value = weeklyExpenses[key] ?? 0;
                    // ✅ تحويل القيمة للعملة المعروضة لحساب الارتفاع
                    final displayValue =
                        settings.convertToDisplayCurrency(value);
                    final barHeight = maxValue > 0
                        ? (displayValue /
                            settings.convertToDisplayCurrency(maxValue) *
                            120)
                        : 0.0;
                    final isToday = _isTodayKey(key);

                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Flexible(
                                  child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                          value > 0
                                              ? formatShortValue(value)
                                              : '',
                                          style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500,
                                              color: isDark
                                                  ? Colors.grey[400]
                                                  : Colors.grey.shade700)))),
                              const SizedBox(height: 4),
                              Flexible(
                                flex: 4,
                                child: Container(
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.grey[800]
                                          : Colors.grey.shade100,
                                      borderRadius: BorderRadius.circular(6)),
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 500),
                                      curve: Curves.easeInOut,
                                      height: barHeight.clamp(4.0, 120.0),
                                      decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: isToday
                                                  ? [
                                                      const Color(0xFFFFCC80),
                                                      const Color(0xFFEF6C00)
                                                    ]
                                                  : [
                                                      const Color(0xFFFFB74D),
                                                      const Color(0xFFE65100)
                                                    ]),
                                          borderRadius: const BorderRadius.all(
                                              Radius.circular(6))),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                  height: 28,
                                  child: Text(key.tr(),
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: isToday
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          color: isToday
                                              ? (isDark
                                                  ? Colors.orange[300]
                                                  : Colors.orange[700])
                                              : (isDark
                                                  ? Colors.grey[400]
                                                  : Colors.grey.shade600),
                                          height: 1.2))),
                            ]),
                      ),
                    );
                  }).toList()),
            ),
          const SizedBox(height: 12),
          Divider(color: isDark ? Colors.grey[700] : Colors.grey[300]),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('weekly_total'.tr(),
                style: TextStyle(
                    color: isDark ? Colors.grey[400] : Colors.grey,
                    fontSize: 13)),
            // ✅ عرض المجموع بالعملة المعروضة
            Text(
              settings.formatMoney(displayTotal),
              style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: Colors.orange),
            ),
          ]),
        ]),
      ),
    );
  }

  // 🆕 مقارنة بالمفتاح الإنجليزي مباشرة
  bool _isTodayKey(String key) {
    final now = DateTime.now();
    const map = {
      1: 'monday',
      2: 'tuesday',
      3: 'wednesday',
      4: 'thursday',
      5: 'friday',
      6: 'saturday',
      7: 'sunday',
    };
    return key == (map[now.weekday] ?? '');
  }
}
