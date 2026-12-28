// lib/widgets/filters/cost_center_filter_widget.dart
// ============================================================
// 📊 واجهة اختيار مركز التكلفة (تصميم مدمج واحترافي للتقارير)
// ============================================================

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/filter_provider.dart';
import '../../models/cost_center_model.dart';
import '../../services/cost_center_service.dart';
import '../../services/auth_service.dart';

import 'package:easy_localization/easy_localization.dart';
class CostCenterFilterWidget extends StatefulWidget {
  final bool showLabel;
  final bool showIcon;
  final bool showBudget;
  final String? labelText;
  final String? hintText;
  final EdgeInsets padding;
  final double? width;
  final double? height;
  final Color? backgroundColor;
  final Color? textColor;
  final bool enabled;
  final Function(CostCenterModel?)? onCostCenterSelected;
  final bool showAllOption;
  final String? allOptionText;
  final bool showHierarchy;
  final bool autoSelectFirst;
  final bool useGlobalSelection;
  final bool showDetails; // ✅ التحكم بظهور التفاصيل السفلية

  const CostCenterFilterWidget({
    super.key,
    this.showLabel = true,
    this.showIcon = true,
    this.showBudget = true,
    this.labelText,
    this.hintText,
    this.padding = const EdgeInsets.symmetric(
        horizontal: 4, vertical: 2), // ✅ تقليل الهوامش الافتراضية
    this.width,
    this.height = 36, // ✅ ارتفاع صغير مناسب للتقارير
    this.backgroundColor,
    this.textColor,
    this.enabled = true,
    this.onCostCenterSelected,
    this.showAllOption = false,
    this.allOptionText,
    this.showHierarchy = true,
    this.autoSelectFirst = true,
    this.useGlobalSelection = true,
    this.showDetails = false, // ✅ مخفية افتراضياً لتوفير المساحة
  });

  @override
  State<CostCenterFilterWidget> createState() => _CostCenterFilterWidgetState();
}

class _CostCenterFilterWidgetState extends State<CostCenterFilterWidget> {
  bool _isLoading = false;
  List<CostCenterModel> _costCenters = [];
  CostCenterModel? _selectedCostCenter;

  final CostCenterService _costCenterService = CostCenterService();

  @override
  void initState() {
    super.initState();
    _loadCostCenters();
  }

