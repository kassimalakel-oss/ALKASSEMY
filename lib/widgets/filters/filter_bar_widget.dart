// lib/widgets/filters/filter_bar_widget.dart
// ============================================================
// 📊 شريط الفلاتر العلوي (تصميم مدمج واحترافي للتقارير)
// ============================================================

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/filter_provider.dart';
import '../../models/fiscal_period_model.dart';
import '../../models/cash_box_model.dart';
import '../../models/branch_model.dart';
import '../../models/cost_center_model.dart';
import 'period_filter_widget.dart';
import 'cash_box_filter_widget.dart';
import 'branch_filter_widget.dart';
import 'cost_center_filter_widget.dart';

import 'package:easy_localization/easy_localization.dart';
class FilterBarWidget extends StatelessWidget {
  final bool showPeriod;
  final bool showCashBox;
  final bool showBranch;
  final bool showCostCenter;
  final bool showClearButton;
  /// Keeps report filters local instead of reading/writing dashboard selections.
  final bool isolateFilters;
  final bool isCollapsible;
  final EdgeInsets padding;
  final double spacing;
  final Function(FiscalPeriodModel?)? onPeriodChanged;
  final Function(CashBoxModel?)? onCashBoxChanged;
  final Function(BranchModel?)? onBranchChanged;
  final Function(CostCenterModel?)? onCostCenterChanged;

