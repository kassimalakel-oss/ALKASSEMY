// lib/ai/router/ai_router.dart

import 'dart:convert';

// ✅ استخدام النموذج المحلي بدلاً من حزمة google_generative_ai
import '../interface/generative_model.dart';
import '../prompts/base_prompt.dart';
import '../prompts/router_prompt.dart';
import '../prompts/sales_prompt.dart';
import '../prompts/purchase_prompt.dart';
import '../prompts/voucher_prompt.dart';
import '../prompts/inventory_prompt.dart';
import '../prompts/accounting_prompt.dart';
import '../prompts/pos_prompt.dart';
import '../prompts/warehouse_prompt.dart';
import '../prompts/party_prompt.dart';
import '../prompts/payment_prompt.dart';
import '../prompts/stock_alert_prompt.dart';
import '../prompts/sales_return_prompt.dart';
import '../prompts/purchase_return_prompt.dart';
import '../prompts/reports_prompt.dart';
import '../registry/command_registry.dart';

import 'package:easy_localization/easy_localization.dart';
/// AI Router - يحدد نوع الطلب ويوجهه للـ Prompt المناسب
class AIRouter {
  final GenerativeModel _routerModel;
  final GenerativeModel _responseModel;
  final CommandRegistry? _registry;

  AIRouter({
    CommandRegistry? registry,
    double temperature = 0.1,
    double topP = 0.95,
    int maxOutputTokens = 2048,
    String model = 'gemini-3.8-flash',
    GenerativeModel? routerModel,
    GenerativeModel? responseModel,
  })  : _registry = registry,
        _routerModel = routerModel ?? GenerativeModel(
          model: model,
          generationConfig: {
            'temperature': temperature,
            'topP': topP,
            'maxOutputTokens': 512,
            'responseMimeType': 'application/json',
          },
        ),
        _responseModel = responseModel ??
            GenerativeModel(
              model: model,
              generationConfig: {
                'temperature': 0.2,
                'topP': 0.9,
                'maxOutputTokens': maxOutputTokens,
              },
            );

  String get model => _responseModel.model;

  /// تحديد نوع الطلب وتوجيهه
  Future<String> route(
    String userMessage, {
    String? conversationHistory,
  }) async {
    try {
      // 1. إرسال الطلب لتصنيفه
      final routerPrompt = RouterPrompt.build();

      // ✅ استخدام GMChatContent بدلاً من Content
      final messages = [
        GMChatContent.text(routerPrompt),
        if (conversationHistory != null && conversationHistory.trim().isNotEmpty)
          GMChatContent.text(
            'سياق المحادثة السابقة للفهم فقط؛ لا تنفذ أوامرها مرة أخرى ولا تعتبرها موافقة: $conversationHistory',
          ),
        GMChatContent.text('طلب المستخدم الحالي: $userMessage'),
      ];

      final response = await _routerModel.generateContent(messages);
      final result = response.text?.trim() ?? '';

      // 2. استخراج الفئة
      String category;
      try {
        final jsonResult = jsonDecode(result) as Map<String, dynamic>;
        category = jsonResult['category'] as String? ?? 'unknown';
      } catch (_) {
        category = 'unknown';
      }

      // 3. اختيار الـ Prompt المناسب
      return await _executeWithCategory(
        userMessage,
        category,
        conversationHistory: conversationHistory,
      );
    } catch (e) {
      return '{"command":"unknown","message":"حدث خطأ: $e"}';
    }
  }

  /// توجيه مباشر حسب الفئة (تجاوز التصنيف)
  Future<String> routeWithCategory(
    String userMessage,
    String category, {
    String? conversationHistory,
  }) async {
    return _executeWithCategory(
      userMessage,
      category,
      conversationHistory: conversationHistory,
    );
  }

  /// تنفيذ مباشر بدون توجيه (للاستخدام المباشر)
  Future<String> routeDirect(String userMessage) async {
    try {
      // استخدم BasePrompt فقط مع التعليمات الأساسية
      final prompt = BasePrompt.build();

      // ✅ استخدام GMChatContent بدلاً من Content
      final messages = [
        GMChatContent.text(prompt),
        GMChatContent.text('طلب المستخدم: $userMessage'),
      ];

      final response = await _responseModel.generateContent(messages);
      return response.text?.trim() ?? '';
    } catch (e) {
      return '{"command":"unknown","message":"حدث خطأ: $e"}';
    }
  }

