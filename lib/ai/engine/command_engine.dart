// lib/ai/engine/command_engine.dart

import 'dart:convert';
import 'dart:async';

import '../models/ai_capability.dart';
import '../models/ai_parameter.dart';
import '../models/ai_response.dart';
import '../registry/command_registry.dart';

// استيراد جميع الـ Adapters القديمة
import '../adapters/party_adapter.dart';
import '../adapters/product_adapter.dart';
import '../adapters/sales_adapter.dart';
import '../adapters/purchase_adapter.dart';
import '../adapters/sales_return_adapter.dart';
import '../adapters/purchase_return_adapter.dart';
import '../adapters/voucher_adapter.dart';
import '../adapters/payment_adapter.dart';
import '../adapters/pos_adapter.dart';
import '../adapters/accounting_adapter.dart';

// ============================================================
// 🆕 استيرادات الـ Adapters الجديدة
// ============================================================
import '../adapters/warehouse_adapter.dart';
import '../adapters/inventory_report_adapter.dart';
import '../adapters/stock_alert_adapter.dart';
import '../adapters/financial_report_adapter.dart';
import '../adapters/sales_report_adapter.dart';
import '../adapters/purchase_report_adapter.dart';

import 'package:easy_localization/easy_localization.dart';
/// محرك تنفيذ الأوامر
class CommandEngine {
  final CommandRegistry _registry;

  // خريطة الـ Adapters
  late final Map<String, dynamic> _adapters;

  // سجل التنفيذ (للتتبع)
  final List<Map<String, dynamic>> _executionLog = [];

  // الحد الأقصى لسجل التنفيذ
  static const int maxLogSize = 100;

  CommandEngine({
    required CommandRegistry registry,
    Map<String, dynamic>? adapters,
  })  : _registry = registry {
    if (adapters != null) {
      _adapters = adapters;
    } else {
      _initializeAdapters();
    }
  }

  // ============================================================
  // 🔧 تهيئة الـ Adapters
  // ============================================================

