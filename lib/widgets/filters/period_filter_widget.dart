// lib/widgets/filters/period_filter_widget.dart
// ============================================================
// 📅 واجهة اختيار الفترة المالية (تصميم مدمج للتقارير)
// ============================================================

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/filter_provider.dart';
import '../../models/fiscal_period_model.dart';

import 'package:easy_localization/easy_localization.dart';
class PeriodFilterWidget extends StatefulWidget {
  final bool showLabel;
  final bool showIcon;
  final String? labelText;
  final String? hintText;
  final EdgeInsets padding;
  final double? width;
  final double? height;
  final Color? backgroundColor;
  final Color? textColor;
  final bool enabled;
  final Function(FiscalPeriodModel?)? onPeriodSelected;
  final bool showAllOption;
  final String? allOptionText;
  final bool autoSelectCurrent;
  final bool useGlobalSelection;
  final bool showDetails; // ✅ إضافة خيار لعرض أو إخفاء التفاصيل الإضافية

  const PeriodFilterWidget({
    super.key,
    this.showLabel = true,
    this.showIcon = true,
    this.labelText,
    this.hintText,
    this.padding = const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    this.width,
    this.height = 36, // ✅ تقليل الارتفاع الافتراضي ليكون مناسباً للتقارير
    this.backgroundColor,
    this.textColor,
    this.enabled = true,
    this.onPeriodSelected,
    this.showAllOption = false,
    this.allOptionText,
    this.autoSelectCurrent = true,
    this.useGlobalSelection = true,
    this.showDetails = false, // ✅ إخفاء التفاصيل الإضافية افتراضياً لتوفير المساحة
  });

  @override
  State<PeriodFilterWidget> createState() => _PeriodFilterWidgetState();
}

class _PeriodFilterWidgetState extends State<PeriodFilterWidget> {
  bool _isLoading = false;
  List<FiscalPeriodModel> _periods = [];
  FiscalPeriodModel? _selectedPeriod;

  @override
  void initState() {
    super.initState();
    _loadPeriods();
  }

