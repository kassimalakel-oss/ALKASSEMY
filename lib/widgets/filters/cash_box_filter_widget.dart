// lib/widgets/filters/cash_box_filter_widget.dart
// ============================================================
// 💰 واجهة اختيار الصندوق (تصميم مدمج واحترافي للتقارير)
// ============================================================

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/filter_provider.dart';
import '../../models/cash_box_model.dart';

import 'package:easy_localization/easy_localization.dart';
class CashBoxFilterWidget extends StatefulWidget {
  final bool showLabel;
  final bool showIcon;
  final bool showBalance;
  final String? labelText;
  final String? hintText;
  final EdgeInsets padding;
  final double? width;
  final double? height;
  final Color? backgroundColor;
  final Color? textColor;
  final bool enabled;
  final Function(CashBoxModel?)? onCashBoxSelected;
  final bool showAllOption;
  final String? allOptionText;
  final bool autoSelectDefault;
  final bool useGlobalSelection;
  final bool showDetails; // ✅ التحكم بظهور تفاصيل الحالة تحت الفلتر

  const CashBoxFilterWidget({
    super.key,
    this.showLabel = true,
    this.showIcon = true,
    this.showBalance = true,
    this.labelText,
    this.hintText,
    this.padding = const EdgeInsets.symmetric(horizontal: 4, vertical: 2), // ✅ تقليل الهوامش الافتراضية
    this.width,
    this.height = 36, // ✅ ارتفاع صغير مناسب للتقارير
    this.backgroundColor,
    this.textColor,
    this.enabled = true,
    this.onCashBoxSelected,
    this.showAllOption = false,
    this.allOptionText,
    this.autoSelectDefault = true,
    this.useGlobalSelection = true,
    this.showDetails = false, // ✅ مخفية افتراضياً لتوفير المساحة
  });

  @override
  State<CashBoxFilterWidget> createState() => _CashBoxFilterWidgetState();
}

class _CashBoxFilterWidgetState extends State<CashBoxFilterWidget> {
  bool _isLoading = false;
  List<CashBoxModel> _cashBoxes = [];
  CashBoxModel? _selectedCashBox;

  @override
  void initState() {
    super.initState();
    _loadCashBoxes();
  }

