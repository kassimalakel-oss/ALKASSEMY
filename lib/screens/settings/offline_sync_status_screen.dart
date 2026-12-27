import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import '../../config/supabase_config.dart';
import '../../data/offline/sync_outbox_repository.dart';
import '../../services/offline_sync_service.dart';

class OfflineSyncStatusScreen extends StatefulWidget {
  const OfflineSyncStatusScreen({super.key});

  @override
  State<OfflineSyncStatusScreen> createState() =>
      _OfflineSyncStatusScreenState();
}

class _OfflineSyncStatusScreenState extends State<OfflineSyncStatusScreen> {
  final _outbox = SyncOutboxRepository();
  List<SyncOutboxOperation> _operations = [];
  bool _loading = true;
  bool _syncing = false;
  bool _connected = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final connectivity = await Connectivity().checkConnectivity();
      final connected =
          connectivity.any((result) => result != ConnectivityResult.none);
      final operations = await _outbox.getRecentOperations(limit: 100);
      if (!mounted) return;
      setState(() {
        _connected = connected;
        _operations = operations;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _syncNow() async {
    if (SupabaseConfig.client.auth.currentSession == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا توجد جلسة خادم نشطة. سجّل الدخول عند توفر الإنترنت لمتابعة المزامنة.',
          ),
        ),
      );
      return;
    }
    if (!_connected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا يوجد اتصال بالإنترنت حالياً.')),
      );
      return;
    }
    setState(() => _syncing = true);
    await OfflineSyncService.instance.syncPendingNow();
    await _refresh();
    if (!mounted) return;
    setState(() => _syncing = false);
  }

  int _count(SyncOperationStatus status) =>
      _operations.where((operation) => operation.status == status).length;

  String _operationName(String value) {
    switch (value) {
      case 'sales_invoice.create':
        return 'إنشاء فاتورة مبيعات';
      case 'sales_invoice.update':
        return 'تعديل فاتورة مبيعات';
      case 'purchase_invoice.create':
        return 'إنشاء فاتورة مشتريات';
      case 'purchase_invoice.update':
        return 'تعديل فاتورة مشتريات';
      case 'sales_return.create':
        return 'إنشاء مرتجع مبيعات';
      case 'purchase_return.create':
        return 'إنشاء مرتجع مشتريات';
      case 'receipt_voucher.create':
        return 'سند قبض';
      case 'payment_voucher.create':
        return 'سند صرف';
      case 'invoice_payment.create':
        return 'دفعة فاتورة';
      default:
        return value;
    }
  }

  String _statusName(SyncOperationStatus status) {
    switch (status) {
      case SyncOperationStatus.pending:
        return 'بانتظار المزامنة';
      case SyncOperationStatus.syncing:
        return 'جارٍ الإرسال';
      case SyncOperationStatus.synced:
        return 'تمت المزامنة';
      case SyncOperationStatus.conflict:
        return 'تعارض يحتاج مراجعة';
      case SyncOperationStatus.failed:
        return 'فشلت المحاولة';
    }
  }

  Color _statusColor(SyncOperationStatus status, BuildContext context) {
    switch (status) {
      case SyncOperationStatus.synced:
        return Colors.green;
      case SyncOperationStatus.conflict:
        return Colors.red;
      case SyncOperationStatus.failed:
        return Colors.deepOrange;
      case SyncOperationStatus.syncing:
        return Theme.of(context).colorScheme.primary;
      case SyncOperationStatus.pending:
        return Colors.orange;
    }
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final pending = _count(SyncOperationStatus.pending);
    final failed = _count(SyncOperationStatus.failed);
    final conflicts = _count(SyncOperationStatus.conflict);
    final synced = _count(SyncOperationStatus.synced);

    return Scaffold(
      appBar: AppBar(
        title: const Text('حالة المزامنة دون اتصال'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'مزامنة العمليات',
            onPressed: _syncing || !_connected ? null : _syncNow,
            icon: _syncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: ListTile(
                      leading: Icon(
                        _connected ? Icons.wifi : Icons.wifi_off,
                        color: _connected ? Colors.green : Colors.orange,
                      ),
                      title: Text(
                        _connected ? 'الاتصال متاح' : 'غير متصل بالإنترنت',
                      ),
                      subtitle: Text(
                        SupabaseConfig.client.auth.currentSession == null
                            ? 'لا توجد جلسة خادم؛ ستبقى العمليات محفوظة محلياً حتى تسجيل الدخول عبر الإنترنت.'
                            : 'المزامنة تتطلب اتصالاً وجلسة خادم صالحة.',
                      ),
                    ),
                  ),
                  if (_loadError != null)
                    Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text('تعذر قراءة قائمة المزامنة: $_loadError'),
                      ),
                    ),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    childAspectRatio: 2.2,
                    children: [
                      _CountCard(label: 'معلقة', count: pending, color: Colors.orange),
                      _CountCard(label: 'فاشلة', count: failed, color: Colors.deepOrange),
                      _CountCard(label: 'تعارضات', count: conflicts, color: Colors.red),
                      _CountCard(label: 'متزامنة', count: synced, color: Colors.green),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'آخر العمليات المحفوظة',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  if (_operations.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: Text('لا توجد عمليات محفوظة في Outbox.')),
                      ),
                    )
                  else
                    ..._operations.map((operation) {
                      final color = _statusColor(operation.status, context);
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: color.withValues(alpha: 0.12),
                            child: Icon(Icons.sync_alt, color: color),
                          ),
                          title: Text(_operationName(operation.operationType)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_formatDate(operation.createdAt)),
                              Text(
                                '${_statusName(operation.status)} • المحاولات: ${operation.attempts}',
                                style: TextStyle(color: color),
                              ),
                              if (operation.lastError != null &&
                                  operation.lastError!.isNotEmpty)
                                Text(
                                  operation.lastError!,
                                  style: const TextStyle(color: Colors.red),
                                ),
                            ],
                          ),
                          isThreeLine: operation.lastError != null,
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                  const Text(
                    'ملاحظة: العمليات المتعارضة لا تُعاد تلقائياً؛ يلزم فحص سبب التعارض قبل إعادة المحاولة.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
    );
  }
}

class _CountCard extends StatelessWidget {
  const _CountCard({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              count.toString(),
              style: TextStyle(
                color: color,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(label),
          ],
        ),
      ),
    );
  }
}
