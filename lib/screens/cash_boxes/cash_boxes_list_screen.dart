// lib/screens/cash_boxes/cash_boxes_list_screen.dart

import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../providers/permission_provider.dart';
import '../../providers/settings_provider.dart';

import '../../services/auth_service.dart';
import '../../services/cash_box_service.dart';

import '../../models/cash_box_model.dart';
import '../../utils/theme_helper.dart';

import 'add_cash_box_screen.dart';
import 'edit_cash_box_screen.dart';
import 'cash_box_details_screen.dart';

class CashBoxesListScreen extends StatefulWidget {
  const CashBoxesListScreen({
    super.key,
  });

  @override
  State<CashBoxesListScreen> createState() => _CashBoxesListScreenState();
}

class _CashBoxesListScreenState extends State<CashBoxesListScreen> {
  List<CashBoxModel> _cashBoxes = [];

  bool _isLoading = true;
  String? _error;

  final CashBoxService _cashBoxService = CashBoxService();

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _loadData(),
    );
  }

  // ============================================================
  // 📋 تحميل الصناديق والتأكد من الصندوق الافتراضي
  // ============================================================

  Future<void> _loadData() async {
    if (!mounted) {
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(
        context,
        listen: false,
      );

      final companyId = await authService.getCurrentCompanyId();

      if (companyId == null || companyId.isEmpty) {
        throw Exception(
          'tr_local_3c5d7b'.tr(),
        );
      }

      // 1. جلب الصناديق الحالية
      var boxes = await _cashBoxService.getCashBoxes(companyId);

      // 2. التحقق من وجود الصندوق الافتراضي، وتوليده إن لم يكن موجوداً
      final hasDefault = boxes.any((box) => box.isDefault);
      if (!hasDefault) {
        await _cashBoxService.createDefaultCashBox(companyId);
        // إعادة الجلب بعد التوليد التلقائي
        boxes = await _cashBoxService.getCashBoxes(companyId);
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _cashBoxes = boxes;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('❌ خطأ في تحميل قائمة الصناديق: $e');

      if (!mounted) {
        return;
      }

      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  // ============================================================
  // 🔍 التفاصيل
  // ============================================================

  void _navigateToDetails(
    CashBoxModel box,
  ) {
    final id = box.id;

    if (id == null || id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'tr_local_c24bd1'.tr(),
          ),
        ),
      );

      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CashBoxDetailsScreen(
          cashBoxId: id,
        ),
      ),
    ).then(
      (_) => _loadData(),
    );
  }

  // ============================================================
  // ✏️ تعديل
  // ============================================================

  void _navigateToEdit(
    CashBoxModel box,
  ) {
    final id = box.id;

    if (id == null || id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'tr_local_c24bd1'.tr(),
          ),
        ),
      );

      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditCashBoxScreen(
          cashBoxId: id,
        ),
      ),
    ).then(
      (_) => _loadData(),
    );
  }

  // ============================================================
  // ➕ إضافة
  // ============================================================

  void _navigateToAddCashBox() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => const AddCashBoxScreen(),
          ),
        )
        .then(
          (_) => _loadData(),
        );
  }

  // ============================================================
  // 💰 تنسيق الرصيد
  // ============================================================

  String _formatBalance(
    double balance,
    SettingsProvider settings,
  ) {
    return '${settings.formatAmount(balance)} '
        '${settings.currencyCode}';
  }

  // ============================================================
  // 🖼️ Build
  // ============================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final pc = ThemeHelper.primaryColor;

    final settings = context.watch<SettingsProvider>();

    final totalBoxes = _cashBoxes.length;

    final activeBoxes = _cashBoxes
        .where(
          (box) => box.isActive && !box.isClosed,
        )
        .length;

    final closedBoxes = _cashBoxes
        .where(
          (box) => box.isClosed,
        )
        .length;

    final totalBalance = _cashBoxes.fold<double>(
      0.0,
      (sum, box) => sum + box.currentBalance,
    );

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('cash_boxes'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 8,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(
                12,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.currency_exchange,
                  size: 16,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(
                  width: 4,
                ),
                Text(
                  settings.currencyCode,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.refresh,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            tooltip: 'update'.tr(),
            onPressed: _loadData,
          ),
        ],
      ),
      body: ResponsivePageContent(child: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                color: pc,
              ),
            )
          : _error != null
              ? _buildError(pc)
              : RefreshIndicator(
                  onRefresh: _loadData,
                  color: pc,
                  child: Column(
                    children: [
                      _buildStats(
                        totalBoxes,
                        activeBoxes,
                        closedBoxes,
                        totalBalance,
                        isDark,
                        settings,
                      ),
                      Expanded(
                        child: _cashBoxes.isEmpty
                            ? _buildEmpty(
                                isDark,
                                pc,
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.all(
                                  16,
                                ),
                                itemCount: _cashBoxes.length,
                                itemBuilder: (
                                  context,
                                  index,
                                ) {
                                  final box = _cashBoxes[index];

                                  return _buildCashBoxCard(
                                    box,
                                    isDark,
                                    settings,
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                )),
      floatingActionButton: _canCreate()
          ? FloatingActionButton(
              onPressed: _navigateToAddCashBox,
              backgroundColor: pc,
              child: const Icon(
                Icons.add,
                color: Colors.white,
              ),
            )
          : null,
    );
  }

  // ============================================================
  // 📊 الإحصائيات
  // ============================================================

  Widget _buildStats(
    int total,
    int active,
    int closed,
    double balance,
    bool isDark,
    SettingsProvider settings,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(
          12,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: isDark ? 0.2 : 0.05,
            ),
            blurRadius: 5,
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _statItem(
            'total'.tr(),
            total.toString(),
            Theme.of(context).colorScheme.onSurfaceVariant,
            isDark,
          ),
          _statItem(
            'active'.tr(),
            active.toString(),
            Theme.of(context).colorScheme.onSurfaceVariant,
            isDark,
          ),
          _statItem(
            'closed'.tr(),
            closed.toString(),
            Theme.of(context).colorScheme.onSurfaceVariant,
            isDark,
          ),
          _statItem(
            'balance'.tr(),
            _formatBalance(
              balance,
              settings,
            ),
            Theme.of(context).colorScheme.onSurfaceVariant,
            isDark,
          ),
        ],
      ),
    );
  }

  Widget _statItem(
    String label,
    String value,
    Color color,
    bool isDark,
  ) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.grey[400] : Colors.grey,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // 💳 بطاقة الصندوق
  // ============================================================

  Widget _buildCashBoxCard(
    CashBoxModel box,
    bool isDark,
    SettingsProvider settings,
  ) {
    final balance = box.currentBalance;

    final formattedBalance = _formatBalance(
      balance,
      settings,
    );

    return Card(
      margin: const EdgeInsets.only(
        bottom: 12,
      ),
      elevation: 0,
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: InkWell,
        onTap: () => _navigateToDetails(
          box,
        ),
        borderRadius: BorderRadius.circular(
          12,
        ),
        child: Padding(
          padding: const EdgeInsets.all(
            16,
          ),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(
                    12,
                  ),
                ),
                child: Icon(
                  box.boxTypeIcon,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  size: 24,
                ),
              ),
              const SizedBox(
                width: 16,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            box.displayName,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(
                          width: 8,
                        ),
                        if (box.isDefault)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(
                                4,
                              ),
                            ),
                            child: Text(
                              'default'.tr(),
                              style: const TextStyle(
                                fontSize: 10,
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(
                      height: 4,
                    ),
                    Row(
                      children: [
                        Text(
                          box.code,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.grey[400] : Colors.grey,
                          ),
                        ),
                        const SizedBox(
                          width: 12,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(
                              4,
                            ),
                          ),
                          child: Text(
                            box.boxTypeName,
                            style: TextStyle(
                              fontSize: 10,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (box.branchName != null) ...[
                      const SizedBox(
                        height: 2,
                      ),
                      Row(
                        children: [
                          Icon(
                            Icons.business,
                            size: 12,
                            color: isDark ? Colors.grey[400] : Colors.grey,
                          ),
                          const SizedBox(
                            width: 4,
                          ),
                          Flexible(
                            child: Text(
                              box.branchName!,
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.grey[400] : Colors.grey,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formattedBalance,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(
                    height: 8,
                  ),
                  InkWell(
                    onTap: () => _navigateToEdit(
                      box,
                    ),
                    borderRadius: BorderRadius.circular(
                      20,
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(
                        6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.blue.withValues(
                          alpha: 0.1,
                        ),
                        borderRadius: BorderRadius.circular(
                          20,
                        ),
                      ),
                      child: const Icon(
                        Icons.edit,
                        size: 18,
                        color: Colors.blue,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 📭 لا توجد صناديق
  // ============================================================

  Widget _buildEmpty(
    bool isDark,
    Color pc,
  ) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.all(
            32,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.account_balance_wallet,
                size: 64,
                color: isDark ? Colors.grey[600] : Colors.grey.shade400,
              ),
              const SizedBox(
                height: 16,
              ),
              Text(
                'no_cash_boxes'.tr(),
                style: TextStyle(
                  fontSize: 18,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(
                height: 8,
              ),
              if (_canCreate())
                ElevatedButton.icon(
                  onPressed: _navigateToAddCashBox,
                  icon: const Icon(
                    Icons.add,
                  ),
                  label: Text(
                    'add_cash_box'.tr(),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: pc,
                    foregroundColor: Colors.white,
                  ),
                ),
            ],
          ),
        ),
      );

  // ============================================================
  // ❌ الخطأ
  // ============================================================

  Widget _buildError(
    Color pc,
  ) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.all(
            32,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                size: 64,
                color: Colors.red,
              ),
              const SizedBox(
                height: 16,
              ),
              Text(
                _error!,
                style: const TextStyle(
                  color: Colors.red,
                ),
              ),
              const SizedBox(
                height: 24,
              ),
              ElevatedButton.icon(
                onPressed: _loadData,
                icon: const Icon(
                  Icons.refresh,
                ),
                label: Text(
                  'retry'.tr(),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: pc,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );

  // ============================================================
  // 🔐 الصلاحيات
  // ============================================================

  bool _canCreate() {
    final permissionProvider = Provider.of<PermissionProvider>(
      context,
      listen: false,
    );

    return permissionProvider.hasPermission(
          'cash_boxes.create',
        ) ||
        permissionProvider.isAdmin;
  }
}
