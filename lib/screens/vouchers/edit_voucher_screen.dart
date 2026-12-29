// lib/screens/vouchers/edit_voucher_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';

import '../../providers/permission_provider.dart';
import '../../services/voucher_service.dart';
import '../../models/receipt_voucher_model.dart';
import '../../models/payment_voucher_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';

import 'package:easy_localization/easy_localization.dart';
class EditVoucherScreen extends StatefulWidget {
  final String voucherId;
  final bool isReceipt;

  const EditVoucherScreen({
    super.key,
    required this.voucherId,
    required this.isReceipt,
  });

  @override
  State<EditVoucherScreen> createState() => _EditVoucherScreenState();
}

class _EditVoucherScreenState extends State<EditVoucherScreen> {
  final _formKey = GlobalKey<FormState>();

  final VoucherService _voucherService = VoucherService();

  final TextEditingController _amountController = TextEditingController();

  final TextEditingController _referenceController = TextEditingController();

  final TextEditingController _bankNameController = TextEditingController();

  final TextEditingController _notesController = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;

  String? _error;

  ReceiptVoucherModel? _receiptVoucher;
  PaymentVoucherModel? _paymentVoucher;

  DateTime _selectedDate = DateTime.now();
  String _paymentMethod = 'cash';

  // ============================================================
  // ✅ Dynamic Theme (من ThemeHelper)
  // ============================================================

  Color get _themeColor => ThemeHelper.primaryColor;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  Color get _surfaceColor =>
      _isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard;

  Color get _backgroundColor =>
      _isDark ? ThemeHelper.darkBackground : ThemeHelper.lightBackground;

  Color get _borderColor =>
      _isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

