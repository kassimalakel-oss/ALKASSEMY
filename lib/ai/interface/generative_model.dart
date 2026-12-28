// lib/ai/interface/generative_model.dart

import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

/// نموذج ذكاء اصطناعي بديل لـ Gemini API
/// يستخدم HTTP مباشرة بدلاً من الحزمة google_generative_ai
class GenerativeModel {
  final String apiKey;
  final String model;
  final Map<String, dynamic> generationConfig;

  GenerativeModel({
    required this.apiKey,
    this.model = 'gemini-3.8-flash',
    Map<String, dynamic>? generationConfig,
  }) : generationConfig = generationConfig ??
            {
              'temperature': 0.1,
              'topP': 0.95,
              'maxOutputTokens': 2048,
            };

  /// إنشاء محتوى من النص
  static GMChatContent text(String text) {
    return GMChatContent(parts: [GMChatPart.text(text)]);
  }

  /// توليد محتوى من قائمة الرسائل
  Future<GMGenerateContentResponse> generateContent(
    List<GMChatContent> contents,
  ) async {
    if (apiKey.trim().isEmpty) {
      throw StateError('GEMINI_API_KEY is not configured.');
    }

    final url = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
    );
    final requestBody = {
      'contents': contents.map((content) => content.toJson()).toList(),
      'generationConfig': generationConfig,
    };

    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final response = await http
            .post(
              url,
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': apiKey,
              },
              body: jsonEncode(requestBody),
            )
            .timeout(const Duration(seconds: 45));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          return GMGenerateContentResponse.fromJson(data);
        }

        const retryableStatusCodes = {429, 500, 502, 503, 504};
        if (!retryableStatusCodes.contains(response.statusCode) ||
            attempt == 2) {
          throw Exception(
            'Gemini API request failed with HTTP ${response.statusCode}.',
          );
        }
      } on TimeoutException {
        if (attempt == 2) rethrow;
      } on http.ClientException {
        if (attempt == 2) rethrow;
      }

      await Future.delayed(Duration(milliseconds: 500 * (1 << attempt)));
    }

    throw StateError('Gemini API request failed after retries.');
  }
}

/// نموذج محتوى المحادثة
class GMChatContent {
  final List<GMChatPart> parts;
  final String? role;

  GMChatContent({
    required this.parts,
    this.role,
  });

  factory GMChatContent.text(String text, {String? role}) {
    return GMChatContent(
      parts: [GMChatPart.text(text)],
      role: role,
    );
  }

  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{
      'parts': parts.map((p) => p.toJson()).toList(),
    };
    if (role != null) {
      json['role'] = role;
    }
    return json;
  }

  factory GMChatContent.fromJson(Map<String, dynamic> json) {
    return GMChatContent(
      parts: (json['parts'] as List)
          .map((p) => GMChatPart.fromJson(p as Map<String, dynamic>))
          .toList(),
      role: json['role'] as String?,
    );
  }

  @override
  String toString() {
    return 'GMChatContent(parts: $parts, role: $role)';
  }
}

/// نموذج جزء المحادثة
class GMChatPart {
  final String? text;
  final String? inlineData;

  GMChatPart({
    this.text,
    this.inlineData,
  }) : assert(text != null || inlineData != null);

  factory GMChatPart.text(String text) {
    return GMChatPart(text: text);
  }

  Map<String, dynamic> toJson() {
    if (text != null) {
      return {'text': text};
    } else if (inlineData != null) {
      return {
        'inlineData': {'data': inlineData, 'mimeType': 'image/png'}
      };
    }
    return {};
  }

  factory GMChatPart.fromJson(Map<String, dynamic> json) {
    if (json.containsKey('text')) {
      return GMChatPart.text(json['text'] as String);
    } else if (json.containsKey('inlineData')) {
      final data = json['inlineData'] as Map<String, dynamic>;
      return GMChatPart(inlineData: data['data'] as String);
    }
    return GMChatPart.text('');
  }

  @override
  String toString() {
    return 'GMChatPart(text: $text, inlineData: ${inlineData != null ? 'present' : 'null'})';
  }
}

/// استجابة توليد المحتوى
class GMGenerateContentResponse {
  final List<GMCandidate> candidates;
  final GMPromptFeedback? promptFeedback;

  GMGenerateContentResponse({
    required this.candidates,
    this.promptFeedback,
  });

  String? get text {
    try {
      if (candidates.isEmpty) return null;
      final firstCandidate = candidates.first;
      if (firstCandidate.content.parts.isEmpty) return null;
      return firstCandidate.content.parts.first.text;
    } catch (_) {
      return null;
    }
  }

  String get textOrDefault => text ?? '';

  factory GMGenerateContentResponse.fromJson(Map<String, dynamic> json) {
    return GMGenerateContentResponse(
      candidates: (json['candidates'] as List?)
              ?.map((c) => GMCandidate.fromJson(c as Map<String, dynamic>))
              .toList() ??
          [],
      promptFeedback: json['promptFeedback'] != null
          ? GMPromptFeedback.fromJson(
              json['promptFeedback'] as Map<String, dynamic>)
          : null,
    );
  }
}

/// نموذج المرشح
class GMCandidate {
  final GMChatContent content;
  final String? finishReason;
  final int? index;
  final List<GMSafetyRating>? safetyRatings;

  GMCandidate({
    required this.content,
    this.finishReason,
    this.index,
    this.safetyRatings,
  });

  factory GMCandidate.fromJson(Map<String, dynamic> json) {
    return GMCandidate(
      content: GMChatContent.fromJson(json['content'] as Map<String, dynamic>),
      finishReason: json['finishReason'] as String?,
      index: json['index'] as int?,
      safetyRatings: (json['safetyRatings'] as List?)
          ?.map((s) => GMSafetyRating.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// نموذج تقييم الأمان
class GMSafetyRating {
  final String category;
  final String probability;

  GMSafetyRating({
    required this.category,
    required this.probability,
  });

  factory GMSafetyRating.fromJson(Map<String, dynamic> json) {
    return GMSafetyRating(
      category: json['category'] as String,
      probability: json['probability'] as String,
    );
  }
}

/// نموذج ملاحظات الطلب
class GMPromptFeedback {
  final List<GMSafetyRating>? safetyRatings;

  GMPromptFeedback({this.safetyRatings});

  factory GMPromptFeedback.fromJson(Map<String, dynamic> json) {
    return GMPromptFeedback(
      safetyRatings: (json['safetyRatings'] as List?)
          ?.map((s) => GMSafetyRating.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }
}
