// lib/screens/settings/payment_transactions_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/payment_transaction_service.dart';
import '../../models/payment_transaction_model.dart';
import '../../utils/theme_helper.dart';

class PaymentTransactionsScreen extends StatefulWidget {
  const PaymentTransactionsScreen({super.key});

  @override
  State<PaymentTransactionsScreen> createState() =>
      _PaymentTransactionsScreenState();
}

class _PaymentTransactionsScreenState extends State<PaymentTransactionsScreen> {
  List<PaymentTransactionModel> _transactions = [];
  List<PaymentTransactionModel> _filteredTransactions = [];
  bool _isLoading = true;  String? _error;
  String _searchQuery = '';
  String _selectedStatus = 'all';
  String _selectedMethod = 'all';

  final PaymentTransactionService _transactionService =
      PaymentTransactionService();

  final List<String> _statuses = [
    'all',
    PaymentTransactionModel.statusPending,
    PaymentTransactionModel.statusSuccess,
    PaymentTransactionModel.statusFailed,
    PaymentTransactionModel.statusRefunded
  ];
  final List<String> _methods = [
    'all',
    PaymentTransactionModel.methodCash,
    PaymentTransactionModel.methodCard,
    PaymentTransactionModel.methodBankTransfer,
    PaymentTransactionModel.methodMobileWallet
  ];

  String _getStatusDisplayName(String status) {
    switch (status) {
      case PaymentTransactionModel.statusPending:
        return 'pending'.tr();
      case PaymentTransactionModel.statusSuccess:
        return 'success'.tr();
      case PaymentTransactionModel.statusFailed:
        return 'failed'.tr();
      case PaymentTransactionModel.statusRefunded:
        return 'refunded'.tr();
      default:
        return status;
    }
  }

