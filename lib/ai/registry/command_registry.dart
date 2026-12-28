// lib/ai/registry/command_registry.dart

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/ai_capability.dart';
import '../capabilities/party_capabilities.dart';
import '../capabilities/product_capabilities.dart';
import '../capabilities/sales_capabilities.dart';
import '../capabilities/purchase_capabilities.dart';
import '../capabilities/sales_return_capabilities.dart';
import '../capabilities/purchase_return_capabilities.dart';
import '../capabilities/voucher_capabilities.dart';
import '../capabilities/payment_capabilities.dart';
import '../capabilities/pos_capabilities.dart';
import '../capabilities/accounting_capabilities.dart';

// ============================================================
// 🆕 استيرادات القدرات الجديدة
// ============================================================
import '../capabilities/warehouse_capabilities.dart';
import '../capabilities/inventory_report_capabilities.dart';
import '../capabilities/stock_alert_capabilities.dart';
import '../capabilities/financial_report_capabilities.dart';
import '../capabilities/sales_report_capabilities.dart';
import '../capabilities/purchase_report_capabilities.dart';

import 'package:easy_localization/easy_localization.dart';
/// سجل الأوامر - يحتوي على جميع قدرات النظام
class CommandRegistry {
  // الخريطة الرئيسية: commandName -> AICapability
  final Map<String, AICapability> _capabilities = {};

  // فهرس الفئات: categoryName -> List<AICapability>
  final Map<String, List<AICapability>> _categoryIndex = {};

  // قائمة الأوامر التي تتطلب موافقة
  final Set<String> _commandsRequiringApproval = {};

  CommandRegistry() {
    _registerAll();
  }

  // ============================================================
  // 🔧 تسجيل جميع القدرات
  // ============================================================