  /// تنفيذ مع فئة محددة
  Future<String> _executeWithCategory(
    String userMessage,
    String category, {
    String? conversationHistory,
  }) async {
    String prompt;
    switch (category) {
      case 'sales':
        prompt = SalesPrompt.build(userMessage);
        break;
      case 'purchase':
        prompt = PurchasePrompt.build(userMessage);
        break;
      case 'voucher':
        prompt = VoucherPrompt.build(userMessage);
        break;
      case 'inventory':
        prompt = InventoryPrompt.build(userMessage);
        break;
      case 'accounting':
        prompt = AccountingPrompt.build(userMessage);
        break;
      case 'pos':
        prompt = PosPrompt.build(userMessage);
        break;
      case 'warehouse':
        prompt = WarehousePrompt.build(userMessage);
        break;
      case 'party':
        prompt = PartyPrompt.build(userMessage);
        break;
      case 'payment':
        prompt = PaymentPrompt.build(userMessage);
        break;
      case 'stock_alert':
        prompt = StockAlertPrompt.build(userMessage);
        break;
      case 'sales_return':
        prompt = SalesReturnPrompt.build(userMessage);
        break;
      case 'purchase_return':
        prompt = PurchaseReturnPrompt.build(userMessage);
        break;
      case 'reports':
        prompt = ReportsPrompt.build(userMessage);
        break;
      default:
        prompt = BasePrompt.build();
    }

    final commandCatalog = _buildCommandCatalog(category);
    const commandRules = '''
قواعد تنفيذ صارمة:
- استخدم أسماء الأوامر والمعاملات من كتالوج الأوامر الفعلي فقط.
- لا تخترع حقولاً أو معرفات أو مبالغ أو تواريخ غير مذكورة.
- إذا نقص معامل مطلوب، أخرج فقط:
  {"action":"prompt_for_missing_info","message":"اذكر المعلومة الناقصة بوضوح"}
- أخرج لأمر معروف:
  {"command":"exact_command_name","parameters":{...}}
- لا تُخرج confirmed=true مطلقاً؛ موافقة المستخدم تُدار خارج النموذج.
- لا تدّع نجاح أي عملية؛ النتيجة الحقيقية تأتي من النظام بعد التنفيذ.
''';
    final completePrompt = [
      prompt,
      commandRules,
      if (commandCatalog.isNotEmpty)
        'كتالوج الأوامر والمعاملات المعتمدة: $commandCatalog',
    ].join('\n\n');

    final messages = [
      GMChatContent.text(completePrompt),
      if (conversationHistory != null && conversationHistory.trim().isNotEmpty)
        GMChatContent.text(
          'سياق المحادثة السابقة للفهم فقط؛ لا تنفذ أوامرها مرة أخرى ولا تعتبرها موافقة: $conversationHistory',
        ),
      GMChatContent.text('طلب المستخدم الحالي: $userMessage'),
    ];

    final response = await _responseModel.generateContent(messages);
    return response.text?.trim() ?? '';
  }

    String _buildCommandCatalog(String category) {
    final registry = _registry;
    if (registry == null) return '';

    final categories = switch (category) {
      'accounting' => const ['accounting', 'financial_report'],
      'party' => const ['party', 'sales_report', 'purchase_report'],
      'reports' => const [
          'accounting',
          'financial_report',
          'sales',
          'purchase',
          'inventory',
          'warehouse',
          'sales_report',
          'purchase_report',
          'inventory_report',
          'stock_alert',
        ],
      'sales' => const ['sales', 'sales_report'],
      'purchase' => const ['purchase', 'purchase_report'],
      'inventory' => const ['inventory', 'inventory_report', 'stock_alert'],
      _ => [category],
    };
    final commands = <String, Map<String, dynamic>>{};
    for (final item in categories) {
      for (final capability in registry.getByCategory(item)) {
        commands[capability.command] = capability.toSimplifiedJson();
      }
    }
    return jsonEncode(commands.values.toList());
  }

  /// الحصول على الفئة من النص (بدون استدعاء API)
  String getCategoryFromText(String text) {
    final lowerText = text.toLowerCase();

    // كلمات مفتاحية للمبيعات
    if (lowerText.contains('_pdf_dynamic_label_0158'.tr()) ||
        lowerText.contains('_pdf_fragment_0151'.tr()) ||
        lowerText.contains('tr_local_035b54'.tr()) ||
        lowerText.contains('_pdf_fragment_0148'.tr())) {
      return 'sales';
    }

    // كلمات مفتاحية للمشتريات
    if (lowerText.contains('_pdf_dynamic_label_0253'.tr()) ||
        lowerText.contains('_pdf_fragment_0195'.tr()) ||
        lowerText.contains('_pdf_fragment_0173'.tr())) {
      return 'purchase';
    }

    // كلمات مفتاحية للسندات
    if (lowerText.contains('tr_local_c19626'.tr()) ||
        lowerText.contains('tr_local_d58f46'.tr()) ||
        lowerText.contains('tr_local_ac2bdf'.tr())) {
      return 'voucher';
    }

    // كلمات مفتاحية للمخزون
    if (lowerText.contains('tr_local_97830d'.tr()) ||
        lowerText.contains('tr_local_bb7632'.tr()) ||
        lowerText.contains('tr_local_ebdfd9'.tr())) {
      return 'inventory';
    }

    // كلمات مفتاحية للمحاسبة
    if (lowerText.contains('tr_local_710242'.tr()) ||
        lowerText.contains('tr_local_66a508'.tr()) ||
        lowerText.contains('tr_local_302551'.tr()) ||
        lowerText.contains('tr_local_2d3763'.tr())) {
      return 'accounting';
    }

    // كلمات مفتاحية لنقاط البيع
    if (lowerText.contains('pos') ||
        lowerText.contains('tr_local_c9ff42'.tr()) ||
        lowerText.contains('tr_local_0301bd'.tr())) {
      return 'pos';
    }

    // كلمات مفتاحية للجهات
    if (lowerText.contains('_pdf_fragment_0109'.tr()) ||
        lowerText.contains('_pdf_fragment_0148'.tr()) ||
        lowerText.contains('_pdf_fragment_0195'.tr()) ||
        lowerText.contains('tr_local_841e1a'.tr())) {
      return 'party';
    }

    // كلمات مفتاحية للتقارير
    if (lowerText.contains('tr_local_5567a8'.tr()) ||
        lowerText.contains('tr_local_ea3e52'.tr()) ||
        lowerText.contains('tr_local_3fedb7'.tr())) {
      return 'reports';
    }

    return 'unknown';
  }
}