  void _initializeAdapters() {
    final party = PartyAdapter();
    final product = ProductAdapter();
    final sales = SalesAdapter();
    final purchase = PurchaseAdapter();
    final salesReturn = SalesReturnAdapter();
    final purchaseReturn = PurchaseReturnAdapter();
    final voucher = VoucherAdapter();
    final payment = PaymentAdapter();
    final pos = PosAdapter();
    final accounting = AccountingAdapter();
    final warehouse = WarehouseAdapter();
    final inventoryReport = InventoryReportAdapter();
    final stockAlert = StockAlertAdapter();
    final financialReport = FinancialReportAdapter();
    final salesReport = SalesReportAdapter();
    final purchaseReport = PurchaseReportAdapter();

    // Dart objects do not support reflective method lookup. Each adapter is
    // therefore exposed as an explicit, typed method table. This keeps the
    // capability registry and executable dispatch contract aligned.
    _adapters = {
      'PartyAdapter': {
        'getParties': party.getParties,
        'createParty': party.createParty,
        'findParty': party.findParty,
        'getPartyBalances': party.getPartyBalances,
        'getPartyStats': party.getPartyStats,
        'getCustomerSupplierStats': party.getCustomerSupplierStats,
        'updatePreferredCurrency': party.updatePreferredCurrency,
        'togglePartyStatus': party.togglePartyStatus,
        'updateParty': party.updateParty,
      },
      'ProductAdapter': {
        'getProducts': product.getProducts,
        'createProduct': product.createProduct,
        'updateStock': product.updateStock,
        'getStockReport': product.getStockReport,
        'quickSearch': product.quickSearch,
        'getLowStockProducts': product.getLowStockProducts,
      },
      'SalesAdapter': {
        'createInvoice': sales.createInvoice,
        'getInvoices': sales.getInvoices,
        'getInvoice': sales.getInvoice,
        'cancelInvoice': sales.cancelInvoice,
        'getSalesStats': sales.getSalesStats,
      },
      'PurchaseAdapter': {
        'createPurchase': purchase.createPurchase,
        'getPurchases': purchase.getPurchases,
        'getPurchaseStats': purchase.getPurchaseStats,
        'getPurchaseById': purchase.getPurchaseById,
      },
      'SalesReturnAdapter': {
        'createReturn': salesReturn.createReturn,
        'getReturns': salesReturn.getReturns,
        'getReturnStats': salesReturn.getReturnStats,
        'getReturnById': salesReturn.getReturnById,
        'deleteReturn': salesReturn.deleteReturn,
      },
      'PurchaseReturnAdapter': {
        'createReturn': purchaseReturn.createReturn,
        'getReturns': purchaseReturn.getReturns,
        'getReturnById': purchaseReturn.getReturnById,
        'deleteReturn': purchaseReturn.deleteReturn,
      },
      'VoucherAdapter': {
        'createReceiptVoucher': voucher.createReceiptVoucher,
        'createPaymentVoucher': voucher.createPaymentVoucher,
        'getReceiptVouchers': voucher.getReceiptVouchers,
        'getPaymentVouchers': voucher.getPaymentVouchers,
        'getReceiptVoucherById': voucher.getReceiptVoucherById,
        'getPaymentVoucherById': voucher.getPaymentVoucherById,
      },
      'PaymentAdapter': {
        'createReceipt': payment.createReceipt,
        'createPayment': payment.createPayment,
        'getPayments': payment.getPayments,
        'getPaymentStats': payment.getPaymentStats,
        'getPaymentById': payment.getPaymentById,
      },
      'PosAdapter': {
        'openSession': pos.openSession,
        'closeSession': pos.closeSession,
        'createTransaction': pos.createTransaction,
        'createReturn': pos.createReturn,
        'getCashierStats': pos.getCashierStats,
        'getTransactions': pos.getTransactions,
        'getSessions': pos.getSessions,
      },
      'AccountingAdapter': {
        'createAccount': accounting.createAccount,
        'getTrialBalance': accounting.getTrialBalance,
        'getIncomeStatement': accounting.getIncomeStatement,
        'getCashFlow': accounting.getCashFlow,
        'getJournalEntries': accounting.getJournalEntries,
        'getAccountBalance': accounting.getAccountBalance,
        'getDashboardSummary': accounting.getDashboardSummary,
        'getAccountLedger': accounting.getAccountLedger,
      },
      'WarehouseAdapter': {
        'getWarehouses': warehouse.getWarehouses,
        'createWarehouse': warehouse.createWarehouse,
        'updateWarehouse': warehouse.updateWarehouse,
        'deleteWarehouse': warehouse.deleteWarehouse,
        'getWarehouseById': warehouse.getWarehouseById,
        'getWarehouseStatsWithParams': warehouse.getWarehouseStatsWithParams,
      },
      'InventoryReportAdapter': {
        'getInventoryReport': inventoryReport.getInventoryReport,
        'getInventoryByCategory': inventoryReport.getInventoryByCategory,
        'getInventoryMovements': inventoryReport.getInventoryMovements,
        'getLowStockReport': inventoryReport.getLowStockReport,
        'getInventoryValuation': inventoryReport.getInventoryValuation,
        'getInventoryQuickSummary': inventoryReport.getInventoryQuickSummary,
      },
      'StockAlertAdapter': {
        'getStockAlerts': stockAlert.getStockAlerts,
        'getProductAlerts': stockAlert.getProductAlerts,
        'resolveStockAlert': stockAlert.resolveStockAlert,
        'resolveProductAlerts': stockAlert.resolveProductAlerts,
        'checkAndCreateAlerts': stockAlert.checkAndCreateAlerts,
        'getAlertStats': stockAlert.getAlertStats,
        'cleanOldAlerts': stockAlert.cleanOldAlerts,
      },
      'FinancialReportAdapter': {
        'getTrialBalance': financialReport.getTrialBalance,
        'getIncomeStatement': financialReport.getIncomeStatement,
        'getBalanceSheet': financialReport.getBalanceSheet,
        'getCashFlowStatement': financialReport.getCashFlowStatement,
        'getFinancialSummary': financialReport.getFinancialSummary,
        'comparePeriods': financialReport.comparePeriods,
        'getMainAccountBalances': financialReport.getMainAccountBalances,
        'getFinancialRatios': financialReport.getFinancialRatios,
      },
      'SalesReportAdapter': {
        'getSalesReport': salesReport.getSalesReport,
        'getSalesByParty': salesReport.getSalesByParty,
        'getPartyStatement': salesReport.getPartyStatement,
        'getSalesReturnsReport': salesReport.getSalesReturnsReport,
        'getDailySalesReport': salesReport.getDailySalesReport,
        'getMonthlySalesReport': salesReport.getMonthlySalesReport,
        'getSalesByProduct': salesReport.getSalesByProduct,
        'getSalesByPaymentMethod': salesReport.getSalesByPaymentMethod,
      },
      'PurchaseReportAdapter': {
        'getPurchaseReport': purchaseReport.getPurchaseReport,
        'getPurchasesByParty': purchaseReport.getPurchasesByParty,
        'getPurchasePartyStatement': purchaseReport.getPurchasePartyStatement,
        'getPurchaseReturnsReport': purchaseReport.getPurchaseReturnsReport,
        'getDailyPurchaseReport': purchaseReport.getDailyPurchaseReport,
      },
    };
  }

