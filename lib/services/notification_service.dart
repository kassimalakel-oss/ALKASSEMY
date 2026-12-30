// lib/services/notification_service.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/notification_model.dart';
import '../data/offline/offline_cache_repository.dart';

import 'package:easy_localization/easy_localization.dart';
class NotificationService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;

  bool _isLoading = false;
  String? _error;
  int _unreadCount = 0;
  List<AppNotification> _notifications = [];
  RealtimeChannel? _channel;

  // ============================================================
  // 📊 Getters
  // ============================================================
  bool get isLoading => _isLoading;
  String? get error => _error;
  int get unreadCount => _unreadCount;
  List<AppNotification> get notifications => List.unmodifiable(_notifications);

  // ============================================================
  // 🆕 دالة مساعدة للحصول على رمز العملة
  // ============================================================
  String _getCurrencySymbol(String code) {
    switch (code) {
      case 'USD':
        return '\$';
      case 'SAR':
        return '_pdf_fragment_0129'.tr();
      case 'YER':
        return '﷼';
      case 'AED':
        return 'tr_local_9f8d2c'.tr();
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      case 'KWD':
        return 'tr_local_e560a3'.tr();
      default:
        return code;
    }
  }

  // ============================================================
  // 🆕 تنسيق المبلغ مع العملة
  // ============================================================
  String _formatAmountWithCurrency(double amount, String currency) {
    final symbol = _getCurrencySymbol(currency);
    return '${amount.toStringAsFixed(2)} $symbol';
  }

  // ============================================================
  // 🔄 تهيئة الخدمة
  // ============================================================
  void initialize() {
    subscribeToNotifications();
    _listenToAuthChanges();
  }

  void _listenToAuthChanges() {
    _supabase.auth.onAuthStateChange.listen((event) {
      switch (event.event) {
        case AuthChangeEvent.signedIn:
          subscribeToNotifications();
          getUserNotifications();
          break;
        case AuthChangeEvent.signedOut:
          _channel?.unsubscribe();
          _notifications.clear();
          _unreadCount = 0;
          notifyListeners();
          break;
        case AuthChangeEvent.tokenRefreshed:
          subscribeToNotifications();
          break;
        default:
          break;
      }
    });
  }