  String _getMethodDisplayName(String method) {
    switch (method) {
      case PaymentTransactionModel.methodCash:
        return 'cash'.tr();
      case PaymentTransactionModel.methodCard:
        return 'credit_card'.tr();
      case PaymentTransactionModel.methodBankTransfer:
        return 'bank_transfer'.tr();
      case PaymentTransactionModel.methodMobileWallet:
        return 'mobile_wallet'.tr();
      default:
        return method;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadTransactions();
  }

  Future<void> _loadTransactions() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final transactions =
            await _transactionService.getPaymentTransactions(companyId);
        setState(() {
          _transactions = transactions;
          _filteredTransactions = transactions;
        });
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() {
        _isLoading = false;      });
    }
  }

  Future<void> _refreshData() async {    await _loadTransactions();
  }

  void _applyFilters() {
    setState(() {
      _filteredTransactions = _transactions.where((t) {
        if (_selectedStatus != 'all' && t.status != _selectedStatus) {
          return false;
        }
        if (_selectedMethod != 'all' && t.paymentMethod != _selectedMethod) {
          return false;
        }
        if (_searchQuery.isNotEmpty) {
          return t.transactionNumber
                  .toLowerCase()
                  .contains(_searchQuery.toLowerCase()) ||
              t.paymentMethodName.contains(_searchQuery);
        }
        return true;
      }).toList();
    });
  }

  void _showTransactionDetails(PaymentTransactionModel transaction) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(children: [
          Icon(transaction.paymentMethodIcon, color: transaction.statusColor),
          const SizedBox(width: 8),
          Text('transaction_details'.tr())
        ]),
        content: SingleChildScrollView(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDetailRow(
                    'transaction_number'.tr(), transaction.transactionNumber),
                _buildDetailRow(
                    'date'.tr(), _formatDateTime(transaction.transactionDate)),
                _buildDetailRow('amount'.tr(),
                    '${transaction.amount.toStringAsFixed(2)} ${transaction.currencyCode}'),
                _buildDetailRow(
                    'payment_method'.tr(), transaction.paymentMethodName),
                _buildDetailRow('status'.tr(), transaction.statusName,
                    valueColor: transaction.statusColor),
                if (transaction.cardLastFour != null)
                  _buildDetailRow('last_four_digits'.tr(),
                      '**** **** **** ${transaction.cardLastFour}'),
                if (transaction.cardBrand != null)
                  _buildDetailRow('card_brand'.tr(), transaction.cardBrand!),
                if (transaction.bankName != null)
                  _buildDetailRow('bank_name'.tr(), transaction.bankName!),
                if (transaction.transferReference != null)
                  _buildDetailRow('transfer_reference'.tr(),
                      transaction.transferReference!),
                if (transaction.walletProvider != null)
                  _buildDetailRow(
                      'wallet_provider'.tr(), transaction.walletProvider!),
                if (transaction.gatewayTransactionId != null)
                  _buildDetailRow(
                      'gateway_id'.tr(), transaction.gatewayTransactionId!),
                if (transaction.errorMessage != null)
                  _buildDetailRow(
                      'error_message'.tr(), transaction.errorMessage!,
                      valueColor: Colors.red),
              ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('close'.tr()))
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {Color? valueColor}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 100,
              child: Text(label,
                  style: const TextStyle(fontWeight: FontWeight.bold))),
          const SizedBox(width: 8),
          Expanded(child: Text(value, style: TextStyle(color: valueColor))),
        ]),
      );

  String _formatDateTime(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final pc = ThemeHelper.primaryColor;
    return Scaffold(
      appBar: AppBar(
          title: Text('payment_transactions'.tr()),
          centerTitle: true,
          backgroundColor: pc,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
                icon: Icon(Icons.filter_list, color: Theme.of(context).colorScheme.onSurfaceVariant),
                onPressed: () => _showFilterDialog(),
                tooltip: 'filter'.tr()),
            IconButton(
                icon: Icon(Icons.search, color: Theme.of(context).colorScheme.onSurfaceVariant),
                onPressed: () => _showSearchDialog(),
                tooltip: 'search'.tr()),
            IconButton(
                icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
                onPressed: _refreshData,
                tooltip: 'refresh'.tr()),
          ]),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildErrorWidget()
              : _transactions.isEmpty
                  ? _buildEmptyWidget()
                  : RefreshIndicator(
                      onRefresh: _refreshData, child: _buildTransactionsList()),
    );
  }

  Widget _buildErrorWidget() => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.error_outline, size: 64, color: Colors.red),
        const SizedBox(height: 16),
        Text(_error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 16),
        ElevatedButton(onPressed: _loadTransactions, child: Text('retry'.tr()))
      ]));
  Widget _buildEmptyWidget() => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.payment, size: 64, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(height: 16),
        Text('no_payment_transactions'.tr())
      ]));

  Widget _buildTransactionsList() => ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _filteredTransactions.length,
        itemBuilder: (context, index) {
          final t = _filteredTransactions[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            elevation: 2,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: InkWell(
              onTap: () => _showTransactionDetails(t),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                            color: t.statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12)),
                        child: Icon(t.paymentMethodIcon,
                            color: t.statusColor, size: 28)),
                    const SizedBox(width: 16),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(t.transactionNumber,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text(t.paymentMethodName,
                              style: TextStyle(
                                  fontSize: 12, color: t.statusColor)),
                          const SizedBox(height: 4),
                          Text(_formatDateTime(t.transactionDate),
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.grey)),
                        ])),
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                              '${t.amount.toStringAsFixed(2)} ${t.currencyCode}',
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                  color: t.statusColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12)),
                              child: Text(t.statusName,
                                  style: TextStyle(
                                      fontSize: 11, color: t.statusColor))),
                        ]),
                  ])),
            ),
          );
        },
      );

  void _showFilterDialog() => showDialog(
      context: context,
      builder: (context) => AlertDialog(
            title: Text('filter_transactions'.tr()),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                  initialValue: _selectedStatus,
                  decoration: InputDecoration(
                      labelText: 'status'.tr(),
                      border: const OutlineInputBorder()),
                  items: _statuses
                      .map((s) => DropdownMenuItem(
                          value: s,
                          child: Text(s == 'all'
                              ? 'all'.tr()
                              : _getStatusDisplayName(s))))
                      .toList(),
                  onChanged: (v) {
                    setState(() => _selectedStatus = v!);
                    _applyFilters();
                  }),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                  initialValue: _selectedMethod,
                  decoration: InputDecoration(
                      labelText: 'payment_method'.tr(),
                      border: const OutlineInputBorder()),
                  items: _methods
                      .map((m) => DropdownMenuItem(
                          value: m,
                          child: Text(m == 'all'
                              ? 'all'.tr()
                              : _getMethodDisplayName(m))))
                      .toList(),
                  onChanged: (v) {
                    setState(() => _selectedMethod = v!);
                    _applyFilters();
                  }),
            ]),
            actions: [
              TextButton(
                  onPressed: () {
                    setState(() {
                      _selectedStatus = 'all';
                      _selectedMethod = 'all';
                      _searchQuery = '';
                      _applyFilters();
                    });
                    Navigator.pop(context);
                  },
                  child: Text('clear_all'.tr())),
              ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('apply'.tr())),
            ],
          ));

  void _showSearchDialog() => showDialog(
      context: context,
      builder: (context) => AlertDialog(
            title: Text('search_transaction'.tr()),
            content: TextField(
                autofocus: true,
                decoration: InputDecoration(
                    hintText: 'search_by_transaction_number'.tr(),
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder()),
                onChanged: (v) {
                  setState(() => _searchQuery = v);
                  _applyFilters();
                }),
            actions: [
              TextButton(
                  onPressed: () {
                    setState(() => _searchQuery = '');
                    _applyFilters();
                    Navigator.pop(context);
                  },
                  child: Text('clear'.tr())),
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('close'.tr())),
            ],
          ));
}