  // ============================================================
  // 🚀 تنفيذ أمر واحد
  // ============================================================

  /// تنفيذ أمر من JSON
  Future<AIResponse> executeCommand(Map<String, dynamic> command) async {
    final stopwatch = Stopwatch()..start();

    try {
      // 1. استخراج اسم الأمر
      final commandName = command['command'] as String?;
      if (commandName == null || commandName.isEmpty) {
        return AIResponse.error('tr_local_09b1d0'.tr());
      }

      // 2. البحث عن القدرة
      final capability = _registry.find(commandName);
      if (capability == null) {
        return AIResponse.error('الأمر غير معروف: $commandName');
      }

      final requiredPermission = capability.permissionLevel;
      if (requiredPermission != null) {
        final permissions = command['permissions'] is List
            ? (command['permissions'] as List).whereType<String>().toSet()
            : <String>{};
        final isOwner = command['isOwner'] == true;
        final isAdmin = command['isAdmin'] == true || isOwner;
        final allowed = switch (requiredPermission) {
          'system_owner' => isOwner,
          'admin' => isAdmin,
          _ => permissions.contains(requiredPermission),
        };
        if (!allowed) {
          return AIResponse.error(
            'لا تملك الصلاحية المطلوبة لتنفيذ هذا الأمر.',
            command: commandName,
          );
        }
      }

      // 3. استخراج المعاملات
      final params = command['parameters'] as Map<String, dynamic>? ?? {};

      // ✅ إضافة companyId إذا كان موجوداً في الأمر
      if (command.containsKey('companyId') && command['companyId'] != null) {
        params['companyId'] = command['companyId'];
      }

      // 4. التحقق من المعاملات المطلوبة
      final validationError = _validateParameters(capability, params);
      if (validationError != null) {
        return AIResponse.error(validationError, command: commandName);
      }

      // 5. التحقق من الموافقة المسبقة (إذا كان الأمر يتطلب موافقة)
      if (_requiresExplicitConfirmation(capability) &&
          command['confirmed'] != true) {
        return AIResponse.confirmation(
          message: 'tr_local_3e923a'.tr(),
          command: commandName,
          parameters: params,
          confirmationMessage: 'tr_local_84423c'.tr(),
        );
      }

      // 6. العثور على الـ Adapter المناسب
      final adapter = _adapters[capability.adapter];
      if (adapter == null) {
        return AIResponse.error(
          'الـ Adapter غير موجود: ${capability.adapter}',
          command: commandName,
        );
      }

      // 7. تنفيذ الأمر مرة واحدة فقط.
      // لا تعاود الاستدعاء عند ArgumentError: قد يصدر الخطأ من داخل
      // الخدمة بعد بدء معاملة أو كتابة بيانات، وإعادة المحاولة هنا قد
      // تنفذ الأثر الجانبي مرتين. جميع دوال الـ adapters تستقبل params.
      final method = adapter[capability.method];
      if (method is! Future<dynamic> Function(Map<String, dynamic>)) {
        return AIResponse.error(
          'تعريف دالة التنفيذ غير صالح: ${capability.adapter}.${capability.method}',
          command: commandName,
        );
      }
      final result = await method(params);

      // 8. تسجيل التنفيذ
      _logExecution(commandName, params, result, stopwatch.elapsedMilliseconds);

      // 9. إرجاع النتيجة
      if (result is AIResponse) {
        return result;
      }

      // إذا كانت النتيجة Map، نحولها إلى AIResponse
      if (result is Map<String, dynamic>) {
        return AIResponse.fromJson(result);
      }

      // إذا كانت النتيجة String
      if (result is String) {
        return AIResponse.success(
          message: result,
          command: commandName,
          parameters: params,
          executionTimeMs: stopwatch.elapsedMilliseconds,
        );
      }

      // أي نوع آخر
      return AIResponse.success(
        message: 'tr_local_b65586'.tr(),
        data: {'result': result},
        command: commandName,
        parameters: params,
        executionTimeMs: stopwatch.elapsedMilliseconds,
      );
    } catch (e) {
      final failedCommand =
          command['command'] is String ? command['command'] as String : 'unknown';
      final rawParameters = command['parameters'];
      final failedParameters = rawParameters is Map<String, dynamic>
          ? rawParameters
          : <String, dynamic>{};
      _logExecution(
        failedCommand,
        failedParameters,
        const {'success': false},
        stopwatch.elapsedMilliseconds,
      );
      return AIResponse.error(
        'خطأ في التنفيذ: $e',
        command: failedCommand,
        parameters: failedParameters,
      );
    }
  }

