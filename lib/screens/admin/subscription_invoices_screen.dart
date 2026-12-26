// lib/screens/admin/subscription_invoices_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import 'package:flutter/foundation.dart';
import '../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class SubscriptionInvoicesScreen extends StatefulWidget {
  const SubscriptionInvoicesScreen({super.key});

  @override
  State<SubscriptionInvoicesScreen> createState() =>
      _SubscriptionInvoicesScreenState();
}

class _SubscriptionInvoicesScreenState
    extends State<SubscriptionInvoicesScreen> {
  final SupabaseClient _supabase = SupabaseConfig.client;
  List<Map<String, dynamic>> _invoices = [];
  bool _isLoading = true;
  double _totalAmount = 0;
  double _pendingAmount = 0;
  double _approvedAmount = 0;
  double _rejectedAmount = 0;
  String _filterStatus = 'all'; // all, pending, approved, rejected

  @override
  void initState() {
    super.initState();
    _loadInvoices();
  }

  // ============================================================
  // 📊 تحميل الفواتير (من wallet_payments)
  // ============================================================
  Future<void> _loadInvoices() async {
    setState(() => _isLoading = true);
    try {
      // ✅ جلب جميع الدفعات من wallet_payments مع تفاصيلها
      final response = await _supabase.from('wallet_payments').select('''
            *,
            subscription:subscription_id(
              id,
              plan_id:plan_id(id, name_ar, display_name, price),
              status,
              start_date,
              end_date
            )
          ''').order('created_at', ascending: false);

      final companyIds = response
          .map((item) => item['company_id']?.toString())
          .whereType<String>()
          .toSet()
          .toList();
      final companyRows = companyIds.isEmpty
          ? <Map<String, dynamic>>[]
          : await _supabase
              .from('companies')
              .select('id, name, email, phone')
              .inFilter('id', companyIds);
      final companiesById = <String, Map<String, dynamic>>{
        for (final company in companyRows)
          company['id'].toString(): Map<String, dynamic>.from(company),
      };
      final invoices = response.map((item) {
        final invoice = Map<String, dynamic>.from(item);
        invoice['company'] = companiesById[invoice['company_id']?.toString()];
        return invoice;
      }).toList();

      double total = 0;
      double pending = 0;
      double approved = 0;
      double rejected = 0;

      for (var item in invoices) {
        final amount = (item['amount'] as num).toDouble();
        final status = item['status'] as String;
        total += amount;
        switch (status) {
          case 'pending':
            pending += amount;
            break;
          case 'approved':
            approved += amount;
            break;
          case 'rejected':
            rejected += amount;
            break;
        }
      }

      if (mounted) {
        setState(() {
          _invoices = invoices;
          _totalAmount = total;
          _pendingAmount = pending;
          _approvedAmount = approved;
          _rejectedAmount = rejected;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (kDebugMode) print('Error loading invoices: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ============================================================
  // 📋 تصفية الفواتير
  // ============================================================
  List<Map<String, dynamic>> get _filteredInvoices {
    if (_filterStatus == 'all') return _invoices;
    return _invoices.where((inv) => inv['status'] == _filterStatus).toList();
  }

  // ============================================================
  // 📄 عرض تفاصيل الفاتورة
  // ============================================================
  void _showInvoiceDetails(Map<String, dynamic> invoice) {
    final company = invoice['company'] as Map<String, dynamic>?;
    final subscription = invoice['subscription'] as Map<String, dynamic>?;
    final plan = subscription?['plan_id'] as Map<String, dynamic>?;
    final status = invoice['status'] as String;
    final amount = (invoice['amount'] as num).toDouble();
    final createdAt = invoice['created_at'] as String;
    final approvedAt = invoice['approved_at'] as String?;
    final transactionRef = invoice['transaction_reference']?.toString() ?? '-';
    final senderName = invoice['sender_name'] as String?;
    final senderPhone = invoice['sender_phone'] as String?;
    final notes = invoice['notes'] as String?;
    final rejectionReason = invoice['rejection_reason'] as String?;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(
              _getStatusIcon(status),
              color: _getStatusColor(status),
            ),
            const SizedBox(width: 8),
            Text('invoice_details'.tr()),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // الشركة
              _detailSection('tr_local_a81d73'.tr(), [
                '${'lbl_الاسم'.tr()}: ${company?['name'] ?? 'lbl_غير_معروف'.tr()}',
                '${'lbl_البريد'.tr()}: ${company?['email'] ?? 'lbl_غير_معروف'.tr()}',
                '${'lbl_الجوال'.tr()}: ${company?['phone'] ?? 'lbl_غير_معروف'.tr()}',
              ]),
              const Divider(),

              // الخطة
              _detailSection('tr_local_0bd24d'.tr(), [
                '${'lbl_الاسم'.tr()}: ${plan?['display_name'] ?? plan?['name_ar'] ?? 'lbl_غير_معروف'.tr()}',
                '${'lbl_السعر'.tr()}: ${plan?['price'] ?? 0} ${'lbl_ريال'.tr()}',
              ]),
              const Divider(),

              // الدفع
              _detailSection('tr_local_80adf1'.tr(), [
                '${'lbl_المبلغ'.tr()}: ${amount.toStringAsFixed(0)} ${'lbl_ريال'.tr()}',
                '${'lbl_رقم_العملية'.tr()}: $transactionRef',
                '${'lbl_المرسل'.tr()}: ${senderName ?? 'lbl_غير_معروف'.tr()}',
                '${'lbl_الجوال'.tr()}: ${senderPhone ?? 'lbl_غير_معروف'.tr()}',
                '${'lbl_التاريخ'.tr()}: ${_formatDate(createdAt)}',
                if (approvedAt != null)
                  '${'lbl_تاريخ_الموافقة'.tr()}: ${_formatDate(approvedAt)}',
                if (rejectionReason != null) '${'lbl_سبب_الرفض'.tr()}: $rejectionReason',
                if (notes != null) '${'lbl_ملاحظات'.tr()}: $notes',
              ]),
              const Divider(),

              // بيانات الإيصال مشتقة من سجل الدفع المعتمد نفسه.
              if (status == 'approved')
                _detailSection('tr_local_686959'.tr(), [
                  '${'lbl_رقم_الإيصال'.tr()}: $transactionRef',
                  '${'lbl_تاريخ_الإصدار'.tr()}: ${approvedAt != null ? _formatDate(approvedAt) : _formatDate(createdAt)}',
                ]),
              const Divider(),

              // حالة الاشتراك
              if (subscription != null)
                _detailSection('tr_local_5af8d9'.tr(), [
                  '${'lbl_الحالة'.tr()}: ${subscription['status'] ?? 'lbl_غير_معروف'.tr()}',
                  if (subscription['start_date'] != null)
                    '${'lbl_تاريخ_البداية'.tr()}: ${subscription['start_date']}',
                  if (subscription['end_date'] != null)
                    '${'lbl_تاريخ_الانتهاء'.tr()}: ${subscription['end_date']}',
                ]),

              // حالة الدفع
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _getStatusColor(status).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _getStatusColor(status).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(_getStatusIcon(status),
                        color: _getStatusColor(status)),
                    const SizedBox(width: 8),
                    Text(
                      '${'lbl_الحالة'.tr()}: ${_getStatusText(status)}',
                      style: TextStyle(
                        color: _getStatusColor(status),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('close'.tr()),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 🎨 دوال مساعدة
  // ============================================================

  Widget _detailSection(String title, List<String> lines) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        ...lines.map((line) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                line,
                style: const TextStyle(fontSize: 13),
              ),
            )),
      ],
    );
  }

  String _formatDate(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return dateStr;
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'pending':
        return Icons.pending;
      case 'approved':
        return Icons.check_circle;
      case 'rejected':
        return Icons.cancel;
      default:
        return Icons.info;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'pending':
        return 'pending_review'.tr();
      case 'approved':
        return 'tr_local_ef9a10'.tr();
      case 'rejected':
        return '_pdf_fragment_0169'.tr();
      default:
        return status;
    }
  }

  // ============================================================
  // 🎨 بناء الواجهة
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: isDark ? ThemeHelper.darkBackground : Colors.grey[50],
      appBar: AppBar(
        title: Text('subscription_invoices'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadInvoices,
            tooltip: 'update'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : Column(
              children: [
                // ============================================================
                // 📊 ملخص الإيرادات
                // ============================================================
                Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [primaryColor, ThemeHelper.secondaryColor],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _summaryItem(
                            '_pdf_dynamic_label_0271'.tr(),
                            '${_invoices.length}',
                            Icons.receipt,
                          ),
                          _summaryItem(
                            '_pdf_dynamic_label_0050'.tr(),
                            '\$${_totalAmount.toStringAsFixed(0)}',
                            Icons.monetization_on,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _summaryItemSmall(
                            '_pdf_dynamic_label_0330'.tr(),
                            '\$${_pendingAmount.toStringAsFixed(0)}',
                            Colors.orange,
                          ),
                          _summaryItemSmall(
                            'tr_local_19837e'.tr(),
                            '\$${_approvedAmount.toStringAsFixed(0)}',
                            Colors.green,
                          ),
                          _summaryItemSmall(
                            'rejected'.tr(),
                            '\$${_rejectedAmount.toStringAsFixed(0)}',
                            Colors.red,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // ============================================================
                // 🔍 فلتر الحالة
                // ============================================================
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Text(
                        'tr_local_c041ad'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 8),
                      _filterChip('allNotifications'.tr(), 'all', isDark),
                      _filterChip('_pdf_dynamic_label_0330'.tr(), 'pending', isDark),
                      _filterChip('tr_local_19837e'.tr(), 'approved', isDark),
                      _filterChip('rejected'.tr(), 'rejected', isDark),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // ============================================================
                // 📋 قائمة الفواتير
                // ============================================================
                Expanded(
                  child: _filteredInvoices.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.receipt_long,
                                size: 64,
                                color: Colors.grey[400],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'tr_local_d3beba'.tr(),
                                style: TextStyle(
                                  color:
                                      isDark ? Colors.white70 : Colors.black54,
                                  fontSize: 16,
                                ),
                              ),
                              if (_filterStatus != 'all')
                                TextButton(
                                  onPressed: () =>
                                      setState(() => _filterStatus = 'all'),
                                  child: Text('view_all'.tr()),
                                ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _filteredInvoices.length,
                          itemBuilder: (_, i) {
                            final inv = _filteredInvoices[i];
                            final company =
                                inv['company'] as Map<String, dynamic>?;
                            final subscription =
                                inv['subscription'] as Map<String, dynamic>?;
                            final plan = subscription?['plan_id']
                                as Map<String, dynamic>?;
                            final status = inv['status'] as String;
                            final amount = (inv['amount'] as num).toDouble();
                            final date = inv['created_at'] as String;
                            final senderName = inv['sender_name'] as String?;

                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              color:
                                  isDark ? ThemeHelper.darkCard : Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: ListTile(
                                leading: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: _getStatusColor(status)
                                        .withValues(alpha: 0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    _getStatusIcon(status),
                                    color: _getStatusColor(status),
                                    size: 24,
                                  ),
                                ),
                                title: Text(
                                  company?['name'] ?? 'lbl_شركة_غير_معروفة'.tr(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${'lbl_الخطة'.tr()}: ${plan?['display_name'] ?? plan?['name_ar'] ?? 'lbl_غير_معروف'.tr()}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? Colors.grey[400]
                                            : Colors.grey[600],
                                      ),
                                    ),
                                    Text(
                                      '${'lbl_المبلغ'.tr()}: ${amount.toStringAsFixed(0)} ${'lbl_ريال'.tr()}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? Colors.grey[400]
                                            : Colors.grey[600],
                                      ),
                                    ),
                                    Text(
                                      '${'lbl_الحالة'.tr()}: ${_getStatusText(status)}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: _getStatusColor(status),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    if (senderName != null)
                                      Text(
                                        '${'lbl_المرسل'.tr()}: $senderName',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isDark
                                              ? Colors.grey[500]
                                              : Colors.grey[500],
                                        ),
                                      ),
                                  ],
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      _formatDate(date),
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: isDark
                                            ? Colors.grey[500]
                                            : Colors.grey[500],
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _getStatusColor(status)
                                            .withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        _getStatusText(status),
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: _getStatusColor(status),
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                onTap: () => _showInvoiceDetails(inv),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  // ============================================================
  // 🎨 دوال بناء الواجهة المساعدة
  // ============================================================

  Widget _summaryItem(String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, color: Colors.white, size: 28),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _summaryItemSmall(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: color.withValues(alpha: 0.9),
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  Widget _filterChip(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: FilterChip(
        label: Text(
          label,
          style: TextStyle(
            color: _filterStatus == value
                ? Colors.white
                : isDark
                    ? Colors.white70
                    : Colors.black87,
            fontSize: 12,
          ),
        ),
        selected: _filterStatus == value,
        onSelected: (_) => setState(() => _filterStatus = value),
        selectedColor: ThemeHelper.primaryColor,
        backgroundColor: isDark ? Colors.grey[800] : Colors.grey[100],
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
    );
  }
}
