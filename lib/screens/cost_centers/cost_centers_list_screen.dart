// lib/screens/cost_centers/cost_centers_list_screen.dart
// ============================================================
// 📊 شاشة عرض قائمة مراكز التكلفة
// ============================================================

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../models/cost_center_model.dart';
import '../../services/cost_center_service.dart';
import '../../services/auth_service.dart';
import '../../providers/filter_provider.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/filters/branch_filter_widget.dart';
import '../../widgets/filters/period_filter_widget.dart';
import 'cost_center_form_screen.dart';
import 'cost_center_details_screen.dart';

class CostCentersListScreen extends StatefulWidget {
  const CostCentersListScreen({super.key});

  @override
  State<CostCentersListScreen> createState() => _CostCentersListScreenState();
}

class _CostCentersListScreenState extends State<CostCentersListScreen> {
  final CostCenterService _costCenterService = CostCenterService();
  List<CostCenterModel> _costCenters = [];
  bool _isLoading = true;
  String? _error;
  String? _companyId;
  String? _searchQuery;
  String? _selectedBranchId;
  String? _selectedPeriodId;
  bool _showTreeView = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadCostCenters();
    });
  }

  Future<void> _loadCostCenters() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final filterProvider = context.read<FilterProvider>();
      _companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;

      if (_companyId == null) {
        setState(() {
          _error = 'tr_local_0bc9b9'.tr();
          _isLoading = false;
        });
        return;
      }

      var centers = await _costCenterService.getCostCenters(
        _companyId!,
        branchId: null,
        includeInactive: true,
      );

      final branchId = _selectedBranchId ?? filterProvider.selectedBranch?.id;
      if (branchId != null && branchId.isNotEmpty) {
        centers = centers.where((c) {
          return c.branchId == branchId || c.branchId == null;
        }).toList();
      }

      if (_selectedPeriodId != null && _selectedPeriodId!.isNotEmpty) {
        centers = centers.where((c) {
          return c.periodId == _selectedPeriodId || c.periodId == null;
        }).toList();
      }

      if (_searchQuery != null && _searchQuery!.isNotEmpty) {
        final query = _searchQuery!.toLowerCase();
        centers = centers.where((c) {
          return c.code.toLowerCase().contains(query) ||
              c.name.toLowerCase().contains(query) ||
              (c.nameAr?.toLowerCase().contains(query) ?? false) ||
              (c.description?.toLowerCase().contains(query) ?? false);
        }).toList();
      }

      if (mounted) {
        setState(() {
          _costCenters = centers;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _deleteCostCenter(CostCenterModel center) async {
    final id = center.id;
    if (id == null || id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('lbl_معرف_المركز_غير_متوفر'.tr())),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('حذف مركز التكلفة'.tr()),
        content: Text('هل أنت متأكد من حذف هذا المركز؟'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('إلغاء'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text('حذف'.tr()),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _costCenterService.deleteCostCenter(id);
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('lbl_تم_حذف_مركز_التكلفة_بنجاح'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        _loadCostCenters();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('مراكز التكلفة'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(
              _showTreeView ? Icons.list : Icons.account_tree,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            onPressed: () {
              setState(() => _showTreeView = !_showTreeView);
            },
            tooltip: _showTreeView ? 'عرض قائمة'.tr() : 'عرض شجري'.tr(),
          ),
          IconButton(
            icon: Icon(Icons.add, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: () => _navigateToForm(),
            tooltip: 'إضافة مركز تكلفة'.tr(),
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _loadCostCenters,
            tooltip: 'تحديث'.tr(),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: _buildFiltersRow(isDark),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildErrorWidget(pc)
              : _costCenters.isEmpty
                  ? _buildEmptyWidget(pc)
                  : _showTreeView
                      ? _buildTreeView(isDark)
                      : _buildListView(isDark),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _navigateToForm(),
        backgroundColor: pc,
        foregroundColor: Colors.white,
        tooltip: 'إضافة مركز تكلفة'.tr(),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildFiltersRow(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: isDark ? Colors.grey[850] : Colors.grey[50],
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          SizedBox(
            width: 150,
            child: BranchFilterWidget(
              showLabel: false,
              padding: EdgeInsets.zero,
              onBranchSelected: (branch) {
                setState(() => _selectedBranchId = branch?.id);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _loadCostCenters();
                });
              },
            ),
          ),
          SizedBox(
            width: 150,
            child: PeriodFilterWidget(
              showLabel: false,
              padding: EdgeInsets.zero,
              onPeriodSelected: (period) {
                setState(() => _selectedPeriodId = period?.id);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _loadCostCenters();
                });
              },
            ),
          ),
          SizedBox(
            width: 200,
            child: TextField(
              decoration: InputDecoration(
                hintText: 'بحث...'.tr(),
                prefixIcon: const Icon(Icons.search, size: 20),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                filled: true,
                fillColor: isDark ? Colors.grey[800] : Colors.white,
              ),
              onChanged: (value) {
                _searchQuery = value.trim().isEmpty ? null : value.trim();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _loadCostCenters();
                });
              },
            ),
          ),
          if (_selectedBranchId != null ||
              _selectedPeriodId != null ||
              _searchQuery != null)
            IconButton(
              icon: const Icon(Icons.clear_all, size: 20),
              onPressed: () {
                setState(() {
                  _selectedBranchId = null;
                  _selectedPeriodId = null;
                  _searchQuery = null;
                });
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _loadCostCenters();
                });
              },
              tooltip: 'إزالة الفلاتر'.tr(),
              color: Colors.red,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
        ],
      ),
    );
  }

  Widget _buildListView(bool isDark) {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _costCenters.length,
      itemBuilder: (context, index) {
        final center = _costCenters[index];
        return _buildCostCenterCard(center, isDark);
      },
    );
  }

  Widget _buildTreeView(bool isDark) {
    final tree = CostCenterList(_costCenters).buildTree();

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: tree.length,
      itemBuilder: (context, index) {
        return _buildTreeItem(tree[index], 0, isDark);
      },
    );
  }

  Widget _buildTreeItem(Map<String, dynamic> node, int level, bool isDark) {
    final center = node['center'] as CostCenterModel;
    final children = node['children'] as List<Map<String, dynamic>>;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildCostCenterCard(center, isDark, indent: level * 16),
        if (children.isNotEmpty) ...[
          ...children.map((child) => _buildTreeItem(child, level + 1, isDark)),
        ],
      ],
    );
  }

  // ✅ بطاقة مركز التكلفة - الآن قابلة للنقر للذهاب للتفاصيل
  Widget _buildCostCenterCard(CostCenterModel center, bool isDark,
      {double indent = 0}) {
    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: 8),
      child: Card(
        color: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: InkWell(
          // ✅ النقر على البطاقة يفتح التفاصيل
          onTap: () => _navigateToDetails(center),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // المؤشر الملون
                Container(
                  width: 4,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 12),
                // المحتوى
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // العنوان والحالة
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${center.code} - ${center.displayName}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (!center.isActive)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'filter_inactive'.tr(),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          if (center.hasParent)
                            Container(
                              margin: const EdgeInsets.only(left: 4),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'filter_sub'.tr(),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // التاقز
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (center.costCenterType != null)
                            _buildTag(
                              center.costCenterTypeName,
                              center.costCenterTypeColor,
                            ),
                          if (center.branchName != null)
                            _buildTag(center.branchName!, Colors.blue),
                          if (center.periodName != null)
                            _buildTag(center.periodName!, Colors.orange),
                          if (center.budget > 0)
                            _buildTag(
                              '${center.budgetUtilization.toStringAsFixed(0)}%',
                              center.budgetUtilizationColor,
                            ),
                        ],
                      ),
                      // الوصف
                      if (center.description != null &&
                          center.description!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          center.description!,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      // الميزانية
                      if (center.budget > 0) ...[
                        const SizedBox(height: 6),
                        _buildBudgetProgress(center),
                      ],
                    ],
                  ),
                ),
                // أزرار الإجراءات
                Column(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit, size: 20),
                      onPressed: () => _navigateToForm(center),
                      tooltip: 'تعديل'.tr(),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                    ),
                    IconButton(
                      icon:
                          const Icon(Icons.delete, size: 20, color: Colors.red),
                      onPressed: () => _deleteCostCenter(center),
                      tooltip: 'حذف'.tr(),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildBudgetProgress(CostCenterModel center) {
    final utilization = center.budgetUtilization;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: utilization / 100,
                  backgroundColor: Colors.grey[200],
                  color: center.budgetUtilizationColor,
                  minHeight: 4,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${utilization.toStringAsFixed(0)}%',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: center.budgetUtilizationColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Text(
              '${'lbl_الميزانية'.tr()}: ${center.budget.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
            const SizedBox(width: 8),
            Text(
              '${'lbl_المصروف'.tr()}: ${center.spentAmount.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
            const SizedBox(width: 8),
            Text(
              '${'lbl_المتبقي'.tr()}: ${center.remainingBudget.toStringAsFixed(2)}',
              style: TextStyle(
                fontSize: 10,
                color: center.remainingBudget > 0 ? Colors.green : Colors.red,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmptyWidget(Color pc) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.account_tree,
            size: 80,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 16),
          Text(
            'لا توجد مراكز تكلفة'.tr(),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'أضف مركز تكلفة جديد من خلال زر الإضافة'.tr(),
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _navigateToForm(),
            icon: const Icon(Icons.add),
            label: Text('إضافة مركز تكلفة'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: pc,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorWidget(Color pc) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              _error!,
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadCostCenters,
              icon: const Icon(Icons.refresh),
              label: Text('إعادة المحاولة'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: pc,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _navigateToForm([CostCenterModel? center]) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CostCenterFormScreen(
          costCenter: center,
          onSaved: () => _loadCostCenters(),
        ),
      ),
    );
  }

  void _navigateToDetails(CostCenterModel center) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CostCenterDetailsScreen(costCenter: center),
      ),
    );
  }
}
