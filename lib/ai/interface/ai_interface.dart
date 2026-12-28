// lib/ai/interface/ai_interface.dart

import 'dart:convert';

import 'package:flutter/foundation.dart';
import '../../ai/models/ai_response.dart';
import 'generative_model.dart';
import '../registry/command_registry.dart';
import '../engine/command_engine.dart';
import '../router/ai_router.dart';

import 'package:easy_localization/easy_localization.dart';
/// واجهة الذكاء الاصطناعي - تربط بين النموذج اللغوي ونظام الأوامر
class AIInterface {
  final CommandRegistry _registry;
  final CommandEngine _engine;
  final AIRouter _router;

  String _companyId;
  String? _branchId;
  String? _userId;

  final Map<String, List<GMChatContent>> _chatHistoryMap = {};
  Map<String, dynamic>? _pendingCommand;

  static const int maxHistorySize = 50;

  final double temperature;
  final double topP;
  final int maxOutputTokens;

  // ============================================================
  // ✅ المُنشئ
  // ============================================================
  AIInterface({
    required CommandRegistry registry,
    required CommandEngine engine,
    required String companyId,
    String? branchId,
    String? userId,
    this.temperature = 0.1,
    this.topP = 0.95,
    this.maxOutputTokens = 2048,
  })  : _registry = registry,
        _engine = engine,
        _companyId = companyId,
        _branchId = branchId,
        _userId = userId,
        _router = AIRouter(
          registry: registry,
          temperature: temperature,
          topP: topP,
          maxOutputTokens: maxOutputTokens,
        );

  // ============================================================
  // ✅ Getters
  // ============================================================
  String get companyId => _companyId;
  String? get branchId => _branchId;
  String? get userId => _userId;

  // ============================================================
  // ✅ تحديث السياق
  // ============================================================
  void updateContext({
    String? companyId,
    String? branchId,
    String? userId,
    bool clearBranchId = false,
    bool clearUserId = false,
  }) {
    var changed = false;
    if (companyId != null && _companyId != companyId) {
      _companyId = companyId;
      changed = true;
    }
    if (clearBranchId && _branchId != null) {
      _branchId = null;
      changed = true;
    } else if (branchId != null && _branchId != branchId) {
      _branchId = branchId;
      changed = true;
    }
    if (clearUserId && _userId != null) {
      _userId = null;
      changed = true;
    } else if (userId != null && _userId != userId) {
      _userId = userId;
      changed = true;
    }
    if (changed) {
      _pendingCommand = null;
    }
  }

  // ============================================================
  // 📋 الحصول على سجل المحادثة
  // ============================================================
  String _historyKey({
    required String companyId,
    String? branchId,
    String? userId,
  }) =>
      '$companyId::${branchId ?? ''}::${userId ?? ''}';

  List<GMChatContent> get _chatHistory {
    return _chatHistoryMap[
            _historyKey(companyId: _companyId, branchId: _branchId, userId: _userId)] ??
        [];
  }

  List<GMChatContent> getChatHistoryForCompany(String companyId) {
    if (companyId != _companyId) return [];
    return getChatHistoryForContext(
      companyId: companyId,
      branchId: _branchId,
      userId: _userId,
    );
  }

  List<GMChatContent> getChatHistoryForContext({
    required String companyId,
    String? branchId,
    String? userId,
  }) {
    return _chatHistoryMap[
            _historyKey(companyId: companyId, branchId: branchId, userId: userId)] ??
        [];
  }

  void _setActiveContext({
    required String companyId,
    String? branchId,
    String? userId,
  }) {
    final changed = _companyId != companyId ||
        _branchId != branchId ||
        _userId != userId;
    _companyId = companyId;
    _branchId = branchId;
    _userId = userId;
    if (changed) _pendingCommand = null;
  }

