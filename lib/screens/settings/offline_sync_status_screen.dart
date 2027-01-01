import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../config/supabase_config.dart';
import '../../data/offline/offline_cache_repository.dart';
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
  DateTime? _lastCacheRefresh;
  List<OfflineCacheDatasetFreshness> _datasetFreshness = [];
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
      final cache = OfflineCacheRepository();
      final lastCacheRefresh = await cache.getLatestFetchedAt();
      final datasetFreshness = await cache.getDatasetFreshness();
      if (!mounted) return;
      setState(() {
        _connected = connected;
        _operations = operations;
        _lastCacheRefresh = lastCacheRefresh;
        _datasetFreshness = datasetFreshness;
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
        SnackBar(
          content: Text('offline_sync_session_required'.tr()),
        ),
      );
      return;
    }
    if (!_connected) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('offline_sync_no_internet_message'.tr())),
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
        return 'offline_op_sales_create'.tr();
      case 'sales_invoice.update':
        return 'offline_op_sales_update'.tr();
      case 'purchase_invoice.create':
        return 'offline_op_purchase_create'.tr();
      case 'purchase_invoice.update':
        return 'offline_op_purchase_update'.tr();
      case 'sales_return.create':
        return 'offline_op_sales_return_create'.tr();
      case 'purchase_return.create':
        return 'offline_op_purchase_return_create'.tr();
      case 'receipt_voucher.create':
        return 'offline_op_receipt_voucher_create'.tr();
      case 'payment_voucher.create':
        return 'offline_op_payment_voucher_create'.tr();
      case 'invoice_payment.create':
        return 'offline_op_invoice_payment_create'.tr();
      case 'stock_transfer.apply':
        return 'offline_op_stock_transfer_apply'.tr();
      default:
        return value;
    }
  }

  String _statusName(SyncOperationStatus status) {
    switch (status) {
      case SyncOperationStatus.pending:
        return 'offline_sync_pending_state'.tr();
      case SyncOperationStatus.syncing:
        return 'offline_sync_syncing_state'.tr();
      case SyncOperationStatus.synced:
        return 'offline_sync_synced_state'.tr();
      case SyncOperationStatus.conflict:
        return 'offline_sync_conflict_state'.tr();
      case SyncOperationStatus.failed:
        return 'offline_sync_failed_state'.tr();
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
        title: Text('offline_sync_status_title'.tr()),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'offline_sync_refresh'.tr(),
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'offline_sync_sync_now'.tr(),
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
                    elevation: 0,
                    color: Theme.of(context).colorScheme.surface,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                    child: ListTile(
                      leading: Icon(
                        _connected ? Icons.wifi : Icons.wifi_off,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      title: Text(
                        _connected
                            ? 'offline_sync_connected'.tr()
                            : 'offline_sync_disconnected'.tr(),
                      ),
                      subtitle: Text(
                        SupabaseConfig.client.auth.currentSession == null
                            ? 'offline_sync_no_session_message'.tr()
                            : 'offline_sync_session_active'.tr(),
                      ),
                    ),
                  ),
                  if (_loadError != null)
                    Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                            '${'offline_sync_loading_error'.tr()}: $_loadError'),
                      ),
                    ),
                  Card(
                    elevation: 0,
                    color: Theme.of(context).colorScheme.surface,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                    child: ListTile(
                      leading: Icon(Icons.storage, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      title: Text('offline_sync_cache_last_updated'.tr()),
                      subtitle: Text(
                        _lastCacheRefresh == null
                            ? '—'
                            : _formatDate(_lastCacheRefresh!),
                      ),
                    ),
                  ),
                  Card(
                    elevation: 0,
                    color: Theme.of(context).colorScheme.surface,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ListTile(
                            leading: Icon(Icons.storage, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            title: Text('offline_sync_cache_datasets'.tr()),
                            subtitle: Text(_datasetFreshness.length.toString()),
                          ),
                          if (_datasetFreshness.isEmpty)
                            const ListTile(
                              dense: true,
                              title: Text('—'),
                            )
                          else
                            ..._datasetFreshness.map((dataset) => ListTile(
                                  dense: true,
                                  title: Text(dataset.entityType),
                                  subtitle: Text(
                                    '${dataset.branchId.isEmpty ? '—' : dataset.branchId} • '
                                    '${dataset.recordCount} • '
                                    '${_formatDate(dataset.latestFetchedAt)}',
                                  ),
                                )),
                        ],
                      ),
                    ),
                  ),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    childAspectRatio: 2.2,
                    children: [
                      _CountCard(
                          label: 'offline_sync_pending_count'.tr(),
                          count: pending,
                          color: Colors.orange),
                      _CountCard(
                          label: 'offline_sync_failed_count'.tr(),
                          count: failed,
                          color: Colors.deepOrange),
                      _CountCard(
                          label: 'offline_sync_conflict_count'.tr(),
                          count: conflicts,
                          color: Colors.red),
                      _CountCard(
                          label: 'offline_sync_synced_count'.tr(),
                          count: synced,
                          color: Colors.green),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'offline_sync_recent_operations'.tr(),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  if (_operations.isEmpty)
                    Card(
                      elevation: 0,
                      color: Theme.of(context).colorScheme.surface,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Center(child: Text('offline_sync_empty'.tr())),
                      ),
                    )
                  else
                    ..._operations.map((operation) {
                      final color = _statusColor(operation.status, context);
                      return Card(
                        elevation: 0,
                        color: Theme.of(context).colorScheme.surface,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                            child: Icon(Icons.sync_alt, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                          title: Text(_operationName(operation.operationType)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_formatDate(operation.createdAt)),
                              Text(
                                '${_statusName(operation.status)} • ${'offline_sync_attempts'.tr()}: ${operation.attempts}',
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
                  Text(
                    'offline_sync_conflict_note'.tr(),
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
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
