// lib/screens/accounts/account_details_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:alqasemysoft/providers/settings_provider.dart';
import 'package:alqasemysoft/models/account_model.dart';
import 'package:alqasemysoft/services/accounting_service.dart';
import 'package:alqasemysoft/utils/theme_helper.dart';
import 'package:alqasemysoft/widgets/currency_selector.dart';
import 'package:alqasemysoft/widgets/currency_display_badge.dart';
import 'edit_account_screen.dart';
import '../dashboard/workspace_navigation_scope.dart';

class AccountDetailsScreen extends StatefulWidget {
  final AccountModel account;
  const AccountDetailsScreen({super.key, required this.account});

  @override
  State<AccountDetailsScreen> createState() => _AccountDetailsScreenState();
}

class _AccountDetailsScreenState extends State<AccountDetailsScreen>
    with WidgetsBindingObserver {
  late final AccountingService _accountingService;
  double _currentBalance = 0;
  bool _isLoadingBalance = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _accountingService = AccountingService();
    _loadBalance();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadBalance() async {
    if (widget.account.id == null) {
      setState(() => _isLoadingBalance = false);
      return;
    }

    try {
      final balance = await _accountingService.getAccountBalance(
          accountId: widget.account.id!);
      if (mounted) {
        setState(() {
          _currentBalance = balance;
          _isLoadingBalance = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingBalance = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // ✅ الاستماع للتغييرات
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    // ✅ تحويل الرصيد إلى العملة المعروضة
    final displayBalance = settings.convertToDisplayCurrency(_currentBalance);
    final balanceColor = displayBalance >= 0 ? Colors.green : Colors.red;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'back'.tr(),
          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface),
          onPressed: () {
            final workspace = WorkspaceNavigationScope.maybeOf(context);
            if (workspace != null) {
              workspace.closeCurrentPage();
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: Text('account_details_title'
            .tr(args: [widget.account.getDisplayName(context)])),
        centerTitle: false,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          // ✅ زر تبديل العملة
          const CurrencySelector(),
          // ✅ عرض العملة الحالية
          const CurrencyDisplayBadge(),
          IconButton(
            icon: Icon(Icons.edit, color: Theme.of(context).colorScheme.onSurface),
            onPressed: () => _navigateToEdit(context),
            tooltip: 'edit_account'.tr(),
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurface),
            onPressed: _loadBalance,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: ResponsivePageContent(child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildInfoCard(isDark),
            const SizedBox(height: 16),
            _buildBalanceCard(settings, isDark, displayBalance, balanceColor),
            const SizedBox(height: 16),
            _buildAdditionalInfoCard(isDark),
          ],
        ),
      )),
    );
  }

  Widget _buildInfoCard(bool isDark) {
    return Card(
      elevation: 0,
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                      color: widget.account.typeLightColor,
                      borderRadius: BorderRadius.circular(12)),
                  child: Icon(widget.account.typeIcon,
                      size: 30, color: widget.account.typeColor),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.account.getDisplayName(context),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      if (widget.account.nameAr.isNotEmpty)
                        Text(
                          widget.account.nameAr,
                          style: TextStyle(
                            fontSize: 16,
                            color: isDark ? Colors.grey[400] : Colors.grey,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            Divider(
              height: 32,
              color: isDark ? Colors.grey[700] : Colors.grey[300],
            ),
            _buildInfoRow('account_code'.tr(), widget.account.code, isDark),
            _buildInfoRow('account_type'.tr(),
                widget.account.getTypeName(context), isDark),
            _buildInfoRow(
              'account_nature'.tr(),
              widget.account.isDebitNormal
                  ? 'debit_balance'.tr()
                  : 'credit_balance'.tr(),
              isDark,
            ),
            if (widget.account.parentId != null)
              _buildInfoRow('parent_account'.tr(), 'existing'.tr(), isDark),
            if (widget.account.isParent)
              _buildInfoRow('account_type'.tr(), 'parent'.tr(), isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceCard(
    SettingsProvider settings,
    bool isDark,
    double displayBalance,
    Color balanceColor,
  ) {
    return Card(
      elevation: 0,
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.account_balance_wallet,
                    color: widget.account.typeColor, size: 20),
                const SizedBox(width: 8),
                Text(
                  'current_balance'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    color: isDark ? Colors.grey[400] : Colors.grey.shade700,
                  ),
                ),
                const SizedBox(width: 8),
                // ✅ عرض العملة
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: widget.account.typeColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    settings.displayCurrencyCode,
                    style: TextStyle(
                      fontSize: 10,
                      color: widget.account.typeColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (_isLoadingBalance) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: widget.account.typeColor,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            // ✅ عرض الرصيد المحول
            Text(
              settings.formatMoney(displayBalance),
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.bold,
                color: isDark
                    ? (displayBalance >= 0
                        ? Colors.green.shade400
                        : Colors.red.shade400)
                    : balanceColor,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: widget.account.typeLightColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    widget.account.isDebitNormal
                        ? 'account_nature_debit'.tr()
                        : 'account_nature_credit'.tr(),
                    style: TextStyle(
                        fontSize: 12, color: widget.account.typeColor),
                  ),
                ),
                const SizedBox(width: 8),
                // ✅ عرض سعر الصرف
                if (settings.isDisplayCurrencyDifferent)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '1 ${settings.currencyCode} = ${settings.displayExchangeRate.toStringAsFixed(4)} ${settings.displayCurrencyCode}',
                      style: TextStyle(
                        fontSize: 10,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdditionalInfoCard(bool isDark) {
    return Card(
      elevation: 0,
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'additional_info'.tr(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            Divider(
              height: 24,
              color: isDark ? Colors.grey[700] : Colors.grey[300],
            ),
            _buildInfoRow(
              'created_at'.tr(),
              _formatDate(widget.account.createdAt),
              isDark,
            ),
            _buildInfoRow(
              'updated_at'.tr(),
              _formatDate(widget.account.updatedAt),
              isDark,
            ),
            _buildInfoRow(
              'status'.tr(),
              widget.account.isActive ? 'active'.tr() : 'inactive'.tr(),
              isDark,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey.shade600,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 14,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final locale = context.locale;
    if (locale.languageCode == 'ar') {
      final months = [
        'tr_local_268db6'.tr(),
        'tr_local_00c75a'.tr(),
        'tr_local_1b4c6e'.tr(),
        'tr_local_be5752'.tr(),
        'tr_local_12b6fc'.tr(),
        'tr_local_168bed'.tr(),
        'tr_local_081d25'.tr(),
        'tr_local_ad5310'.tr(),
        'tr_local_827210'.tr(),
        'tr_local_be1964'.tr(),
        'tr_local_4f4173'.tr(),
        'tr_local_fcbc1f'.tr()
      ];
      return '${date.day} ${months[date.month - 1]} ${date.year}';
    }
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  void _navigateToEdit(BuildContext context) {
    final screen = EditAccountScreen(account: widget.account);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'accounts'.tr(), onClosed: _loadBalance);
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadBalance());
  }
}
