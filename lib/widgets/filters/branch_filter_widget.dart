// lib/widgets/filters/branch_filter_widget.dart
// ============================================================
// 🏢 واجهة اختيار الفرع (تصميم مدمج واحترافي للتقارير)
// ============================================================

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/filter_provider.dart';
import '../../models/branch_model.dart';

import 'package:easy_localization/easy_localization.dart';
class BranchFilterWidget extends StatefulWidget {
  final bool showLabel;
  final bool showIcon;
  final bool showLocation;
  final String? labelText;
  final String? hintText;
  final EdgeInsets padding;
  final double? width;
  final double? height;
  final Color? backgroundColor;
  final Color? textColor;
  final bool enabled;
  final Function(BranchModel?)? onBranchSelected;
  final bool showAllOption;
  final String? allOptionText;
  final bool autoSelectUserBranch;
  final bool useGlobalSelection;
  final bool showDetails; // ✅ التحكم بظهور التفاصيل السفلية للفرع

  const BranchFilterWidget({
    super.key,
    this.showLabel = true,
    this.showIcon = true,
    this.showLocation = true,
    this.labelText,
    this.hintText,
    this.padding = const EdgeInsets.symmetric(horizontal: 4, vertical: 2), // ✅ تقليل الهوامش الافتراضية
    this.width,
    this.height = 36, // ✅ ارتفاع صغير مناسب للتقارير
    this.backgroundColor,
    this.textColor,
    this.enabled = true,
    this.onBranchSelected,
    this.showAllOption = false,
    this.allOptionText,
    this.autoSelectUserBranch = true,
    this.useGlobalSelection = true,
    this.showDetails = false, // ✅ مخفية افتراضياً لتوفير المساحة
  });

  @override
  State<BranchFilterWidget> createState() => _BranchFilterWidgetState();
}

class _BranchFilterWidgetState extends State<BranchFilterWidget> {
  bool _isLoading = false;
  List<BranchModel> _branches = [];
  BranchModel? _selectedBranch;

  @override
  void initState() {
    super.initState();
    _loadBranches();
  }

