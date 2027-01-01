// lib/screens/cash_boxes/cash_box_details_screen.dart
// ============================================================
// 💰 شاشة تفاصيل الصندوق
// ============================================================

import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../providers/voucher_provider.dart';
import '../../services/cash_box_service.dart';
import '../../services/auth_service.dart';
import '../../models/cash_box_model.dart';
import '../../utils/theme_helper.dart';
import 'edit_cash_box_screen.dart';

class CashBoxDetailsScreen extends StatefulWidget {
  final String cashBoxId;

  const CashBoxDetailsScreen({
    super.key,
    required this.cashBoxId,
  });

  @override
  State<CashBoxDetailsScreen> createState() => _CashBoxDetailsScreenState();
}

class _CashBoxDetailsScreenState extends State<CashBoxDetailsScreen> {
  CashBoxModel? _cashBox;
  bool _isLoading = true;
  bool _isClosing = false;
  String? _error;

  final CashBoxService _cashBoxService = CashBoxService();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // ✅ تحديث الواجهة عند تغير العملة
    context.watch<SettingsProvider>();
    if (!_isLoading && _cashBox != null) {
      setState(() {});
    }
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final cashBox = await _cashBoxService.getCashBoxById(widget.cashBoxId);
      if (cashBox == null) {
        throw Exception('tr_local_5ce6fb'.tr());
      }
      setState(() {
        _cashBox = cashBox;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _closeCashBox() async {
    if (_cashBox == null) return;

    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('cash_boxes.close') &&
        !permissionProvider.isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('permission_denied_cash_box_close'.tr()),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('close_cash_box'.tr()),
        content: Text(
          'confirm_close_cash_box'.tr(args: [_cashBox!.displayName]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr()),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text('close'.tr()),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() {
      _isClosing = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final userId = authService.currentUser?.id;

      final success = await _cashBoxService.closeCashBox(
        widget.cashBoxId,
        closedBy: userId,
      );

      if (success && mounted) {
        // ✅ تحديث VoucherProvider بعد إغلاق الصندوق
        
        // إعادة تحميل بيانات الصناديق في VoucherProvider

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('cash_box_closed_successfully'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        await _loadData();
      } else {
        throw Exception('tr_local_44f072'.tr());
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isClosing = false;
        });
      }
    }
  }

  Future<void> _reopenCashBox() async {
    if (_cashBox == null) return;

    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('cash_boxes.reopen') &&
        !permissionProvider.isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('permission_denied_cash_box_reopen'.tr()),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('reopen_cash_box'.tr()),
        content: Text(
          'confirm_reopen_cash_box'.tr(args: [_cashBox!.displayName]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr()),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.green),
            child: Text('reopen'.tr()),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      _isClosing = true;
      _error = null;
    });

    try {
      final success = await _cashBoxService.reopenCashBox(widget.cashBoxId);

      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('cash_box_reopened_successfully'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        await _loadData();
      } else {
        throw Exception('tr_local_f308c5'.tr());
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isClosing = false;
        });
      }
    }
  }

  void _navigateToEdit() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => EditCashBoxScreen(cashBoxId: widget.cashBoxId),
          ),
        )
        .then((_) => _loadData());
  }

  // ✅ دالة تنسيق المبلغ باستخدام SettingsProvider
  String _formatBalance(double balance) {
    final settings = context.read<SettingsProvider>();
    return '${settings.formatAmount(balance)} ${settings.currencyCode}';
  }

  // ✅ دالة تنسيق التاريخ
  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final settings = context.watch<SettingsProvider>();
    context.watch<VoucherProvider>();
    final permissionProvider = context.watch<PermissionProvider>();

    if (_isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('cash_box_details'.tr()),
          centerTitle: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          actions: [
            // ✅ عرض العملة الحالية
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.currency_exchange, size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text(
                    settings.currencyCode,
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
        body: Center(child: CircularProgressIndicator(color: pc)),
      );
    }

    if (_error != null || _cashBox == null) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('cash_box_details'.tr()),
          centerTitle: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          actions: [
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                settings.currencyCode,
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                Text(
                  _error ?? 'cash_box_not_found'.tr(),
                  style: const TextStyle(color: Colors.red),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _loadData,
                  icon: const Icon(Icons.refresh),
                  label: Text('retry'.tr()),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: pc,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final box = _cashBox!;
    final isActive = box.isActive && !box.isClosed;
    final canEdit = permissionProvider.hasPermission('cash_boxes.edit') ||
        permissionProvider.isAdmin;
    final canClose = permissionProvider.hasPermission('cash_boxes.close') ||
        permissionProvider.isAdmin;
    final canReopen = permissionProvider.hasPermission('cash_boxes.reopen') ||
        permissionProvider.isAdmin;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('cash_box_details'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          // ✅ عرض العملة الحالية
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.currency_exchange, size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
                const SizedBox(width: 4),
                Text(
                  settings.currencyCode,
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (canEdit)
            IconButton(
              icon: Icon(Icons.edit, color: Theme.of(context).colorScheme.onSurfaceVariant),
              onPressed: _navigateToEdit,
              tooltip: 'edit'.tr(),
            ),
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _loadData,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: ResponsivePageContent(child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ✅ بطاقة الحالة والمعلومات الرئيسية
            _buildHeaderCard(box, isDark, pc),

            const SizedBox(height: 16),

            // ✅ معلومات الصندوق
            _buildInfoCard(box, settings, isDark, pc),

            const SizedBox(height: 16),

            // ✅ الأرصدة (محدثة بالعملة من SettingsProvider)
            _buildBalanceCard(box, settings, isDark),

            const SizedBox(height: 16),

            // ✅ معلومات إضافية (الفرع، الفترة، إلخ)
            _buildExtraInfoCard(box, isDark),

            const SizedBox(height: 16),

            // ✅ أزرار الإجراءات
            _buildActionButtons(
              box,
              isActive,
              canClose,
              canReopen,
              isDark,
              pc,
            ),

            const SizedBox(height: 16),

            // ✅ عرض الأخطاء
            if (_error != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      )),
    );
  }

  Widget _buildHeaderCard(CashBoxModel box, bool isDark, Color pc) {
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: box.boxTypeColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    box.boxTypeIcon,
                    color: box.boxTypeColor,
                    size: 32,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        box.displayName,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            box.code,
                            style: TextStyle(
                              fontSize: 14,
                              color: isDark ? Colors.grey[400] : Colors.grey,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: box.boxTypeColor.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              box.boxTypeName,
                              style: TextStyle(
                                fontSize: 11,
                                color: box.boxTypeColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (box.isDefault) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.blue.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'default'.tr(),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.blue,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: (box.isActive && !box.isClosed)
                            ? Colors.green.withValues(alpha: 0.15)
                            : Colors.red.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        box.isActive && !box.isClosed
                            ? 'active'.tr()
                            : box.isClosed
                                ? 'closed'.tr()
                                : 'inactive'.tr(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: box.isActive && !box.isClosed
                              ? Colors.green
                              : Colors.red,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (box.closedAt != null)
                      Text(
                        '${'closed_at'.tr()}: ${_formatDate(box.closedAt!)}',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.grey[400] : Colors.grey,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard(
      CashBoxModel box, SettingsProvider settings, bool isDark, Color pc) {
    return Card(
      elevation: isDark ? 2 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'general_information'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : pc,
              ),
            ),
            const Divider(),
            _infoRow('code'.tr(), box.code, isDark),
            _infoRow('name'.tr(), box.name, isDark),
            if (box.nameAr.isNotEmpty)
              _infoRow('name_ar'.tr(), box.nameAr, isDark),
            _infoRow('type'.tr(), box.boxTypeName, isDark),
            _infoRow('currency'.tr(), box.currencyCode, isDark),
            if (box.description != null && box.description!.isNotEmpty)
              _infoRow('description'.tr(), box.description!, isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceCard(
      CashBoxModel box, SettingsProvider settings, bool isDark) {
    return Card(
      elevation: isDark ? 2 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'balances'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'opening_balance'.tr(),
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.grey[400] : Colors.grey,
                  ),
                ),
                Text(
                  _formatBalance(box.openingBalance),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'current_balance'.tr(),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.grey[400] : Colors.grey,
                  ),
                ),
                Text(
                  _formatBalance(box.currentBalance),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: box.currentBalance >= 0 ? Colors.green : Colors.red,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'base_currency_balance'.tr(),
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.grey[400] : Colors.grey,
                  ),
                ),
                Text(
                  box.baseCurrencyBalance != null
                      ? _formatBalance(box.baseCurrencyBalance!)
                      : 'N/A',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExtraInfoCard(CashBoxModel box, bool isDark) {
    return Card(
      elevation: isDark ? 2 : 4,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'additional_information'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const Divider(),
            if (box.branchName != null)
              _infoRow('branch'.tr(), box.branchName!, isDark),
            if (box.periodName != null)
              _infoRow('period'.tr(), box.periodName!, isDark),
            if (box.closedBy != null)
              _infoRow('closed_by'.tr(), box.closedBy!, isDark),
            if (box.closedAt != null)
              _infoRow('closed_at'.tr(), _formatDate(box.closedAt!), isDark),
            if (box.openedBy != null)
              _infoRow('opened_by'.tr(), box.openedBy!, isDark),
            if (box.openedAt != null)
              _infoRow('opened_at'.tr(), _formatDate(box.openedAt!), isDark),
            _infoRow('created_at'.tr(), _formatDate(box.createdAt), isDark),
            _infoRow('updated_at'.tr(), _formatDate(box.updatedAt), isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(
    CashBoxModel box,
    bool isActive,
    bool canClose,
    bool canReopen,
    bool isDark,
    Color pc,
  ) {
    return Row(
      children: [
        if (isActive && canClose)
          Expanded(
            child: ElevatedButton.icon(
              onPressed: _isClosing ? null : _closeCashBox,
              icon: _isClosing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.lock),
              label: Text(_isClosing ? 'closing'.tr() : 'close_cash_box'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        if (!isActive && canReopen) ...[
          if (!box.isClosed)
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _isClosing ? null : _reopenCashBox,
                icon: _isClosing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.lock_open),
                label: Text(
                    _isClosing ? 'reopening'.tr() : 'reopen_cash_box'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _infoRow(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.grey[400] : Colors.grey,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