  const FilterBarWidget({
    super.key,
    this.showPeriod = true,
    this.showCashBox = true,
    this.showBranch = true,
    this.showCostCenter = true,
    this.showClearButton = true,
    this.isolateFilters = false,
    this.isCollapsible = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8), // ✅ تقليل الهوامش
    this.spacing = 8, // ✅ تقليل المسافات بين الفلاتر
    this.onPeriodChanged,
    this.onCashBoxChanged,
    this.onBranchChanged,
    this.onCostCenterChanged,
  });

  @override
  Widget build(BuildContext context) {
    final filterProvider = context.watch<FilterProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // التحقق من وجود فلاتر نشطة
    final hasFilters = !isolateFilters && filterProvider.hasFilters;

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.white, // ✅ لون أنظف للخلفية
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
            width: 1,
          ),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 4,
              offset: const Offset(0, 2),
            )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min, // ✅ أخذ المساحة المطلوبة فقط
        children: [
          // 🔹 شريط العنوان والأزرار
          Row(
            children: [
              Icon(
                Icons.filter_alt_outlined, // ✅ أيقونة عصرية
                size: 18,
                color: isDark ? Colors.white70 : Colors.grey[700],
              ),
              const SizedBox(width: 6),
              Text(
                'filter_report_title'.tr(),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.grey[800],
                ),
              ),
              if (hasFilters) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Theme.of(context).primaryColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _getActiveFilterCount(filterProvider).toString(),
                    style: TextStyle(
                      fontSize: 10,
                      color: Theme.of(context).primaryColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              
              // 🔹 زر مسح الفلاتر (أصغر وأكثر أناقة)
              if (showClearButton && hasFilters && !isolateFilters) ...[
                TextButton.icon(
                  onPressed: () => _clearAllFilters(context, filterProvider),
                  icon: const Icon(Icons.clear_all_rounded, size: 16),
                  label: Text(
                    'filter_clear'.tr(),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red[400],
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                ),
              ],
              
              // 🔹 زر الطي
              if (isCollapsible) ...[
                const SizedBox(width: 4),
                InkWell(
                  onTap: () {
                    // يمكن إضافة منطق الطي لاحقاً
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(4.0),
                    child: Icon(
                      Icons.keyboard_arrow_up_rounded,
                      size: 20,
                      color: isDark ? Colors.white70 : Colors.grey[500],
                    ),
                  ),
                ),
              ],
            ],
          ),
          
          const SizedBox(height: 8),
          
          // 🔹 شبكة الفلاتر (Wrap)
          Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              if (showPeriod) _buildPeriodFilter(context, filterProvider),
              if (showBranch) _buildBranchFilter(context, filterProvider),
              if (showCashBox) _buildCashBoxFilter(context, filterProvider),
              if (showCostCenter) _buildCostCenterFilter(context, filterProvider),
            ],
          ),
          
          // 🔹 ملخص الفلاتر النشطة (علامات/Tags)
          if (hasFilters && !isolateFilters) ...[
            const SizedBox(height: 10),
            _buildActiveFiltersSummary(context, filterProvider),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // 🏗️ بناء واجهات الفلاتر الفردية
  // ============================================================

  Widget _buildPeriodFilter(BuildContext context, FilterProvider provider) {
    return Container(
      constraints: const BoxConstraints(minWidth: 150, maxWidth: 220), // ✅ تجاوب أفضل للشاشات المزدحمة
      child: PeriodFilterWidget(
        showLabel: false,
        showIcon: true,
        showDetails: false, // ✅ إخفاء التفاصيل لتقليل المساحة
        hintText: 'filter_choose_period'.tr(),
        padding: EdgeInsets.zero,
        height: 36, // ✅ الارتفاع القياسي الجديد
        onPeriodSelected: onPeriodChanged,
        autoSelectCurrent: true,
        useGlobalSelection: !isolateFilters,
        showAllOption: true,
        allOptionText: 'filter_all_periods'.tr(),
      ),
    );
  }

  Widget _buildCashBoxFilter(BuildContext context, FilterProvider provider) {
    return Container(
      constraints: const BoxConstraints(minWidth: 150, maxWidth: 220),
      child: CashBoxFilterWidget(
        showLabel: false,
        showIcon: true,
        showBalance: false, // ✅ إخفاء الرصيد من الشريط الرئيسي
        showDetails: false,
        hintText: 'filter_choose_cash_box'.tr(),
        padding: EdgeInsets.zero,
        height: 36, // ✅ الارتفاع القياسي الجديد
        onCashBoxSelected: onCashBoxChanged,
        autoSelectDefault: !isolateFilters,
        useGlobalSelection: !isolateFilters,
        showAllOption: true,
        allOptionText: 'filter_all_cash_boxes'.tr(),
      ),
    );
  }

  Widget _buildBranchFilter(BuildContext context, FilterProvider provider) {
    return Container(
      constraints: const BoxConstraints(minWidth: 150, maxWidth: 220),
      child: BranchFilterWidget(
        showLabel: false,
        showIcon: true,
        showLocation: false, // ✅ إخفاء الموقع
        showDetails: false,
        hintText: 'filter_choose_branch'.tr(),
        padding: EdgeInsets.zero,
        height: 36, // ✅ الارتفاع القياسي الجديد
        onBranchSelected: onBranchChanged,
        autoSelectUserBranch: !isolateFilters,
        useGlobalSelection: !isolateFilters,
        showAllOption: true,
        allOptionText: 'filter_all_branches'.tr(),
      ),
    );
  }

  Widget _buildCostCenterFilter(BuildContext context, FilterProvider provider) {
    return Container(
      constraints: const BoxConstraints(minWidth: 150, maxWidth: 220),
      child: CostCenterFilterWidget(
        showLabel: false,
        showIcon: true,
        showBudget: false, // ✅ إخفاء الميزانية
        showDetails: false,
        hintText: 'lbl_اختر_المركز'.tr(),
        padding: EdgeInsets.zero,
        height: 36, // ✅ الارتفاع القياسي الجديد
        onCostCenterSelected: onCostCenterChanged,
        autoSelectFirst: !isolateFilters,
        useGlobalSelection: !isolateFilters,
        showAllOption: true,
        allOptionText: 'filter_all_cost_centers'.tr(),
        showHierarchy: false,
      ),
    );
  }

  // ============================================================
  // 📊 ملخص الفلاتر النشطة (Tags)
  // ============================================================

  Widget _buildActiveFiltersSummary(BuildContext context, FilterProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final List<Widget> activeChips = [];

    Widget buildChip(IconData icon, String text, Color iconColor) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[800] : Colors.grey[100],
          borderRadius: BorderRadius.circular(4), // ✅ حواف مسطحة عصرية
          border: Border.all(color: isDark ? Colors.grey[700]! : Colors.grey[300]!, width: 0.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: iconColor),
            const SizedBox(width: 4),
            Text(
              text,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white70 : Colors.grey[700],
              ),
            ),
          ],
        ),
      );
    }

    if (provider.selectedPeriod != null) {
      activeChips.add(buildChip(Icons.calendar_month, provider.selectedPeriod!.periodName, Colors.blue));
    }
    if (provider.selectedBranch != null) {
      activeChips.add(buildChip(Icons.business, provider.selectedBranch!.displayName, Colors.orange));
    }
    if (provider.selectedCashBox != null) {
      activeChips.add(buildChip(Icons.account_balance_wallet, provider.selectedCashBox!.displayName, Colors.green));
    }
    if (provider.selectedCostCenter != null) {
      activeChips.add(buildChip(Icons.account_tree, provider.selectedCostCenter!.displayName, Colors.purple));
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: activeChips,
    );
  }

  // ============================================================
  // 🧹 دوال مساعدة
  // ============================================================

  int _getActiveFilterCount(FilterProvider provider) {
    int count = 0;
    if (provider.selectedPeriod != null) count++;
    if (provider.selectedCashBox != null) count++;
    if (provider.selectedBranch != null) count++;
    if (provider.selectedCostCenter != null) count++;
    return count;
  }

  Future<void> _clearAllFilters(BuildContext context, FilterProvider provider) async {
    await provider.resetFilters();
    onPeriodChanged?.call(null);
    onCashBoxChanged?.call(null);
    onBranchChanged?.call(null);
    onCostCenterChanged?.call(null);
  }
}

// ============================================================
// ✅ Extension لتسهيل استخدام الـ Widget
// ============================================================

extension FilterBarExtension on BuildContext {
  void showFilterBar() {
    // يمكن استدعاء هذا الامتداد إذا تم تحويل الشريط إلى نافذة منبثقة أو Modal
  }
}
