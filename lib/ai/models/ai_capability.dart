// lib/ai/models/ai_capability.dart

import 'ai_parameter.dart';

import 'package:easy_localization/easy_localization.dart';
/// تعريف قدرة (أمر) يمكن للذكاء الاصطناعي استخدامها
class AICapability {
  /// اسم الأمر (يستخدم في JSON و routing)
  final String command;

  /// وصف الأمر بالعربية (لفهم الذكاء الاصطناعي)
  final String description;

  /// وصف الأمر بالإنجليزية (للتوثيق)
  final String? descriptionEn;

  /// المعاملات المطلوبة والاختيارية
  final List<AIParameter> parameters;

  /// ✅ المعاملات المطلوبة (قائمة بأسماء المعاملات التي يجب توفرها)
  final List<String> requiredParameterNames;

  /// اسم الـ Adapter المسؤول عن تنفيذ الأمر
  final String adapter;

  /// اسم الدالة في الـ Adapter
  final String method;

  /// الفئة التصنيفية (للعرض فقط)
  final String? category;

  /// أمثلة على استخدام الأمر
  final List<String>? examples;

  /// هل الأمر يحتاج إلى موافقة؟
  final bool requiresApproval;

  /// ✅ مستوى الصلاحية المطلوبة (مثل: 'admin', 'manager', 'user')
  final String? permissionLevel;

  /// ✅ هل الأمر متاح في وضع الإنتاج؟
  final bool isProductionReady;

  /// ✅ الإصدار الذي تمت إضافة الأمر فيه
  final String? versionAdded;

  /// ✅ وقت تنفيذ الأمر المتوقع (بالمللي ثانية)
  final int? expectedExecutionTimeMs;

  /// ✅ هل الأمر يتطلب اتصالاً بقاعدة البيانات؟
  final bool requiresDatabase;

  /// ✅ هل الأمر يتطلب اتصالاً بـ API خارجي؟
  final bool requiresExternalApi;

  /// ✅ التبعيات (أوامر أخرى يجب تنفيذها قبله)
  final List<String>? dependencies;

  /// ✅ هل الأمر قابل للإلغاء؟
  final bool isCancellable;

  /// ✅ رسالة التأكيد (إذا كان requiresApproval = true)
  final String? confirmationMessage;

  /// ✅ رسالة الخطأ الافتراضية
  final String? defaultErrorMessage;

  /// ✅ الكلمات المفتاحية للبحث السريع
  final List<String>? keywords;

  const AICapability({
    required this.command,
    required this.description,
    this.descriptionEn,
    required this.parameters,
    this.requiredParameterNames = const [],
    required this.adapter,
    required this.method,
    this.category,
    this.examples,
    this.requiresApproval = false,
    this.permissionLevel,
    this.isProductionReady = true,
    this.versionAdded,
    this.expectedExecutionTimeMs,
    this.requiresDatabase = true,
    this.requiresExternalApi = false,
    this.dependencies,
    this.isCancellable = true,
    this.confirmationMessage,
    this.defaultErrorMessage,
    this.keywords,
  });

  // ============================================================
  // ✅ خصائص محسوبة (Computed Properties)
  // ============================================================

  /// هل لديه معاملات مطلوبة؟
  bool get hasRequiredParameters => requiredParameterNames.isNotEmpty;

  /// هل لديه تبعيات؟
  bool get hasDependencies => dependencies != null && dependencies!.isNotEmpty;

  /// هل هو أمر إداري؟
  bool get isAdminCommand =>
      permissionLevel == 'admin' || permissionLevel == 'system_owner';

  /// الوقت المتوقع للتنفيذ بالثواني
  double get expectedExecutionSeconds =>
      expectedExecutionTimeMs != null ? expectedExecutionTimeMs! / 1000 : 0;

  /// اسم الفئة للعرض
  String get displayCategory => category ?? 'tr_local_e3e8fc'.tr();

  // ============================================================
  // ✅ دوال التحقق
  // ============================================================