  void _registerAll() {
    // 📦 الجهات - ✅ استخدام getCapabilities()
    for (final cap in PartyCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📦 المنتجات والمخزون - ✅ استخدام getCapabilities()
    for (final cap in ProductCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📦 المبيعات - ✅ استخدام getCapabilities()
    for (final cap in SalesCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📦 المشتريات - ✅ استخدام getCapabilities()
    for (final cap in PurchaseCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📦 مرتجعات المبيعات - ✅ استخدام getCapabilities()
    for (final cap in SalesReturnCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📦 مرتجعات المشتريات - ✅ استخدام getCapabilities()
    for (final cap in PurchaseReturnCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📦 السندات - ✅ استخدام getCapabilities()
    for (final cap in VoucherCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📦 المدفوعات - ✅ استخدام getCapabilities()
    for (final cap in PaymentCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📦 نقاط البيع - ✅ استخدام getCapabilities()
    for (final cap in PosCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📦 المحاسبة - ✅ استخدام getCapabilities()
    for (final cap in AccountingCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 🏚️ المخازن - ✅ استخدام getCapabilities()
    for (final cap in WarehouseCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📊 تقارير المخزون - ✅ استخدام getCapabilities()
    for (final cap in InventoryReportCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 🔔 تنبيهات المخزون - ✅ استخدام getCapabilities()
    for (final cap in StockAlertCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📈 التقارير المالية - ✅ استخدام getCapabilities()
    for (final cap in FinancialReportCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📊 تقارير المبيعات - ✅ استخدام getCapabilities()
    for (final cap in SalesReportCapabilities.getCapabilities()) {
      _register(cap);
    }

    // 📊 تقارير المشتريات - ✅ استخدام getCapabilities()
    for (final cap in PurchaseReportCapabilities.getCapabilities()) {
      _register(cap);
    }
  }

  // ============================================================
  // 🔧 تسجيل قدرة واحدة
  // ============================================================

  void _register(AICapability capability) {
    if (_capabilities.containsKey(capability.command)) {
      final existing = _capabilities[capability.command]!;
      throw StateError(
        'Duplicate AI command "${capability.command}" registered by '
        '${existing.adapter}.${existing.method} and '
        '${capability.adapter}.${capability.method}.',
      );
    }

    // تسجيل في الخريطة الرئيسية
    _capabilities[capability.command] = capability;

    // تسجيل في فهرس الفئات
    final category = capability.category ?? 'wallet_payment_other'.tr();
    _categoryIndex.putIfAbsent(category, () => []);
    _categoryIndex[category]!.add(capability);

    // تسجيل الأوامر التي تتطلب موافقة
    if (capability.requiresApproval) {
      _commandsRequiringApproval.add(capability.command);
    }
  }

  // ============================================================
  // 🔍 البحث عن قدرة
  // ============================================================

  /// البحث عن قدرة بالاسم
  AICapability? find(String command) {
    return _capabilities[command];
  }

  /// البحث عن قدرة مع التحقق من وجودها
  AICapability findOrThrow(String command) {
    final capability = _capabilities[command];
    if (capability == null) {
      throw Exception('الأمر غير معروف: $command');
    }
    return capability;
  }

  /// التحقق من وجود أمر
  bool contains(String command) {
    return _capabilities.containsKey(command);
  }

  /// التحقق من أن الأمر يتطلب موافقة
  bool requiresApproval(String command) {
    return _commandsRequiringApproval.contains(command);
  }

  // ============================================================
  // 📋 جلب القوائم
  // ============================================================

  /// جلب جميع الأوامر
  List<AICapability> get allCommands {
    return _capabilities.values.toList();
  }

  /// جلب أسماء جميع الأوامر
  List<String> get allCommandNames {
    return _capabilities.keys.toList();
  }

  /// جلب عدد الأوامر الكلي
  int get totalCommands => _capabilities.length;

  /// جلب جميع الفئات
  List<String> get categories {
    return _categoryIndex.keys.toList()..sort();
  }

  /// جلب الأوامر حسب الفئة
  List<AICapability> getByCategory(String category) {
    return _categoryIndex[category] ?? [];
  }

  /// جلب الأوامر التي تتطلب موافقة
  List<AICapability> get commandsRequiringApproval {
    return _commandsRequiringApproval
        .map((name) => _capabilities[name]!)
        .toList();
  }

  // ============================================================
  // 🔍 البحث والتصفية
  // ============================================================

  /// البحث في الأوامر (حسب الوصف والاسم)
  List<AICapability> search(String query) {
    if (query.isEmpty) return allCommands;

    final lowerQuery = query.toLowerCase();
    return allCommands.where((cap) {
      return cap.command.toLowerCase().contains(lowerQuery) ||
          cap.description.contains(query) ||
          (cap.category?.contains(query) ?? false) ||
          (cap.examples?.any((e) => e.contains(query)) ?? false);
    }).toList();
  }

  /// البحث عن طريق الـ Adapter
  List<AICapability> getByAdapter(String adapterName) {
    return allCommands.where((cap) => cap.adapter == adapterName).toList();
  }

  // ============================================================
  // 📄 إنشاء الكتالوجات (لإرسالها للذكاء الاصطناعي)
  // ============================================================

  /// كتالوج كامل بالتفاصيل
  String getFullCatalog() {
    final catalog = {
      'version': '1.0.0',
      'totalCommands': totalCommands,
      'categories': _categoryIndex.map((category, capabilities) {
        return MapEntry(
          category,
          capabilities.map((cap) => cap.toJson()).toList(),
        );
      }),
    };
    return jsonEncode(catalog);
  }

  /// كتالوج مبسط (للذكاء الاصطناعي)
  String getSimplifiedCatalog() {
    final commands = allCommands.map((cap) => cap.toSimplifiedJson()).toList();
    return jsonEncode(commands);
  }

  /// كتالوج خفيف (للأوامر السريعة)
  String getLightCatalog() {
    final commands = allCommands.map((cap) {
      return {
        'command': cap.command,
        'description': cap.description,
        'parameters': cap.parameters.map((p) => p.name).toList(),
        'requiresApproval': cap.requiresApproval,
      };
    }).toList();
    return jsonEncode(commands);
  }

  /// كتالوج حسب الفئة
  String getCatalogByCategory(String category) {
    final commands = getByCategory(category);
    return jsonEncode(commands.map((cap) => cap.toSimplifiedJson()).toList());
  }

  // ============================================================
  // 📊 إحصائيات السجل
  // ============================================================

  Map<String, dynamic> getStats() {
    // عدد الأوامر حسب الفئة
    final categoryStats = <String, int>{};
    _categoryIndex.forEach((category, capabilities) {
      categoryStats[category] = capabilities.length;
    });

    // عدد الأوامر حسب الـ Adapter
    final adapterStats = <String, int>{};
    for (final cap in allCommands) {
      adapterStats[cap.adapter] = (adapterStats[cap.adapter] ?? 0) + 1;
    }

    return {
      'totalCommands': totalCommands,
      'totalCategories': categories.length,
      'commandsRequiringApproval': _commandsRequiringApproval.length,
      'categoryStats': categoryStats,
      'adapterStats': adapterStats,
      'categories': categories,
    };
  }

  // ============================================================
  // 🔧 دوال مساعدة للـ Debug
  // ============================================================

  @override
  String toString() {
    return 'CommandRegistry(totalCommands: $totalCommands, categories: ${categories.length})';
  }

  /// طباعة جميع الأوامر في الكونسول (للتطوير)
  void printAllCommands() {
    debugPrint('📋 Command Registry ($totalCommands commands):');
    debugPrint('─' * 60);

    for (final category in categories) {
      debugPrint('\n📂 $category:');
      final commands = getByCategory(category);
      for (final cap in commands) {
        final approval = cap.requiresApproval ? '🔒' : '🔓';
        final requiredParams = cap.requiredParameterNames.isNotEmpty
            ? ' (${cap.requiredParameterNames.join(", ")})'
            : '';
        debugPrint(
            '  $approval ${cap.command} → ${cap.adapter}.${cap.method}$requiredParams');
      }
    }
    debugPrint('\n${'─' * 60}');
    debugPrint(
        '🔒 Requires Approval: ${_commandsRequiringApproval.length} commands');
  }

  /// طباعة كتالوج مبسط (للتطوير)
  void printSimplifiedCatalog() {
    debugPrint('📄 Simplified Catalog:');
    debugPrint('─' * 60);
    debugPrint(getSimplifiedCatalog());
  }
}