  // ============================================================
  // 🔍 تنفيذ أمر من نص (للاستخدام المباشر)
  // ============================================================

  /// تنفيذ أمر من JSON String
  Future<AIResponse> executeCommandString(String commandJson) async {
    try {
      final command = jsonDecode(commandJson) as Map<String, dynamic>;
      return await executeCommand(command);
    } catch (e) {
      return AIResponse.error('خطأ في تحليل الأمر: $e');
    }
  }

  // ============================================================
  // 📋 تنفيذ أوامر متعددة (دفعة واحدة)
  // ============================================================

  /// تنفيذ مجموعة أوامر
  Future<List<AIResponse>> executeBatch(
      List<Map<String, dynamic>> commands) async {
    final results = <AIResponse>[];

    for (final command in commands) {
      final result = await executeCommand(command);
      results.add(result);

      // إذا فشل أمر، نوقف التنفيذ (يمكن تعديل هذا السلوك)
      if (!result.success && !result.requiresConfirmation) {
        break;
      }
    }

    return results;
  }

  // ============================================================
  // 🔧 التحقق من المعاملات
  // ============================================================

  bool _requiresExplicitConfirmation(AICapability capability) {
    if (capability.requiresApproval) return true;

    const mutatingPrefixes = [
      'create_',
      'update_',
      'delete_',
      'cancel_',
      'post_',
      'approve_',
      'reject_',
      'adjust_',
      'transfer_',
      'open_',
      'close_',
      'start_',
      'add_',
      'remove_',
      'set_',
      'record_',
      'issue_',
      'reverse_',
      'void_',
      'sync_',
      'toggle_',
      'resolve_',
      'clean_',
      'check_and_create_',
    ];

    return mutatingPrefixes.any(capability.command.startsWith);
  }

  String? _validateParameters(
      AICapability capability, Map<String, dynamic> params) {
    for (final requiredName in capability.requiredParameterNames) {
      if (!params.containsKey(requiredName) || params[requiredName] == null) {
        return capability.getMissingParameterMessage(requiredName) ??
            'المعطى "$requiredName" مطلوب';
      }
    }

    // التحقق من جميع المعاملات، بما فيها الاختيارية عند إرسالها.
    for (final param in capability.parameters) {
      final hasValue = params.containsKey(param.name) &&
          params[param.name] != null;
      if (!hasValue) {
        if (param.required) {
          return 'المعطى "${param.name}" مطلوب (${param.description})';
        }
        continue;
      }

      final value = params[param.name];
      final validationError = _validateParameterType(param, value);
      if (validationError != null) {
        return validationError;
      }

      // النموذج يرسل التواريخ كنصوص ISO؛ حوّلها إلى DateTime قبل وصولها
      // إلى الـ Adapters التي تقرأها باستخدام (as DateTime?).
      if ((param.type == ParameterType.date ||
              param.type == ParameterType.datetime) &&
          value is String) {
        params[param.name] = DateTime.parse(value);
      }

      if (param.enumValues != null &&
          value is String &&
          !param.enumValues!.contains(value)) {
        return 'القيمة "$value" ${'tr_local_e46c2c'.tr()} "${param.name}". القيم المسموحة: ${param.enumValues!.join(', ')}';
      }
    }

    return null;
  }