  /// التحقق من وجود معامل مطلوب
  bool hasRequiredParameter(String name) {
    return requiredParameterNames.contains(name);
  }

  /// التحقق من صحة المعاملات
  bool validateParameters(Map<String, dynamic> params) {
    // التحقق من جميع المعاملات المطلوبة
    for (final paramName in requiredParameterNames) {
      if (!params.containsKey(paramName) || params[paramName] == null) {
        return false;
      }
    }
    return true;
  }

  /// الحصول على رسالة الخطأ للمعامل المفقود
  String? getMissingParameterMessage(String paramName) {
    final param = findParameter(paramName);
    if (param == null) {
      return 'المعطى "$paramName" مطلوب';
    }
    return 'المعطى "${param.name}" مطلوب (${param.description})';
  }

  // ============================================================
  // ✅ البحث عن المعاملات
  // ============================================================

  /// البحث عن معامل بالاسم
  AIParameter? findParameter(String name) {
    try {
      return parameters.firstWhere((p) => p.name == name);
    } catch (_) {
      return null;
    }
  }

  /// الحصول على المعاملات المطلوبة
  List<AIParameter> get requiredParameters {
    return parameters.where((p) => p.required).toList();
  }

  /// الحصول على المعاملات الاختيارية
  List<AIParameter> get optionalParameters {
    return parameters.where((p) => !p.required).toList();
  }

  // ============================================================
  // ✅ تحويل إلى JSON
  // ============================================================

  /// تحويل إلى JSON كامل (للتخزين والتوثيق)
  Map<String, dynamic> toJson() => {
        'command': command,
        'description': description,
        if (descriptionEn != null) 'descriptionEn': descriptionEn,
        'parameters': parameters.map((p) => p.toJson()).toList(),
        'requiredParameterNames': requiredParameterNames,
        'adapter': adapter,
        'method': method,
        if (category != null) 'category': category,
        if (examples != null) 'examples': examples,
        'requiresApproval': requiresApproval,
        if (permissionLevel != null) 'permissionLevel': permissionLevel,
        'isProductionReady': isProductionReady,
        if (versionAdded != null) 'versionAdded': versionAdded,
        if (expectedExecutionTimeMs != null)
          'expectedExecutionTimeMs': expectedExecutionTimeMs,
        'requiresDatabase': requiresDatabase,
        'requiresExternalApi': requiresExternalApi,
        if (dependencies != null) 'dependencies': dependencies,
        'isCancellable': isCancellable,
        if (confirmationMessage != null)
          'confirmationMessage': confirmationMessage,
        if (defaultErrorMessage != null)
          'defaultErrorMessage': defaultErrorMessage,
        if (keywords != null) 'keywords': keywords,
      };

  /// تحويل مبسط (للذكاء الاصطناعي)
  Map<String, dynamic> toSimplifiedJson() => {
        'command': command,
        'description': description,
        'parameters': parameters
            .map((p) => {
                  'name': p.name,
                  'description': p.description,
                  'type': p.type.name,
                  'required': p.required,
                  if (p.enumValues != null) 'enumValues': p.enumValues,
                  if (p.example != null) 'example': p.example,
                })
            .toList(),
        'requiredParams': requiredParameterNames,
        if (examples != null) 'examples': examples,
        if (requiresApproval) 'requiresApproval': requiresApproval,
        if (permissionLevel != null) 'permissionLevel': permissionLevel,
      };

  /// تحويل لـ System Prompt (ما يرسل للذكاء الاصطناعي)
  Map<String, dynamic> toSystemPromptJson() => {
        'command': command,
        'description': description,
        'requiredParams': requiredParameterNames,
        'params': parameters
            .map((p) => {
                  'name': p.name,
                  'required': p.required,
                  'type': p.type.name,
                  'desc': p.description,
                  if (p.enumValues != null) 'options': p.enumValues,
                })
            .toList(),
        if (examples != null) 'examples': examples?.take(2).toList(),
        if (requiresApproval) 'requiresConfirmation': true,
      };

