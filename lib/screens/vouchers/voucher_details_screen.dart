// lib/screens/vouchers/voucher_details_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../dashboard/workspace_navigation_scope.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../providers/voucher_provider.dart';
import '../../utils/theme_helper.dart';
import '../../widgets/vouchers/voucher_status_badge.dart';
import '../../screens/vouchers/receipt_voucher_print_screen.dart';
import '../../screens/vouchers/payment_voucher_print_screen.dart';
import '../../screens/vouchers/edit_voucher_screen.dart';

class VoucherDetailsScreen extends StatefulWidget {
  final String voucherId;
  final bool isReceipt;
  final String? userId;
  final String? companyId;
  final String? branchId;

  const VoucherDetailsScreen({
    super.key,
    required this.voucherId,
    required this.isReceipt,
    this.userId,
    this.companyId,
    this.branchId,
  });

  @override
  State<VoucherDetailsScreen> createState() => _VoucherDetailsScreenState();
}

class _VoucherDetailsScreenState extends State<VoucherDetailsScreen> {
  // ✅ استخدام لون الثيم من ThemeHelper
  Color get _themeColor => ThemeHelper.primaryColor;

  IconData get _voucherIcon =>
      widget.isReceipt ? Icons.arrow_downward : Icons.arrow_upward;

  String get _voucherTypeName =>
      widget.isReceipt ? 'voucher_receipt'.tr() : 'voucher_payment'.tr();