  String? _validateParameterType(AIParameter param, dynamic value) {
    switch (param.type) {
      case ParameterType.string:
        if (value is! String) {
          return 'المعطى "${param.name}" يجب أن يكون نصاً';
        }
        break;

      case ParameterType.number:
        if (value is! num) {
          return 'المعطى "${param.name}" يجب أن يكون رقماً';
        }
        break;

      case ParameterType.boolean:
        if (value is! bool) {
          return 'المعطى "${param.name}" يجب أن يكون صح/خطأ (true/false)';
        }
        break;

      case ParameterType.array:
        if (value is! List) {
          return 'المعطى "${param.name}" يجب أن يكون قائمة';
        }
        break;

      case ParameterType.object:
        if (value is! Map) {
          return 'المعطى "${param.name}" يجب أن يكون كائناً';
        }
        break;

      case ParameterType.date:
        if (value is! DateTime &&
            (value is! String || !_isValidDate(value))) {
          return 'المعطى "${param.name}" يجب أن يكون تاريخاً (YYYY-MM-DD)';
        }
        break;

      case ParameterType.datetime:
        if (value is! DateTime &&
            (value is! String || !_isValidDateTime(value))) {
          return 'المعطى "${param.name}" يجب أن يكون تاريخاً ووقتاً (YYYY-MM-DDTHH:mm:ss)';
        }
        break;

      case ParameterType.time:
        if (value is! String || !_isValidTime(value)) {
          return 'المعطى "${param.name}" يجب أن يكون وقتاً (HH:mm:ss)';
        }
        break;
    }

    return null;
  }

  // ============================================================
  // 📝 دوال مساعدة للتحقق من التواريخ والأوقات
  // ============================================================