  @override
  void didUpdateWidget(BranchFilterWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      setState(() {});
    }
    if (oldWidget.autoSelectUserBranch != widget.autoSelectUserBranch ||
        oldWidget.showAllOption != widget.showAllOption) {
      _loadBranches();
    }
  }

  Future<void> _loadBranches() async {
    setState(() => _isLoading = true);

    try {
      final filterProvider = context.read<FilterProvider>();

      if (!filterProvider.isInitialized) {
        await filterProvider.initialize();
      }

      _branches = filterProvider.availableBranches;

      if (widget.useGlobalSelection && filterProvider.selectedBranch != null) {
        _selectedBranch = filterProvider.selectedBranch;
      } else if (widget.autoSelectUserBranch && _branches.isNotEmpty) {
        final userBranch = filterProvider.userCurrentBranch;
        if (userBranch != null && _branches.any((b) => b.id == userBranch.id)) {
          _selectedBranch = userBranch;
        } else {
          _selectedBranch = _branches.firstWhere(
            (b) => b.isHeadquarters,
            orElse: () => _branches.first,
          );
        }
        if (widget.useGlobalSelection) await filterProvider.setBranch(_selectedBranch!);
      }

      widget.onBranchSelected?.call(_selectedBranch);
    } catch (e) {
      debugPrint('❌ Error loading branches: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _showBranchPicker() async {
    if (!widget.enabled || _isLoading) return;

    final filterProvider = context.read<FilterProvider>();

    final branchesToShow = widget.showAllOption
        ? [...filterProvider.availableBranches]
        : filterProvider.availableBranches;

    if (branchesToShow.isEmpty) {
      _showEmptyDialog();
      return;
    }

    final selected = await showDialog<BranchModel>(
      context: context,
      builder: (context) => _BranchPickerDialog(
        branches: branchesToShow,
        selectedBranch: _selectedBranch,
        showAllOption: widget.showAllOption,
        allOptionText: (widget.allOptionText ?? ''),
      ),
    );

    if (selected != null) {
      setState(() => _selectedBranch = selected);
      if (widget.useGlobalSelection) await filterProvider.setBranch(selected);
      widget.onBranchSelected?.call(selected);
    }
  }

  void _showEmptyDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('filter_no_branches'.tr(), style: const TextStyle(fontSize: 16)),
        content: Text('filter_no_branches_help'.tr(),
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
    
    final backgroundColor = widget.backgroundColor ??
        (isDark ? Colors.grey[850] : Colors.white);
        
    final textColor = widget.textColor ?? 
        (isDark ? Colors.white : Colors.black87);
        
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
              (widget.labelText ?? ''),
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
            onTap: _showBranchPicker,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: widget.width ?? double.infinity,
              height: widget.height,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: widget.enabled ? backgroundColor : (isDark ? Colors.grey[800] : Colors.grey[100]),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: widget.enabled ? borderColor : borderColor.withValues(alpha: 0.5),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  if (widget.showIcon) ...[
                    Icon(
                      Icons.business_outlined, // ✅ أيقونة مفرغة للمظهر العصري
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
                                _selectedBranch?.displayName ?? (widget.hintText ?? ''),
                                style: TextStyle(
                                  fontSize: 13, // ✅ خط أصغر للتقارير
                                  fontWeight: FontWeight.w500,
                                  color: _selectedBranch != null
                                      ? textColor
                                      : textColor.withValues(alpha: 0.5),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (widget.showLocation && _selectedBranch != null && (_selectedBranch!.city != null || _selectedBranch!.address != null))
                                Text(
                                  _selectedBranch!.city ?? _selectedBranch!.address ?? '',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: textColor.withValues(alpha: 0.5),
                                    height: 1.1,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                  ),

                  // ✅ الشارات (Tags) إذا اتسعت المساحة
                  if (_selectedBranch != null && (widget.width == null || widget.width! > 180)) ...[
                    if (_selectedBranch!.isHeadquarters) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'filter_main'.tr(),
                          style: TextStyle(
                            fontSize: 9,
                            color: isDark ? Colors.amber[400] : Colors.amber[700],
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (_selectedBranch!.branchType != null && !_selectedBranch!.isHeadquarters) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _getBranchTypeColor(_selectedBranch!.branchType!).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          _getBranchTypeName(_selectedBranch!.branchType!),
                          style: TextStyle(
                            fontSize: 9,
                            color: _getBranchTypeColor(_selectedBranch!.branchType!),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],

                  Icon(
                    Icons.unfold_more_rounded, // ✅ أيقونة السهم العصرية
                    size: 18,
                    color: textColor.withValues(alpha: 0.4),
                  ),
                ],
              ),
            ),
          ),
          
          // ✅ التفاصيل (مخفية افتراضياً لتوفير المساحة في التقارير)
          if (widget.showDetails && _selectedBranch != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  _selectedBranch!.isActive ? Icons.check_circle : Icons.cancel,
                  size: 10,
                  color: _selectedBranch!.isActive ? Colors.green : Colors.red,
                ),
                const SizedBox(width: 4),
                Text(
                  _selectedBranch!.isActive ? 'filter_active'.tr() : 'filter_inactive'.tr(),
                  style: TextStyle(
                    fontSize: 10,
                    color: _selectedBranch!.isActive ? Colors.green : Colors.red,
                  ),
                ),
                if (_selectedBranch!.address != null) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.location_on, size: 10, color: textColor.withValues(alpha: 0.5)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      _selectedBranch!.address!,
                      style: TextStyle(fontSize: 10, color: textColor.withValues(alpha: 0.5)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                if (_selectedBranch!.code.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${'code'.tr()}: ${_selectedBranch!.code}',
                    style: TextStyle(fontSize: 10, color: textColor.withValues(alpha: 0.4)),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _getBranchTypeName(String type) {
    switch (type) {
      case 'store':
        return 'filter_store'.tr();
      case 'warehouse':
        return 'filter_warehouse'.tr();
      case 'office':
        return 'filter_office'.tr();
      default:
        return type;
    }
  }

  Color _getBranchTypeColor(String type) {
    switch (type) {
      case 'store':
        return Colors.blue;
      case 'warehouse':
        return Colors.orange;
      case 'office':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }
}

// ============================================================
// 🏢 نافذة اختيار الفرع (محدثة ومدمجة)
// ============================================================

class _BranchPickerDialog extends StatefulWidget {
  final List<BranchModel> branches;
  final BranchModel? selectedBranch;
  final bool showAllOption;
  final String? allOptionText;

  const _BranchPickerDialog({
    required this.branches,
    this.selectedBranch,
    this.showAllOption = false,
    this.allOptionText,
  });

  @override
  State<_BranchPickerDialog> createState() => _BranchPickerDialogState();
}

class _BranchPickerDialogState extends State<_BranchPickerDialog> {
  late BranchModel? _selectedBranch;
  String _searchQuery = '';
  List<BranchModel> _filteredBranches = [];

  @override
  void initState() {
    super.initState();
    _selectedBranch = widget.selectedBranch;
    _filteredBranches = widget.branches;
  }

  void _filterBranches(String query) {
    setState(() {
      _searchQuery = query;
      if (query.isEmpty) {
        _filteredBranches = widget.branches;
      } else {
        _filteredBranches = widget.branches.where((b) {
          final name = b.displayName.toLowerCase();
          final code = b.code.toLowerCase();
          final city = (b.city ?? '').toLowerCase();
          final search = query.toLowerCase();
          return name.contains(search) ||
              code.contains(search) ||
              city.contains(search);
        }).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), // ✅ حواف أنعم
      elevation: 4,
      child: Container(
        padding: const EdgeInsets.all(16),
        width: 380,
        constraints: const BoxConstraints(maxHeight: 450), // ✅ تقييد الارتفاع ليتناسب مع الشاشات الصغيرة
        child: RadioGroup<BranchModel?>(
          groupValue: _selectedBranch,
          onChanged: (value) {
            _selectedBranch = value;
            Navigator.pop(context, value);
          },
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // العنوان
            Row(
              children: [
                Icon(
                  Icons.business_outlined,
                  color: Theme.of(context).primaryColor,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  'filter_choose_branch'.tr(),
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
                  hintText: 'filter_search_branch'.tr(),
                  hintStyle: const TextStyle(fontSize: 13),
                  prefixIcon: const Icon(Icons.search, size: 18),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: isDark ? Colors.grey[700]! : Colors.grey[300]!),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  filled: true,
                  fillColor: isDark ? Colors.grey[800] : Colors.grey[50],
                ),
                style: const TextStyle(fontSize: 14),
                onChanged: _filterBranches,
              ),
            ),
            const SizedBox(height: 12),

            // خيار "جميع الفروع"
            if (widget.showAllOption) ...[
              InkWell(
                onTap: () {
                  _selectedBranch = null;
                  Navigator.pop(context, null);
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _selectedBranch == null
                        ? Theme.of(context).primaryColor.withValues(alpha: 0.1)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Radio<BranchModel?>(
                        value: null,
                        activeColor: Theme.of(context).primaryColor,
                      ),
                      Text(
                        (widget.allOptionText ?? ''),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: _selectedBranch == null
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

            // قائمة الفروع
            Expanded(
              child: _filteredBranches.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.business,
                            size: 36,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _searchQuery.isEmpty
                                ? 'filter_no_branches'.tr()
                                : 'filter_no_results'.tr(),
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: _filteredBranches.length,
                      itemBuilder: (context, index) {
                        final branch = _filteredBranches[index];
                        final isSelected = _selectedBranch?.id == branch.id;
                        final isActive = branch.isActive;

                        return InkWell(
                          onTap: () {
                            _selectedBranch = branch;
                            Navigator.pop(context, branch);
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            margin: const EdgeInsets.only(bottom: 4),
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
                              children: [
                                Radio<BranchModel?>(
                                  value: branch,
                                  activeColor: Theme.of(context).primaryColor,
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          if (branch.isHeadquarters) ...[
                                            const Icon(Icons.star_rounded, size: 16, color: Colors.amber),
                                            const SizedBox(width: 4),
                                          ],
                                          Expanded(
                                            child: Text(
                                              branch.displayName,
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: isSelected
                                                    ? FontWeight.w600
                                                    : FontWeight.normal,
                                                color: isDark ? Colors.white : Colors.black87,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (branch.isHeadquarters) ...[
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.amber.withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                'filter_main'.tr(),
                                                style: TextStyle(
                                                  fontSize: 9,
                                                  color: isDark ? Colors.amber[400] : Colors.amber[700],
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ] else if (branch.branchType != null) ...[
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: _getBranchTypeColor(branch.branchType!).withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                _getBranchTypeName(branch.branchType!),
                                                style: TextStyle(
                                                  fontSize: 9,
                                                  color: _getBranchTypeColor(branch.branchType!),
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Icon(
                                            isActive ? Icons.check_circle : Icons.cancel,
                                            size: 10,
                                            color: isActive ? Colors.green : Colors.red,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            isActive ? 'نشط' : 'filter_inactive'.tr(),
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isActive ? Colors.green : Colors.red,
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            '${'code'.tr()}: ${branch.code}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.grey[500],
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (branch.city != null || branch.address != null || branch.managerName != null) ...[
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            if (branch.city != null || branch.address != null) ...[
                                              Icon(Icons.location_on, size: 10, color: Colors.grey[500]),
                                              const SizedBox(width: 2),
                                              Expanded(
                                                child: Text(
                                                  branch.city ?? branch.address ?? '',
                                                  style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                            if (branch.managerName != null) ...[
                                              const SizedBox(width: 8),
                                              Icon(Icons.person, size: 10, color: Colors.grey[500]),
                                              const SizedBox(width: 2),
                                              Text(
                                                branch.managerName!,
                                                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  String _getBranchTypeName(String type) {
    switch (type) {
      case 'store':
        return 'filter_store'.tr();
      case 'warehouse':
        return 'filter_warehouse'.tr();
      case 'office':
        return 'filter_office'.tr();
      default:
        return type;
    }
  }

  Color _getBranchTypeColor(String type) {
    switch (type) {
      case 'store':
        return Colors.blue;
      case 'warehouse':
        return Colors.orange;
      case 'office':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }
}

// ============================================================
// ✅ Extension لتسهيل استخدام الـ Widget
// ============================================================

extension BranchFilterExtension on BuildContext {
  Future<void> showBranchPicker({
    BranchModel? selectedBranch,
    required Function(BranchModel?) onSelected,
  }) async {
    final filterProvider = read<FilterProvider>();
    final branches = filterProvider.availableBranches;

    if (branches.isEmpty) {
      ScaffoldMessenger.of(this).showSnackBar(
        SnackBar(
          content: Text('filter_no_branches_available'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final selected = await showDialog<BranchModel>(
      context: this,
      builder: (context) => _BranchPickerDialog(
        branches: branches,
        selectedBranch: selectedBranch ?? filterProvider.selectedBranch,
        showAllOption: true,
        allOptionText: 'filter_all_branches'.tr(),
      ),
    );

    if (selected != null) {
      await filterProvider.setBranch(selected);
      onSelected(selected);
    }
  }
}
