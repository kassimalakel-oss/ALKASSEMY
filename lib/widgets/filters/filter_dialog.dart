// lib/widgets/filters/filter_dialog.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/filter_provider.dart';
import '../../models/fiscal_period_model.dart';
import '../../models/cash_box_model.dart';
import '../../models/branch_model.dart';
import '../../models/cost_center_model.dart';
import '../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class FilterDialog extends StatefulWidget {
  final VoidCallback onApply;

  const FilterDialog({
    super.key,
    required this.onApply,
  });

  @override
  State<FilterDialog> createState() => _FilterDialogState();
}

class _FilterDialogState extends State<FilterDialog> {
  FiscalPeriodModel? _selectedPeriod;
  CashBoxModel? _selectedCashBox;
  BranchModel? _selectedBranch;
  CostCenterModel? _selectedCostCenter;

  List<FiscalPeriodModel> get _periods =>
      Provider.of<FilterProvider>(context, listen: false).availablePeriods;

  List<CashBoxModel> get _cashBoxes =>
      Provider.of<FilterProvider>(context, listen: false).availableCashBoxes;

  List<BranchModel> get _branches =>
      Provider.of<FilterProvider>(context, listen: false).availableBranches;

  List<CostCenterModel> get _costCenters =>
      Provider.of<FilterProvider>(context, listen: false).availableCostCenters;

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadFilters();
  }

  Future<void> _loadFilters() async {
    setState(() => _isLoading = true);

    try {
      final filterProvider = Provider.of<FilterProvider>(context, listen: false);

      _selectedPeriod = filterProvider.selectedPeriod;
      _selectedCashBox = filterProvider.selectedCashBox;
      _selectedBranch = filterProvider.selectedBranch;
      _selectedCostCenter = filterProvider.selectedCostCenter;

      if (!filterProvider.isInitialized) {
        await filterProvider.initialize();
        _selectedPeriod = filterProvider.selectedPeriod;
        _selectedCashBox = filterProvider.selectedCashBox;
        _selectedBranch = filterProvider.selectedBranch;
        _selectedCostCenter = filterProvider.selectedCostCenter;
      }
    } catch (e) {
      debugPrint('❌ Error loading filters: $e');
    }

    if (mounted) setState(() => _isLoading = false);
  }

  void _applyFilters() {
    final filterProvider = Provider.of<FilterProvider>(context, listen: false);

    filterProvider.setPeriod(_selectedPeriod);
    filterProvider.setCashBox(_selectedCashBox);
    filterProvider.setBranch(_selectedBranch);
    filterProvider.setCostCenter(_selectedCostCenter);

    widget.onApply();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    final screenWidth = MediaQuery.of(context).size.width;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), // ✅ حواف أنعم (12 بدلاً من 16)
      backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
      elevation: 4,
      child: Container(
        width: screenWidth * 0.9,
        constraints: const BoxConstraints(maxWidth: 400), // ✅ تصغير العرض الأقصى ليكون مدمجاً
        padding: const EdgeInsets.all(16), // ✅ تقليل الهوامش الداخلية
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ✅ العنوان (بتصميم عصري ومدمج)
            Row(
              children: [
                Icon(Icons.filter_alt_outlined, color: primaryColor, size: 22),
                const SizedBox(width: 8),
                Text(
                  'filter_report_title'.tr(),
                  style: TextStyle(
                    fontSize: 16, // ✅ خط أصغر واحترافي
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => Navigator.pop(context),
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(4.0),
                    child: Icon(
                      Icons.close,
                      size: 20,
                      color: isDark ? Colors.white70 : Colors.grey[600],
                    ),
                  ),
                ),
              ],
            ),

            const Divider(height: 16), // ✅ تقليل المسافة المهدرة

            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else ...[
              // ✅ الفترة المالية
              _buildDropdown(
                label: 'filter_report_period'.tr(),
                value: _selectedPeriod,
                items: _periods,
                onChanged: (value) => setState(() => _selectedPeriod = value),
                displayName: (p) => p?.periodName ?? '',
                isDark: isDark,
              ),

              const SizedBox(height: 12), // ✅ تقليل المسافة

              // ✅ الصندوق
              _buildDropdown(
                label: 'filter_cash_box'.tr(),
                value: _selectedCashBox,
                items: _cashBoxes,
                onChanged: (value) => setState(() => _selectedCashBox = value),
                displayName: (c) => c?.displayName ?? c?.name ?? '',
                isDark: isDark,
              ),

              const SizedBox(height: 12),

              // ✅ الفرع
              _buildDropdown(
                label: 'filter_branch'.tr(),
                value: _selectedBranch,
                items: _branches,
                onChanged: (value) => setState(() => _selectedBranch = value),
                displayName: (b) => b?.displayName ?? b?.name ?? '',
                isDark: isDark,
              ),

              const SizedBox(height: 12),

              // ✅ مركز التكلفة
              _buildDropdown(
                label: 'filter_cost_center'.tr(),
                value: _selectedCostCenter,
                items: _costCenters,
                onChanged: (value) => setState(() => _selectedCostCenter = value),
                displayName: (c) => c?.displayName ?? c?.name ?? '',
                isDark: isDark,
              ),

              const SizedBox(height: 20),

              // ✅ أزرار التحكم (بتصميم مسطح ومدمج)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _selectedPeriod = null;
                          _selectedCashBox = null;
                          _selectedBranch = null;
                          _selectedCostCenter = null;
                        });
                      },
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 36), // ✅ ارتفاع 36 ليتطابق مع الفلاتر
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        side: BorderSide(
                          color: isDark ? Colors.white30 : Colors.grey[300]!,
                        ),
                        foregroundColor: isDark ? Colors.white70 : Colors.grey[700],
                      ),
                      child: Text('filter_clear'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _applyFilters,
                      style: ElevatedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 36), // ✅ ارتفاع 36 ليتطابق مع الفلاتر
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                      ),
                      child: Text('lbl_تطبيق_الفلاتر'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ✅ دالة بناء القوائم المنسدلة (بتصميم مطابق لـ Compact Filter Widgets)
  Widget _buildDropdown<T>({
    required String label,
    required T? value,
    required List<T> items,
    required ValueChanged<T?> onChanged,
    required String Function(T?) displayName,
    required bool isDark,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12, // ✅ خط أصغر لعنوان الحقل
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : Colors.grey[700],
          ),
        ),
        const SizedBox(height: 4),
        Container(
          height: 36, // ✅ ارتفاع قياسي مطابق للتصميم الجديد
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: isDark ? Colors.grey[800] : Colors.grey[50],
            border: Border.all(
              color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
            ),
            borderRadius: BorderRadius.circular(6), // ✅ حواف 6px
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              isExpanded: true,
              isDense: true, // ✅ ضروري لتناسب الارتفاع 36
              value: value,
              hint: Text(
                '${'select'.tr()} $label',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white38 : Colors.grey[500],
                ),
              ),
              items: [
                DropdownMenuItem<T>(
                  value: null,
                  child: Text(
                    'allNotifications'.tr(),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ),
                ...items.map((item) => DropdownMenuItem<T>(
                      value: item,
                      child: Text(
                        displayName(item),
                        style: TextStyle(
                          fontSize: 13, // ✅ خط أصغر للخيارات
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    )),
              ],
              onChanged: onChanged,
              dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
              icon: Icon(
                Icons.unfold_more_rounded, // ✅ أيقونة عصرية مشابهة لباقي الفلاتر
                size: 18,
                color: isDark ? Colors.white54 : Colors.grey[400],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
