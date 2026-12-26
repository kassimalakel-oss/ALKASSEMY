// lib/services/speech_service.dart

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'package:easy_localization/easy_localization.dart';
/// خدمة تحويل الكلام إلى نص
class SpeechService {
  final stt.SpeechToText _speech = stt.SpeechToText();

  bool _isListening = false;
  String _lastRecognizedText = '';
  String? _error;
  bool _isAvailable = false;

  // ✅ متغير لحفظ مستوى الصوت
  double _soundLevel = 0.0;

  // ✅ عداد محاولات إعادة الاتصال
  int _retryCount = 0;
  static const int maxRetries = 3;

  void Function(String finalText)? _onFinalCallback;

  // ============================================================
  // ✅ Getters
  // ============================================================
  bool get isListening => _isListening;
  bool get isAvailable => _isAvailable;
  String get lastText => _lastRecognizedText;
  String? get error => _error;
  double get soundLevel => _soundLevel;

  // ============================================================
  // ✅ التهيئة (معدلة)
  // ============================================================
  Future<bool> initialize() async {
    try {
      _isAvailable = await _speech.initialize(
        onStatus: (status) {
          if (kDebugMode) {
            print('🎤 Speech status: $status');
          }
          // ✅ فقط عند الانتهاء نهائياً
          if (status == 'notListening' || status == 'done') {
            if (_isListening) {
              _isListening = false;
              // ✅ استدعاء onFinal عند الانتهاء التلقائي
              final callback = _onFinalCallback;
              _onFinalCallback = null;
              if (callback != null && _lastRecognizedText.isNotEmpty) {
                callback(_lastRecognizedText);
              }
            }
          }
        },
        onError: (error) {
          _error = error.errorMsg;
          _isListening = false;
          if (kDebugMode) {
            print('❌ Speech error: ${error.errorMsg}');
          }
          // ✅ معالجة أخطاء الشبكة (بدون await)
          if (error.errorMsg.contains('network') ||
              error.errorMsg.contains('timeout') ||
              error.errorMsg.contains('connection')) {
            _handleNetworkError(); // ✅ هذه الدالة الآن غير async
          }
        },
      );
      return _isAvailable;
    } catch (e) {
      _error = e.toString();
      _isAvailable = false;
      return false;
    }
  }

  // ============================================================
  // ✅ معالجة أخطاء الشبكة (غير async)
  // ============================================================
  void _handleNetworkError() {
    if (_retryCount < maxRetries) {
      _retryCount++;
      if (kDebugMode) {
        print('🔄 محاولة إعادة الاتصال ($_retryCount/$maxRetries)...');
      }
      // ✅ تأخير تصاعدي: 2s, 4s, 6s
      Future.delayed(Duration(seconds: _retryCount * 2), () {
        if (!_isAvailable) {
          initialize();
        }
      });
    } else {
      _retryCount = 0;
      if (kDebugMode) {
        print('❌ فشل الاتصال بعد $maxRetries محاولات');
      }
      _error = 'tr_local_d5f85d'.tr();
    }
  }

  // ============================================================
  // ✅ بدء الاستماع (معدل)
  // ============================================================
  Future<void> startListening({
    required void Function(String text) onResult,
    void Function(String finalText)? onFinal,
    String? localeId,
    Duration listenFor = const Duration(minutes: 1),
    Duration pauseFor = const Duration(seconds: 8),
  }) async {
    // ✅ محاولة إعادة التهيئة إذا كانت الخدمة غير متاحة
    if (!_isAvailable) {
      final available = await initialize();
      if (!available) {
        _error = 'tr_local_7b70db'.tr();
        return;
      }
    }

    if (_isListening) {
      await stopListening();
    }

    // ✅ إعادة تعيين عداد المحاولات
    _retryCount = 0;

    _isListening = true;
    _error = null;
    _lastRecognizedText = '';
    _soundLevel = 0.0;
    _onFinalCallback = onFinal;

    try {
      // ✅ انتظار نتيجة listen()
      final started = await _speech.listen(
        onResult: (result) {
          _lastRecognizedText = result.recognizedWords;
          onResult(_lastRecognizedText);

          if (result.finalResult) {
            _isListening = false;
            final callback = _onFinalCallback;
            _onFinalCallback = null;
            callback?.call(_lastRecognizedText);
          }
        },
        listenOptions: stt.SpeechListenOptions(
          listenFor: listenFor,
          pauseFor: pauseFor,
          partialResults: true,
          localeId: localeId ?? 'ar_SA',
          cancelOnError: false, // ✅ لا تلغي عند الخطأ
        ),
        onSoundLevelChange: (level) {
          _soundLevel = level;
        },
      );

      // ✅ التحقق من نجاح بدء الاستماع
      if (!started) {
        _isListening = false;
        _error = 'tr_local_ba0f91'.tr();
        // ✅ محاولة إعادة المحاولة
        _handleNetworkError();
      }
    } catch (e) {
      _isListening = false;
      _error = 'خطأ في بدء الاستماع: $e';
      if (e.toString().contains('network') ||
          e.toString().contains('timeout') ||
          e.toString().contains('connection')) {
        _handleNetworkError();
      }
    }
  }