  String get _voucherTypeSubtitle => widget.isReceipt
      ? 'voucher_receipt_subtitle'.tr()
      : 'voucher_payment_subtitle'.tr();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadVoucher();
    });
  }

  // ============================================================
  // دوال الوصول الآمن لبيانات السند من Provider
  // ============================================================
  Map<String, dynamic>? _getVoucherData(VoucherProvider provider) {
    return widget.isReceipt
        ? provider.selectedReceiptVoucher
        : provider.selectedPaymentVoucher;
  }

  dynamic _getVoucher(VoucherProvider provider) {
    final data = _getVoucherData(provider);
    return data?['voucher'];
  }

  String _getVoucherNumber(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.voucherNumber ?? 'N/A';
  }

  DateTime _getVoucherDate(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.date ?? DateTime.now();
  }

  double _getVoucherAmount(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.amount ?? 0;
  }

  String? _getVoucherPaymentMethod(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.paymentMethod;
  }

  String? _getVoucherReferenceNumber(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.referenceNumber;
  }

  String? _getVoucherBankName(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.bankName;
  }

  String? _getVoucherNotes(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.notes;
  }

  String _getVoucherStatus(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.status ?? 'pending';
  }

  DateTime _getVoucherCreatedAt(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.createdAt ?? DateTime.now();
  }

  String _getPartyName(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.partyName ?? 'not_specified'.tr();
  }

  // ✅ تعديل طريقة عرض اسم الصندوق ليكون ديناميكياً
  String _getCashBoxName(VoucherProvider provider) {
    final data = _getVoucherData(provider);
    final String? cashBoxName = data?['cashBoxName'] as String?;
    final v = _getVoucher(provider);
    final String? cashBoxId = v?.cashBoxId;

    if (cashBoxId != null && cashBoxId.isNotEmpty) {
      return cashBoxName ?? 'tr_local_e5c9f3'.tr();
    } else {
      return 'tr_local_695fcf'.tr();
    }
  }

  String _getPeriodName(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.periodId != null ? 'tr_local_60656d'.tr() : 'no_period'.tr();
  }

  String _getCostCenterName(VoucherProvider provider) {
    return 'no_cost_center'.tr();
  }

  String _getCreatedBy(VoucherProvider provider) {
    final v = _getVoucher(provider);
    return v?.createdBy ?? 'unknown_user'.tr();
  }

  bool _canEdit(VoucherProvider provider) {
    // Only drafts are editable; cancelled vouchers are immutable audit records.
    return _getVoucherStatus(provider) == 'draft';
  }

  String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  String _formatDateTime(DateTime d) {
    return '${_formatDate(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  String _getPaymentMethodName(String? m) {
    switch (m) {
      case 'cash':
        return 'payment_cash'.tr();
      case 'bank':
      case 'bank_transfer':
        return 'payment_bank'.tr();
      case 'check':
        return 'payment_check'.tr();
      case 'credit_card':
        return 'payment_credit_card'.tr();
      default:
        return m ?? 'not_specified'.tr();
    }
  }

  IconData _getPaymentMethodIcon(String? m) {
    switch (m) {
      case 'cash':
        return Icons.money;
      case 'bank':
      case 'bank_transfer':
        return Icons.account_balance;
      case 'check':
        return Icons.receipt;
      case 'credit_card':
        return Icons.credit_card;
      default:
        return Icons.payment;
    }
  }

  Future<void> _loadVoucher() async {
    final provider = Provider.of<VoucherProvider>(context, listen: false);
    if (widget.isReceipt) {
      await provider.loadReceiptVoucherDetails(
        voucherId: widget.voucherId,
        forceRefresh: true,
      );
    } else {
      await provider.loadPaymentVoucherDetails(
        voucherId: widget.voucherId,
        forceRefresh: true,
      );
    }
  }

  void _navigateToPrintScreen() {
    final provider = context.read<VoucherProvider>();
    final voucher = _getVoucher(provider);
    if (voucher == null) return;

    if (widget.isReceipt) {
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ReceiptVoucherPrintScreen(
              voucherId: widget.voucherId,
              userId: widget.userId,
              companyId: widget.companyId,
              branchId: widget.branchId)));
    } else {
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => PaymentVoucherPrintScreen(
              voucherId: widget.voucherId,
              userId: widget.userId,
              companyId: widget.companyId,
              branchId: widget.branchId)));
    }
  }

  void _navigateToEditScreen() {
    final screen = EditVoucherScreen(
      voucherId: widget.voucherId,
      isReceipt: widget.isReceipt,
    );
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, _voucherTypeName, onClosed: () {
        if (mounted) _loadVoucher();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) => _loadVoucher());
  }

  void _shareVoucher() {
    final settings = context.read<SettingsProvider>();
    final provider = context.read<VoucherProvider>();
    final voucher = _getVoucher(provider);
    if (voucher == null) return;

    final textSummary = '''
📄 *$_voucherTypeName*
----------------------------------------
🔢 ${'voucher_number'.tr()}: ${_getVoucherNumber(provider)}
📅 ${'voucher_date'.tr()}: ${_formatDate(_getVoucherDate(provider))}
👤 ${'party_name'.tr()}: ${_getPartyName(provider)}
💰 ${'voucher_amount'.tr()}: ${settings.formatMoney(_getVoucherAmount(provider))} ${settings.currencyCode}
💳 ${'payment_method'.tr()}: ${_getPaymentMethodName(_getVoucherPaymentMethod(provider))}
📝 ${'notes'.tr()}: ${_getVoucherNotes(provider) ?? "no_notes".tr()}
----------------------------------------
${'generated_by_system'.tr()}
''';

    final scaffoldMessenger = ScaffoldMessenger.of(context);
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        height: 200,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('share_voucher_title'.tr(),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.copy, color: Colors.blue),
              title: Text('copy_to_clipboard'.tr()),
              onTap: () async {
                Navigator.pop(context);
                await Clipboard.setData(ClipboardData(text: textSummary));
                scaffoldMessenger.showSnackBar(
                  SnackBar(
                      content: Text('copied_successfully'.tr()),
                      backgroundColor: Colors.green),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final permissionProvider = context.watch<PermissionProvider>();
    final voucherProvider = context.watch<VoucherProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final isLoading = widget.isReceipt
        ? voucherProvider.isLoadingReceiptDetails
        : voucherProvider.isLoadingPaymentDetails;

    final error = widget.isReceipt
        ? voucherProvider.receiptDetailsError
        : voucherProvider.paymentDetailsError;

    final hasVoucher = _getVoucher(voucherProvider) != null;

    final permissionKey =
        widget.isReceipt ? 'receipt_vouchers.view' : 'payment_vouchers.view';
    if (!permissionProvider.hasPermission(permissionKey) &&
        !permissionProvider.isAdmin &&
        !isLoading) {
      return Scaffold(
        appBar: AppBar(
          title: Text(_voucherTypeName),
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              final workspace = WorkspaceNavigationScope.maybeOf(context);
              if (workspace != null) {
                workspace.closeCurrentPage();
              } else {
                Navigator.pop(context);
              }
            },
          ),
        ),
        body: Center(
          child: Text('no_permission_message'.tr(),
              style: const TextStyle(color: Colors.red, fontSize: 18)),
        ),
      );
    }

    return Scaffold(
      backgroundColor:
          isDark ? ThemeHelper.darkBackground : ThemeHelper.lightBackground,
      appBar: _buildAppBar(voucherProvider),
      body: ResponsivePageContent(child: isLoading
          ? Center(child: CircularProgressIndicator(color: _themeColor))
          : error != null
              ? _buildErrorView()
              : !hasVoucher
                  ? Center(
                      child: Text('voucher_not_found'.tr(),
                          style: const TextStyle(
                              color: Colors.grey, fontSize: 16)),
                    )
                  : ListView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      children: [
                        _buildTopBanner(isDark, voucherProvider),
                        const SizedBox(height: 16),
                        _buildMainInfoCard(isDark, settings, voucherProvider),
                        const SizedBox(height: 16),
                        _buildAccountingPreviewTable(
                            isDark, settings, voucherProvider),
                        const SizedBox(height: 16),
                        _buildNotesSection(isDark, voucherProvider),
                        const SizedBox(height: 16),
                        _buildRoutingInfoCard(isDark, voucherProvider),
                        const SizedBox(height: 24),
                      ],
                    )),
      bottomNavigationBar: isLoading || !hasVoucher
          ? null
          : _buildBottomActions(isDark, voucherProvider),
    );
  }

  AppBar _buildAppBar(VoucherProvider provider) {
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.arrow_back),
        onPressed: () {
          final workspace = WorkspaceNavigationScope.maybeOf(context);
          if (workspace != null) {
            workspace.closeCurrentPage();
          } else {
            Navigator.pop(context);
          }
        },
        tooltip: 'back'.tr(),
      ),
      title: Text(_voucherTypeName,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      centerTitle: false,
      backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      elevation: 0,
      iconTheme: IconThemeData(color: Theme.of(context).colorScheme.onSurface),
      actions: [
        if (_canEdit(provider))
          IconButton(
            icon: const Icon(Icons.edit),
            tooltip: 'edit_voucher'.tr(),
            onPressed: _navigateToEditScreen,
          ),
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'refresh_data'.tr(),
          onPressed: _loadVoucher,
        ),
        IconButton(
          icon: const Icon(Icons.print),
          tooltip: 'print_now'.tr(),
          onPressed: _navigateToPrintScreen,
        ),
        IconButton(
          icon: const Icon(Icons.share),
          tooltip: 'share_voucher'.tr(),
          onPressed: _shareVoucher,
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildTopBanner(bool isDark, VoucherProvider provider) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: isDark ? Colors.grey[850]! : Colors.grey[200]!, width: 1),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: _themeColor.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(_voucherIcon, color: _themeColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${'voucher_number'.tr()}: ${_getVoucherNumber(provider)}',
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontSize: 14,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: _themeColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _getVoucherStatus(provider) == 'approved' ||
                                _getVoucherStatus(provider) == 'posted'
                            ? 'status_approved'.tr()
                            : 'status_draft'.tr(),
                        style: TextStyle(
                            color: _themeColor,
                            fontSize: 11,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                Text(
                  _voucherTypeSubtitle,
                  style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                      fontSize: 11),
                ),
              ],
            ),
          ),
          VoucherStatusBadge(status: _getVoucherStatus(provider)),
        ],
      ),
    );
  }

  Widget _buildErrorView() {
    final error = widget.isReceipt
        ? context.read<VoucherProvider>().receiptDetailsError
        : context.read<VoucherProvider>().paymentDetailsError;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 64),
          const SizedBox(height: 16),
          Text(error ?? 'unknown_error'.tr(),
              style: const TextStyle(color: Colors.red, fontSize: 15)),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _loadVoucher,
            icon: const Icon(Icons.refresh),
            label: Text('retry'.tr()),
            style: ElevatedButton.styleFrom(
                backgroundColor: _themeColor, foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions(bool isDark, VoucherProvider provider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        border: Border(
            top: BorderSide(
                color: isDark ? Colors.grey[850]! : Colors.grey[200]!)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, -3))
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            if (_canEdit(provider)) ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.edit, size: 18),
                label: Text('edit'.tr(),
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _themeColor,
                  side: BorderSide(color: _themeColor, width: 1.2),
                  padding:
                      const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _navigateToEditScreen,
              ),
              const SizedBox(width: 10),
            ],
            OutlinedButton.icon(
              icon: const Icon(Icons.arrow_back, size: 18),
              label: Text('back'.tr(),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.grey[700],
                side: BorderSide(color: Colors.grey[400]!, width: 1.2),
                padding:
                    const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                final workspace = WorkspaceNavigationScope.maybeOf(context);
                if (workspace != null) {
                  workspace.closeCurrentPage();
                } else {
                  Navigator.pop(context);
                }
              },
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                icon: const Icon(Icons.print, size: 20),
                label: Text('print_voucher'.tr(),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _themeColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _navigateToPrintScreen,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainInfoCard(
      bool isDark, SettingsProvider settings, VoucherProvider provider) {
    final amount = _getVoucherAmount(provider);
    final isApproved = _getVoucherStatus(provider) == 'approved' ||
        _getVoucherStatus(provider) == 'posted';

    return _buildSectionCard(
      isDark: isDark,
      title: 'voucher_basic_data'.tr(),
      icon: Icons.payments,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.isReceipt
                        ? 'amount_received'.tr()
                        : 'amount_paid'.tr(),
                    style: TextStyle(
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                        fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${settings.formatMoney(amount)} ${settings.currencyCode}',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: isApproved ? _themeColor : Colors.orange,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                  child: _buildInfoItem(isDark, 'party_name'.tr(),
                      _getPartyName(provider), Icons.business)),
              Expanded(
                child: _buildInfoItem(
                  isDark,
                  'payment_method'.tr(),
                  _getPaymentMethodName(_getVoucherPaymentMethod(provider)),
                  _getPaymentMethodIcon(_getVoucherPaymentMethod(provider)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                  child: _buildInfoItem(isDark, 'reference_number'.tr(),
                      _getVoucherReferenceNumber(provider) ?? '-', Icons.tag)),
              Expanded(
                  child: _buildInfoItem(
                      isDark,
                      'bank_name'.tr(),
                      _getVoucherBankName(provider) ?? '-',
                      Icons.account_balance)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem(
      bool isDark, String label, String value, IconData icon) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: Colors.grey[500]),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(color: Colors.grey[500], fontSize: 11)),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccountingPreviewTable(
      bool isDark, SettingsProvider settings, VoucherProvider provider) {
    final amount = _getVoucherAmount(provider);
    final partyAccount = _getPartyName(provider);
    final paymentAccount = _getVoucherPaymentMethod(provider) == 'cash'
        ? 'cash_account'.tr()
        : 'bank_account'.tr();

    String debitAccount = widget.isReceipt ? paymentAccount : partyAccount;
    String creditAccount = widget.isReceipt ? partyAccount : paymentAccount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('accounting_effect'.tr(),
            style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey)),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: isDark ? Colors.grey[850]! : Colors.grey[200]!),
          ),
          child: DataTable(
            horizontalMargin: 12,
            headingRowHeight: 40,
            dataRowMaxHeight: 45,
            headingRowColor: WidgetStateProperty.all(
                isDark ? Colors.grey[900] : Colors.grey[50]),
            columns: [
              DataColumn(
                  label: Text('account_name'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12))),
              DataColumn(
                  label: Text('debit'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12))),
              DataColumn(
                  label: Text('credit'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12))),
            ],
            rows: [
              DataRow(cells: [
                DataCell(Text(debitAccount,
                    style: const TextStyle(
                        fontWeight: FontWeight.w500, fontSize: 12))),
                DataCell(Text(settings.formatMoney(amount),
                    style: const TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                        fontSize: 12))),
                const DataCell(Text('-', style: TextStyle(fontSize: 12))),
              ]),
              DataRow(cells: [
                DataCell(Text(creditAccount,
                    style: const TextStyle(
                        fontWeight: FontWeight.w500, fontSize: 12))),
                const DataCell(Text('-', style: TextStyle(fontSize: 12))),
                DataCell(Text(settings.formatMoney(amount),
                    style: const TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                        fontSize: 12))),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNotesSection(bool isDark, VoucherProvider provider) {
    final notes = _getVoucherNotes(provider);
    if (notes == null || notes.isEmpty) return const SizedBox.shrink();

    return _buildSectionCard(
      isDark: isDark,
      title: 'notes_additional'.tr(),
      icon: Icons.notes,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2C2C2C) : Colors.grey[50],
          borderRadius: BorderRadius.circular(8),
          border:
              Border.all(color: isDark ? Colors.grey[800]! : Colors.grey[200]!),
        ),
        child: Text(
          notes,
          style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black87,
              height: 1.5,
              fontSize: 13),
        ),
      ),
    );
  }

  Widget _buildRoutingInfoCard(bool isDark, VoucherProvider provider) {
    return _buildSectionCard(
      isDark: isDark,
      title: 'routing_info'.tr(),
      icon: Icons.account_tree,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildRoutingItem(isDark, 'cash_box'.tr(), _getCashBoxName(provider),
              Icons.account_balance_wallet),
          const Divider(height: 20),
          _buildRoutingItem(isDark, 'fiscal_period'.tr(),
              _getPeriodName(provider), Icons.calendar_month),
          const Divider(height: 20),
          _buildRoutingItem(isDark, 'cost_center'.tr(),
              _getCostCenterName(provider), Icons.pie_chart),
          const Divider(height: 20),
          _buildRoutingItem(isDark, 'created_by'.tr(), _getCreatedBy(provider),
              Icons.person_outline),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 8),
          Text(
            '${'created_at'.tr()}: ${_formatDateTime(_getVoucherCreatedAt(provider))}',
            style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[500],
                fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildRoutingItem(
      bool isDark, String label, String value, IconData icon) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Colors.grey[500]),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(fontSize: 11, color: Colors.grey[500])),
              const SizedBox(height: 3),
              Text(
                value,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87),
              ),
            ],
          ),
        )
      ],
    );
  }

  Widget _buildSectionCard({
    required bool isDark,
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: isDark ? Colors.grey[850]! : Colors.grey[200]!),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.01),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: _themeColor, size: 20),
              const SizedBox(width: 8),
              Text(title,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}
