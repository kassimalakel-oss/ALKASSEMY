// lib/widgets/wallet_payment_dialog.dart
import 'package:material_ui/material_ui.dart';
import '../models/subscription_plan_model.dart';

import 'package:easy_localization/easy_localization.dart';
class WalletPaymentDialog extends StatefulWidget {
  final SubscriptionPlanModel plan;
  final String companyId;

  const WalletPaymentDialog({
    super.key,
    required this.plan,
    required this.companyId,
  });

  @override
  State<WalletPaymentDialog> createState() => _WalletPaymentDialogState();
}

class _WalletPaymentDialogState extends State<WalletPaymentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _senderNameController = TextEditingController();
  final _senderPhoneController = TextEditingController();
  final _transactionRefController = TextEditingController();
  final _notesController = TextEditingController();
  final _otherWalletController = TextEditingController();

  String? _selectedWalletType = 'one_cash';

  // ✅ أرقام المحافظ الثابتة
  static const Map<String, String> walletAccounts = {
    'one_cash': '182610463', // ✅ رقم حساب One Cash
    'jeeb': '8861297', // رقم حساب جيب
    'other': '', // سيطلب من المستخدم إدخاله
  };

  // ✅ أسماء المحافظ
  static final Map<String, String> walletNames = {
    'one_cash': 'One Cash',
    'jeeb': 'wallet_payment_jeeb'.tr(),
    'other': 'wallet_payment_other'.tr(),
  };

  String get _currentWalletAccount => walletAccounts[_selectedWalletType] ?? '';

  @override
  void dispose() {
    _senderNameController.dispose();
    _senderPhoneController.dispose();
    _transactionRefController.dispose();
    _notesController.dispose();
    _otherWalletController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: const EdgeInsets.all(24),
        constraints: const BoxConstraints(maxWidth: 400),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // العنوان
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: Colors.orange.shade100,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.account_balance_wallet,
                  size: 32,
                  color: Colors.orange.shade800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'wallet_payment'.tr(),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.orange.shade800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'wallet_payment_plan_label'.tr(namedArgs: {'plan': widget.plan.displayName}),
                style: TextStyle(color: Colors.grey[600]),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'wallet_payment_required_amount'.tr(),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '\$${widget.plan.price.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ✅ اختيار نوع المحفظة
              DropdownButtonFormField<String>(
                decoration: InputDecoration(
                  labelText: 'wallet_type'.tr(),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.account_balance_wallet),
                ),
                initialValue: _selectedWalletType,
                items: walletNames.entries.map((entry) {
                  return DropdownMenuItem(
                    value: entry.key,
                    child: Text(entry.value),
                  );
                }).toList(),
                onChanged: (value) =>
                    setState(() => _selectedWalletType = value),
                validator: (value) => value == null ? 'wallet_payment_choose_wallet'.tr() : null,
              ),
              const SizedBox(height: 12),

              // ✅ رقم حساب المحفظة (عرض فقط - ثابت)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.numbers, color: Colors.grey),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'wallet_account_number'.tr(),
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _selectedWalletType == 'other'
                                ? 'wallet_payment_enter_wallet_manually'.tr()
                                : _currentWalletAccount,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: _selectedWalletType == 'other'
                                  ? Colors.grey.shade600
                                  : Colors.black,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_selectedWalletType != 'other')
                      Icon(Icons.check_circle,
                          color: Colors.green.shade600, size: 20),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // ✅ حقل إدخال رقم المحفظة (يظهر فقط عند اختيار "أخرى")
              if (_selectedWalletType == 'other')
                TextFormField(
                  controller: _otherWalletController,
                  decoration: InputDecoration(
                    labelText: 'wallet_account_number'.tr(),
                    hintText: 'wallet_payment_enter_wallet_number_hint'.tr(),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.numbers),
                  ),
                  validator: (value) {
                    if (_selectedWalletType == 'other' &&
                        (value == null || value.isEmpty)) {
                      return 'wallet_payment_enter_account_number'.tr();
                    }
                    return null;
                  },
                ),
              const SizedBox(height: 12),

              // اسم المرسل
              TextFormField(
                controller: _senderNameController,
                decoration: InputDecoration(
                  labelText: 'sender_name'.tr(),
                  hintText: 'sender_name_hint'.tr(),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.person),
                ),
                validator: (value) => value!.isEmpty ? 'wallet_payment_enter_sender_name'.tr() : null,
              ),
              const SizedBox(height: 12),

              // رقم الجوال
              TextFormField(
                controller: _senderPhoneController,
                decoration: InputDecoration(
                  labelText: 'sender_phone'.tr(),
                  hintText: 'wallet_payment_mobile_example'.tr(),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.phone),
                ),
                keyboardType: TextInputType.phone,
                validator: (value) => value!.isEmpty ? 'wallet_payment_enter_mobile'.tr() : null,
              ),
              const SizedBox(height: 12),

              // رقم العملية
              TextFormField(
                controller: _transactionRefController,
                decoration: InputDecoration(
                  labelText: 'transaction_number'.tr(),
                  hintText: 'transaction_ref_hint'.tr(),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.receipt_long),
                ),
                validator: (value) =>
                    value!.isEmpty ? 'wallet_payment_enter_transaction_number'.tr() : null,
              ),
              const SizedBox(height: 12),

              // ملاحظات
              TextFormField(
                controller: _notesController,
                decoration: InputDecoration(
                  labelText: 'notes_optional'.tr(),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.note),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 16),

              // معلومات إرشادية
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.blue.shade700),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'wallet_payment_review_notice'.tr(),
                        style: TextStyle(
                          color: Colors.blue.shade700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // الأزرار
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text('unlink'.tr()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        foregroundColor: Colors.white,
                      ),
                      child: Text('wallet_payment_submit_request'.tr()),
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

  void _submit() {
    if (_formKey.currentState!.validate()) {
      String walletAccountId;

      if (_selectedWalletType == 'other') {
        walletAccountId = _otherWalletController.text;
      } else {
        walletAccountId = _currentWalletAccount;
      }

      Navigator.pop(context, {
        'walletAccountId': walletAccountId,
        'senderName': _senderNameController.text,
        'senderPhone': _senderPhoneController.text,
        'transactionReference': _transactionRefController.text,
        'notes': _notesController.text,
        'walletType': _selectedWalletType!,
      });
    }
  }
}
