// lib/screens/subscriptions/subscription_checkout_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/subscription_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../utils/theme_helper.dart';

class SubscriptionCheckoutScreen extends StatefulWidget {
  final String planId;
  final String planName;
  final double planPrice;
  final String planType;
  final int trialDays;

  const SubscriptionCheckoutScreen({
    super.key,
    required this.planId,
    required this.planName,
    required this.planPrice,
    required this.planType,
    this.trialDays = 0,
  });

  @override
  State<SubscriptionCheckoutScreen> createState() =>
      _SubscriptionCheckoutScreenState();
}

class _SubscriptionCheckoutScreenState extends State<SubscriptionCheckoutScreen>
    with WidgetsBindingObserver {
  final _walletAccountController = TextEditingController();
  final _senderNameController = TextEditingController();
  final _senderPhoneController = TextEditingController();
  final _transactionRefController = TextEditingController();
  final _notesController = TextEditingController();

  String _selectedWalletType = 'one_cash';
  bool _isProcessing = false;
  bool _isTrial = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _walletAccountController.dispose();
    _senderNameController.dispose();
    _senderPhoneController.dispose();
    _transactionRefController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  Future<void> _submitWalletRequest() async {
    if (_walletAccountController.text.isEmpty) {
      _showError('wallet_account_required'.tr());
      return;
    }
    if (_senderNameController.text.isEmpty) {
      _showError('sender_name_required'.tr());
      return;
    }
    if (_senderPhoneController.text.isEmpty) {
      _showError('phone_number_required'.tr());
      return;
    }
    if (_transactionRefController.text.isEmpty) {
      _showError('transaction_number_required'.tr());
      return;
    }

    setState(() => _isProcessing = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final provider =
          Provider.of<SubscriptionProvider>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;
      final userId = authService.currentUser?.id;

      if (companyId == null || userId == null) {
        _showError('user_data_incomplete'.tr());
        return;
      }

      if (_isTrial) {
        final success = await provider.startTrial(
          companyId: companyId,
          planId: widget.planId,
          userId: userId,
        );

        if (mounted) {
          setState(() => _isProcessing = false);
          if (success) {
            _showSuccessDialog(
              'trial_started'.tr(),
              'trial_started_message'.tr(args: [widget.trialDays.toString()]),
            );
          } else {
            _showError(provider.error ?? 'trial_start_failed'.tr());
          }
        }
        return;
      }

      final success = await provider.requestWalletSubscription(
        companyId: companyId,
        planId: widget.planId,
        userId: userId,
        walletAccountId: _walletAccountController.text,
        senderName: _senderNameController.text,
        senderPhone: _senderPhoneController.text,
        transactionReference: _transactionRefController.text,
        notes: _notesController.text.isNotEmpty ? _notesController.text : null,
      );

      if (mounted) {
        setState(() => _isProcessing = false);
        if (success) {
          _showSuccessDialog(
            'subscription_request_sent'.tr(),
            'subscription_request_review'.tr(),
          );
        } else {
          _showError(provider.error ?? 'request_failed'.tr());
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        _showError(e.toString());
      }
    }
  }

  void _showSuccessDialog(String title, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: Colors.green, size: 60),
        title: Text(title, textAlign: TextAlign.center),
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
              child: Text('ok'.tr()),
            ),
          ),
        ],
      ),
    );
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('checkout'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        // ✅ عرض العملة في AppBar
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ============================================================
            // 📋 ملخص الخطة
            // ============================================================
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _getPlanIcon(),
                        size: 32,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.planName,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.planType,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // ✅ استخدام formatMoney
                        Text(
                          settings.formatMoney(widget.planPrice),
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: primaryColor,
                          ),
                        ),
                        if (widget.trialDays > 0) ...[
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.shade100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${'trial_days'.tr()} ${widget.trialDays}',
                              style: TextStyle(
                                color: Colors.green.shade800,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // ============================================================
            // 🔄 خيار: تجربة مجانية
            // ============================================================
            if (widget.trialDays > 0) ...[
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: _isTrial ? Colors.green : Colors.grey.shade300,
                    width: 2,
                  ),
                ),
                child: SwitchListTile(
                  title: Text('start_free_trial'.tr()),
                  subtitle: Text(
                    'free_trial_days'.tr(args: [widget.trialDays.toString()]),
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                  value: _isTrial,
                  onChanged: (value) {
                    setState(() {
                      _isTrial = value;
                      if (value) {
                        _senderNameController.text = 'trial_user'.tr();
                        _transactionRefController.text =
                            'TRIAL-${DateTime.now().millisecondsSinceEpoch}';
                      }
                    });
                  },
                  activeThumbColor: Colors.green,
                ),
              ),
              const SizedBox(height: 16),
              if (_isTrial)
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
                          'trial_info'.tr(),
                          style: TextStyle(
                            color: Colors.blue.shade700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
            ],

            // ============================================================
            // 💳 بيانات الدفع
            // ============================================================
            if (!_isTrial) ...[
              Text(
                'wallet_payment_data'.tr(),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'enter_wallet_transfer_data'.tr(),
                style: TextStyle(color: Colors.grey[600]),
              ),
              const SizedBox(height: 16),

              // ✅ إصلاح: إزالة const من items واستخدام List.generate
              DropdownButtonFormField<String>(
                decoration: InputDecoration(
                  labelText: 'wallet_type'.tr(),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.account_balance_wallet),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                ),
                initialValue: _selectedWalletType,
                items: [
                  DropdownMenuItem(
                    value: 'one_cash',
                    child: Text('wallet_payment_one_cash'.tr()),
                  ),
                  DropdownMenuItem(
                    value: 'jeeb',
                    child: Text('wallet_payment_jeeb'.tr()),
                  ),
                                    DropdownMenuItem(
                    value: 'other',
                    child: Text('other'.tr()),
                  ),
                ],
                onChanged: (value) =>
                    setState(() => _selectedWalletType = value!),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _walletAccountController,
                decoration: InputDecoration(
                  labelText: '${'wallet_account_number'.tr()} *',
                  hintText: 'wallet_account_hint'.tr(),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.numbers),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _senderNameController,
                decoration: InputDecoration(
                  labelText: '${'sender_name'.tr()} *',
                  hintText: 'sender_name_hint'.tr(),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.person),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _senderPhoneController,
                decoration: InputDecoration(
                  labelText: '${'phone_number'.tr()} *',
                  hintText: 'phone_hint'.tr(),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.phone),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                ),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _transactionRefController,
                decoration: InputDecoration(
                  labelText: '${'transaction_number'.tr()} *',
                  hintText: 'transaction_ref_hint'.tr(),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.receipt_long),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _notesController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: '${'notes'.tr()} (${'optional'.tr()})',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.note),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                ),
              ),
              const SizedBox(height: 16),

              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.orange.shade700),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'review_time_info'.tr(),
                        style: TextStyle(
                          color: Colors.orange.shade700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),

            // ============================================================
            // 🚀 زر التأكيد
            // ============================================================
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _isProcessing ? null : _submitWalletRequest,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isTrial ? Colors.green : primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 2,
                ),
                child: _isProcessing
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(
                        _isTrial
                            ? 'start_free_trial'.tr()
                            : 'send_subscription_request'.tr(),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),

            const SizedBox(height: 12),

            Center(
              child: TextButton(
                onPressed: _isProcessing ? null : () => Navigator.pop(context),
                child: Text('back'.tr()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getPlanIcon() {
    final planName = widget.planName.toLowerCase();
    if (planName.contains('tr_local_23f60d'.tr()) || planName.contains('bronze')) {
      return Icons.workspace_premium;
    } else if (planName.contains('tr_local_811d41'.tr()) || planName.contains('silver')) {
      return Icons.workspace_premium;
    } else if (planName.contains('tr_local_8403da'.tr()) || planName.contains('gold')) {
      return Icons.workspace_premium;
    } else if (planName.contains('tr_local_62bbaa'.tr()) || planName.contains('diamond')) {
      return Icons.diamond;
    }
    return Icons.auto_awesome;
  }
}