// ============================================================
  // ⏰ المحرك الذكي لفحص وإشعار الفواتير المتأخرة (مشتريات ومبيعات)
  // ============================================================
  Future<void> checkAndNotifyOverdueInvoices(String companyId) async {
    try {
      final today = DateTime.now();
      final startOfToday =
          DateTime(today.year, today.month, today.day).toIso8601String();
      final dateStr = today.toIso8601String().split('T').first;

      // 1. جلب فواتير المبيعات المتأخرة (تم تصحيح currency)
      final overdueSales = await _supabase
          .from('sales_invoices')
          .select('id, invoice_number, remaining_amount, due_date, currency')
          .eq('company_id', companyId)
          .inFilter('payment_status', ['unpaid', 'partial']).lt(
              'due_date', dateStr);

      // 2. جلب فواتير المشتريات المتأخرة (تم تصحيح currency)
      final overduePurchases = await _supabase
          .from('purchases')
          .select('id, purchase_number, remaining_amount, due_date, currency')
          .eq('company_id', companyId)
          .inFilter('payment_status', ['unpaid', 'partial']).lt(
              'due_date', dateStr);

      // 3. جلب الإشعارات التي تم إرسالها "اليوم" لمنع التكرار المزعج
      final recentNotifications = await _supabase
          .from('notifications')
          .select('data')
          .eq('company_id', companyId)
          .inFilter('type', ['invoice_overdue', 'purchase_overdue']).gte(
              'created_at', startOfToday);

      final notifiedIds = recentNotifications
          .map((n) => n['data']['invoice_id'] ?? n['data']['purchase_id'])
          .where((id) => id != null)
          .toSet();

      // 4. إطلاق إشعارات مديونيات العملاء (المبيعات)
      for (var invoice in overdueSales) {
        final id = invoice['id'];
        if (!notifiedIds.contains(id)) {
          final dueDate = DateTime.parse(invoice['due_date']);
          final daysOverdue = today.difference(dueDate).inDays;

          await notifyInvoiceOverdue(
            companyId: companyId,
            invoiceNumber: invoice['invoice_number'],
            amount: (invoice['remaining_amount'] ?? 0).toDouble(),
            daysOverdue: daysOverdue,
            invoiceId: id,
            currency: invoice['currency'] ?? 'YER', // 👈 تم التصحيح هنا
          );
        }
      }

      // 5. إطلاق إشعارات مديونيات الموردين (المشتريات)
      for (var purchase in overduePurchases) {
        final id = purchase['id'];
        if (!notifiedIds.contains(id)) {
          final dueDate = DateTime.parse(purchase['due_date']);
          final daysOverdue = today.difference(dueDate).inDays;

          await notifyPurchaseOverdue(
            companyId: companyId,
            purchaseNumber: purchase['purchase_number'],
            amount: (purchase['remaining_amount'] ?? 0).toDouble(),
            daysOverdue: daysOverdue,
            purchaseId: id,
            currency: purchase['currency'] ?? 'YER', // 👈 تم التصحيح هنا
          );
        }
      }

      debugPrint('✅ تم فحص الفواتير المتأخرة وإطلاق الإشعارات بنجاح');
    } catch (e) {
      _logError('tr_local_ca6593'.tr(), e);
    }
  }

  Future<List<AppNotification>> getUserNotifications({
    int limit = 50,
    bool unreadOnly = false,
    String? companyId,
  }) async {
    final offlineCache = OfflineCacheRepository();
    _setLoading(true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) {
        _setLoading(false);
        return [];
      }

      dynamic query = _supabase
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(limit);
      if (companyId != null && companyId.isNotEmpty) {
        query = query.eq('company_id', companyId);
      }

      if (unreadOnly) {
        query = query.eq('is_read', false);
      }

      final response = await query;

      _notifications = (response as List)
          .map((json) => AppNotification.fromJson(json))
          .toList();

      if (companyId != null && companyId.isNotEmpty) {
        try {
          await offlineCache.replaceScope(
            companyId: companyId,
            entityType: 'global_search_notifications',
            records: _notifications.where((notification) => notification.id != null).map((notification) => OfflineCacheRecord(
              companyId: companyId,
              entityType: 'global_search_notifications',
              entityId: notification.id!,
              payload: notification.toJson(),
              fetchedAt: DateTime.now().toUtc(),
            )),
          );
        } catch (cacheError) {
          debugPrint('Unable to refresh encrypted notification search cache: $cacheError');
        }
      }
      _updateUnreadCount();
      _setLoading(false);

      return _notifications;
    } catch (e) {
      if (companyId != null && companyId.isNotEmpty) {
        try {
          final cached = await offlineCache.getAll(
            companyId: companyId,
            entityType: 'global_search_notifications',
          );
          if (cached.isNotEmpty) {
            _notifications = cached.map((record) =>
              AppNotification.fromJson(record.payload)).toList();
            _updateUnreadCount();
            _setLoading(false);
            return _notifications;
          }
        } catch (cacheError) {
          debugPrint('Unable to read encrypted notification search cache: $cacheError');
        }
      }
      _handleError('tr_local_1285c2'.tr(), e);
      return [];
    }
  }

  Future<int> getUnreadCount() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return 0;

      final response = await _supabase
          .from('notifications')
          .select('id')
          .eq('user_id', userId)
          .eq('is_read', false);

      _unreadCount = response.length;
      notifyListeners();
      return _unreadCount;
    } catch (e) {
      _handleError('tr_local_0fb56c'.tr(), e);
      return _unreadCount;
    }
  }

  Future<void> markAsRead(String notificationId) async {
    try {
      final now = DateTime.now().toIso8601String();

      await _supabase.from('notifications').update({
        'is_read': true,
        'read_at': now,
      }).eq('id', notificationId);

      _updateLocalNotificationRead(notificationId, true, DateTime.now());
      _updateUnreadCount();
      notifyListeners();
    } catch (e) {
      _handleError('tr_local_c2b216'.tr(), e);
    }
  }

  Future<void> markAllAsRead() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;

      final now = DateTime.now().toIso8601String();

      await _supabase
          .from('notifications')
          .update({'is_read': true, 'read_at': now})
          .eq('user_id', userId)
          .eq('is_read', false);

      _markAllLocalAsRead(DateTime.now());
      _unreadCount = 0;
      notifyListeners();
    } catch (e) {
      _handleError('tr_local_569d77'.tr(), e);
    }
  }

  Future<void> deleteNotification(String notificationId) async {
    try {
      final notification = _findLocalNotification(notificationId);

      await _supabase.from('notifications').delete().eq('id', notificationId);

      _notifications.removeWhere((n) => n.id == notificationId);
      if (notification != null && !notification.isRead) {
        _unreadCount = (_unreadCount - 1).clamp(0, 999);
      }
      notifyListeners();
    } catch (e) {
      _handleError('tr_local_2a0bbf'.tr(), e);
    }
  }

  Future<void> deleteAllReadNotifications() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;

      await _supabase
          .from('notifications')
          .delete()
          .eq('user_id', userId)
          .eq('is_read', true);

      _notifications.removeWhere((n) => n.isRead);
      notifyListeners();
    } catch (e) {
      _handleError('tr_local_cead72'.tr(), e);
    }
  }

  Future<AppNotification?> createNotification({
    required String companyId,
    required String userId,
    required String type,
    required String title,
    required String message,
    Map<String, dynamic>? data,
    String? currency,
    String? currencySymbol,
  }) async {
    try {
      final currentUserId = _supabase.auth.currentUser?.id;

      final notification = {
        'company_id': companyId,
        'user_id': userId,
        'creator_id': currentUserId,
        'type': type,
        'title': title,
        'message': message,
        'data': data ?? {},
        'is_read': false,
        'is_sent': false,
        'created_at': DateTime.now().toIso8601String(),
        if (currency != null) 'currency': currency,
        if (currencySymbol != null) 'currency_symbol': currencySymbol,
      };

      final response = await _supabase
          .from('notifications')
          .insert(notification)
          .select()
          .single();

      final newNotification = AppNotification.fromJson(response);

      if (userId == currentUserId) {
        _notifications.insert(0, newNotification);
        _unreadCount++;
        notifyListeners();
      }

      return newNotification;
    } catch (e) {
      _handleError('tr_local_5acf21'.tr(), e);
      return null;
    }
  }

  Future<void> notifyAllCompanyUsers({
    required String companyId,
    required String type,
    required String title,
    required String message,
    Map<String, dynamic>? data,
    String? currency,
    String? currencySymbol,
  }) async {
    try {
      final currentUserId = _supabase.auth.currentUser?.id;

      final usersResponse = await _supabase
          .from('user_profiles')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_active', true);

      if (usersResponse.isEmpty) {
        _logWarning('No active users found for company: $companyId');
        return;
      }

      final now = DateTime.now().toIso8601String();
      final users = usersResponse as List;

      final notifications = users
          .map((user) => {
                'company_id': companyId,
                'user_id': user['id'],
                'creator_id': currentUserId,
                'type': type,
                'title': title,
                'message': message,
                'data': data ?? {},
                'is_read': false,
                'is_sent': false,
                'created_at': now,
                if (currency != null) 'currency': currency,
                if (currencySymbol != null) 'currency_symbol': currencySymbol,
              })
          .toList();

      await _supabase.from('notifications').insert(notifications);

      _logInfo(
          'Created ${notifications.length} notifications for company $companyId');
      await getUnreadCount();
    } catch (e) {
      _handleError('tr_local_539f18'.tr(), e);
    }
  }

  // ============================================================
  // 📦 إشعارات جاهزة للأحداث الشائعة
  // ============================================================

  Future<void> notifyLowStock({
    required String companyId,
    required String productName,
    required double quantity,
    String? productId,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'low_stock',
      title: 'lbl_مخزون_منخفض'.tr(),
      message:
          'منتج "$productName" وصل إلى الحد الأدنى ($quantity وحدات متبقية)',
      data: productId != null ? {'product_id': productId} : null,
    );
  }

  Future<void> notifyInvoiceCreated({
    required String companyId,
    required String invoiceNumber,
    required double amount,
    String? invoiceId,
    String currency = 'YER',
  }) async {
    final formattedAmount = _formatAmountWithCurrency(amount, currency);
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'invoice_created',
      title: 'lbl_فاتورة_مبيعات_جديدة'.tr(),
      message:
          'تم إنشاء فاتورة مبيعات رقم $invoiceNumber بقيمة $formattedAmount',
      data: {
        'invoice_id': invoiceId,
        'amount': amount,
        'currency': currency,
        'currency_symbol': _getCurrencySymbol(currency),
      },
      currency: currency,
      currencySymbol: _getCurrencySymbol(currency),
    );
  }

  Future<void> notifyInvoiceOverdue({
    required String companyId,
    required String invoiceNumber,
    required double amount,
    required int daysOverdue,
    String? invoiceId,
    String currency = 'YER',
  }) async {
    final formattedAmount = _formatAmountWithCurrency(amount, currency);
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'invoice_overdue',
      title: 'lbl_فاتورة_مبيعات_متأخرة'.tr(),
      message:
          'فاتورة المبيعات رقم $invoiceNumber المستحقة بقيمة $formattedAmount متأخرة منذ $daysOverdue يوم',
      data: {
        'invoice_id': invoiceId,
        'amount': amount,
        'currency': currency,
        'currency_symbol': _getCurrencySymbol(currency),
        'days_overdue': daysOverdue,
      },
      currency: currency,
      currencySymbol: _getCurrencySymbol(currency),
    );
  }

  // 🆕 إشعار الفواتير الشرائية المتأخرة (للموردين)
  Future<void> notifyPurchaseOverdue({
    required String companyId,
    required String purchaseNumber,
    required double amount,
    required int daysOverdue,
    String? purchaseId,
    String currency = 'YER',
  }) async {
    final formattedAmount = _formatAmountWithCurrency(amount, currency);
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'purchase_overdue',
      title: 'lbl_مطالبة_سداد_لمورد'.tr(),
      message:
          'فاتورة المشتريات رقم $purchaseNumber المستحقة للمورد بقيمة $formattedAmount متأخرة السداد منذ $daysOverdue يوم',
      data: {
        'purchase_id': purchaseId,
        'amount': amount,
        'currency': currency,
        'currency_symbol': _getCurrencySymbol(currency),
        'days_overdue': daysOverdue,
      },
      currency: currency,
      currencySymbol: _getCurrencySymbol(currency),
    );
  }

  Future<void> notifyPaymentReceived({
    required String companyId,
    required double amount,
    required String customerName,
    String? paymentId,
    String currency = 'YER',
  }) async {
    final formattedAmount = _formatAmountWithCurrency(amount, currency);
    final symbol = _getCurrencySymbol(currency);

    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'payment_received',
      title: 'lbl_دفعة_مستلمة'.tr(),
      message: 'تم استلام دفعة بقيمة $formattedAmount من $customerName',
      data: {
        'payment_id': paymentId,
        'amount': amount,
        'customer_name': customerName,
        'currency': currency,
        'currency_symbol': symbol,
      },
      currency: currency,
      currencySymbol: symbol,
    );
  }

  Future<void> notifyJournalPosted({
    required String companyId,
    required String entryNumber,
    String? entryId,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'journal_posted',
      title: 'lbl_قيد_مرحل'.tr(),
      message: 'تم ترحيل قيد رقم $entryNumber بنجاح',
      data: entryId != null ? {'entry_id': entryId} : null,
    );
  }

  Future<void> notifyExchangeRatesUpdated({
    required String companyId,
    required int updatedCount,
    String? source,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'exchange_rates_updated',
      title: 'lbl_تحديث_أسعار_الصرف'.tr(),
      message:
          'تم تحديث $updatedCount عملة${updatedCount > 1 ? 'ات' : ''} بنجاح${source != null ? " من $source" : ''}',
      data: {
        'updated_count': updatedCount,
        'source': source,
      },
    );
  }

  Future<void> notifyCurrencyChanged({
    required String companyId,
    required String fromCurrency,
    required String toCurrency,
    required double rate,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'currency_changed',
      title: 'lbl_تبديل_العملة'.tr(),
      message: 'تم تبديل العملة من $fromCurrency إلى $toCurrency بسعر $rate',
      data: {
        'from_currency': fromCurrency,
        'to_currency': toCurrency,
        'rate': rate,
      },
    );
  }

  // ============================================================
  // 📅 إشعارات الفترات المالية والإقفال
  // ============================================================

  Future<void> notifyPeriodOpened({
    required String companyId,
    required String periodName,
    required String periodNumber,
    String? periodId,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'period_opened',
      title: 'lbl_فتح_فترة_مالية_جديدة'.tr(),
      message: 'تم فتح الفترة المالية "$periodName" (رقم $periodNumber)',
      data: periodId != null ? {'period_id': periodId} : null,
    );
  }

  Future<void> notifyPeriodClosed({
    required String companyId,
    required String periodName,
    required String periodNumber,
    double? netIncome,
    String? periodId,
  }) async {
    String message =
        'تم إغلاق الفترة المالية "$periodName" (رقم $periodNumber)';
    if (netIncome != null) {
      message += ' بصافي أرباح ${netIncome.toStringAsFixed(2)}';
    }
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'period_closed',
      title: 'lbl_إغلاق_فترة_مالية'.tr(),
      message: message,
      data: {
        'period_id': periodId,
        'net_income': netIncome,
      },
    );
  }

  Future<void> notifyClosingStarted({
    required String companyId,
    required String periodName,
    required String periodNumber,
    String? periodId,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'closing_started',
      title: 'lbl_بدء_الإقفال_المالي'.tr(),
      message:
          'بدأت عملية إقفال الفترة المالية "$periodName" (رقم $periodNumber)',
      data: {
        'period_id': periodId,
        'status': 'started',
      },
    );
  }

  Future<void> notifyClosingCompleted({
    required String companyId,
    required String periodName,
    required String periodNumber,
    required double netIncome,
    String? periodId,
  }) async {
    final isProfit = netIncome >= 0;
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'closing_completed',
      title: isProfit ? '✅ اكتمل الإقفال المالي' : 'tr_local_1c596e'.tr(),
      message:
          'تم إكمال إقفال الفترة "$periodName" بصافي ${isProfit ? 'ربح' : 'tr_local_5e405c'.tr()} ${netIncome.abs().toStringAsFixed(2)}',
      data: {
        'period_id': periodId,
        'net_income': netIncome,
        'is_profit': isProfit,
        'status': 'completed',
      },
    );
  }

  Future<void> notifyClosingFailed({
    required String companyId,
    required String periodName,
    required String errorMessage,
    String? periodId,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'closing_failed',
      title: 'lbl_فشل_الإقفال_المالي'.tr(),
      message: 'فشلت عملية إقفال الفترة "$periodName": $errorMessage',
      data: {
        'period_id': periodId,
        'error_message': errorMessage,
        'status': 'failed',
      },
    );
  }

  Future<void> notifyOpeningBalancesCreated({
    required String companyId,
    required String periodName,
    required int entriesCount,
    String? periodId,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'opening_balances',
      title: 'lbl_أرصدة_افتتاحية'.tr(),
      message: 'تم إنشاء $entriesCount أرصدة افتتاحية للفترة "$periodName"',
      data: {
        'period_id': periodId,
        'entries_count': entriesCount,
      },
    );
  }

  Future<void> notifyBalancesCarriedForward({
    required String companyId,
    required String fromPeriod,
    required String toPeriod,
    required int accountsCount,
    String? fromPeriodId,
    String? toPeriodId,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'balances_carried_forward',
      title: 'lbl_ترحيل_الأرصدة'.tr(),
      message:
          'تم ترحيل أرصدة $accountsCount حساب من الفترة "$fromPeriod" ${'to'.tr()} "$toPeriod"',
      data: {
        'from_period_id': fromPeriodId,
        'to_period_id': toPeriodId,
        'accounts_count': accountsCount,
      },
    );
  }

  // ============================================================
  // 🆕 إشعارات الاشتراكات
  // ============================================================
  Future<void> notifySubscriptionActivated({
    required String companyId,
    required String planName,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'subscription',
      title: 'lbl_تم_تفعيل_الاشتراك'.tr(),
      message: 'تم تفعيل اشتراكك في خطة $planName بنجاح. شكراً لثقتك بنا!',
      data: {'action': 'subscription_activated'},
    );
  }

  Future<void> notifySubscriptionExpiring({
    required String companyId,
    required String planName,
    required int daysLeft,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'subscription',
      title: 'lbl_اشتراكك_على_وشك_الانتهاء'.tr(),
      message:
          'سينتهي اشتراكك في خطة $planName خلال $daysLeft يوم. قم بالتجديد الآن للاستمرار في استخدام النظام.',
      data: {'action': 'subscription_expiring', 'days_left': daysLeft},
    );
  }

  Future<void> notifySubscriptionExpired({
    required String companyId,
  }) async {
    await notifyAllCompanyUsers(
      companyId: companyId,
      type: 'subscription',
      title: 'lbl_انتهى_الاشتراك'.tr(),
      message:
          'tr_local_f9a8e2'.tr(),
      data: {'action': 'subscription_expired'},
    );
  }

  // ============================================================
  // 📊 إحصائيات الإشعارات
  // ============================================================
  Future<Map<String, dynamic>> getNotificationStats() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return {};

      final response = await _supabase
          .from('notifications')
          .select('type, is_read')
          .eq('user_id', userId);

      final stats = <String, Map<String, int>>{};
      int totalUnread = 0;

      for (var row in response) {
        final type = row['type'] as String;
        final isRead = row['is_read'] as bool;

        stats.putIfAbsent(type, () => {'total': 0, 'unread': 0});
        stats[type]!['total'] = (stats[type]!['total'] ?? 0) + 1;
        if (!isRead) {
          stats[type]!['unread'] = (stats[type]!['unread'] ?? 0) + 1;
          totalUnread++;
        }
      }

      return {
        'byType': stats,
        'totalUnread': totalUnread,
        'totalAll': response.length,
      };
    } catch (e) {
      _handleError('tr_local_e5c97c'.tr(), e);
      return {};
    }
  }

  // ============================================================
  // 🔄 Real-time Listener
  // ============================================================
  void subscribeToNotifications() {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    _channel?.unsubscribe();

    _channel = _supabase
        .channel('notifications_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: _handleRealtimeEvent,
        )
        .subscribe(_handleSubscriptionStatus);
  }

  void _handleRealtimeEvent(PostgresChangePayload payload) {
    switch (payload.eventType) {
      case PostgresChangeEvent.insert:
        _handleInsert(payload.newRecord);
        break;
      case PostgresChangeEvent.update:
        _handleUpdate(payload.newRecord);
        break;
      case PostgresChangeEvent.delete:
        _handleDelete(payload.oldRecord);
        break;
      case PostgresChangeEvent.all:
        getUserNotifications();
        break;
    }
    notifyListeners();
  }

  void _handleInsert(Map<String, dynamic>? record) {
    if (record == null) return;
    try {
      final newNotification = AppNotification.fromJson(record);
      if (!_notifications.any((n) => n.id == newNotification.id)) {
        _notifications.insert(0, newNotification);
        if (!newNotification.isRead) _unreadCount++;
      }
    } catch (e) {
      _logError('Handle insert error', e);
    }
  }

  void _handleUpdate(Map<String, dynamic>? record) {
    if (record == null) return;
    try {
      final updated = AppNotification.fromJson(record);
      final index = _notifications.indexWhere((n) => n.id == updated.id);
      if (index != -1) {
        final wasRead = _notifications[index].isRead;
        _notifications[index] = updated;
        if (!wasRead && updated.isRead) {
          _unreadCount = (_unreadCount - 1).clamp(0, 999);
        } else if (wasRead && !updated.isRead) {
          _unreadCount++;
        }
      }
    } catch (e) {
      _logError('Handle update error', e);
    }
  }

  void _handleDelete(Map<String, dynamic>? record) {
    if (record == null) return;
    try {
      final deletedId = record['id'] as String?;
      if (deletedId == null) return;
      final index = _notifications.indexWhere((n) => n.id == deletedId);
      if (index != -1) {
        if (!_notifications[index].isRead) {
          _unreadCount = (_unreadCount - 1).clamp(0, 999);
        }
        _notifications.removeAt(index);
      }
    } catch (e) {
      _logError('Handle delete error', e);
    }
  }

  void _handleSubscriptionStatus(
      RealtimeSubscribeStatus status, Object? error) {
    if (error != null) {
      _logError('Subscription error', error);
      Future.delayed(const Duration(seconds: 5), subscribeToNotifications);
    } else {
      _logInfo('Realtime connected: $status');
    }
  }

  // ============================================================
  // 🔧 دوال مساعدة داخلية
  // ============================================================
  void _setLoading(bool value) {
    _isLoading = value;
    if (!value) _error = null;
    notifyListeners();
  }

  void _updateUnreadCount() {
    _unreadCount = _notifications.where((n) => !n.isRead).length;
    notifyListeners();
  }

  void _updateLocalNotificationRead(String id, bool isRead, DateTime? readAt) {
    final index = _notifications.indexWhere((n) => n.id == id);
    if (index != -1) {
      _notifications[index] =
          _notifications[index].copyWith(isRead: isRead, readAt: readAt);
    }
  }

  void _markAllLocalAsRead(DateTime readAt) {
    for (var i = 0; i < _notifications.length; i++) {
      if (!_notifications[i].isRead) {
        _notifications[i] =
            _notifications[i].copyWith(isRead: true, readAt: readAt);
      }
    }
  }

  AppNotification? _findLocalNotification(String id) {
    try {
      return _notifications.firstWhere((n) => n.id == id);
    } catch (_) {
      return null;
    }
  }

  void _handleError(String message, Object error) {
    _error = message;
    _isLoading = false;
    _logError(message, error);
    notifyListeners();
  }

  void _logInfo(String message) {
    if (kDebugMode) debugPrint('📡 [NotificationService] $message');
  }

  void _logWarning(String message) {
    if (kDebugMode) debugPrint('⚠️ [NotificationService] $message');
  }

  void _logError(String message, Object error) {
    if (kDebugMode) {
      debugPrint('❌ [NotificationService] $message');
      debugPrint('   Error: $error');
    }
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    _channel = null;
    super.dispose();
  }
}
