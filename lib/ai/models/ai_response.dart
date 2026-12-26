import 'package:easy_localization/easy_localization.dart';
// lib/ai/models/ai_response.dart

/// استجابة الذكاء الاصطناعي بعد تنفيذ الأمر
class AIResponse {
  /// هل تم التنفيذ بنجاح؟
  final bool success;

  /// رسالة توضيحية
  final String message;

  /// بيانات إضافية (نتيجة العملية)
  final Map<String, dynamic>? data;

  /// الأمر الذي تم تنفيذه (للتتبع)
  final String? command;

  /// المعاملات المستخدمة (للتتبع)
  final Map<String, dynamic>? parameters;

  /// وقت التنفيذ
  final DateTime? executedAt;

  /// المدة المستغرقة بالمللي ثانية
  final int? executionTimeMs;

  /// هل يحتاج الأمر إلى تأكيد؟
  final bool requiresConfirmation;

  /// رسالة التأكيد المطلوبة
  final String? confirmationMessage;

  const AIResponse({
    required this.success,
    required this.message,
    this.data,
    this.command,
    this.parameters,
    this.executedAt,
    this.executionTimeMs,
    this.requiresConfirmation = false,
    this.confirmationMessage,
  });

  /// إنشاء استجابة نجاح
  factory AIResponse.success({
    required String message,
    Map<String, dynamic>? data,
    String? command,
    Map<String, dynamic>? parameters,
    int? executionTimeMs,
  }) {
    return AIResponse(
      success: true,
      message: message,
      data: data,
      command: command,
      parameters: parameters,
      executedAt: DateTime.now(),
      executionTimeMs: executionTimeMs,
    );
  }

  /// إنشاء استجابة خطأ
  factory AIResponse.error(
    String message, {
    String? command,
    Map<String, dynamic>? parameters,
  }) {
    return AIResponse(
      success: false,
      message: message,
      command: command,
      parameters: parameters,
      executedAt: DateTime.now(),
    );
  }

  /// إنشاء استجابة تحتاج تأكيد
  factory AIResponse.confirmation({
    required String message,
    required String command,
    required Map<String, dynamic> parameters,
    String? confirmationMessage,
  }) {
    return AIResponse(
      success: true,
      message: message,
      command: command,
      parameters: parameters,
      executedAt: DateTime.now(),
      requiresConfirmation: true,
      confirmationMessage:
          confirmationMessage ?? 'tr_local_84423c'.tr(),
    );
  }

  /// تحويل من JSON
  factory AIResponse.fromJson(Map<String, dynamic> json) {
    return AIResponse(
      success: json['success'] ?? false,
      message: json['message'] ?? '',
      data: json['data'] as Map<String, dynamic>?,
      command: json['command'] as String?,
      parameters: json['parameters'] as Map<String, dynamic>?,
      executedAt: json['executedAt'] != null
          ? DateTime.tryParse(json['executedAt'])
          : null,
      executionTimeMs: json['executionTimeMs'] as int?,
      requiresConfirmation: json['requiresConfirmation'] ?? false,
      confirmationMessage: json['confirmationMessage'] as String?,
    );
  }

  /// تحويل إلى JSON
  Map<String, dynamic> toJson() => {
        'success': success,
        'message': message,
        if (data != null) 'data': data,
        if (command != null) 'command': command,
        if (parameters != null) 'parameters': parameters,
        if (executedAt != null) 'executedAt': executedAt!.toIso8601String(),
        if (executionTimeMs != null) 'executionTimeMs': executionTimeMs,
        'requiresConfirmation': requiresConfirmation,
        if (confirmationMessage != null)
          'confirmationMessage': confirmationMessage,
      };

  /// تنسيق الرسالة للعرض
  String get formattedMessage {
    if (success) {
      return '✅ $message';
    } else {
      return '❌ $message';
    }
  }

  /// تنسيق البيانات للعرض
  String get formattedData {
    if (data == null || data!.isEmpty) return '';
    final buffer = StringBuffer();
    data!.forEach((key, value) {
      buffer.writeln('• $key: $value');
    });
    return buffer.toString();
  }

  /// الحصول على نص كامل للعرض
  String get fullDisplay {
    final buffer = StringBuffer();
    buffer.writeln(formattedMessage);
    if (data != null && data!.isNotEmpty) {
      buffer.writeln();
      buffer.writeln(formattedData);
    }
    if (executionTimeMs != null) {
      buffer.writeln();
      buffer.writeln('⏱️ ${executionTimeMs}ms');
    }
    return buffer.toString();
  }

  /// هل الاستجابة تحتوي على بيانات؟
  bool get hasData => data != null && data!.isNotEmpty;

  /// هل الاستجابة تحتوي على رسالة تأكيد؟
  bool get needsConfirmation => requiresConfirmation;

  /// نسخة معدلة
  AIResponse copyWith({
    bool? success,
    String? message,
    Map<String, dynamic>? data,
    String? command,
    Map<String, dynamic>? parameters,
    DateTime? executedAt,
    int? executionTimeMs,
    bool? requiresConfirmation,
    String? confirmationMessage,
  }) {
    return AIResponse(
      success: success ?? this.success,
      message: message ?? this.message,
      data: data ?? this.data,
      command: command ?? this.command,
      parameters: parameters ?? this.parameters,
      executedAt: executedAt ?? this.executedAt,
      executionTimeMs: executionTimeMs ?? this.executionTimeMs,
      requiresConfirmation: requiresConfirmation ?? this.requiresConfirmation,
      confirmationMessage: confirmationMessage ?? this.confirmationMessage,
    );
  }

  @override
  String toString() {
    return 'AIResponse(success: $success, message: $message, command: $command)';
  }
}