  // ============================================================
  // ✅ دوال مساعدة
  // ============================================================

  /// نسخة معدلة
  AICapability copyWith({
    String? command,
    String? description,
    String? descriptionEn,
    List<AIParameter>? parameters,
    List<String>? requiredParameterNames,
    String? adapter,
    String? method,
    String? category,
    List<String>? examples,
    bool? requiresApproval,
    String? permissionLevel,
    bool? isProductionReady,
    String? versionAdded,
    int? expectedExecutionTimeMs,
    bool? requiresDatabase,
    bool? requiresExternalApi,
    List<String>? dependencies,
    bool? isCancellable,
    String? confirmationMessage,
    String? defaultErrorMessage,
    List<String>? keywords,
  }) {
    return AICapability(
      command: command ?? this.command,
      description: description ?? this.description,
      descriptionEn: descriptionEn ?? this.descriptionEn,
      parameters: parameters ?? this.parameters,
      requiredParameterNames:
          requiredParameterNames ?? this.requiredParameterNames,
      adapter: adapter ?? this.adapter,
      method: method ?? this.method,
      category: category ?? this.category,
      examples: examples ?? this.examples,
      requiresApproval: requiresApproval ?? this.requiresApproval,
      permissionLevel: permissionLevel ?? this.permissionLevel,
      isProductionReady: isProductionReady ?? this.isProductionReady,
      versionAdded: versionAdded ?? this.versionAdded,
      expectedExecutionTimeMs:
          expectedExecutionTimeMs ?? this.expectedExecutionTimeMs,
      requiresDatabase: requiresDatabase ?? this.requiresDatabase,
      requiresExternalApi: requiresExternalApi ?? this.requiresExternalApi,
      dependencies: dependencies ?? this.dependencies,
      isCancellable: isCancellable ?? this.isCancellable,
      confirmationMessage: confirmationMessage ?? this.confirmationMessage,
      defaultErrorMessage: defaultErrorMessage ?? this.defaultErrorMessage,
      keywords: keywords ?? this.keywords,
    );
  }

  // ============================================================
  // ✅ دالة مساعدة لتوليد وصف كامل للأمر
  // ============================================================

  /// الحصول على وصف كامل للأمر (للعرض)
  String getFullDescription() {
    final buffer = StringBuffer();
    buffer.writeln('📌 $command');
    buffer.writeln('   $description');
    if (descriptionEn != null) {
      buffer.writeln('   (${descriptionEn!})');
    }
    buffer.writeln('   📂 الفئة: $displayCategory');
    buffer.writeln('   🔧 المحول: $adapter.$method');

    if (requiredParameterNames.isNotEmpty) {
      buffer.writeln(
          '   ⚠️ المعاملات المطلوبة: ${requiredParameterNames.join(', ')}');
    }

    if (parameters.isNotEmpty) {
      buffer.writeln('tr_local_2b5964'.tr());
      for (final param in parameters) {
        final req = param.required ? 'مطلوب' : 'optional'.tr();
        buffer.writeln('      - ${param.name}: ${param.description} ($req)');
      }
    }

    if (examples != null && examples!.isNotEmpty) {
      buffer.writeln('   💡 أمثلة: ${examples!.take(2).join(', ')}');
    }

    if (requiresApproval) {
      buffer.writeln('tr_local_52ea3a'.tr());
    }

    if (permissionLevel != null) {
      buffer.writeln('   🛡️ الصلاحية المطلوبة: $permissionLevel');
    }

    return buffer.toString();
  }

  // ============================================================
  // ✅ مقارنة وتجزئة
  // ============================================================

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AICapability &&
        other.command == command &&
        other.adapter == adapter &&
        other.method == method;
  }

  @override
  int get hashCode => command.hashCode ^ adapter.hashCode ^ method.hashCode;

  @override
  String toString() {
    return 'AICapability(command: $command, adapter: $adapter, method: $method, requiredParams: ${requiredParameterNames.length})';
  }
}