  bool _isValidDate(String date) {
    try {
      DateTime.parse(date);
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _isValidDateTime(String dateTime) {
    try {
      DateTime.parse(dateTime);
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _isValidTime(String time) {
    try {
      final parts = time.split(':');
      if (parts.length != 3) return false;
      final hour = int.parse(parts[0]);
      final minute = int.parse(parts[1]);
      final second = int.parse(parts[2]);
      return hour >= 0 &&
          hour < 24 &&
          minute >= 0 &&
          minute < 60 &&
          second >= 0 &&
          second < 60;
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // 📊 سجل التنفيذ
  // ============================================================

  void _logExecution(
    String command,
    Map<String, dynamic> params,
    dynamic result,
    int durationMs,
  ) {
    _executionLog.add({
      'timestamp': DateTime.now().toIso8601String(),
      'command': command,
      'parameters': params,
      'success': result is AIResponse
          ? result.success
          : result is Map
              ? result['success'] == true
              : true,
      'durationMs': durationMs,
    });

    // الحفاظ على حجم السجل
    if (_executionLog.length > maxLogSize) {
      _executionLog.removeAt(0);
    }
  }

  /// الحصول على سجل التنفيذ
  List<Map<String, dynamic>> getExecutionLog({int? limit}) {
    final log = List<Map<String, dynamic>>.from(_executionLog.reversed);
    if (limit != null && limit > 0) {
      return log.take(limit).toList();
    }
    return log;
  }

  /// مسح سجل التنفيذ
  void clearExecutionLog() {
    _executionLog.clear();
  }

  // ============================================================
  // 📊 إحصائيات التنفيذ
  // ============================================================

  Map<String, dynamic> getExecutionStats() {
    if (_executionLog.isEmpty) {
      return {
        'totalExecutions': 0,
        'successCount': 0,
        'failureCount': 0,
        'averageDurationMs': 0,
      };
    }

    final total = _executionLog.length;
    final successCount =
        _executionLog.where((e) => e['success'] == true).length;
    final failureCount = total - successCount;
    final totalDuration = _executionLog.fold<int>(
      0,
      (sum, e) => sum + (e['durationMs'] as int),
    );

    // الأوامر الأكثر تنفيذاً
    final commandCounts = <String, int>{};
    for (final entry in _executionLog) {
      final cmd = entry['command'] as String;
      commandCounts[cmd] = (commandCounts[cmd] ?? 0) + 1;
    }

    final sortedCommands = commandCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return {
      'totalExecutions': total,
      'successCount': successCount,
      'failureCount': failureCount,
      'successRate':
          total > 0 ? (successCount / total * 100).toStringAsFixed(1) : '0',
      'averageDurationMs':
          total > 0 ? (totalDuration / total).toStringAsFixed(0) : '0',
      'mostUsedCommands': sortedCommands.take(5).toList(),
    };
  }

  // ============================================================
  // 🧪 أوامر مساعدة
  // ============================================================

  /// Whether a registered command has a concrete adapter method.
  bool hasAdapterMethodForCommand(String commandName) {
    final capability = _registry.find(commandName);
    if (capability == null) return false;
    final adapter = _adapters[capability.adapter];
    if (adapter is! Map) return false;
    final method = adapter[capability.method];
    return method is Future<dynamic> Function(Map<String, dynamic>);
  }

  /// الحصول على معلومات عن أمر معين
  Map<String, dynamic> getCommandInfo(String commandName) {
    final capability = _registry.find(commandName);
    if (capability == null) {
      return {'exists': false, 'message': 'tr_local_f623a5'.tr()};
    }

    return {
      'exists': true,
      'command': capability.command,
      'description': capability.description,
      'category': capability.category,
      'parameters': capability.parameters.map((p) => p.toJson()).toList(),
      'requiresApproval': capability.requiresApproval,
      'adapter': capability.adapter,
      'method': capability.method,
      'examples': capability.examples,
    };
  }

  /// الحصول على قائمة الأوامر المتاحة
  List<String> getAvailableCommands() {
    return _registry.allCommandNames;
  }

  /// التحقق من صحة أمر (بدون تنفيذ)
  AIResponse? validateCommand(Map<String, dynamic> command) {
    try {
      final commandName = command['command'] as String?;
      if (commandName == null || commandName.isEmpty) {
        return AIResponse.error('tr_local_09b1d0'.tr());
      }

      final capability = _registry.find(commandName);
      if (capability == null) {
        return AIResponse.error('الأمر غير معروف: $commandName');
      }

      final params = command['parameters'] as Map<String, dynamic>? ?? {};
      final validationError = _validateParameters(capability, params);
      if (validationError != null) {
        return AIResponse.error(validationError, command: commandName);
      }

      return AIResponse.success(
        message: 'tr_local_cd3ea0'.tr(),
        command: commandName,
        parameters: params,
      );
    } catch (e) {
      return AIResponse.error('خطأ في التحقق: $e');
    }
  }

  // ============================================================
  // 🔧 دوال مساعدة لإعادة المحاولة
  // ============================================================

  /// تنفيذ أمر مع إعادة المحاولة عند الفشل
  Future<AIResponse> executeWithRetry(
    Map<String, dynamic> command, {
    int maxRetries = 3,
    Duration delay = const Duration(seconds: 1),
  }) async {
    int attempts = 0;
    AIResponse? lastResponse;

    while (attempts < maxRetries) {
      attempts++;
      final response = await executeCommand(command);

      if (response.success || response.requiresConfirmation) {
        return response;
      }

      lastResponse = response;

      if (attempts < maxRetries) {
        await Future.delayed(delay * attempts);
      }
    }

    return lastResponse ??
        AIResponse.error('فشل التنفيذ بعد $maxRetries محاولات');
  }

  // ============================================================
  // 🗑️ التخلص من الموارد
  // ============================================================

  void dispose() {
    _executionLog.clear();
  }

  @override
  String toString() {
    return 'CommandEngine(commands: ${_registry.totalCommands}, logSize: ${_executionLog.length})';
  }
}
