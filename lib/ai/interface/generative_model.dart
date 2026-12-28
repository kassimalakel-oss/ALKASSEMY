// lib/ai/interface/generative_model.dart

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

typedef GeminiGatewayRequest = Future<Map<String, dynamic>> Function(
  Map<String, dynamic> body,
);

/// Gemini is called only through the authenticated Supabase Edge Function.
/// The API key must never be embedded in or shipped with the Flutter client.
class GenerativeModel {
  final String model;
  final Map<String, dynamic> generationConfig;
  final GeminiGatewayRequest? _request;

  GenerativeModel({
    this.model = 'gemini-3.8-flash',
    Map<String, dynamic>? generationConfig,
    GeminiGatewayRequest? request,
  })  : generationConfig = generationConfig ??
            {
              'temperature': 0.1,
              'topP': 0.95,
              'maxOutputTokens': 2048,
              'responseMimeType': 'application/json',
            },
        _request = request;

  static GMChatContent text(String text) {
    return GMChatContent(parts: [GMChatPart.text(text)]);
  }

  Future<GMGenerateContentResponse> generateContent(
    List<GMChatContent> contents,
  ) async {
    if (contents.isEmpty) {
      throw ArgumentError.value(contents, 'contents', 'Must not be empty.');
    }

    final requestBody = {
      'contents': contents.map((content) => content.toJson()).toList(),
      'generationConfig': generationConfig,
    };

    // The Edge Function owns the single upstream retry policy. Retrying here
    // would multiply Gemini calls (and cost) and could duplicate inference
    // after an ambiguous client timeout. The client therefore makes one
    // authenticated gateway request and reports failures without replaying it.
    try {
      final data = await _sendToGateway(requestBody)
          .timeout(const Duration(seconds: 35));
      final response = GMGenerateContentResponse.fromJson(data);
      final generatedText = response.text?.trim();

      if (generatedText == null || generatedText.isEmpty) {
        final finishReason = response.candidates.isNotEmpty
            ? response.candidates.first.finishReason ?? 'UNKNOWN'
            : 'NO_CANDIDATE';
        throw StateError(
          'AI provider returned no usable text (finishReason: $finishReason).',
        );
      }

      return response;
    } on FunctionException catch (error) {
      throw StateError(
        'AI gateway request failed with HTTP ${error.status}.',
      );
    } on TimeoutException {
      // Do not replay a request whose upstream completion is unknown.
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _sendToGateway(
    Map<String, dynamic> body,
  ) async {
    final request = _request;
    if (request != null) return request(body);

    final response = await Supabase.instance.client.functions.invoke(
      'ai-gateway',
      body: body,
    );
    final data = response.data;
    if (data is! Map) {
      throw const FormatException('AI gateway returned an invalid response.');
    }
    return Map<String, dynamic>.from(data);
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
      final textParts = firstCandidate.content.parts
          .map((part) => part.text)
          .whereType<String>()
          .where((value) => value.isNotEmpty)
          .toList();
      if (textParts.isEmpty) return null;
      return textParts.join();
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