  Color get _primaryTextColor =>
      _isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);

  Color get _secondaryTextColor =>
      _isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

  Color get _inputColor =>
      _isDark ? ThemeHelper.darkBackground : const Color(0xFFF1F5F9);

  // ============================================================
  // Voucher Values
  // ============================================================

  dynamic get _voucher => widget.isReceipt ? _receiptVoucher : _paymentVoucher;

  String get _voucherNumber => _voucher?.voucherNumber ?? '-';

  String get _partyName => _voucher?.partyName ?? 'not_specified'.tr();

  String? get _partyId => _voucher?.partyId;

  String? get _branchId => _voucher?.branchId;

  String? get _periodId => _voucher?.periodId;

  String? get _cashBoxId => _voucher?.cashBoxId;

  String? get _costCenterId =>
      widget.isReceipt ? null : _paymentVoucher?.costCenterId;

  String get _currency => _voucher?.currency ?? 'YER';

  String get _status => _voucher?.status ?? '';

  // ============================================================
  // Lifecycle
  // ============================================================

  @override
  void initState() {
    super.initState();
    _loadVoucher();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    _bankNameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  // ============================================================
  // Load Voucher
  // ============================================================

  Future<void> _loadVoucher() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final Map<String, dynamic> result;

      if (widget.isReceipt) {
        result = await _voucherService.getReceiptVoucherWithBalance(
          widget.voucherId,
        );
      } else {
        result = await _voucherService.getPaymentVoucherWithBalance(
          widget.voucherId,
        );
      }

      if (result['exists'] != true || result['voucher'] == null) {
        throw Exception(
          result['error'] ?? 'voucher_not_found'.tr(),
        );
      }

      if (!mounted) return;

      if (widget.isReceipt) {
        _receiptVoucher = result['voucher'] as ReceiptVoucherModel;
      } else {
        _paymentVoucher = result['voucher'] as PaymentVoucherModel;
      }

      final voucher = _voucher;

      _amountController.text = voucher.amount.toString();

      _referenceController.text = voucher.referenceNumber ?? '';

      _bankNameController.text = voucher.bankName ?? '';

      _notesController.text = voucher.notes ?? '';

      _selectedDate = voucher.date;

      _paymentMethod = voucher.paymentMethod ?? 'cash';

      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = ThemeHelper.getErrorMessage(e);
        _isLoading = false;
      });
    }
  }

  // ============================================================
  // Save Voucher
  // ============================================================

  Future<void> _saveVoucher() async {
    if (_isSaving || _voucher == null) {
      return;
    }

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_status == 'posted') {
      _showSnackBar(
        '${'tr_local_dd7d2b'.tr()} ${'tr_local_1a2954'.tr()}',
        ThemeHelper.warningColor,
      );
      return;
    }

    final partyId = _partyId;
    final branchId = _branchId;

    if (partyId == null || partyId.isEmpty) {
      _showSnackBar(
        'tr_local_74f579'.tr(),
        ThemeHelper.errorColor,
      );
      return;
    }

    if (branchId == null || branchId.isEmpty) {
      _showSnackBar(
        'tr_local_9ab1bc'.tr(),
        ThemeHelper.errorColor,
      );
      return;
    }

    final amount = double.tryParse(_amountController.text.trim()) ?? 0;

    setState(() {
      _isSaving = true;
    });

    try {
      bool success;

      if (widget.isReceipt) {
        success = await _voucherService.updateReceiptVoucher(
          id: widget.voucherId,
          expectedVersion: _receiptVoucher!.documentVersion,
          date: _selectedDate,
          branchId: branchId,
          partyId: partyId,
          partyName: _partyName,
          amount: amount,
          paymentMethod: _paymentMethod,
          referenceNumber: _referenceController.text.trim().isEmpty
              ? null
              : _referenceController.text.trim(),
          bankName: _bankNameController.text.trim().isEmpty
              ? null
              : _bankNameController.text.trim(),
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          currency: _currency,
          periodId: _periodId,
          cashBoxId: _cashBoxId,
          costCenterId: null,
        );
      } else {
        success = await _voucherService.updatePaymentVoucher(
          id: widget.voucherId,
          expectedVersion: _paymentVoucher!.documentVersion,
          date: _selectedDate,
          branchId: branchId,
          partyId: partyId,
          partyName: _partyName,
          amount: amount,
          paymentMethod: _paymentMethod,
          referenceNumber: _referenceController.text.trim().isEmpty
              ? null
              : _referenceController.text.trim(),
          bankName: _bankNameController.text.trim().isEmpty
              ? null
              : _bankNameController.text.trim(),
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          currency: _currency,
          periodId: _periodId,
          cashBoxId: _cashBoxId,
          costCenterId: _costCenterId,
        );
      }

      if (!mounted) return;

      if (!success) {
        throw Exception(
          _status == 'posted'
              ? 'tr_local_3fd906'.tr()
              : 'tr_local_6bba91'.tr(),
        );
      }

      _showSnackBar(
        'tr_local_142715'.tr(),
        ThemeHelper.successColor,
      );

      final workspace = WorkspaceNavigationScope.maybeOf(context);
      if (workspace != null) {
        workspace.closeCurrentPage();
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (!mounted) return;

      _showSnackBar(
        ThemeHelper.getErrorMessage(e),
        ThemeHelper.errorColor,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // ============================================================
  // Date
  // ============================================================

  Future<void> _selectDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );

    if (date == null || !mounted) return;

    setState(() {
      _selectedDate = date;
    });
  }

  String _formatDate(DateTime date) {
    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // SnackBar
  // ============================================================

  void _showSnackBar(
    String message,
    Color color,
  ) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ============================================================
  // Build
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final permissionProvider = context.watch<PermissionProvider>();

    final permissionKey =
        widget.isReceipt ? 'receipt_vouchers.edit' : 'payment_vouchers.edit';

    final canEdit = permissionProvider.hasPermission(permissionKey) ||
        permissionProvider.isAdmin;

    if (!canEdit) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            widget.isReceipt ? 'edit_receipt_voucher'.tr() : 'tr_local_c47230'.tr(),
          ),
          backgroundColor: _themeColor,
          foregroundColor: Colors.white,
        ),
        body: _buildNoPermission(),
      );
    }

    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: _buildAppBar(),
      body: ResponsivePageContent(child: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                color: _themeColor,
              ),
            )
          : _error != null
              ? _buildError()
              : _buildContent()),
      bottomNavigationBar: !_isLoading && _error == null && _voucher != null
          ? _buildBottomBar()
          : null,
    );
  }

  // ============================================================
  // AppBar
  // ============================================================

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: Text(
        widget.isReceipt ? 'edit_receipt_voucher'.tr() : 'tr_local_c47230'.tr(),
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      centerTitle: false,
      foregroundColor: Colors.white,
      backgroundColor: _themeColor,
      elevation: 0,
      scrolledUnderElevation: 0,
      iconTheme: const IconThemeData(
        color: Colors.white,
      ),
      flexibleSpace: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              _themeColor,
              Color.lerp(
                    _themeColor,
                    Colors.black,
                    0.12,
                  ) ??
                  _themeColor,
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // Content
  // ============================================================

  Widget _buildContent() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 850,
        ),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_status == 'posted') ...[
                _buildPostedWarning(),
                const SizedBox(height: 16),
              ],
              _buildVoucherInfo(),
              const SizedBox(height: 16),
              _buildAmountSection(),
              const SizedBox(height: 16),
              _buildPaymentSection(),
              const SizedBox(height: 16),
              _buildNotesSection(),
              const SizedBox(height: 100),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // Posted Warning
  // ============================================================

  Widget _buildPostedWarning() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ThemeHelper.warningColor.withValues(
          alpha: 0.10,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: ThemeHelper.warningColor.withValues(
            alpha: 0.30,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.lock_outline_rounded,
            color: ThemeHelper.warningColor,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${'tr_local_6fe3dc'.tr()} ${'tr_local_71ecca'.tr()}',
              style: const TextStyle(
                color: ThemeHelper.warningColor,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Voucher Information
  // ============================================================

  Widget _buildVoucherInfo() {
    return _buildSectionCard(
      title: 'tr_local_6ed71c'.tr(),
      icon: Icons.receipt_long_rounded,
      child: Column(
        children: [
          _buildInfoRow(
            '_pdf_dynamic_label_0237'.tr(),
            _voucherNumber,
            Icons.tag_rounded,
          ),
          _divider(),
          _buildInfoRow(
            widget.isReceipt ? 'payer_entity_label'.tr() : 'tr_local_a312b3'.tr(),
            _partyName,
            Icons.person_outline_rounded,
          ),
          _divider(),
          _buildInfoRow(
            '_pdf_dynamic_label_0099'.tr(),
            _currency,
            Icons.currency_exchange_rounded,
          ),
          if (_cashBoxId != null) ...[
            _divider(),
            _buildInfoRow(
              'filter_cash_box'.tr(),
              _cashBoxId!,
              Icons.account_balance_wallet_rounded,
            ),
          ],
        ],
      ),
    );
  }

  Widget _divider() {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 12,
      ),
      child: Divider(
        height: 1,
        color: _borderColor,
      ),
    );
  }

  Widget _buildInfoRow(
    String label,
    String value,
    IconData icon,
  ) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: _themeColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            icon,
            color: _themeColor,
            size: 18,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: _secondaryTextColor,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: TextStyle(
                  color: _primaryTextColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // Amount / Date
  // ============================================================

  Widget _buildAmountSection() {
    return _buildSectionCard(
      title: 'tr_local_a7cef3'.tr(),
      icon: Icons.payments_rounded,
      child: Column(
        children: [
          TextFormField(
            controller: _amountController,
            enabled: _status != 'posted',
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            style: TextStyle(
              color: _themeColor,
              fontSize: 25,
              fontWeight: FontWeight.w700,
            ),
            decoration: _inputDecoration(
              '_pdf_dynamic_label_0124'.tr(),
              Icons.payments_rounded,
            ).copyWith(
              suffixText: _currency,
            ),
            validator: (value) {
              final amount = double.tryParse(value ?? '') ?? 0;

              if (amount <= 0) {
                return 'tr_local_17b03f'.tr();
              }

              return null;
            },
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: _status == 'posted' ? null : _selectDate,
            borderRadius: BorderRadius.circular(16),
            child: InputDecorator(
              decoration: _inputDecoration(
                'voucherDate'.tr(),
                Icons.calendar_today_rounded,
              ),
              child: Text(
                _formatDate(_selectedDate),
                style: TextStyle(
                  color: _primaryTextColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Payment Method
  // ============================================================

  Widget _buildPaymentSection() {
    return _buildSectionCard(
      title: widget.isReceipt ? 'tr_local_df3035'.tr() : '_pdf_dynamic_label_0266'.tr(),
      icon: Icons.account_balance_wallet_rounded,
      child: Column(
        children: [
          DropdownButtonFormField<String>(
            initialValue: _paymentMethod,
            isExpanded: true,
            decoration: _inputDecoration(
              widget.isReceipt ? 'tr_local_df3035'.tr() : '_pdf_dynamic_label_0266'.tr(),
              Icons.account_balance_rounded,
            ),
            dropdownColor: _surfaceColor,
            items: [
              DropdownMenuItem<String>(
                value: 'cash',
                child: Text(
                  'cash_cashbox'.tr(),
                ),
              ),
              DropdownMenuItem<String>(
                value: 'bank',
                child: Text(
                  'bank_cheque'.tr(),
                ),
              ),
            ],
            onChanged: _status == 'posted'
                ? null
                : (value) {
                    if (value == null) return;

                    setState(() {
                      _paymentMethod = value;
                    });
                  },
          ),
          if (_paymentMethod == 'bank') ...[
            const SizedBox(height: 14),
            TextFormField(
              controller: _referenceController,
              enabled: _status != 'posted',
              decoration: _inputDecoration(
                'tr_local_c4f073'.tr(),
                Icons.tag_rounded,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _bankNameController,
              enabled: _status != 'posted',
              decoration: _inputDecoration(
                'bankName'.tr(),
                Icons.account_balance_rounded,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // Notes
  // ============================================================

  Widget _buildNotesSection() {
    return _buildSectionCard(
      title: 'notes_and_statement'.tr(),
      icon: Icons.notes_rounded,
      child: TextFormField(
        controller: _notesController,
        enabled: _status != 'posted',
        minLines: 3,
        maxLines: 6,
        decoration: _inputDecoration(
          '_pdf_dynamic_label_0059'.tr(),
          null,
        ),
      ),
    );
  }

  // ============================================================
  // Section Card
  // ============================================================

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _surfaceColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _borderColor,
          width: 0.8,
        ),
        boxShadow: _isDark ? null : ThemeHelper.defaultShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _themeColor.withValues(
                    alpha: 0.10,
                  ),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  icon,
                  color: _themeColor,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: _primaryTextColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    );
  }

  // ============================================================
  // Input Decoration
  // ============================================================

  InputDecoration _inputDecoration(
    String label,
    IconData? icon,
  ) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        color: _secondaryTextColor,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      prefixIcon: icon == null
          ? null
          : Icon(
              icon,
              color: _secondaryTextColor,
              size: 18,
            ),
      filled: true,
      fillColor: _inputColor,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 15,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: _borderColor,
          width: 1,
        ),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: _borderColor,
          width: 1,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: _themeColor,
          width: 2,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: ThemeHelper.errorColor,
          width: 1.5,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: ThemeHelper.errorColor,
          width: 2,
        ),
      ),
    );
  }

  // ============================================================
  // Bottom Bar
  // ============================================================

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: _surfaceColor,
        border: Border(
          top: BorderSide(
            color: _borderColor,
            width: 0.8,
          ),
        ),
        boxShadow: _isDark ? null : ThemeHelper.defaultShadow,
      ),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed:
                        _isSaving || _status == 'posted' ? null : _saveVoucher,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 19,
                            height: 19,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(
                            Icons.save_rounded,
                          ),
                    label: Text(
                      _status == 'posted'
                          ? 'tr_local_787b6c'.tr()
                          : _isSaving
                              ? 'tr_local_c41cc0'.tr()
                              : 'tr_local_91d6db'.tr(),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _themeColor,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                    ),
                    label: Text('unlink'.tr()),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _themeColor,
                      side: BorderSide(color: _themeColor, width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // Error
  // ============================================================

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: ThemeHelper.errorColor.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: ThemeHelper.errorColor,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _error ?? 'tr_local_201cac'.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _primaryTextColor,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 210,
              child: ElevatedButton.icon(
                onPressed: _loadVoucher,
                icon: const Icon(
                  Icons.refresh_rounded,
                ),
                label: Text(
                  'retry'.tr(),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _themeColor,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // Permission
  // ============================================================

  Widget _buildNoPermission() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: ThemeHelper.errorColor.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lock_outline_rounded,
                size: 38,
                color: ThemeHelper.errorColor,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'tr_local_54f3de'.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _primaryTextColor,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