  // ============================================================
  // 💬 المحادثة الأساسية
  // ============================================================
  Future<String> chat(
    String userMessage, {
    String? companyId,
    String? branchId,
    String? userId,
    Map<String, dynamic>? additionalContext,
  }) async {
    try {
      final effectiveCompanyId = companyId ?? _companyId;
      final effectiveBranchId = branchId ?? _branchId;
      final effectiveUserId = userId ?? _userId;
      if (effectiveCompanyId.trim().isEmpty) {
        return 'تعذر تنفيذ الطلب: لا توجد شركة نشطة مرتبطة بجلسة المستخدم.';
      }

      _setActiveContext(
        companyId: effectiveCompanyId,
        branchId: effectiveBranchId,
        userId: effectiveUserId,
      );

      final context = <String, dynamic>{
        if (additionalContext != null) ...additionalContext,
        'companyId': effectiveCompanyId,
        if (effectiveBranchId != null) 'branchId': effectiveBranchId,
        if (effectiveUserId != null) 'userId': effectiveUserId,
      };

      final pendingResponse = await _handlePendingCommand(userMessage, context);
      if (pendingResponse != null) return pendingResponse;

      return await _chatWithContextInternal(userMessage, context);
    } catch (e) {
      if (kDebugMode) {
        print('❌ AIInterface.chat error: $e');
      }
      return '❌ عذراً، حدث خطأ: $e';
    }
  }

  Future<String> _chatWithContextInternal(
    String userMessage,
    Map<String, dynamic> context, {
    bool executeCommands = true,
  }) async {
    final contextText = _buildContextText(context);
    final fullMessage = contextText.isNotEmpty
        ? 'السياق: $contextText\n\nالمستخدم: $userMessage'
        : userMessage;

    final conversationHistory = _buildConversationHistory(context);
    final aiResponse = await _router.route(
      fullMessage,
      conversationHistory: conversationHistory,
    );
    _addToHistory(userMessage, aiResponse, context);

    final executionResult = executeCommands
        ? await _tryExecuteCommand(aiResponse, context)
        : null;
    if (executionResult != null) {
      return executionResult;
    }

    return aiResponse;
  }

  // ============================================================
  // 💬 المحادثة مع سياق محدد
  // ============================================================
  Future<String> chatWithContext({
    required String userMessage,
    Map<String, dynamic>? context,
    bool executeCommands = true,
  }) async {
    try {
      if (_companyId.trim().isEmpty) {
        return 'تعذر تنفيذ الطلب: لا توجد شركة نشطة مرتبطة بجلسة المستخدم.';
      }
      final fullContext = <String, dynamic>{
        if (context != null) ...context,
        'companyId': _companyId,
        if (_branchId != null) 'branchId': _branchId,
        if (_userId != null) 'userId': _userId,
      };

      if (executeCommands) {
        final pendingResponse =
            await _handlePendingCommand(userMessage, fullContext);
        if (pendingResponse != null) return pendingResponse;
      }

      return await _chatWithContextInternal(
        userMessage,
        fullContext,
        executeCommands: executeCommands,
      );
    } catch (e) {
      return '❌ عذراً، حدث خطأ: $e';
    }
  }

  // ============================================================
  // 💬 إرسال مع فئة محددة
  // ============================================================
  Future<String> chatWithCategory({
    required String userMessage,
    required String category,
    String? companyId,
    String? branchId,
    String? userId,
  }) async {
    try {
      final effectiveCompanyId = companyId ?? _companyId;
      final effectiveBranchId = branchId ?? _branchId;
      final effectiveUserId = userId ?? _userId;
      if (effectiveCompanyId.trim().isEmpty) {
        return 'تعذر تنفيذ الطلب: لا توجد شركة نشطة مرتبطة بجلسة المستخدم.';
      }

      _setActiveContext(
        companyId: effectiveCompanyId,
        branchId: effectiveBranchId,
        userId: effectiveUserId,
      );

      final context = <String, dynamic>{
        'companyId': effectiveCompanyId,
        if (effectiveBranchId != null) 'branchId': effectiveBranchId,
        if (effectiveUserId != null) 'userId': effectiveUserId,
      };

      final pendingResponse = await _handlePendingCommand(userMessage, context);
      if (pendingResponse != null) return pendingResponse;

      final aiResponse = await _router.routeWithCategory(
        userMessage,
        category,
        conversationHistory: _buildConversationHistory(context),
      );
      _addToHistory(userMessage, aiResponse, context);

      final executionResult = await _tryExecuteCommand(aiResponse, context);
      if (executionResult != null) {
        return executionResult;
      }

      return aiResponse;
    } catch (e) {
      return '❌ عذراً، حدث خطأ: $e';
    }
  }