  @override
  void didUpdateWidget(CostCenterFilterWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      if (mounted) setState(() {});
    }
    if (oldWidget.showHierarchy != widget.showHierarchy ||
        oldWidget.showAllOption != widget.showAllOption) {
      _loadCostCenters();
    }
  }

  Future<void> _loadCostCenters() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final filterProvider = context.read<FilterProvider>();

      if (!filterProvider.isInitialized) {
        await filterProvider.initialize();
      }

      // ✅ فحص الأمان بعد فجوة الانتظار (Async Gap) الاولى
      if (!mounted) return;

      final authService = context.read<AuthService>();
      final companyId = await authService.getCurrentCompanyId();

      // ✅ فحص الأمان بعد فجوة الانتظار الثانية
      if (!mounted) return;

      if (companyId == null) {
        setState(() => _isLoading = false);
        return;
      }

      var allCenters = await _costCenterService.getCostCenters(
        companyId,
        branchId: null,
        includeInactive: true,
      );

      // ✅ فحص الأمان بعد فجوة الانتظار الثالثة
      if (!mounted) return;

      final branchId = widget.useGlobalSelection
          ? filterProvider.selectedBranch?.id
          : null;
      if (branchId != null && branchId.isNotEmpty) {
        allCenters = allCenters.where((c) {
          return c.branchId == branchId || c.branchId == null;
        }).toList();
      }

      final periodId = widget.useGlobalSelection
          ? filterProvider.selectedPeriod?.id
          : null;
      if (periodId != null && periodId.isNotEmpty) {
        allCenters = allCenters.where((c) {
          return c.periodId == periodId || c.periodId == null;
        }).toList();
      }

      setState(() {
        _costCenters = allCenters;
      });

      if (widget.useGlobalSelection && filterProvider.selectedCostCenter != null) {
        _selectedCostCenter = filterProvider.selectedCostCenter;
      } else if (widget.autoSelectFirst && _costCenters.isNotEmpty) {
        _selectedCostCenter = _costCenters.firstWhere(
          (c) => !c.hasParent,
          orElse: () => _costCenters.first,
        );
        if (widget.useGlobalSelection) await filterProvider.setCostCenter(_selectedCostCenter!);

        // ✅ فحص الأمان رابع للتأكد من حالة البناء قبل التحديث النهائي
        if (!mounted) return;
      }

      widget.onCostCenterSelected?.call(_selectedCostCenter);
    } catch (e) {
      debugPrint('❌ Error loading cost centers: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _showCostCenterPicker() async {
    if (!widget.enabled || _isLoading) return;

    final filterProvider = context.read<FilterProvider>();

    await _loadCostCenters();

    // ✅ التحقق من البناء بعد جلب مراكز التكلفة
    if (!mounted) return;

    final centersToShow =
        widget.showAllOption ? [..._costCenters] : _costCenters;

    if (centersToShow.isEmpty) {
      _showEmptyDialog();
      return;
    }

    final selected = await showDialog<CostCenterModel>(
      context: context,
      builder: (context) => _CostCenterPickerDialog(
        costCenters: centersToShow,
        selectedCostCenter: _selectedCostCenter,
        showAllOption: widget.showAllOption,
        allOptionText: (widget.allOptionText ?? 'filter_all_cost_centers'.tr()),
        showHierarchy: widget.showHierarchy,
      ),
    );

    // ✅ التحقق من البناء بعد إغلاق نافذة الاختيار (Dialog)
    if (!mounted) return;

    if (selected != null) {
      setState(() => _selectedCostCenter = selected);
      if (widget.useGlobalSelection) await filterProvider.setCostCenter(selected);

      if (!mounted) return;
      widget.onCostCenterSelected?.call(selected);
    }
  }

  void _showEmptyDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title:
            Text('filter_no_cost_centers'.tr(), style: const TextStyle(fontSize: 16)),
        content: Text(
            'filter_no_cost_centers_help'.tr(),
            style: const TextStyle(fontSize: 14)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('filter_ok'.tr()),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final backgroundColor =
        widget.backgroundColor ?? (isDark ? Colors.grey[850] : Colors.white);

    final textColor =
        widget.textColor ?? (isDark ? Colors.white : Colors.black87);

    final borderColor = isDark ? Colors.grey[700]! : Colors.grey[300]!;

    return Padding(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ✅ التسمية العلوية (بخط احترافي صغير)
          if (widget.showLabel) ...[
            Text(
              (widget.labelText ?? 'filter_cost_center'.tr()),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textColor.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 4),
          ],

          // ✅ زر الفلتر المدمج
          InkWell(
            onTap: _showCostCenterPicker,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: widget.width ?? double.infinity,
              height: widget.height,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: widget.enabled
                    ? backgroundColor
                    : (isDark ? Colors.grey[800] : Colors.grey[100]),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: widget.enabled
                      ? borderColor
                      : borderColor.withValues(alpha: 0.5),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  if (widget.showIcon) ...[
                    Icon(
                      Icons.account_tree_outlined, // ✅ أيقونة عصرية مفرغة
                      size: 16,
                      color: textColor.withValues(alpha: 0.6),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: _isLoading
                        ? const Align(
                            alignment: Alignment.centerRight,
                            child: SizedBox(
                              height: 14,
                              width: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _selectedCostCenter?.displayName ??
                                    (widget.hintText ?? 'filter_choose_cost_center'.tr()),
                                style: TextStyle(
                                  fontSize: 13, // ✅ خط أصغر للتقارير
                                  fontWeight: FontWeight.w500,
                                  color: _selectedCostCenter != null
                                      ? textColor
                                      : textColor.withValues(alpha: 0.5),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (widget.showBudget &&
                                  _selectedCostCenter != null)
                                Text(
                                  _getBudgetText(_selectedCostCenter!),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: _selectedCostCenter!.isOverBudget
                                        ? Colors.red
                                        : textColor.withValues(alpha: 0.5),
                                    height: 1.1,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                  ),

                  // ✅ الشارات (Tags) تظهر بشكل مدمج
                  if (_selectedCostCenter != null &&
                      (widget.width == null || widget.width! > 180)) ...[
                    if (_selectedCostCenter!.hasParent) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.purple.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'filter_sub'.tr(),
                          style: TextStyle(
                            fontSize: 9,
                            color: isDark
                                ? Colors.purple[300]
                                : Colors.purple[700],
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (_selectedCostCenter!.costCenterType != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _getCostCenterTypeColor(
                                  _selectedCostCenter!.costCenterType!)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          _selectedCostCenter!.costCenterTypeName,
                          style: TextStyle(
                            fontSize: 9,
                            color: _getCostCenterTypeColor(
                                _selectedCostCenter!.costCenterType!),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],

                  Icon(
                    Icons.unfold_more_rounded, // ✅ أيقونة سهم عصرية
                    size: 18,
                    color: textColor.withValues(alpha: 0.4),
                  ),
                ],
              ),
            ),
          ),

          // ✅ التفاصيل (مخفية افتراضياً لتوفير المساحة في التقارير)
          if (widget.showDetails && _selectedCostCenter != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  _selectedCostCenter!.isActive
                      ? Icons.check_circle
                      : Icons.cancel,
                  size: 10,
                  color:
                      _selectedCostCenter!.isActive ? Colors.green : Colors.red,
                ),
                const SizedBox(width: 4),
                Text(
                  _selectedCostCenter!.isActive ? 'نشط' : 'filter_inactive'.tr(),
                  style: TextStyle(
                    fontSize: 10,
                    color: _selectedCostCenter!.isActive
                        ? Colors.green
                        : Colors.red,
                  ),
                ),
                if (_selectedCostCenter!.branchName != null) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.business,
                      size: 10, color: textColor.withValues(alpha: 0.5)),
                  const SizedBox(width: 2),
                  Expanded(
                    child: Text(
                      _selectedCostCenter!.branchName!,
                      style: TextStyle(
                          fontSize: 10, color: textColor.withValues(alpha: 0.5)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                if (_selectedCostCenter!.code.isNotEmpty) ...[
                  const Spacer(),
                  Text(
                    '${'code'.tr()}: ${_selectedCostCenter!.code}',
                    style: TextStyle(
                        fontSize: 10, color: textColor.withValues(alpha: 0.4)),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _getBudgetText(CostCenterModel center) {
    if (center.budget <= 0) return 'filter_no_budget'.tr();
    final utilization = center.budgetUtilization;
    return 'cost_center_budget_usage'.tr(args: [utilization.toStringAsFixed(0), center.spentAmount.toStringAsFixed(0), center.budget.toStringAsFixed(0)]);
  }

  Color _getCostCenterTypeColor(String type) {
    switch (type) {
      case 'operational':
        return Colors.blue;
      case 'project':
        return Colors.green;
      case 'department':
        return Colors.orange;
      case 'service':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }
}

// ============================================================
// 📊 نافذة اختيار مركز التكلفة (محدثة ومدمجة)
// ============================================================

class _CostCenterPickerDialog extends StatefulWidget {
  final List<CostCenterModel> costCenters;
  final CostCenterModel? selectedCostCenter;
  final bool showAllOption;
  final String? allOptionText;
  final bool showHierarchy;

  const _CostCenterPickerDialog({
    required this.costCenters,
    this.selectedCostCenter,
    this.showAllOption = false,
    this.allOptionText,
    this.showHierarchy = true,
  });

  @override
  State<_CostCenterPickerDialog> createState() =>
      _CostCenterPickerDialogState();
}

class _CostCenterPickerDialogState extends State<_CostCenterPickerDialog> {
  late CostCenterModel? _selectedCostCenter;
  String _searchQuery = '';
  List<CostCenterModel> _filteredCostCenters = [];
  List<Map<String, dynamic>> _treeData = [];

  @override
  void initState() {
    super.initState();
    _selectedCostCenter = widget.selectedCostCenter;
    _filteredCostCenters = widget.costCenters;
    _buildTree();
  }

  void _buildTree() {
    if (!widget.showHierarchy) return;

    final Map<String, Map<String, dynamic>> nodeMap = {};
    final List<Map<String, dynamic>> roots = [];

    for (var center in widget.costCenters) {
      if (center.id != null) {
        nodeMap[center.id!] = {
          'center': center,
          'children': <Map<String, dynamic>>[],
          'level': 0,
        };
      }
    }

    for (var center in widget.costCenters) {
      if (center.parentCostCenterId != null &&
          nodeMap.containsKey(center.parentCostCenterId)) {
        final parent = nodeMap[center.parentCostCenterId!];
        final child = nodeMap[center.id!];
        if (parent != null && child != null) {
          parent['children'].add(child);
          child['level'] = (parent['level'] as int) + 1;
        }
      } else {
        if (center.parentCostCenterId == null ||
            !nodeMap.containsKey(center.parentCostCenterId)) {
          final node = nodeMap[center.id!];
          if (node != null) roots.add(node);
        }
      }
    }

    _treeData = roots;
  }

  void _filterCostCenters(String query) {
    if (!mounted) return;
    setState(() {
      _searchQuery = query;
      if (query.isEmpty) {
        _filteredCostCenters = widget.costCenters;
      } else {
        _filteredCostCenters = widget.costCenters.where((c) {
          final name = c.displayName.toLowerCase();
          final code = c.code.toLowerCase();
          final search = query.toLowerCase();
          return name.contains(search) || code.contains(search);
        }).toList();
      }
    });
  }

  Widget _buildTreeItem(Map<String, dynamic> node, int level) {
    final center = node['center'] as CostCenterModel?;
    if (center == null) return const SizedBox.shrink();

    final children = node['children'] as List<Map<String, dynamic>>? ?? [];
    final isSelected = _selectedCostCenter?.id == center.id;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () {
            _selectedCostCenter = center;
            Navigator.pop(context, center);
          },
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: EdgeInsets.only(
              left: 8 + (level * 16.0), // إزاحة شجرية محسّنة
              right: 8,
              top: 6,
              bottom: 6,
            ),
            margin: const EdgeInsets.only(bottom: 2),
            decoration: BoxDecoration(
              color: isSelected
                  ? Theme.of(context).primaryColor.withValues(alpha: 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: isSelected
                  ? Border.all(
                      color: Theme.of(context).primaryColor.withValues(alpha: 0.5),
                      width: 1,
                    )
                  : Border.all(color: Colors.transparent),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (level > 0) ...[
                  Icon(
                    Icons.subdirectory_arrow_left_rounded, // استخدام سهم عصري
                    size: 16,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(width: 4),
                ],
                Radio<CostCenterModel?>(
                  value: center,
                  activeColor: Theme.of(context).primaryColor,
                  visualDensity: VisualDensity.compact,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              center.displayName,
                              style: TextStyle(
                                fontSize: 14, // ✅ خط أنيق
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                          ),
                          if (center.budget > 0) ...[
                            Text(
                              '${center.budgetUtilization.toStringAsFixed(0)}%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: center.isOverBudget
                                    ? Colors.red
                                    : Colors.green,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (center.costCenterType != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 2),
                              decoration: BoxDecoration(
                                color: _getCostCenterTypeColor(
                                        center.costCenterType!)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                center.costCenterTypeName,
                                style: TextStyle(
                                  fontSize: 9,
                                  color: _getCostCenterTypeColor(
                                      center.costCenterType!),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Icon(
                            center.isActive ? Icons.check_circle : Icons.cancel,
                            size: 10,
                            color: center.isActive ? Colors.green : Colors.red,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            center.isActive ? 'نشط' : 'filter_inactive'.tr(),
                            style: TextStyle(
                              fontSize: 11,
                              color:
                                  center.isActive ? Colors.green : Colors.red,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            center.code,
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey[500]),
                          ),
                        ],
                      ),
                      if (center.branchName != null) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(Icons.business,
                                size: 10, color: Colors.grey[500]),
                            const SizedBox(width: 4),
                            Text(
                              center.branchName!,
                              style: TextStyle(
                                  fontSize: 11, color: Colors.grey[600]),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (children.isNotEmpty) ...[
          ...children.map((child) => _buildTreeItem(child, level + 1)),
        ],
      ],
    );
  }

  Color _getCostCenterTypeColor(String type) {
    switch (type) {
      case 'operational':
        return Colors.blue;
      case 'project':
        return Colors.green;
      case 'department':
        return Colors.orange;
      case 'service':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12)), // ✅ حواف أنعم
      elevation: 4,
      child: Container(
        padding: const EdgeInsets.all(16),
        width: 400,
        constraints: const BoxConstraints(
            maxHeight: 480), // ✅ ارتفاع مخصص للشاشات الصغيرة
        child: RadioGroup<CostCenterModel?>(
          groupValue: _selectedCostCenter,
          onChanged: (value) {
            _selectedCostCenter = value;
            Navigator.pop(context, value);
          },
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // العنوان
            Row(
              children: [
                Icon(
                  Icons.account_tree_outlined,
                  color: Theme.of(context).primaryColor,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  'filter_choose_cost_center_title'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => Navigator.pop(context),
                  borderRadius: BorderRadius.circular(20),
                  child: const Padding(
                    padding: EdgeInsets.all(4.0),
                    child: Icon(Icons.close, size: 20),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // حقل البحث
            SizedBox(
              height: 40, // ✅ حقل بحث صغير ومدمج
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'filter_search_cost_center'.tr(),
                  hintStyle: const TextStyle(fontSize: 13),
                  prefixIcon: const Icon(Icons.search, size: 18),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                        color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                        color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  filled: true,
                  fillColor: isDark ? Colors.grey[800] : Colors.grey[50],
                ),
                style: const TextStyle(fontSize: 14),
                onChanged: _filterCostCenters,
              ),
            ),
            const SizedBox(height: 12),

            // خيار "جميع المراكز"
            if (widget.showAllOption) ...[
              InkWell(
                onTap: () {
                  _selectedCostCenter = null;
                  Navigator.pop(context, null);
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _selectedCostCenter == null
                        ? Theme.of(context).primaryColor.withValues(alpha: 0.1)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Radio<CostCenterModel?>(
                        value: null,
                        activeColor: Theme.of(context).primaryColor,
                      ),
                      Text(
                        (widget.allOptionText ?? 'filter_all_cost_centers'.tr()),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: _selectedCostCenter == null
                              ? FontWeight.w600
                              : FontWeight.normal,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 16),
            ],

            // قائمة مراكز التكلفة
            Expanded(
              child: _searchQuery.isNotEmpty || !widget.showHierarchy
                  ? _filteredCostCenters.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.account_tree,
                                size: 36,
                                color: Colors.grey[400],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _searchQuery.isEmpty
                                    ? 'filter_no_cost_centers'.tr()
                                    : 'filter_no_results'.tr(),
                                style: TextStyle(
                                    fontSize: 13, color: Colors.grey[600]),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          itemCount: _filteredCostCenters.length,
                          itemBuilder: (context, index) {
                            return _buildTreeItem(
                              {
                                'center': _filteredCostCenters[index],
                                'children': []
                              },
                              0,
                            );
                          },
                        )
                  : ListView(
                      children: _treeData.map((node) {
                        return _buildTreeItem(node, 0);
                      }).toList(),
                    ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

// ============================================================
// ✅ Extension لتسهيل استخدام الـ Widget
// ============================================================

extension CostCenterFilterExtension on BuildContext {
  Future<void> showCostCenterPicker({
    CostCenterModel? selectedCostCenter,
    required Function(CostCenterModel?) onSelected,
    bool showHierarchy = true,
  }) async {
    final filterProvider = read<FilterProvider>();
    final costCenters = filterProvider.availableCostCenters;

    if (costCenters.isEmpty) {
      ScaffoldMessenger.of(this).showSnackBar(
        SnackBar(
          content: Text('filter_no_cost_centers_available'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final selected = await showDialog<CostCenterModel>(
      context: this,
      builder: (context) => _CostCenterPickerDialog(
        costCenters: costCenters,
        selectedCostCenter:
            selectedCostCenter ?? filterProvider.selectedCostCenter,
        showAllOption: true,
        allOptionText: 'filter_all_cost_centers'.tr(),
        showHierarchy: showHierarchy,
      ),
    );

    if (selected != null) {
      await filterProvider.setCostCenter(selected);
      onSelected(selected);
    }
  }
}
