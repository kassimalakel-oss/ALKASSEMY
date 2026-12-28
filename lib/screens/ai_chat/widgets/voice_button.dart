// lib/screens/ai_chat/widgets/voice_button.dart

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../services/speech_service.dart';
import '../providers/chat_provider.dart';

import 'package:easy_localization/easy_localization.dart';
/// زر التسجيل الصوتي - يعمل بنظام Toggle (ضغطة للتشغيل، ضغطة للإيقاف)
///
/// طريقة الاستخدام:
/// - ضغطة واحدة: يبدأ التسجيل (يظهر أحمر مع موجات)
/// - ضغطة أخرى: يوقف التسجيل ويرسل النص المكتشف
class VoiceButton extends StatefulWidget {
  final VoidCallback? onListeningStart;
  final VoidCallback? onListeningStop;
  final void Function(String error)? onError;
  final Color? color;
  final double size;
  final bool enabled;

  const VoiceButton({
    super.key,
    this.onListeningStart,
    this.onListeningStop,
    this.onError,
    this.color,
    this.size = 56,
    this.enabled = true,
  });

  @override
  State<VoiceButton> createState() => _VoiceButtonState();
}

class _VoiceButtonState extends State<VoiceButton>
    with SingleTickerProviderStateMixin {
  late final SpeechService _speechService;
  bool _isInitialized = false;
  bool _isListening = false;
  bool _finalResultSent = false;

  late final AnimationController _animationController;

  // ============================================================
  // ✅ دورة الحياة
  // ============================================================
  @override
  void initState() {
    super.initState();
    _speechService = SpeechService();
    _initializeSpeech();

    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1400),
      vsync: this,
    )..repeat();
  }

  @override
  void dispose() {
    _speechService.dispose();
    _animationController.dispose();
    super.dispose();
  }

  // ============================================================
  // ✅ التهيئة
  // ============================================================
  Future<void> _initializeSpeech() async {
    try {
      final available = await _speechService.initialize();
      if (!mounted) return;
      setState(() {
        _isInitialized = available;
      });
      if (!available) {
        widget.onError?.call('tr_local_5ef55e'.tr());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isInitialized = false;
      });
      widget.onError?.call('lbl_خطأ_تهيئة_الخدمة_الصوتية'.tr(args: [e.toString()]));
    }
  }

  bool get _isEnabled => _isInitialized && widget.enabled;

  // ============================================================
  // ✅ بدء التسجيل
  // ============================================================
  Future<void> _startListening() async {
    if (!_isInitialized) {
      widget.onError?.call('tr_local_4d5921'.tr());
      return;
    }

    if (!widget.enabled || _isListening) return;

    _finalResultSent = false;
    // ✅ تحديث الحالة
    setState(() {
      _isListening = true;
    });

    widget.onListeningStart?.call();

    // ✅ بدء التسجيل مع مدة أطول
    await _speechService.startListening(
      onResult: (text) {
        if (!mounted) return;

        try {
          context.read<ChatProvider>().updateInputText(text);
        } catch (_) {
          // تجاهل
        }
      },
      onFinal: (finalText) {
        if (!mounted) return;

        setState(() {
          _isListening = false;
        });
        widget.onListeningStop?.call();

        _sendIfNeeded(finalText);
      },
      localeId: _speechLocaleId(context),
      // ✅ مدة أطول للمساعد المحاسبي
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 5),
    );
  }

  String _speechLocaleId(BuildContext context) {
    final languageCode = Localizations.localeOf(context).languageCode;
    return switch (languageCode) {
      'en' => 'en_US',
      'fr' => 'fr_FR',
      'es' => 'es_ES',
      _ => 'ar_SA',
    };
  }

  // ============================================================
  // ✅ إيقاف التسجيل
  // ============================================================
  Future<void> _stopListening() async {
    if (!_isListening) return;
    await _speechService.stopListening();
    // onFinal سيُستدعى من SpeechService.stopListening
  }

  // ============================================================
  // ✅ إلغاء التسجيل
  // ============================================================
  // ============================================================
  // ✅ إرسال النص
  // ============================================================
  void _sendIfNeeded(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _finalResultSent) return;
    _finalResultSent = true;
    try {
      context.read<ChatProvider>().sendVoiceMessage(trimmed);
    } catch (_) {
      // تجاهل
    }
  }

  // ============================================================
  // ✅ البناء
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final isEnabled = _isEnabled;
    final baseColor = widget.color ?? (_isListening ? Colors.red : Colors.blue);
    final displayColor = isEnabled ? baseColor : Colors.grey.shade400;

    return GestureDetector(
      // ✅ Toggle: ضغطة = بدء، ضغطة أخرى = إيقاف
      onTap: () async {
        if (!isEnabled) return;

        if (_isListening) {
          await _stopListening();
        } else {
          await _startListening();
        }
      },
      // ✅ إزالة جميع إيماءات long press
      // onLongPress: null,
      // onLongPressUp: null,
      // onLongPressCancel: null,
      // onLongPressMoveUpdate: null,
      child: AnimatedBuilder(
        animation: _animationController,
        builder: (context, child) {
          final t = _animationController.value;
          final pulseScale = _isListening ? 1.0 + 0.06 * _sinWave(t) : 1.0;

          return Transform.scale(
            scale: pulseScale,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: displayColor,
                boxShadow: [
                  if (_isListening)
                    BoxShadow(
                      color: displayColor.withValues(alpha: 0.4),
                      blurRadius: 20,
                      spreadRadius: 10,
                    ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // ✅ موجات التسجيل
                  if (_isListening) ..._buildWaveRings(t, displayColor),

                  // ✅ أيقونة المايك
                  Icon(
                    _isListening ? Icons.mic : Icons.mic_none,
                    color: Colors.white,
                    size: widget.size * 0.5,
                  ),

                  // ✅ مؤشر التسجيل (النقطة الحمراء)
                  if (_isListening)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Opacity(
                        opacity: 0.5 + 0.5 * _sinWave(t),
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                          child: const Icon(
                            Icons.circle,
                            color: Colors.red,
                            size: 8,
                          ),
                        ),
                      ),
                    ),

                  // ✅ حالة التعطيل
                  if (!isEnabled)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.grey.shade400.withValues(alpha: 0.3),
                        ),
                        child: const Icon(
                          Icons.block,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ============================================================
  // ✅ دوال مساعدة للرسم
  // ============================================================
  List<Widget> _buildWaveRings(double t, Color color) {
    const ringCount = 3;
    return List.generate(ringCount, (index) {
      final phase = (t + index / ringCount) % 1.0;
      final scale = 1.0 + phase * 0.9;
      final opacity = (1.0 - phase) * 0.35;

      return Container(
        width: widget.size * scale,
        height: widget.size * scale,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: opacity.clamp(0.0, 1.0)),
        ),
      );
    });
  }

  double _sinWave(double t) {
    return (1 - (2 * t - 1).abs());
  }
}
