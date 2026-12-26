// lib/ai/models/ai_parameter.dart

/// أنواع المعاملات التي يمكن للذكاء الاصطناعي التعامل معها
enum ParameterType {
  string,
  number,
  boolean,
  array,
  object,
  date,
  time,
  datetime,
}

/// تعريف معامل في قدرة النظام
class AIParameter {
  /// اسم المعامل (يستخدم في JSON)
  final String name;

  /// وصف المعامل بالعربية (لفهم الذكاء الاصطناعي)
  final String description;

  /// نوع المعامل
  final ParameterType type;

  /// هل المعامل مطلوب؟
  final bool required;

  /// القيم المسموح بها (للإختيارات المحددة)
  final List<String>? enumValues;

  /// المعاملات الفرعية (للـ array و object)
  final List<AIParameter>? subParameters;

  /// القيمة الافتراضية
  final dynamic defaultValue;

  /// مثال توضيحي للقيمة
  final String? example;

  const AIParameter({
    required this.name,
    required this.description,
    required this.type,
    this.required = true,
    this.enumValues,
    this.subParameters,
    this.defaultValue,
    this.example,
  });

  /// تحويل إلى JSON
  Map<String, dynamic> toJson() => {
        'name': name,
        'description': description,
        'type': type.name,
        'required': required,
        if (enumValues != null) 'enumValues': enumValues,
        if (subParameters != null)
          'subParameters': subParameters!.map((p) => p.toJson()).toList(),
        if (defaultValue != null) 'defaultValue': defaultValue,
        if (example != null) 'example': example,
      };

  /// نسخة معدلة
  AIParameter copyWith({
    String? name,
    String? description,
    ParameterType? type,
    bool? required,
    List<String>? enumValues,
    List<AIParameter>? subParameters,
    dynamic defaultValue,
    String? example,
  }) {
    return AIParameter(
      name: name ?? this.name,
      description: description ?? this.description,
      type: type ?? this.type,
      required: required ?? this.required,
      enumValues: enumValues ?? this.enumValues,
      subParameters: subParameters ?? this.subParameters,
      defaultValue: defaultValue ?? this.defaultValue,
      example: example ?? this.example,
    );
  }

  @override
  String toString() {
    return 'AIParameter(name: $name, type: ${type.name}, required: $required)';
  }
}