  // ============================================================
  // 🔧 تنفيذ الأوامر
  // ============================================================
  Future<String?> _tryExecuteCommand(
    String aiResponse,
    Map<String, dynamic> context,
  ) async {
    try {
      var candidate = aiResponse.trim();
      if (candidate.startsWith('```')) {
        candidate = candidate
            .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
            .replaceFirst(RegExp(r'\s*```
      if (jsonResponse['action'] == 'prompt_for_missing_info') {
        final message = jsonResponse['message'] as String? ??
            jsonResponse['prompt'] as String? ??
            'tr_local_9bbeb2'.tr();
        return 'ℹ️ $message';
      }

      if (jsonResponse['command'] != null &&
          jsonResponse['command'] != 'unknown') {
        final params =
            jsonResponse['parameters'] as Map<String, dynamic>? ?? {};
        params['companyId'] = context['companyId'] ?? _companyId;
        if (context['branchId'] is String &&
            (context['branchId'] as String).isNotEmpty) {
          params['branchId'] = context['branchId'];
        } else {
          params.remove('branchId');
        }
        if (context['userId'] is String &&
            (context['userId'] as String).isNotEmpty) {
          params['userId'] = context['userId'];
        } else {
          params.remove('userId');
        }

        final result = await _engine.executeCommand({
          'command': jsonResponse['command'],
          'parameters': params,
          // لا نثق بموافقة يولدها النموذج؛ التأكيد يأتي برسالة لاحقة صريحة من المستخدم.
          'confirmed': false,
          'isAdmin': context['isAdmin'] == true,
          'isOwner': context['isOwner'] == true,
          'permissions': context['permissions'] is List
              ? context['permissions']
              : const <String>[],
        });

        if (result.requiresConfirmation) {
          _pendingCommand = {
            'command': result.command ?? jsonResponse['command'],
            'parameters': Map<String, dynamic>.from(result.parameters ?? params),
            'companyId': context['companyId'] ?? _companyId,
            'branchId': context['branchId'],
            'userId': context['userId'],
          };
          return "🔐 ${result.message}\n\n${result.confirmationMessage ?? ""}\n${"tr_local_aae6e2".tr()} ${"confirm".tr()} / ${"yes".tr()}";
        }

        // ✅ استخدام التنسيق الجميل
        return _formatExecutionResult(result);
      }

      if (jsonResponse['command'] == 'unknown') {
        return jsonResponse['message'] as String? ?? 'لم أفهم الطلب';
      }

      return null;
    } on FormatException {
      return aiResponse.trimLeft().startsWith('{')
          ? 'تعذر تحليل استجابة المساعد. لم يتم تنفيذ أي أمر؛ أعد صياغة الطلب.'
          : null;
    } catch (e) {
      if (kDebugMode) {
        print('⚠️ Error executing command: $e');
      }
      return '❌ تعذر تنفيذ الأمر بأمان: $e';
    }
  }

  // ============================================================
  // ✅ تنسيق النتيجة للعرض بشكل جميل
  // ============================================================
  String _formatExecutionResult(AIResponse result) {
    if (!result.success) {
      return '❌ ${result.message}';
    }

    final buffer = StringBuffer();
    buffer.writeln('✅ ${result.message}');

    if (result.data != null && result.data!.isNotEmpty) {
      buffer.writeln();
      result.data!.forEach((key, value) {
        if (value is List && value.isNotEmpty) {
          buffer.writeln('📌 $key:');
          for (final item in value) {
            if (item is Map) {
              // عرض حقول مهمة من الـ Map
              final name = item['name'] ??
                  item['fullName'] ??
                  item['displayName'] ??
                  item['id'] ??
                  'tr_local_fbfdf0'.tr();
              buffer.writeln('  • $name');
            } else {
              buffer.writeln('  • $item');
            }
          }
        } else if (value is Map && value.isNotEmpty) {
          buffer.writeln('📌 $key:');
          value.forEach((subKey, subValue) {
            buffer.writeln('  • $subKey: $subValue');
          });
        } else {
          buffer.writeln('📌 $key: $value');
        }
      });
    }

    if (result.executionTimeMs != null) {
      buffer.writeln();
      buffer.writeln('⏱️ ${result.executionTimeMs}ms');
    }

    return buffer.toString();
  }

  // ============================================================
  // ✅ تأكيد الأمر
  // ============================================================
  Future<String> confirmCommand(String userMessage) async {
    try {
      final context = <String, dynamic>{
        'companyId': _companyId,
        if (_branchId != null) 'branchId': _branchId,
        if (_userId != null) 'userId': _userId,
      };
      return await _handlePendingCommand(userMessage, context) ??
          'tr_local_30cf9f'.tr();
    } catch (e) {
      return '❌ خطأ في تأكيد الأمر: $e';
    }
  }

  Future<String?> _handlePendingCommand(
    String userMessage,
    Map<String, dynamic> context,
  ) async {
    final pending = _pendingCommand;
    if (pending == null) return null;

    if (pending['companyId'] != context['companyId'] ||
        pending['branchId'] != context['branchId'] ||
        pending['userId'] != context['userId']) {
      _pendingCommand = null;
      return 'أُلغي الأمر المعلّق لأن سياق الشركة أو الفرع أو المستخدم تغيّر. أعد إرسال الطلب في السياق الحالي.';
    }

    final answer = userMessage
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .replaceAll(RegExp(r'[.!؟?،,]+'), '')
        .trim();

    const affirmative = {
      'yes', 'y', 'confirm', 'approve', 'نعم', 'موافق', 'موافقة',
      'اوافق', 'نفذ', 'تاكيد', 'تأكيد'
    };
    const negative = {
      'no', 'n', 'cancel', 'رفض', 'لا', 'الغاء', 'إلغاء'
    };

    if (affirmative.contains(answer)) {
      _pendingCommand = null;
      final parameters = Map<String, dynamic>.from(
        pending['parameters'] as Map<String, dynamic>? ?? {},
      );
      parameters['companyId'] = context['companyId'] ?? _companyId;
      if (context['branchId'] is String &&
          (context['branchId'] as String).isNotEmpty) {
        parameters['branchId'] = context['branchId'];
      } else {
        parameters.remove('branchId');
      }
      if (context['userId'] is String &&
          (context['userId'] as String).isNotEmpty) {
        parameters['userId'] = context['userId'];
      } else {
        parameters.remove('userId');
      }

      final result = await _engine.executeCommand({
        'command': pending['command'],
        'parameters': parameters,
        'confirmed': true,
        'isAdmin': context['isAdmin'] == true,
        'isOwner': context['isOwner'] == true,
        'permissions': context['permissions'] is List
            ? context['permissions']
            : const <String>[],
      });
      return _formatExecutionResult(result);
    }

    if (negative.contains(answer)) {
      _pendingCommand = null;
      return 'تم إلغاء العملية. لم يتم تنفيذ أي تغيير.';
    }

    return 'يوجد أمر ينتظر التأكيد. أرسل «نعم» لتنفيذه أو «إلغاء» لإلغائه.';
  }

  // ============================================================
  // 📝 إدارة المحادثة
  // ============================================================
  void _addToHistory(
    String userMessage,
    String aiResponse,
    Map<String, dynamic> context,
  ) {
    final key = _historyKey(
      companyId: context['companyId'] as String? ?? _companyId,
      branchId: context['branchId'] as String?,
      userId: context['userId'] as String?,
    );
    final history = _chatHistoryMap[key] ?? [];

    history.add(GMChatContent.text('المستخدم: $userMessage', role: 'user'));
    history.add(GMChatContent.text('الذكاء: $aiResponse', role: 'model'));

    while (history.length > maxHistorySize) {
      history.removeAt(0);
    }

    _chatHistoryMap[key] = history;
  }

  void clearHistory() {
    _chatHistoryMap.remove(
      _historyKey(companyId: _companyId, branchId: _branchId, userId: _userId),
    );
    _pendingCommand = null;
    _engine.clearExecutionLog();
  }

  void clearHistoryForCompany(String companyId) {
    final prefix = '$companyId::';
    _chatHistoryMap.removeWhere((key, _) => key.startsWith(prefix));
    if (_pendingCommand?['companyId'] == companyId) {
      _pendingCommand = null;
    }
  }

  // ============================================================
  // 📊 الحصول على السجل
  // ============================================================
  List<Map<String, dynamic>> getHistory() {
    final history = _chatHistory;
    return history.map((content) {
      final text = content.parts.isNotEmpty ? content.parts.first.text : '';
      return {
        'role': content.role ?? 'unknown',
        'text': text ?? '',
      };
    }).toList();
  }

  List<Map<String, dynamic>> getHistoryForCompany(String companyId) {
    final history = getChatHistoryForCompany(companyId);
    return history.map((content) {
      final text = content.parts.isNotEmpty ? content.parts.first.text : '';
      return {
        'role': content.role ?? 'unknown',
        'text': text ?? '',
      };
    }).toList();
  }

  String _buildConversationHistory(Map<String, dynamic> context) {
    final key = _historyKey(
      companyId: context['companyId'] as String? ?? _companyId,
      branchId: context['branchId'] as String?,
      userId: context['userId'] as String?,
    );
    final history = _chatHistoryMap[key] ?? const <GMChatContent>[];
    final recent = history.length > 12
        ? history.sublist(history.length - 12)
        : history;
    return recent.map((entry) {
      final text = entry.parts.isNotEmpty ? entry.parts.first.text ?? '' : '';
      return '${entry.role ?? 'unknown'}: $text';
    }).join('\n');
  }

  // ============================================================
  // 🏗️ دوال مساعدة
  String _buildContextText(Map<String, dynamic> context) {
    if (context.isEmpty) return '';

    final parts = <String>[];
    final now = DateTime.now();
    parts.add(
      'التاريخ والوقت المحليان الحاليان (مرجع التواريخ النسبية): ${now.toIso8601String()}',
    );
    const privateContextKeys = {
      'companyId',
      'branchId',
      'userId',
      'permissions',
      'isAdmin',
      'isOwner',
    };
    context.forEach((key, value) {
      if (!privateContextKeys.contains(key)) {
        parts.add('$key: $value');
      }
    });
    return parts.join('، ');
  }

  Map<String, dynamic> getStatus() {
    return {
      'companyId': _companyId,
      'branchId': _branchId,
      'userId': _userId,
      'model': _router.model,
      'temperature': temperature,
      'topP': topP,
      'maxOutputTokens': maxOutputTokens,
      'historySize': _chatHistory.length,
      'maxHistorySize': maxHistorySize,
      'commandsCount': _registry.totalCommands,
      'executionLogSize': _engine.getExecutionLog().length,
      'availableCommands': _registry.allCommandNames,
    };
  }

  // ============================================================
  // 🔧 دوال متقدمة
  // ============================================================
  Future<List<String>> chatBatch(List<String> messages) async {
    final results = <String>[];
    for (final message in messages) {
      final result = await chat(message);
      results.add(result);
    }
    return results;
  }

  Future<String> chatWithRetry(
    String userMessage, {
    int maxRetries = 2,
  }) async {
    int attempts = 0;
    String? lastError;

    while (attempts < maxRetries) {
      try {
        attempts++;
        return await chat(userMessage);
      } catch (e) {
        lastError = e.toString();
        if (attempts < maxRetries) {
          await Future.delayed(Duration(seconds: attempts));
        }
      }
    }

    return '❌ فشل إرسال الرسالة بعد $maxRetries محاولات: $lastError';
  }

  // ============================================================
  // 🗑️ التخلص من الموارد
  // ============================================================
  void dispose() {
    _chatHistoryMap.clear();
    _pendingCommand = null;
    _engine.dispose();
  }

  @override
  String toString() {
    return 'AIInterface(model: ${_router.model}, companyId: $_companyId, branchId: $_branchId, historySize: ${_chatHistory.length}, commands: ${_registry.totalCommands})';
  }
}
), '')
            .trim();
      }
      if (!candidate.startsWith('{')) return null;
      final jsonResponse = jsonDecode(candidate) as Map<String, dynamic>;

      // التعامل مع طلب معلومات إضافية
      if (jsonResponse['action'] == 'prompt_for_missing_info') {
        final message = jsonResponse['message'] as String? ??
            jsonResponse['prompt'] as String? ??
            'tr_local_9bbeb2'.tr();
        return 'ℹ️ $message';
      }

      if (jsonResponse['command'] != null &&
          jsonResponse['command'] != 'unknown') {
        final params =
            jsonResponse['parameters'] as Map<String, dynamic>? ?? {};
        params['companyId'] = context['companyId'] ?? _companyId;
        if (context['branchId'] is String &&
            (context['branchId'] as String).isNotEmpty) {
          params['branchId'] = context['branchId'];
        } else {
          params.remove('branchId');
        }
        if (context['userId'] is String &&
            (context['userId'] as String).isNotEmpty) {
          params['userId'] = context['userId'];
        } else {
          params.remove('userId');
        }

        final result = await _engine.executeCommand({
          'command': jsonResponse['command'],
          'parameters': params,
          // لا نثق بموافقة يولدها النموذج؛ التأكيد يأتي برسالة لاحقة صريحة من المستخدم.
          'confirmed': false,
          'isAdmin': context['isAdmin'] == true,
          'isOwner': context['isOwner'] == true,
          'permissions': context['permissions'] is List
              ? context['permissions']
              : const <String>[],
        });

        if (result.requiresConfirmation) {
          _pendingCommand = {
            'command': result.command ?? jsonResponse['command'],
            'parameters': Map<String, dynamic>.from(result.parameters ?? params),
            'companyId': context['companyId'] ?? _companyId,
            'branchId': context['branchId'],
            'userId': context['userId'],
          };
          return "🔐 ${result.message}\n\n${result.confirmationMessage ?? ""}\n${"tr_local_aae6e2".tr()} ${"confirm".tr()} / ${"yes".tr()}";
        }

        // ✅ استخدام التنسيق الجميل
        return _formatExecutionResult(result);
      }

      if (jsonResponse['command'] == 'unknown') {
        return jsonResponse['message'] as String? ?? 'لم أفهم الطلب';
      }

      return null;
    } on FormatException {
      return aiResponse.trimLeft().startsWith('{')
          ? 'تعذر تحليل استجابة المساعد. لم يتم تنفيذ أي أمر؛ أعد صياغة الطلب.'
          : null;
    } catch (e) {
      if (kDebugMode) {
        print('⚠️ Error executing command: $e');
      }
      return '❌ تعذر تنفيذ الأمر بأمان: $e';
    }
  }

  // ============================================================
  // ✅ تنسيق النتيجة للعرض بشكل جميل
  // ============================================================
  String _formatExecutionResult(AIResponse result) {
    if (!result.success) {
      return '❌ ${result.message}';
    }

    final buffer = StringBuffer();
    buffer.writeln('✅ ${result.message}');

    if (result.data != null && result.data!.isNotEmpty) {
      buffer.writeln();
      result.data!.forEach((key, value) {
        if (value is List && value.isNotEmpty) {
          buffer.writeln('📌 $key:');
          for (final item in value) {
            if (item is Map) {
              // عرض حقول مهمة من الـ Map
              final name = item['name'] ??
                  item['fullName'] ??
                  item['displayName'] ??
                  item['id'] ??
                  'tr_local_fbfdf0'.tr();
              buffer.writeln('  • $name');
            } else {
              buffer.writeln('  • $item');
            }
          }
        } else if (value is Map && value.isNotEmpty) {
          buffer.writeln('📌 $key:');
          value.forEach((subKey, subValue) {
            buffer.writeln('  • $subKey: $subValue');
          });
        } else {
          buffer.writeln('📌 $key: $value');
        }
      });
    }

    if (result.executionTimeMs != null) {
      buffer.writeln();
      buffer.writeln('⏱️ ${result.executionTimeMs}ms');
    }

    return buffer.toString();
  }

  // ============================================================
  // ✅ تأكيد الأمر
  // ============================================================
  Future<String> confirmCommand(String userMessage) async {
    try {
      final context = <String, dynamic>{
        'companyId': _companyId,
        if (_branchId != null) 'branchId': _branchId,
        if (_userId != null) 'userId': _userId,
      };
      return await _handlePendingCommand(userMessage, context) ??
          'tr_local_30cf9f'.tr();
    } catch (e) {
      return '❌ خطأ في تأكيد الأمر: $e';
    }
  }

  Future<String?> _handlePendingCommand(
    String userMessage,
    Map<String, dynamic> context,
  ) async {
    final pending = _pendingCommand;
    if (pending == null) return null;

    if (pending['companyId'] != context['companyId'] ||
        pending['branchId'] != context['branchId'] ||
        pending['userId'] != context['userId']) {
      _pendingCommand = null;
      return 'أُلغي الأمر المعلّق لأن سياق الشركة أو الفرع أو المستخدم تغيّر. أعد إرسال الطلب في السياق الحالي.';
    }

    final answer = userMessage
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .replaceAll(RegExp(r'[.!؟?،,]+'), '')
        .trim();

    const affirmative = {
      'yes', 'y', 'confirm', 'approve', 'نعم', 'موافق', 'موافقة',
      'اوافق', 'نفذ', 'تاكيد', 'تأكيد'
    };
    const negative = {
      'no', 'n', 'cancel', 'رفض', 'لا', 'الغاء', 'إلغاء'
    };

    if (affirmative.contains(answer)) {
      _pendingCommand = null;
      final parameters = Map<String, dynamic>.from(
        pending['parameters'] as Map<String, dynamic>? ?? {},
      );
      parameters['companyId'] = context['companyId'] ?? _companyId;
      if (context['branchId'] is String &&
          (context['branchId'] as String).isNotEmpty) {
        parameters['branchId'] = context['branchId'];
      } else {
        parameters.remove('branchId');
      }
      if (context['userId'] is String &&
          (context['userId'] as String).isNotEmpty) {
        parameters['userId'] = context['userId'];
      } else {
        parameters.remove('userId');
      }

      final result = await _engine.executeCommand({
        'command': pending['command'],
        'parameters': parameters,
        'confirmed': true,
        'isAdmin': context['isAdmin'] == true,
        'isOwner': context['isOwner'] == true,
        'permissions': context['permissions'] is List
            ? context['permissions']
            : const <String>[],
      });
      return _formatExecutionResult(result);
    }

    if (negative.contains(answer)) {
      _pendingCommand = null;
      return 'تم إلغاء العملية. لم يتم تنفيذ أي تغيير.';
    }

    return 'يوجد أمر ينتظر التأكيد. أرسل «نعم» لتنفيذه أو «إلغاء» لإلغائه.';
  }

  // ============================================================
  // 📝 إدارة المحادثة
  // ============================================================
  void _addToHistory(
    String userMessage,
    String aiResponse,
    Map<String, dynamic> context,
  ) {
    final key = _historyKey(
      companyId: context['companyId'] as String? ?? _companyId,
      branchId: context['branchId'] as String?,
      userId: context['userId'] as String?,
    );
    final history = _chatHistoryMap[key] ?? [];

    history.add(GMChatContent.text('المستخدم: $userMessage', role: 'user'));
    history.add(GMChatContent.text('الذكاء: $aiResponse', role: 'model'));

    while (history.length > maxHistorySize) {
      history.removeAt(0);
    }

    _chatHistoryMap[key] = history;
  }

  void clearHistory() {
    _chatHistoryMap.remove(
      _historyKey(companyId: _companyId, branchId: _branchId, userId: _userId),
    );
    _pendingCommand = null;
    _engine.clearExecutionLog();
  }

  void clearHistoryForCompany(String companyId) {
    final prefix = '$companyId::';
    _chatHistoryMap.removeWhere((key, _) => key.startsWith(prefix));
    if (_pendingCommand?['companyId'] == companyId) {
      _pendingCommand = null;
    }
  }

  // ============================================================
  // 📊 الحصول على السجل
  // ============================================================
  List<Map<String, dynamic>> getHistory() {
    final history = _chatHistory;
    return history.map((content) {
      final text = content.parts.isNotEmpty ? content.parts.first.text : '';
      return {
        'role': content.role ?? 'unknown',
        'text': text ?? '',
      };
    }).toList();
  }

  List<Map<String, dynamic>> getHistoryForCompany(String companyId) {
    final history = getChatHistoryForCompany(companyId);
    return history.map((content) {
      final text = content.parts.isNotEmpty ? content.parts.first.text : '';
      return {
        'role': content.role ?? 'unknown',
        'text': text ?? '',
      };
    }).toList();
  }

  String _buildConversationHistory(Map<String, dynamic> context) {
    final key = _historyKey(
      companyId: context['companyId'] as String? ?? _companyId,
      branchId: context['branchId'] as String?,
      userId: context['userId'] as String?,
    );
    final history = _chatHistoryMap[key] ?? const <GMChatContent>[];
    final recent = history.length > 12
        ? history.sublist(history.length - 12)
        : history;
    return recent.map((entry) {
      final text = entry.parts.isNotEmpty ? entry.parts.first.text ?? '' : '';
      return '${entry.role ?? 'unknown'}: $text';
    }).join('\n');
  }

  // ============================================================
  // 🏗️ دوال مساعدة
  String _buildContextText(Map<String, dynamic> context) {
    if (context.isEmpty) return '';

    final parts = <String>[];
    const privateContextKeys = {
      'companyId',
      'branchId',
      'userId',
      'permissions',
      'isAdmin',
      'isOwner',
    };
    context.forEach((key, value) {
      if (!privateContextKeys.contains(key)) {
        parts.add('$key: $value');
      }
    });
    return parts.join('، ');
  }

  Map<String, dynamic> getStatus() {
    return {
      'companyId': _companyId,
      'branchId': _branchId,
      'userId': _userId,
      'model': _router.model,
      'temperature': temperature,
      'topP': topP,
      'maxOutputTokens': maxOutputTokens,
      'historySize': _chatHistory.length,
      'maxHistorySize': maxHistorySize,
      'commandsCount': _registry.totalCommands,
      'executionLogSize': _engine.getExecutionLog().length,
      'availableCommands': _registry.allCommandNames,
    };
  }

  // ============================================================
  // 🔧 دوال متقدمة
  // ============================================================
  Future<List<String>> chatBatch(List<String> messages) async {
    final results = <String>[];
    for (final message in messages) {
      final result = await chat(message);
      results.add(result);
    }
    return results;
  }

  Future<String> chatWithRetry(
    String userMessage, {
    int maxRetries = 2,
  }) async {
    int attempts = 0;
    String? lastError;

    while (attempts < maxRetries) {
      try {
        attempts++;
        return await chat(userMessage);
      } catch (e) {
        lastError = e.toString();
        if (attempts < maxRetries) {
          await Future.delayed(Duration(seconds: attempts));
        }
      }
    }

    return '❌ فشل إرسال الرسالة بعد $maxRetries محاولات: $lastError';
  }

  // ============================================================
  // 🗑️ التخلص من الموارد
  // ============================================================
  void dispose() {
    _chatHistoryMap.clear();
    _pendingCommand = null;
    _engine.dispose();
  }

  @override
  String toString() {
    return 'AIInterface(model: ${_router.model}, companyId: $_companyId, branchId: $_branchId, historySize: ${_chatHistory.length}, commands: ${_registry.totalCommands})';
  }
}
