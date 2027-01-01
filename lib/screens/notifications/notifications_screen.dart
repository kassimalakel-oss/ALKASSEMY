// lib/screens/notifications/notifications_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/notification_service.dart';
import '../../models/notification_model.dart';
import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import '../../screens/sales/sales_invoice_details_screen.dart';
import '../../screens/purchases/purchase_details_screen.dart';
import '../../screens/vouchers/voucher_details_screen.dart';
import '../../screens/journal/journal_entry_details_screen.dart';
import '../../screens/products/product_details_screen.dart';
import '../../services/product_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with WidgetsBindingObserver {
  List<AppNotification> _notifications = [];
  bool _isLoading = true;
  String? _error;
  String _selectedFilter = 'all';

  // ✅ تم تحديث الفلاتر لتشمل كشف الاستحقاقات بذكاء
  List<Map<String, dynamic>> get _filterOptions => [
        {
          'value': 'all',
          'label': 'all_notifications'.tr(),
          'icon': Icons.notifications
        },
        {
          'value': 'unread',
          'label': 'unread'.tr(),
          'icon': Icons.mark_email_unread
        },
        // 🚨 فلتر مخصص لاستحقاقات الفواتير (مبيعات + مشتريات)
        {
          'value': 'overdue',
          'label': 'tr_local_50e588'.tr(),
          'icon': Icons.access_alarms_rounded
        },
        {
          'value': 'low_stock',
          'label': 'stock_notifications'.tr(),
          'icon': Icons.inventory
        },
        {
          'value': 'expiry_alert',
          'label': 'expiry_alerts'.tr(),
          'icon': Icons.warning_amber_rounded
        },
        {
          'value': 'payment_reminder',
          'label': 'payment_notifications'.tr(),
          'icon': Icons.payment
        },
        {
          'value': 'system',
          'label': 'system_notifications'.tr(),
          'icon': Icons.settings
        },
      ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadNotifications();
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

  SettingsProvider get _settings => context.settingsProvider;

  Future<void> _loadNotifications() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final notificationService =
          Provider.of<NotificationService>(context, listen: false);
      final notifications =
          await notificationService.getUserNotifications(limit: 100);
      if (mounted) setState(() => _notifications = notifications);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ✅ فلترة ذكية لدمج أنواع الاستحقاقات
  List<AppNotification> get _filteredNotifications {
    switch (_selectedFilter) {
      case 'unread':
        return _notifications.where((n) => !n.isRead).toList();
      case 'all':
        return _notifications;
      case 'overdue':
        // جلب متأخرات المبيعات والمشتريات معاً
        return _notifications
            .where((n) =>
                n.type == 'invoice_overdue' || n.type == 'purchase_overdue')
            .toList();
      default:
        return _notifications.where((n) => n.type == _selectedFilter).toList();
    }
  }

  Future<void> _markAsRead(AppNotification notification) async {
    if (notification.isRead) return;
    final ns = Provider.of<NotificationService>(context, listen: false);
    await ns.markAsRead(notification.id!);
    _loadNotifications();
  }

  Future<void> _markAllAsRead() async {
    final ns = Provider.of<NotificationService>(context, listen: false);
    await ns.markAllAsRead();
    _loadNotifications();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('mark_all_read_success'.tr()),
          backgroundColor: Colors.green));
    }
  }

  Future<void> _deleteNotification(AppNotification notification) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
              title: Text('delete_notification'.tr(),
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87)),
              content: Text('confirm_delete_notification'.tr(),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text('cancel'.tr(),
                        style:
                            TextStyle(color: isDark ? Colors.white70 : null))),
                TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text('delete'.tr())),
              ],
            ));
    if (confirm == true && notification.id != null && mounted) {
      final ns = Provider.of<NotificationService>(context, listen: false);
      await ns.deleteNotification(notification.id!);
      _loadNotifications();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('delete_success'.tr()),
            backgroundColor: Colors.green));
      }
    }
  }

  Future<void> _deleteAllRead() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
              title: Text('delete_all_read'.tr(),
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87)),
              content: Text('confirm_delete_all_read'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text('cancel'.tr(),
                        style:
                            TextStyle(color: isDark ? Colors.white70 : null))),
                TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text('delete_all'.tr())),
              ],
            ));
    if (confirm == true && mounted) {
      final ns = Provider.of<NotificationService>(context, listen: false);
      await ns.deleteAllReadNotifications();
      _loadNotifications();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('delete_all_read_success'.tr()),
            backgroundColor: Colors.green));
      }
    }
  }

  String? _notificationId(AppNotification notification, List<String> keys) {
    final data = notification.data;
    if (data == null) return null;
    for (final key in keys) {
      final value = data[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return null;
  }

  Future<void> _openNotificationTarget(AppNotification notification) async {
    final data = notification.data ?? <String, dynamic>{};
    final type = notification.type;
    Widget? target;
    String? title;

    // Prefer explicit foreign keys in the payload; notification text is never
    // parsed to guess a document identifier.
    final invoiceId = _notificationId(notification, ['invoice_id', 'sales_invoice_id']);
    final purchaseId = _notificationId(notification, ['purchase_id', 'purchase_invoice_id']);
    final entryId = _notificationId(notification, ['entry_id', 'journal_entry_id']);
    final voucherId = _notificationId(notification, ['voucher_id', 'payment_voucher_id', 'receipt_voucher_id']);
    final productId = _notificationId(notification, ['product_id']);

    if (invoiceId != null &&
        (type.startsWith('invoice_') || data.containsKey('invoice_id') || data.containsKey('sales_invoice_id'))) {
      target = SalesInvoiceDetailsScreen(invoiceId: invoiceId);
      title = 'invoice_details'.tr();
    } else if (purchaseId != null &&
        (type.startsWith('purchase_') || data.containsKey('purchase_id') || data.containsKey('purchase_invoice_id'))) {
      target = PurchaseDetailsScreen(purchaseId: purchaseId);
      title = 'purchase_details'.tr();
    } else if (entryId != null &&
        (type == 'journal_posted' || data.containsKey('entry_id') || data.containsKey('journal_entry_id'))) {
      target = JournalEntryDetailsScreen(entryId: entryId);
      title = 'journal_entry'.tr();
    } else if (voucherId != null) {
      final isReceipt = type == 'voucher_receipt' ||
          type == 'receipt_voucher' ||
          data['voucher_kind'] == 'receipt' ||
          data['is_receipt'] == true ||
          data.containsKey('receipt_voucher_id');
      target = VoucherDetailsScreen(voucherId: voucherId, isReceipt: isReceipt);
      title = isReceipt ? 'voucher_receipt'.tr() : 'voucher_payment'.tr();
    } else if (productId != null &&
        (type == 'expiry_alert' ||
            type == 'low_stock' ||
            type == 'stock_alert' ||
            data.containsKey('product_id'))) {
      try {
        final productService = ProductService();
        var product = await productService.getProductById(productId);
        // ProductService.getProducts falls back to its persisted offline
        // snapshot when Supabase is unavailable.
        if (product == null) {
          final cachedProducts = await productService.getCachedProductsForCurrentBranch();
          for (final cachedProduct in cachedProducts) {
            if (cachedProduct.id == productId) {
              product = cachedProduct;
              break;
            }
          }
        }
        if (product == null) {
          final cachedProducts =
              await productService.getProducts(notification.companyId);
          for (final cachedProduct in cachedProducts) {
            if (cachedProduct.id == productId) {
              product = cachedProduct;
              break;
            }
          }
        }
        if (!mounted) return;
        if (product != null) {
          target = ProductDetailsScreen(product: product);
          title = 'product_details'.tr();
        }
      } catch (error) {
        debugPrint('Unable to load notification product $productId: $error');
      }
    }

    if (!mounted) return;
    if (target == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('notification_target_unavailable'.tr())),
      );
      return;
    }

    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(target, title ?? notification.title);
    } else {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => target!),
      );
    }
  }

  Future<void> _handleNotificationTap(AppNotification notification) async {
    if (notification.id != null) {
      await _markAsRead(notification);
    }
    if (!mounted) return;
    await _openNotificationTarget(notification);
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurfaceVariant),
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
        title: Text('notifications'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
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
          if (_filteredNotifications.any((n) => !n.isRead))
            IconButton(
                icon: Icon(Icons.done_all, color: Theme.of(context).colorScheme.onSurfaceVariant),
                onPressed: _markAllAsRead,
                tooltip: 'mark_all_read'.tr()),
          if (_notifications.any((n) => n.isRead))
            IconButton(
                icon: Icon(Icons.delete_sweep, color: Theme.of(context).colorScheme.onSurfaceVariant),
                onPressed: _deleteAllRead,
                tooltip: 'delete_read'.tr()),
          IconButton(
              icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
              onPressed: _loadNotifications,
              tooltip: 'refresh'.tr()),
        ],
      ),
      body: Column(children: [
        Container(
          height: 50,
          margin: const EdgeInsets.all(12),
          child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _filterOptions.length,
              itemBuilder: (context, index) {
                final filter = _filterOptions[index];
                final isSelected = _selectedFilter == filter['value'];
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(filter['icon'] as IconData,
                          size: 16,
                          color: isSelected
                              ? Colors.white
                              : (isDark ? Colors.grey[400] : Colors.grey)),
                      const SizedBox(width: 4),
                      Text(filter['label'] as String),
                    ]),
                    selected: isSelected,
                    onSelected: (_) => setState(
                        () => _selectedFilter = filter['value'] as String),
                    selectedColor: primaryColor,
                    checkmarkColor: Colors.white,
                    backgroundColor:
                        isDark ? Colors.grey[800] : Colors.grey.shade100,
                    labelStyle: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : (isDark ? Colors.white70 : Colors.black87)),
                  ),
                );
              }),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Text(
                'notifications_count'
                    .tr(args: [_filteredNotifications.length.toString()]),
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13)),
            const Spacer(),
            if (_filteredNotifications.any((n) => !n.isRead))
              Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: isDark ? 0.3 : 0.1),
                      borderRadius: BorderRadius.circular(12)),
                  child: Text(
                      'unread_count'.tr(args: [
                        _filteredNotifications
                            .where((n) => !n.isRead)
                            .length
                            .toString()
                      ]),
                      style:
                          TextStyle(color: Colors.red.shade700, fontSize: 11))),
          ]),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _isLoading
              ? Center(child: CircularProgressIndicator(color: primaryColor))
              : _error != null
                  ? _buildError(primaryColor)
                  : _filteredNotifications.isEmpty
                      ? _buildEmpty(isDark)
                      : RefreshIndicator(
                          onRefresh: _loadNotifications,
                          color: primaryColor,
                          backgroundColor: Theme.of(context).colorScheme.surface,
                          child: ListView.builder(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              itemCount: _filteredNotifications.length,
                              itemBuilder: (_, i) => _buildNotificationCard(context, _filteredNotifications[i], isDark))),
        ),
      ]),
    );
  }

  Widget _buildError(Color pc) => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.error_outline, size: 48, color: Colors.red),
        const SizedBox(height: 12),
        Text(_error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 12),
        ElevatedButton(
            onPressed: _loadNotifications,
            style: ElevatedButton.styleFrom(backgroundColor: pc),
            child: Text('retry'.tr())),
      ]));

  Widget _buildEmpty(bool isDark) => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.notifications_off,
            size: 64, color: isDark ? Colors.grey[600] : Colors.grey.shade400),
        const SizedBox(height: 16),
        Text('no_notifications'.tr(),
            style: TextStyle(
                fontSize: 18, color: isDark ? Colors.white70 : Colors.black54)),
        const SizedBox(height: 8),
        Text('notifications_will_appear'.tr(),
            style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey.shade600)),
      ]));

  // ✅ تصميم البطاقة الغنية لعرض معلومات الاستحقاق والتواريخ
  Widget _buildNotificationCard(BuildContext context, AppNotification notification, bool isDark) {
    // استخراج بيانات التواريخ والمبالغ الخاصة
    String expiryDate = '';
    int? daysOverdue;
    String? amountStr;

    if (notification.type == 'expiry_alert') {
      expiryDate = notification.data?['expiry_date'] ?? '';
    } else if (notification.type == 'invoice_overdue' ||
        notification.type == 'purchase_overdue') {
      daysOverdue = notification.data?['days_overdue'];
      if (notification.data != null &&
          notification.data!.containsKey('amount')) {
        amountStr =
            '${notification.data!['amount']} ${notification.data!['currency_symbol'] ?? ''}';
      }
    }

    return Dismissible(
      key: Key(notification.id ?? DateTime.now().toString()),
      direction: DismissDirection.endToStart,
      background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          color: Colors.red,
          child: const Icon(Icons.delete, color: Colors.white)),
      onDismissed: (_) => _deleteNotification(notification),
      child: Card(
        margin: const EdgeInsets.only(bottom: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        elevation: 0,
        color: notification.isRead
            ? Theme.of(context).colorScheme.surface
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        child: InkWell(
          onTap: () => _handleNotificationTap(notification),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                      color: notification.typeColor
                          .withValues(alpha: isDark ? 0.3 : 0.1),
                      borderRadius: BorderRadius.circular(10)),
                  child: Icon(notification.typeIcon,
                      color: notification.typeColor, size: 22)),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Row(children: [
                      Expanded(
                          child: Text(notification.title,
                              style: TextStyle(
                                  fontWeight: notification.isRead
                                      ? FontWeight.normal
                                      : FontWeight.bold,
                                  fontSize: 14,
                                  color: Theme.of(context).colorScheme.onSurface))),
                      if (!notification.isRead)
                        Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                                color: Colors.blue, shape: BoxShape.circle)),
                    ]),
                    const SizedBox(height: 4),
                    Text(notification.message,
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),

                    // 🚨 عرض مؤشر التأخير لفواتير المبيعات والمشتريات
                    if (daysOverdue != null)
                      Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border:
                              Border.all(color: Colors.red.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.timer_off,
                                size: 14, color: Colors.red.shade700),
                            const SizedBox(width: 4),
                            Text(
                              'overdue_since_days'.tr(args: [daysOverdue.toString()]),
                              style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.red.shade700,
                                  fontWeight: FontWeight.bold),
                            ),
                            if (amountStr != null) ...[
                              const SizedBox(width: 8),
                              Text(
                                'amount_label_inline'.tr(args: [amountStr]),
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.red.shade700,
                                    fontWeight: FontWeight.w600),
                              ),
                            ]
                          ],
                        ),
                      ),

                    if (expiryDate.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          children: [
                            Icon(Icons.calendar_today,
                                size: 12, color: Colors.orange.shade700),
                            const SizedBox(width: 4),
                            Text('${'expiry_date'.tr()}: $expiryDate',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.orange.shade700,
                                    fontWeight: FontWeight.w500)),
                          ],
                        ),
                      ),

                    const SizedBox(height: 8),
                    Row(children: [
                      Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                              color: notification.typeColor
                                  .withValues(alpha: isDark ? 0.3 : 0.1),
                              borderRadius: BorderRadius.circular(8)),
                          child: Text(notification.typeAr,
                              style: TextStyle(
                                  fontSize: 10,
                                  color: notification.typeColor))),
                      const Spacer(),
                      Text(_formatTime(notification.createdAt),
                          style: TextStyle(
                              fontSize: 10,
                              color: isDark ? Colors.grey[400] : Colors.grey)),
                    ]),
                  ])),
              IconButton(
                  icon: Icon(Icons.close,
                      size: 16, color: isDark ? Colors.grey[400] : Colors.grey),
                  onPressed: () => _deleteNotification(notification),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints()),
            ]),
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);
    if (diff.inMinutes < 1) return 'now'.tr();
    if (diff.inMinutes < 60) {
      return 'minutes_ago'.tr(args: [diff.inMinutes.toString()]);
    }
    if (diff.inHours < 24) {
      return 'hours_ago'.tr(args: [diff.inHours.toString()]);
    }
    if (diff.inDays < 7) return 'days_ago'.tr(args: [diff.inDays.toString()]);
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')}';
  }
}
