// lib/screens/payments/payment_details_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/payment_service.dart';
import '../../services/party_service.dart';
import '../../services/accounting_service.dart';
import '../../models/payment_model.dart';
import '../../models/party_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import 'edit_payment_screen.dart';
import 'print_payment_screen.dart';

class PaymentDetailsScreen extends StatefulWidget {
  final String paymentId;
  const PaymentDetailsScreen({super.key, required this.paymentId});

  @override
  State<PaymentDetailsScreen> createState() => _PaymentDetailsScreenState();
}

class _PaymentDetailsScreenState extends State<PaymentDetailsScreen> {
  PaymentModel? _payment;
  PartyModel? _party;
  bool _isLoading = true;
  String? _error;

  double _partyBalance = 0;

  final PaymentService _paymentService = PaymentService();
  final PartyService _partyService = PartyService();
  final AccountingService _accountingService = AccountingService();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final payment = await _paymentService.getPaymentById(widget.paymentId);
      if (payment == null) throw Exception('payment_not_found'.tr());

      if (mounted) setState(() => _payment = payment);

      if (payment.partyId != null && payment.partyId!.isNotEmpty) {
        final party = await _partyService.getPartyById(payment.partyId!);
        if (mounted && party != null) {
          setState(() => _party = party);
          await _loadPartyBalance(party);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadPartyBalance(PartyModel party) async {
    if (!mounted) return;

    try {
      final balance = await _accountingService.getPartyBalance(
        partyId: party.id!,
        partyType: party.isSupplier ? 'supplier' : 'customer',
      );
      if (mounted) setState(() => _partyBalance = balance);
    } catch (e) {
      debugPrint('Error loading party balance: $e');
    }
  }

  void _navigateToEdit() {
    if (_payment == null) return;
    final screen = EditPaymentScreen(paymentId: _payment!.id!);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'payments'.tr(), onClosed: () {
        if (mounted) _loadData();
      });
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((updated) {
      if (updated == true) _loadData();
    });
  }

  void _navigateToPrint() {
    if (_payment == null) return;
    final screen = PrintPaymentScreen(paymentId: _payment!.id!);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(screen, 'payments'.tr());
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  void _sharePayment() {
    if (_payment == null) return;
    final settings = context.read<SettingsProvider>();
    final partyName = _party?.displayName ?? 'not_specified'.tr();
    final textSummary = [
      'share_payment_title'.tr(args: [_payment!.paymentTypeName]),
      'share_voucher_number'.tr(args: [_payment!.paymentNumber]),
      'share_entity'.tr(args: [partyName]),
      'share_amount'.tr(args: ['${settings.formatMoney(_payment!.amount)} ${_payment!.currencyCode ?? settings.displayCurrencyCode}']),
      'share_date'.tr(args: [_formatDate(_payment!.paymentDate)]),
      'share_payment_method'.tr(args: [_payment!.paymentMethodName]),
      'share_notes'.tr(args: [_payment!.notes ?? 'tr_local_9d7155'.tr()]),
      'share_generated_by'.tr(),
    ].join('\n');

    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        height: 220,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('lbl_خيارات_مشاركة_السند'.tr(),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.copy, color: Colors.blue),
              title: Text('lbl_نسخ_تفاصيل_السند_كرسالة_نصية'.tr()),
              onTap: () async {
                Navigator.pop(context);
                await Clipboard.setData(ClipboardData(text: textSummary));
                _showSnackBar('tr_local_dc967f'.tr(), Colors.green);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share, color: Colors.green),
              title: Text('lbl_إرسال_عبر_تطبيقات_التواصل_الاجتماعي'.tr()),
              onTap: () async {
                Navigator.pop(context);
                await Share.share(textSummary);
                _showSnackBar('tr_local_97ea97'.tr(), Colors.blue);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(message),
          backgroundColor: color,
          duration: const Duration(seconds: 3)),
    );
  }

  String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final canView = permissionProvider.hasPermission('payments.view') ||
        permissionProvider.isAdmin;
    final canEdit = permissionProvider.hasPermission('payments.edit') ||
        permissionProvider.isAdmin;

    if (!canView && !_isLoading) {
      return Scaffold(
        appBar: AppBar(
            title: Text('paymentDetails'.tr()),
            backgroundColor: ThemeHelper.primaryColor),
        body: Center(
          child: Text('lbl_ليس_لديك_صلاحية_لعرض_هذه_الصفحة'.tr(),
              style: const TextStyle(color: Colors.red, fontSize: 18)),
        ),
      );
    }

    final themeColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _buildAppBar(themeColor),
      body: ResponsivePageContent(child: _isLoading
          ? Center(child: CircularProgressIndicator(color: themeColor))
          : _error != null
              ? Center(
                  child: Text(_error!,
                      style: const TextStyle(color: Colors.red, fontSize: 16)))
              : ListView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  children: [
                    _buildTopBanner(isDark, themeColor),
                    const SizedBox(height: 16),
                    _buildMainInfoCard(isDark, settings, themeColor),
                    const SizedBox(height: 16),
                    _buildAccountingPreviewTable(isDark),
                    const SizedBox(height: 16),
                    _buildSidebarSettings(isDark, canEdit, themeColor),
                    const SizedBox(height: 24),
                  ],
                )),
      bottomNavigationBar: _isLoading || _error != null
          ? null
          : _buildBottomActions(isDark, canEdit, themeColor),
    );
  }

  AppBar _buildAppBar(Color themeColor) {
    final title =
        _payment?.isReceipt == true ? 'restricted_receipt_voucher'.tr() : 'tr_local_14e707'.tr();
    return AppBar(
      leading: IconButton(
        icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface),
        tooltip: 'back'.tr(),
        onPressed: () {
          final workspace = WorkspaceNavigationScope.maybeOf(context);
          if (workspace != null) {
            workspace.closeCurrentPage();
          } else {
            Navigator.pop(context);
          }
        },
      ),
      title: Text(
          _payment != null
              ? '$title #${_payment!.paymentNumber}'
              : 'paymentDetails'.tr(),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      centerTitle: false,
      backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      elevation: 0,
      iconTheme: IconThemeData(color: Theme.of(context).colorScheme.onSurface),
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'tr_local_fd4458'.tr(),
          onPressed: _loadData,
        ),
        IconButton(
          icon: const Icon(Icons.print),
          tooltip: 'tr_local_4dcd32'.tr(),
          onPressed: _navigateToPrint,
        ),
        IconButton(
          icon: const Icon(Icons.share),
          tooltip: 'tr_local_aa395a'.tr(),
          onPressed: _sharePayment,
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildTopBanner(bool isDark, Color themeColor) {
    final isReceipt = _payment?.isReceipt ?? true;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: 1),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                shape: BoxShape.circle),
            child: Icon(isReceipt ? Icons.task_alt : Icons.payment,
                color: Theme.of(context).colorScheme.onSurfaceVariant, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isReceipt
                      ? 'tr_local_e17219'.tr()
                      : 'tr_local_8b85c0'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                      fontSize: 14,
                      fontWeight: FontWeight.bold),
                ),
                Text(
                  'tr_local_75b252'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                      fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions(bool isDark, bool canEdit, Color themeColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
            top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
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
            Expanded(
              child: ElevatedButton.icon(
                icon: const Icon(Icons.print, size: 18),
                label: Text('print_receipt'.tr(),
                    style:
                        const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  foregroundColor: Theme.of(context).colorScheme.onSurface,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _navigateToPrint,
              ),
            ),
            if (canEdit) ...[
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit, size: 18),
                  label: Text('_pdf_dynamic_label_0176'.tr(),
                      style:
                          const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.onSurface,
                    side: BorderSide(color: Theme.of(context).colorScheme.outline, width: 1.2),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _navigateToEdit,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMainInfoCard(
      bool isDark, SettingsProvider settings, Color themeColor) {
    if (_payment == null) return const SizedBox.shrink();

    final partyName = _party?.displayName ?? 'not_specified'.tr();

    return _buildSectionCard(
      isDark: isDark,
      title: 'lbl_بيانات_المدفوعات_الأساسية'.tr(),
      icon: Icons.payments,
      themeColor: themeColor,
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
                    'tr_local_ac40b9'.tr(),
                    style: TextStyle(
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                        fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${settings.formatMoney(_payment!.amount)} ${_payment!.currencyCode ?? settings.displayCurrencyCode}',
                    style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: themeColor),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: themeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  _payment!.paymentTypeName,
                  style: TextStyle(
                      color: themeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                  child: _buildInfoItem(isDark, 'paymentNumber'.tr(),
                      _payment!.paymentNumber, Icons.numbers)),
              Expanded(
                  child: _buildInfoItem(
                      isDark,
                      '_pdf_dynamic_label_0060'.tr(),
                      _formatDate(_payment!.paymentDate),
                      Icons.calendar_today)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildInfoItem(
                        isDark, 'tr_local_33e459'.tr(), partyName, Icons.business),
                    if (_party != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, right: 26),
                        child: Text(
                          'current_party_balance_label'.tr(args: [NumberFormat('#,##0.00').format(_partyBalance.abs()), _partyBalance > 0 ? (_party!.isSupplier ? '_pdf_fragment_0127'.tr() : '_pdf_dynamic_label_0319'.tr()) : (_party!.isSupplier ? '_pdf_dynamic_label_0319'.tr() : '_pdf_fragment_0127'.tr())]),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color:
                                _partyBalance > 0 ? Colors.green : Colors.red,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildInfoItem(
                  isDark,
                  'tr_local_a602bb'.tr(),
                  _payment!.paymentMethodName,
                  _payment!.paymentMethodIcon,
                ),
              ),
              Expanded(
                child: _buildInfoItem(
                  isDark,
                  'tr_local_a3adb6'.tr(),
                  _payment!.referenceNumber?.isNotEmpty == true
                      ? _payment!.referenceNumber!
                      : '-',
                  Icons.tag,
                ),
              ),
            ],
          ),
          if (_payment!.bankName?.isNotEmpty == true) ...[
            const SizedBox(height: 16),
            _buildInfoItem(isDark, 'tr_local_4ca6d5'.tr(),
                _payment!.bankName!, Icons.account_balance),
          ],
          if (_payment!.notes != null && _payment!.notes!.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'tr_local_aff4ab'.tr(),
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: isDark ? Colors.grey[400] : Colors.grey[700]),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF2C2C2C) : Colors.grey[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: isDark ? Colors.grey[800]! : Colors.grey[200]!),
              ),
              child: Text(
                _payment!.notes!,
                style: TextStyle(
                    color: isDark ? Colors.white70 : Colors.black87,
                    height: 1.5,
                    fontSize: 13),
              ),
            ),
          ]
        ],
      ),
    );
  }

  Widget _buildInfoItem(
      bool isDark, String label, String value, IconData icon) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Colors.grey[500]),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(color: Colors.grey[500], fontSize: 11)),
              const SizedBox(height: 3),
              Text(
                value,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccountingPreviewTable(bool isDark) {
    if (_payment == null || _payment!.partyId == null) {
      return const SizedBox.shrink();
    }

    final partyAccount = _party?.displayName ?? '_pdf_dynamic_label_0062'.tr();
    final paymentAccount = _payment!.paymentMethod == PaymentModel.methodCash
        ? 'filter_cash_box'.tr()
        : '_pdf_dynamic_label_0058'.tr();

    final debitAccount = _payment!.isReceipt ? paymentAccount : partyAccount;
    final creditAccount = _payment!.isReceipt ? partyAccount : paymentAccount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('lbl_الأثر_المحاسبي_الفعلي_القيد_الآلي_ل'.tr(),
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
                  label: Text('_pdf_dynamic_label_0066'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12))),
              DataColumn(
                  label: Text('_pdf_dynamic_label_0319'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12))),
              DataColumn(
                  label: Text('_pdf_fragment_0127'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12))),
            ],
            rows: [
              DataRow(cells: [
                DataCell(Text(debitAccount,
                    style: const TextStyle(
                        fontWeight: FontWeight.w500, fontSize: 12))),
                DataCell(Text(NumberFormat('#,##0.00').format(_payment!.amount),
                    style: const TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                        fontSize: 12))),
                const DataCell(Text('-', style: TextStyle(fontSize: 12))),
              ]),
              DataRow(cells: [
                DataCell(Text(creditAccount,
                    style: const TextStyle(
                        fontWeight: FontWeight.w500, fontSize: 12))),
                const DataCell(Text('-', style: TextStyle(fontSize: 12))),
                DataCell(Text(NumberFormat('#,##0.00').format(_payment!.amount),
                    style: const TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                        fontSize: 12))),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSidebarSettings(bool isDark, bool canEdit, Color themeColor) {
    if (_payment == null) return const SizedBox.shrink();

    return _buildSectionCard(
      isDark: isDark,
      title: 'lbl_معلومات_النظام_والتوجيه'.tr(),
      icon: Icons.tune,
      themeColor: themeColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSidebarItem('tr_local_e42956'.tr(),
              _formatDate(_payment!.createdAt), Icons.access_time, isDark),
          const Divider(height: 20),
          _buildSidebarItem(
              'lbl_الصندوق_المالي'.tr(),
              _payment!.cashBoxId != null ? 'cash_box_selected'.tr() : 'tr_local_54e8f5'.tr(),
              Icons.account_balance_wallet,
              isDark),
          const Divider(height: 20),
          _buildSidebarItem(
              'filter_report_period'.tr(),
              _payment!.periodId != null ? 'tr_local_60656d'.tr() : 'tr_local_668b1a'.tr(),
              Icons.calendar_month,
              isDark),
          if (_payment!.costCenterId != null) ...[
            const Divider(height: 20),
            _buildSidebarItem('filter_cost_center'.tr(), 'tr_local_e5f688'.tr(),
                Icons.account_tree, isDark),
          ],
        ],
      ),
    );
  }

  Widget _buildSidebarItem(
      String title, String value, IconData icon, bool isDark) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.grey[500]),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(fontSize: 11, color: Colors.grey[500])),
              const SizedBox(height: 3),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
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
    required Color themeColor,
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
              Icon(icon, color: themeColor, size: 20),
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