  // ============================================================
  // ✅ إيقاف الاستماع
  // ============================================================
  Future<void> stopListening() async {
    if (_speech.isListening) {
      await _speech.stop();
    }
    _isListening = false;
    _soundLevel = 0.0;

    final callback = _onFinalCallback;
    _onFinalCallback = null;
    if (callback != null && _lastRecognizedText.isNotEmpty) {
      callback(_lastRecognizedText);
    }
  }

  // ============================================================
  // ✅ إلغاء الاستماع
  // ============================================================
  Future<void> cancelListening() async {
    if (_speech.isListening) {
      await _speech.cancel();
    }
    _isListening = false;
    _soundLevel = 0.0;
    _lastRecognizedText = '';
    _onFinalCallback = null;
  }

  // ============================================================
// ✅ التحقق من حالة الإنترنت (معدل)
// ============================================================
  Future<bool> checkInternet() async {
    try {
      // ✅ isAvailable هي getter وليست دالة
      final result = _speech.isAvailable; // ✅ بدون ()
      return result;
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // ✅ إعادة تعيين الخدمة (جديد)
  // ============================================================
  Future<void> resetService() async {
    await _speech.stop();
    _isListening = false;
    _onFinalCallback = null;
    _soundLevel = 0.0;
    _retryCount = 0;
    _error = null;
    _isAvailable = false;
    await initialize();
  }

  // ============================================================
  // ✅ باقي الدوال (بدون تغيير)
  // ============================================================
  Future<List<Map<String, String>>> getAvailableLanguages() async {
    if (!_isAvailable) return [];

    try {
      final locales = await _speech.locales();
      final result = <Map<String, String>>[];
      for (final locale in locales) {
        result.add({
          'localeId': locale.localeId,
          'name': locale.name,
          'country': _getCountryFromLocale(locale.localeId),
        });
      }
      return result;
    } catch (e) {
      if (kDebugMode) {
        print('❌ Error getting available languages: $e');
      }
      return [];
    }
  }

  String _getCountryFromLocale(String localeId) {
    final parts = localeId.split('_');
    if (parts.length >= 2) {
      return parts.last.toUpperCase();
    }
    return '';
  }

  Future<bool> isLanguageAvailable(String localeId) async {
    if (!_isAvailable) return false;
    try {
      final locales = await _speech.locales();
      return locales.any((locale) => locale.localeId == localeId);
    } catch (e) {
      return false;
    }
  }

  List<Map<String, String>> getSupportedLanguages() {
    return [
      {'localeId': 'ar_SA', 'name': 'tr_local_16bd8c'.tr(), 'country': 'SA'},
      {'localeId': 'ar_EG', 'name': 'tr_local_6be743'.tr(), 'country': 'EG'},
      {'localeId': 'ar_AE', 'name': 'tr_local_ba5a5d'.tr(), 'country': 'AE'},
      {'localeId': 'en_US', 'name': 'English (US)', 'country': 'US'},
      {'localeId': 'en_GB', 'name': 'English (UK)', 'country': 'GB'},
      {'localeId': 'fr_FR', 'name': 'Français', 'country': 'FR'},
      {'localeId': 'es_ES', 'name': 'Español', 'country': 'ES'},
      {'localeId': 'de_DE', 'name': 'Deutsch', 'country': 'DE'},
    ];
  }

  Future<bool> reinitialize() async {
    await _speech.stop();
    _isListening = false;
    _onFinalCallback = null;
    _soundLevel = 0.0;
    _retryCount = 0;
    return initialize();
  }

  void dispose() {
    if (_speech.isListening) {
      _speech.stop();
    }
    _isListening = false;
    _onFinalCallback = null;
    _soundLevel = 0.0;
    _retryCount = 0;
  }

  @override
  String toString() {
    return 'SpeechService(isAvailable: $_isAvailable, '
        'isListening: $_isListening, error: $_error, soundLevel: $_soundLevel, retryCount: $_retryCount)';
  }
}