  @override
  void didUpdateWidget(CashBoxFilterWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      setState(() {});
    }
    if (oldWidget.onCashBoxSelected != widget.onCashBoxSelected) {
      // يمكن إعادة تحميل البيانات هنا إذا لزم الأمر
    }
  }

  Future<void> _loadCashBoxes() async {
    setState(() => _isLoading = true);

    try {
      final filterProvider = context.read<FilterProvider>();

      if (!filterProvider.isInitialized) {
        await filterProvider.initialize();
      }

      _cashBoxes = filterProvider.availableCashBoxes;

      if (widget.useGlobalSelection && filterProvider.selectedCashBox != null) {
        _selectedCashBox = filterProvider.selectedCashBox;
      } else if (widget.autoSelectDefault && _cashBoxes.isNotEmpty) {
        final defaultBox = _cashBoxes.firstWhere(
          (b) => b.isDefault,
          orElse: () => _cashBoxes.first,
        );
        _selectedCashBox = defaultBox;
        if (widget.useGlobalSelection) await filterProvider.setCashBox(defaultBox);
      }

      widget.onCashBoxSelected?.call(_selectedCashBox);
    } catch (e) {
      debugPrint('❌ Error loading cash boxes: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _showCashBoxPicker() async {
    if (!widget.enabled || _isLoading) return;

    final filterProvider = context.read<FilterProvider>();

    final boxesToShow = widget.showAllOption
        ? [...filterProvider.availableCashBoxes]
        : filterProvider.availableCashBoxes;

    if (boxesToShow.isEmpty) {
      _showEmptyDialog();
      return;
    }

    final selected = await showDialog<CashBoxModel>(
      context: context,
      builder: (context) => _CashBoxPickerDialog(
        cashBoxes: boxesToShow,
        selectedCashBox: _selectedCashBox,
        showAllOption: widget.showAllOption,
        allOptionText: (widget.allOptionText ?? ''),
      ),
    );

    if (selected != null) {
      setState(() => _selectedCashBox = selected);
      if (widget.useGlobalSelection) await filterProvider.setCashBox(selected);
      widget.onCashBoxSelected?.call(selected);
    }
  }

  void _showEmptyDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('filter_no_cash_boxes'.tr(), style: const TextStyle(fontSize: 16)),
        content: Text(
            'filter_no_cash_boxes_help'.tr(),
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
            onTap: _showCashBoxPicker,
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
                      Icons.account_balance_wallet_outlined, // ✅ أيقونة مفرغة وأكثر أناقة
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
                                _selectedCashBox?.displayName ?? (widget.hintText ?? ''),
                                style: TextStyle(
                                  fontSize: 13, // ✅ خط أصغر
                                  fontWeight: FontWeight.w500,
                                  color: _selectedCashBox != null
                                      ? textColor
                                      : textColor.withValues(alpha: 0.5),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              // ✅ عرض الرصيد بشكل ناعم تحت الاسم إذا توفرت المساحة
                              if (widget.showBalance && _selectedCashBox != null)
                                Text(
                                  '${_selectedCashBox!.currentBalance.toStringAsFixed(2)} ${_selectedCashBox!.currencyCode}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: textColor.withValues(alpha: 0.5),
                                    height: 1.1, // لتقليل المسافة بين الأسطر
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                  ),

                  // ✅ نوع الصندوق (شريحة صغيرة)
                  if (_selectedCashBox != null && widget.showBalance && (widget.width == null || widget.width! > 150)) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: _selectedCashBox!.boxTypeColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _selectedCashBox!.boxTypeName,
                        style: TextStyle(
                          fontSize: 9,
                          color: _selectedCashBox!.boxTypeColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],

                  Icon(
                    Icons.unfold_more_rounded, // ✅ أيقونة عصرية للتقارير
                    size: 18,
                    color: textColor.withValues(alpha: 0.4),
                  ),
                ],
              ),
            ),
          ),

          // ✅ التفاصيل (الحالة - مخفية افتراضياً)
          if (widget.showDetails && _selectedCashBox != null) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _selectedCashBox!.isActive && !_selectedCashBox!.isClosed
                      ? Icons.check_circle
                      : Icons.cancel,
                  size: 10,
                  color: _selectedCashBox!.isActive && !_selectedCashBox!.isClosed
                      ? Colors.green
                      : Colors.red,
                ),
                const SizedBox(width: 4),
                Text(
                  _selectedCashBox!.isActive && !_selectedCashBox!.isClosed
                      ? 'filter_active'.tr()
                      : _selectedCashBox!.isClosed
                          ? 'tr_local_6d7904'.tr()
                          : 'filter_inactive'.tr(),
                  style: TextStyle(
                    fontSize: 10,
                    color: _selectedCashBox!.isActive && !_selectedCashBox!.isClosed
                        ? Colors.green
                        : Colors.red,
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
// 💰 نافذة اختيار الصندوق (محدثة لتكون عصرية ومدمجة)
// ============================================================

class _CashBoxPickerDialog extends StatefulWidget {
  final List<CashBoxModel> cashBoxes;
  final CashBoxModel? selectedCashBox;
  final bool showAllOption;
  final String? allOptionText;

  const _CashBoxPickerDialog({
    required this.cashBoxes,
    this.selectedCashBox,
    this.showAllOption = false,
    this.allOptionText,
  });

  @override
  State<_CashBoxPickerDialog> createState() => _CashBoxPickerDialogState();
}

class _CashBoxPickerDialogState extends State<_CashBoxPickerDialog> {
  late CashBoxModel? _selectedCashBox;
  String _searchQuery = '';
  List<CashBoxModel> _filteredCashBoxes = [];

  @override
  void initState() {
    super.initState();
    _selectedCashBox = widget.selectedCashBox;
    _filteredCashBoxes = widget.cashBoxes;
  }

  void _filterCashBoxes(String query) {
    setState(() {
      _searchQuery = query;
      if (query.isEmpty) {
        _filteredCashBoxes = widget.cashBoxes;
      } else {
        _filteredCashBoxes = widget.cashBoxes.where((b) {
          final name = b.displayName.toLowerCase();
          final code = b.code.toLowerCase();
          final search = query.toLowerCase();
          return name.contains(search) || code.contains(search);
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
        constraints: const BoxConstraints(maxHeight: 450), // ✅ تحديد الارتفاع الأقصى
        child: RadioGroup<CashBoxModel?>(
          groupValue: _selectedCashBox,
          onChanged: (value) {
            _selectedCashBox = value;
            Navigator.pop(context, value);
          },
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // العنوان
            Row(
              children: [
                Icon(
                  Icons.account_balance_wallet_outlined,
                  color: Theme.of(context).primaryColor,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  'filter_choose_cash_box'.tr(),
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
              height: 40, // ✅ حقل بحث مدمج
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'filter_search_cash_box'.tr(),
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
                onChanged: _filterCashBoxes,
              ),
            ),
            const SizedBox(height: 12),

            // خيار "جميع الصناديق"
            if (widget.showAllOption) ...[
              InkWell(
                onTap: () {
                  _selectedCashBox = null;
                  Navigator.pop(context, null);
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _selectedCashBox == null
                        ? Theme.of(context).primaryColor.withValues(alpha: 0.1)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Radio<CashBoxModel?>(
                        value: null,
                        activeColor: Theme.of(context).primaryColor,
                      ),
                      Text(
                        (widget.allOptionText ?? ''),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: _selectedCashBox == null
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

            // قائمة الصناديق
            Expanded(
              child: _filteredCashBoxes.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.account_balance_wallet,
                            size: 36,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _searchQuery.isEmpty
                                ? 'filter_no_cash_boxes'.tr()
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
                      itemCount: _filteredCashBoxes.length,
                      itemBuilder: (context, index) {
                        final box = _filteredCashBoxes[index];
                        final isSelected = _selectedCashBox?.id == box.id;
                        final isActive = box.isActive && !box.isClosed;

                        return InkWell(
                          onTap: () {
                            _selectedCashBox = box;
                            Navigator.pop(context, box);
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
                                Radio<CashBoxModel?>(
                                  value: box,
                                  activeColor: Theme.of(context).primaryColor,
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(4),
                                            decoration: BoxDecoration(
                                              color: box.boxTypeColor.withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Icon(
                                              box.boxTypeIcon,
                                              size: 14,
                                              color: box.boxTypeColor,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              box.displayName,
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
                                          if (box.isDefault) ...[
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.blue.withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                'defaultTheme'.tr(),
                                                style: const TextStyle(
                                                  fontSize: 9,
                                                  color: Colors.blue,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 6),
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
                                            '${box.currentBalance.toStringAsFixed(2)} ${box.currencyCode}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: isDark ? Colors.white : Colors.black87,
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

extension CashBoxFilterExtension on BuildContext {
  Future<void> showCashBoxPicker({
    CashBoxModel? selectedCashBox,
    required Function(CashBoxModel?) onSelected,
  }) async {
    final filterProvider = read<FilterProvider>();
    final cashBoxes = filterProvider.availableCashBoxes;

    if (cashBoxes.isEmpty) {
      ScaffoldMessenger.of(this).showSnackBar(
        SnackBar(
          content: Text('filter_no_cash_boxes_available'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final selected = await showDialog<CashBoxModel>(
      context: this,
      builder: (context) => _CashBoxPickerDialog(
        cashBoxes: cashBoxes,
        selectedCashBox: selectedCashBox ?? filterProvider.selectedCashBox,
        showAllOption: true,
        allOptionText: 'filter_all_cash_boxes'.tr(),
      ),
    );

    if (selected != null) {
      await filterProvider.setCashBox(selected);
      onSelected(selected);
    }
  }
}