  @override
  void didUpdateWidget(PeriodFilterWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      setState(() {});
    }
  }

  Future<void> _loadPeriods() async {
    setState(() => _isLoading = true);

    try {
      final filterProvider = context.read<FilterProvider>();

      if (!filterProvider.isInitialized) {
        await filterProvider.initialize();
      }

      _periods = filterProvider.availablePeriods;

      if (widget.useGlobalSelection && filterProvider.selectedPeriod != null) {
        _selectedPeriod = filterProvider.selectedPeriod;
      } else if (widget.autoSelectCurrent && _periods.isNotEmpty) {
        final currentPeriod = _periods.firstWhere(
          (p) => p.isOpen,
          orElse: () => _periods.first,
        );
        _selectedPeriod = currentPeriod;
        if (widget.useGlobalSelection) await filterProvider.setPeriod(currentPeriod);
      }

      widget.onPeriodSelected?.call(_selectedPeriod);
    } catch (e) {
      debugPrint('❌ Error loading periods: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _showPeriodPicker() async {
    if (!widget.enabled || _isLoading) return;

    final filterProvider = context.read<FilterProvider>();

    final periodsToShow = widget.showAllOption
        ? [...filterProvider.availablePeriods]
        : filterProvider.availablePeriods;

    if (periodsToShow.isEmpty) {
      _showEmptyDialog();
      return;
    }

    final selected = await showDialog<FiscalPeriodModel>(
      context: context,
      builder: (context) => _PeriodPickerDialog(
        periods: periodsToShow,
        selectedPeriod: _selectedPeriod,
        showAllOption: widget.showAllOption,
        allOptionText: (widget.allOptionText ?? 'filter_all_periods'.tr()),
      ),
    );

    if (selected != null) {
      setState(() => _selectedPeriod = selected);
      if (widget.useGlobalSelection) await filterProvider.setPeriod(selected);
      widget.onPeriodSelected?.call(selected);
    }
  }

  void _showEmptyDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('filter_no_periods'.tr(), style: const TextStyle(fontSize: 16)),
        content: Text(
            'filter_no_periods_help'.tr(),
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
    final textColor =
        widget.textColor ?? (isDark ? Colors.white : Colors.black87);
    final borderColor = isDark ? Colors.grey[700]! : Colors.grey[300]!;

    return Padding(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ✅ تسمية الفلتر (بخط صغير واحترافي)
          if (widget.showLabel) ...[
            Text(
              (widget.labelText ?? 'filter_report_period'.tr()),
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
            onTap: _showPeriodPicker,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: widget.width,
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
                mainAxisSize: widget.width == null ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  if (widget.showIcon) ...[
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 16, // ✅ تصغير الأيقونة
                      color: textColor.withValues(alpha: 0.6),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: _isLoading
                        ? const SizedBox(
                            height: 14,
                            width: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            _selectedPeriod?.periodName ?? (widget.hintText ?? 'filter_choose_period'.tr()),
                            style: TextStyle(
                              fontSize: 13, // ✅ خط أصغر ليتناسب مع التقارير
                              fontWeight: FontWeight.w500,
                              color: _selectedPeriod != null
                                  ? textColor
                                  : textColor.withValues(alpha: 0.5),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.unfold_more_rounded, // ✅ أيقونة عصرية أكثر للتقارير
                    size: 18,
                    color: textColor.withValues(alpha: 0.4),
                  ),
                ],
              ),
            ),
          ),
          
          // ✅ التفاصيل (مخفية افتراضياً لتوفير المساحة في التقارير)
          if (widget.showDetails && _selectedPeriod != null) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _selectedPeriod!.isOpen ? Icons.check_circle : Icons.lock,
                  size: 10,
                  color: _selectedPeriod!.isOpen ? Colors.green : Colors.red,
                ),
                const SizedBox(width: 4),
                Text(
                  _selectedPeriod!.dateRangeText,
                  style: TextStyle(
                    fontSize: 10,
                    color: textColor.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// 📅 نافذة اختيار الفترة (تم تحسين مظهرها لتكون أكثر أناقة)
// ============================================================

class _PeriodPickerDialog extends StatefulWidget {
  final List<FiscalPeriodModel> periods;
  final FiscalPeriodModel? selectedPeriod;
  final bool showAllOption;
  final String? allOptionText;

  const _PeriodPickerDialog({
    required this.periods,
    this.selectedPeriod,
    this.showAllOption = false,
    this.allOptionText,
  });

  @override
  State<_PeriodPickerDialog> createState() => _PeriodPickerDialogState();
}

class _PeriodPickerDialogState extends State<_PeriodPickerDialog> {
  late FiscalPeriodModel? _selectedPeriod;
  String _searchQuery = '';
  List<FiscalPeriodModel> _filteredPeriods = [];

  @override
  void initState() {
    super.initState();
    _selectedPeriod = widget.selectedPeriod;
    _filteredPeriods = widget.periods;
  }

  void _filterPeriods(String query) {
    setState(() {
      _searchQuery = query;
      if (query.isEmpty) {
        _filteredPeriods = widget.periods;
      } else {
        _filteredPeriods = widget.periods.where((p) {
          final name = p.periodName.toLowerCase();
          final fullName = p.fullName.toLowerCase();
          final search = query.toLowerCase();
          return name.contains(search) || fullName.contains(search);
        }).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 4,
      child: Container(
        padding: const EdgeInsets.all(16),
        width: 380,
        constraints: const BoxConstraints(maxHeight: 450),
        child: RadioGroup<FiscalPeriodModel?>(
          groupValue: _selectedPeriod,
          onChanged: (value) {
            _selectedPeriod = value;
            Navigator.pop(context, value);
          },
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // العنوان
            Row(
              children: [
                Icon(
                  Icons.calendar_month_outlined,
                  color: Theme.of(context).primaryColor,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  'tr_local_0bc099'.tr(),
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
              height: 40, // جعل حقل البحث أصغر
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'filter_search_period'.tr(),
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
                onChanged: _filterPeriods,
              ),
            ),
            const SizedBox(height: 12),

            // خيار "جميع الفترات"
            if (widget.showAllOption) ...[
              InkWell(
                onTap: () {
                  _selectedPeriod = null;
                  Navigator.pop(context, null);
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _selectedPeriod == null
                        ? Theme.of(context).primaryColor.withValues(alpha: 0.1)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Radio<FiscalPeriodModel?>(
                        value: null,
                        activeColor: Theme.of(context).primaryColor,
                      ),
                      Text(
                        (widget.allOptionText ?? 'filter_all_periods'.tr()),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: _selectedPeriod == null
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

            // قائمة الفترات
            Expanded(
              child: _filteredPeriods.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.search_off,
                            size: 36,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _searchQuery.isEmpty
                                ? 'filter_no_periods'.tr()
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
                      itemCount: _filteredPeriods.length,
                      itemBuilder: (context, index) {
                        final period = _filteredPeriods[index];
                        final isSelected = _selectedPeriod?.id == period.id;
                        final isOpen = period.isOpen;

                        return InkWell(
                          onTap: () {
                            _selectedPeriod = period;
                            Navigator.pop(context, period);
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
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
                                Radio<FiscalPeriodModel?>(
                                  value: period,
                                  activeColor: Theme.of(context).primaryColor,
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                            period.periodName,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: isSelected
                                              ? FontWeight.w600
                                              : FontWeight.normal,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black87,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        children: [
                                          Icon(
                                            isOpen
                                                ? Icons.check_circle
                                                : Icons.lock,
                                            size: 10,
                                            color: isOpen
                                                ? Colors.green
                                                : Colors.red,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            isOpen ? 'مفتوحة' : 'filter_closed'.tr(),
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isOpen
                                                  ? Colors.green
                                                  : Colors.red,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            period.dateRangeText,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.grey[600],
                                            ),
                                          ),
                                        ],
                                      ),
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
}

// ============================================================
// ✅ Extension لتسهيل استخدام الـ Widget
// ============================================================

extension PeriodFilterExtension on BuildContext {
  Future<void> showPeriodPicker({
    FiscalPeriodModel? selectedPeriod,
    required Function(FiscalPeriodModel?) onSelected,
  }) async {
    final filterProvider = read<FilterProvider>();
    final periods = filterProvider.availablePeriods;

    if (periods.isEmpty) {
      ScaffoldMessenger.of(this).showSnackBar(
        SnackBar(
          content: Text('filter_no_periods_available'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final selected = await showDialog<FiscalPeriodModel>(
      context: this,
      builder: (context) => _PeriodPickerDialog(
        periods: periods,
        selectedPeriod: selectedPeriod ?? filterProvider.selectedPeriod,
        showAllOption: true,
        allOptionText: 'filter_all_periods'.tr(),
      ),
    );

    if (selected != null) {
      await filterProvider.setPeriod(selected);
      onSelected(selected);
    }
  }
}
