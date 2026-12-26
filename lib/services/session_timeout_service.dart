// lib/services/session_timeout_service.dart
import 'dart:async';
import 'package:flutter/foundation.dart';

class SessionTimeoutService {
  Timer? _timer;
  VoidCallback? _onTimeout;
  bool _isTracking = false;

  /// مدة الجلسة الافتراضية (15 دقيقة)
  static const Duration defaultTimeout = Duration(minutes: 15);

  /// المدة الحالية للجلسة
  Duration _timeoutDuration = defaultTimeout;

  // ============================================================
  // 🕐 بدء تتبع وقت الجلسة
  // ============================================================
  void startTracking(VoidCallback onTimeout, {Duration? timeout}) {
    _onTimeout = onTimeout;
    _timeoutDuration = timeout ?? defaultTimeout;
    _isTracking = true;
    resetTimer(); // ✅ صح

    debugPrint(
        '⏱️ SessionTimeout: بدء التتبع - المدة: ${_timeoutDuration.inMinutes} دقيقة');
  }

  // ============================================================
  // 🔄 إعادة تعيين المؤقت (عند أي نشاط للمستخدم)
  // ============================================================
  void resetTimer() {
    if (!_isTracking) return;

    _timer?.cancel();
    _timer = Timer(_timeoutDuration, () {
      debugPrint('⏰ SessionTimeout: انتهت الجلسة بسبب عدم النشاط');
      _isTracking = false;
      _onTimeout?.call();
    });
  }

  // ============================================================
  // ⏸️ إيقاف التتبع مؤقتاً
  // ============================================================
  void pauseTracking() {
    _timer?.cancel();
    _isTracking = false;
    debugPrint('⏸️ SessionTimeout: تم إيقاف التتبع مؤقتاً');
  }

  // ============================================================
  // ▶️ استئناف التتبع
  // ============================================================
  void resumeTracking() {
    if (_onTimeout != null) {
      _isTracking = true;
      resetTimer(); // ✅ صح
      debugPrint('▶️ SessionTimeout: تم استئناف التتبع');
    }
  }

  // ============================================================
  // ❌ إلغاء التتبع نهائياً
  // ============================================================
  void cancelTracking() {
    _timer?.cancel();
    _timer = null;
    _onTimeout = null;
    _isTracking = false;
    debugPrint('❌ SessionTimeout: تم إلغاء التتبع');
  }

  // ============================================================
  // ⏳ تحديث مدة الجلسة
  // ============================================================
  void setTimeoutDuration(Duration duration) {
    _timeoutDuration = duration;
    if (_isTracking) {
      resetTimer(); // ✅ صح
    }
    debugPrint(
        '⏳ SessionTimeout: تم تحديث المدة إلى ${duration.inMinutes} دقيقة');
  }

  // ============================================================
  // 📊 الحصول على الوقت المتبقي
  // ============================================================
  Duration? getRemainingTime() {
    if (_timer == null || !_timer!.isActive) return null;
    // لا يمكن الحصول على الوقت المتبقي مباشرة من Timer
    // لكن يمكنك استخدام متغير إضافي إذا احتجت
    return null;
  }

  // ============================================================
  // ✅ التحقق من حالة التتبع
  // ============================================================
  bool get isTracking => _isTracking;

  // ============================================================
  // 🧹 تنظيف الموارد
  // ============================================================
  void dispose() {
    _timer?.cancel();
    _timer = null;
    _onTimeout = null;
    _isTracking = false;
    debugPrint('🗑️ SessionTimeout: تم تنظيف الموارد');
  }
}
