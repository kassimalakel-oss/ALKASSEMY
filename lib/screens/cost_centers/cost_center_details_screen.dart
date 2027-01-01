// lib/screens/cost_centers/cost_center_details_screen.dart
// ============================================================
// 📊 شاشة عرض تفاصيل مركز التكلفة
// ============================================================

import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../models/cost_center_model.dart';
import '../../services/cost_center_service.dart';
import '../../utils/theme_helper.dart';
import 'cost_center_form_screen.dart';

class CostCenterDetailsScreen extends StatefulWidget {
  final CostCenterModel costCenter;

  const CostCenterDetailsScreen({
    super.key,
    required this.costCenter,
  });

  @override
  State<CostCenterDetailsScreen> createState() =>
      _CostCenterDetailsScreenState();
}

class _CostCenterDetailsScreenState extends State<CostCenterDetailsScreen>
    with SingleTickerProviderStateMixin {
  final CostCenterService _costCenterService = CostCenterService();

  late TabController _tabController;
  List<CostCenterModel> _children = [];
  List<Map<String, dynamic>> _transactions = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // جلب المراكز الفرعية
      _children = await _costCenterService.getChildCostCenters(
        widget.costCenter.id!,
      );

      // جلب الحركات (سيتم تنفيذها لاحقاً)
      _transactions = await _loadTransactions();

      setState(() => _isLoading = false);
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<List<Map<String, dynamic>>> _loadTransactions() async {
    // Transaction rows remain empty until a schema-backed cost-center movement query is available.
    return [];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final center = widget.costCenter;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(center.displayName),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.edit, color: Theme.of(context).colorScheme.onSurface),
            onPressed: () => _navigateToEdit(),
            tooltip: 'تعديل'.tr(),
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurface),
            onPressed: _loadData,
            tooltip: 'تحديث'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildErrorWidget(pc)
              : Column(
                  children: [
                    _buildHeader(center, isDark),
                    _buildTabBar(isDark),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildOverviewTab(center, isDark),
                          _buildChildrenTab(isDark),
                          _buildTransactionsTab(isDark),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  // ============================================================
  // ✅ رأس الصفحة
  // ============================================================
  Widget _buildHeader(CostCenterModel center, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      color: isDark ? Colors.grey[900] : Colors.grey[50],
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: center.isActive ? Colors.green : Colors.red,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  center.isActive ? Icons.check : Icons.close,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      center.displayName,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${'الكود'.tr()}: ${center.code}',
                      style: TextStyle(
                        fontSize: 14,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: center.costCenterTypeColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  center.costCenterTypeName,
                  style: TextStyle(
                    color: center.costCenterTypeColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // ✅ الميزانية
          _buildBudgetProgress(center, isDark),
        ],
      ),
    );
  }

  Widget _buildBudgetProgress(CostCenterModel center, bool isDark) {
    final utilization = center.budgetUtilization;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: utilization / 100,
                  backgroundColor: isDark ? Colors.grey[800] : Colors.grey[200],
                  color: center.budgetUtilizationColor,
                  minHeight: 8,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${utilization.toStringAsFixed(1)}%',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: center.budgetUtilizationColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildStatItem(
              'الميزانية'.tr(),
              center.budget,
              Colors.blue,
              isDark,
            ),
            _buildStatItem(
              'المصروف'.tr(),
              center.spentAmount,
              Colors.red,
              isDark,
            ),
            _buildStatItem(
              'المتبقي'.tr(),
              center.remainingBudget,
              center.remainingBudget > 0 ? Colors.green : Colors.red,
              isDark,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatItem(String label, double value, Color color, bool isDark) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.grey[400] : Colors.grey[600],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          NumberFormat.currency(symbol: '_pdf_fragment_0130'.tr()).format(value),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // ✅ تبويبات
  // ============================================================
  Widget _buildTabBar(bool isDark) {
    return Container(
      color: isDark ? Colors.grey[900] : Colors.grey[50],
      child: TabBar(
        controller: _tabController,
        labelColor: ThemeHelper.primaryColor,
        unselectedLabelColor: isDark ? Colors.grey[400] : Colors.grey[600],
        indicatorColor: ThemeHelper.primaryColor,
        tabs: [
          Tab(text: 'نظرة عامة'.tr()),
          Tab(text: 'المراكز الفرعية'.tr()),
          Tab(text: 'الحركات'.tr()),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ تبويب النظرة العامة
  // ============================================================
  Widget _buildOverviewTab(CostCenterModel center, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _buildInfoCard(center, isDark),
          const SizedBox(height: 16),
          _buildRelationsCard(center, isDark),
          const SizedBox(height: 16),
          _buildStatisticsCard(center, isDark),
        ],
      ),
    );
  }

  Widget _buildInfoCard(CostCenterModel center, bool isDark) {
    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'معلومات أساسية'.tr(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            _buildInfoRow('الاسم (إنجليزي)'.tr(), center.name, isDark),
            _buildInfoRow('الاسم (عربي)'.tr(), center.nameAr ?? '-', isDark),
            _buildInfoRow('الكود'.tr(), center.code, isDark),
            _buildInfoRow('النوع'.tr(), center.costCenterTypeName, isDark),
            _buildInfoRow(
              'الحالة'.tr(),
              center.isActive ? 'نشط'.tr() : 'غير نشط'.tr(),
              isDark,
              color: center.isActive ? Colors.green : Colors.red,
            ),
            if (center.description != null) ...[
              const SizedBox(height: 8),
              Text(
                'الوصف'.tr(),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                center.description!,
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRelationsCard(CostCenterModel center, bool isDark) {
    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'العلاقات'.tr(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              'المركز الأب'.tr(),
              center.parentCostCenterName ?? 'بدون أب'.tr(),
              isDark,
            ),
            _buildInfoRow(
              'الفرع'.tr(),
              center.branchName ?? 'غير محدد'.tr(),
              isDark,
            ),
            _buildInfoRow(
              'المدير'.tr(),
              center.managerName ?? 'غير محدد'.tr(),
              isDark,
            ),
            _buildInfoRow(
              'الفترة المالية'.tr(),
              center.periodName ?? 'غير محدد'.tr(),
              isDark,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatisticsCard(CostCenterModel center, bool isDark) {
    return Card(
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'إحصائيات'.tr(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    'المراكز الفرعية'.tr(),
                    _children.length.toString(),
                    Icons.account_tree,
                    Colors.purple,
                    isDark,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    'الحركات'.tr(),
                    _transactions.length.toString(),
                    Icons.receipt,
                    Colors.orange,
                    isDark,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    'استخدام الميزانية'.tr(),
                    '${center.budgetUtilization.toStringAsFixed(0)}%',
                    Icons.percent,
                    center.budgetUtilizationColor,
                    isDark,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(
      String label, String value, IconData icon, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, bool isDark,
      {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: color ?? (isDark ? Colors.white : Colors.black87),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ✅ تبويب المراكز الفرعية
  // ============================================================
  Widget _buildChildrenTab(bool isDark) {
    if (_children.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.account_tree,
              size: 64,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              'لا توجد مراكز فرعية'.tr(),
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _children.length,
      itemBuilder: (context, index) {
        final child = _children[index];
        return Card(
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListTile(
            leading: Container(
              width: 4,
              height: 30,
              decoration: BoxDecoration(
                color: child.isActive ? Colors.green : Colors.red,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            title: Text(
              '${child.code} - ${child.displayName}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            subtitle: Row(
              children: [
                if (child.costCenterType != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: child.costCenterTypeColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      child.costCenterTypeName,
                      style: TextStyle(
                        fontSize: 10,
                        color: child.costCenterTypeColor,
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                Text(
                  '${'lbl_الميزانية'.tr()}: ${NumberFormat.currency(symbol: '${'lbl_ريال'.tr()} ').format(child.budget)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${child.budgetUtilization.toStringAsFixed(0)}%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: child.budgetUtilizationColor,
                  ),
                ),
              ],
            ),
            trailing: IconButton(
              icon: const Icon(Icons.arrow_forward_ios, size: 16),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => CostCenterDetailsScreen(
                      costCenter: child,
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // ✅ تبويب الحركات
  // ============================================================
  Widget _buildTransactionsTab(bool isDark) {
    if (_transactions.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt,
              size: 64,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              'لا توجد حركات'.tr(),
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _transactions.length,
      itemBuilder: (context, index) {
        final transaction = _transactions[index];
        return Card(
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor:
                  (transaction['amount'] ?? 0) > 0 ? Colors.green : Colors.red,
              radius: 20,
              child: Icon(
                (transaction['amount'] ?? 0) > 0
                    ? Icons.arrow_upward
                    : Icons.arrow_downward,
                color: Colors.white,
              ),
            ),
            title: Text(
              transaction['description'] ?? 'حركة'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            subtitle: Text(
              DateFormat('dd/MM/yyyy HH:mm')
                  .format(transaction['date'] ?? DateTime.now()),
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
            trailing: Text(
              NumberFormat.currency(symbol: '_pdf_fragment_0130'.tr()).format(
                transaction['amount'] ?? 0,
              ),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: (transaction['amount'] ?? 0) > 0
                    ? Colors.green
                    : Colors.red,
              ),
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // ✅ دوال مساعدة
  // ============================================================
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
              onPressed: _loadData,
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

  void _navigateToEdit() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CostCenterFormScreen(
          costCenter: widget.costCenter,
          onSaved: () => _loadData(),
        ),
      ),
    );
  }
}
