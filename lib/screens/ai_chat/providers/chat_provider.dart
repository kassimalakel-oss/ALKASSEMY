// lib/screens/ai_chat/providers/chat_provider.dart

import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../ai/ai.dart';

class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final bool isVoice; // ✅ جديد: تمييز الرسائل الصوتية

  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.isVoice = false, // ✅ افتراضي false
  });

  factory ChatMessage.user(String text, {bool isVoice = false}) {
    return ChatMessage(
      text: text,
      isUser: true,
      timestamp: DateTime.now(),
      isVoice: isVoice,
    );
  }

  factory ChatMessage.ai(String text) {
    return ChatMessage(
      text: text,
      isUser: false,
      timestamp: DateTime.now(),
    );
  }

  ChatMessage copyWith({
    String? text,
    bool? isUser,
    DateTime? timestamp,
    bool? isVoice,
  }) {
    return ChatMessage(
      text: text ?? this.text,
      isUser: isUser ?? this.isUser,
      timestamp: timestamp ?? this.timestamp,
      isVoice: isVoice ?? this.isVoice,
    );
  }
}

class ChatProvider extends ChangeNotifier {
  final AIInterface _ai;
  String _companyId;
  String? _branchId; // ✅ إضافة branchId
  String? _userId; // ✅ إضافة userId

  final List<ChatMessage> _messages = [];
  bool _isLoading = false;
  String _inputText = '';
  bool _isVoiceMode = false;

  // ✅ المُنشئ مع معلمات مسماة
  ChatProvider(
    this._ai, {
    String companyId = 'default',
    String? branchId,
    String? userId,
  })  : _companyId = companyId,
        _branchId = branchId,
        _userId = userId;

  // ============================================================
  // ✅ Getters
  // ============================================================
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get isLoading => _isLoading;
  String get inputText => _inputText;
  bool get isVoiceMode => _isVoiceMode;
  bool get hasMessages => _messages.isNotEmpty;
  String get companyId => _companyId;
  String? get branchId => _branchId;
  String? get userId => _userId;

  // ============================================================
  // ✅ تحديث السياق
  // ============================================================
  void updateCompanyId(String newCompanyId) {
    if (_companyId != newCompanyId && newCompanyId.isNotEmpty) {
      _companyId = newCompanyId;
      notifyListeners();
    }
  }

  void updateBranchId(String? newBranchId) {
    if (_branchId != newBranchId) {
      _branchId = newBranchId;
      notifyListeners();
    }
  }

  void updateUserId(String? newUserId) {
    if (_userId != newUserId) {
      _userId = newUserId;
      notifyListeners();
    }
  }

  void updateContext({
    String? companyId,
    String? branchId,
    String? userId,
  }) {
    bool updated = false;
    if (companyId != null && companyId.isNotEmpty && _companyId != companyId) {
      _companyId = companyId;
      updated = true;
    }
    if (branchId != null && _branchId != branchId) {
      _branchId = branchId;
      updated = true;
    }
    if (userId != null && _userId != userId) {
      _userId = userId;
      updated = true;
    }
    if (updated) notifyListeners();
  }

  // ============================================================
  // ✅ دوال الإدخال
  // ============================================================
  void updateInputText(String text) {
    _inputText = text;
    notifyListeners();
  }

  void clearInputText() {
    _inputText = '';
    notifyListeners();
  }

  void toggleVoiceMode() {
    _isVoiceMode = !_isVoiceMode;
    notifyListeners();
  }

  // ============================================================
  // ✅ إدارة الرسائل
  // ============================================================
  void addMessage(ChatMessage message) {
    _messages.add(message);
    notifyListeners();
  }

  void addUserMessage(String text, {bool isVoice = false}) {
    addMessage(ChatMessage.user(text, isVoice: isVoice));
  }

  void addAIMessage(String text) {
    addMessage(ChatMessage.ai(text));
  }

  void updateLastMessage(String newText) {
    if (_messages.isEmpty) return;
    final lastIndex = _messages.length - 1;
    final lastMessage = _messages[lastIndex];
    if (!lastMessage.isUser) {
      _messages[lastIndex] = ChatMessage.ai(newText);
      notifyListeners();
    }
  }

  // ============================================================
  // ✅ إرسال الرسائل
  // ============================================================
  Future<void> sendMessage(String text) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty) return;

    addUserMessage(trimmedText);
    clearInputText();

    _isLoading = true;
    notifyListeners();

    try {
      // ✅ تمرير السياق إلى AI
      final response = await _ai.chat(
        trimmedText,
        companyId: _companyId,
        branchId: _branchId,
        userId: _userId,
      );
      addAIMessage(response);
    } catch (e) {
      addAIMessage('lbl_عذرا_حدث_خطأ'.tr(args: [e.toString()]));
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// ✅ إرسال رسالة صوتية (مع تمييز)
  Future<void> sendVoiceMessage(String text) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty) return;

    // ✅ إضافة رسالة المستخدم مع علامة صوتية
    addUserMessage(trimmedText, isVoice: true);
    clearInputText();

    _isLoading = true;
    notifyListeners();

    try {
      final response = await _ai.chat(
        trimmedText,
        companyId: _companyId,
        branchId: _branchId,
        userId: _userId,
      );
      addAIMessage(response);
    } catch (e) {
      addAIMessage('lbl_عذرا_حدث_خطأ'.tr(args: [e.toString()]));
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // ✅ دوال مساعدة
  // ============================================================
  Future<void> sendMessageWithRetry(String text, {int maxRetries = 2}) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty) return;

    addUserMessage(trimmedText);
    clearInputText();

    _isLoading = true;
    notifyListeners();

    int attempts = 0;
    String? lastError;

    while (attempts < maxRetries) {
      try {
        attempts++;
        final response = await _ai.chat(
          trimmedText,
          companyId: _companyId,
          branchId: _branchId,
          userId: _userId,
        );
        addAIMessage(response);
        _isLoading = false;
        notifyListeners();
        return;
      } catch (e) {
        lastError = e.toString();
        if (attempts < maxRetries) {
          await Future.delayed(Duration(seconds: attempts));
        }
      }
    }

    addAIMessage(
        'lbl_فشل_إرسال_الرسالة_بعد_محاولات'.tr(args: [maxRetries.toString(), lastError.toString()]));
    _isLoading = false;
    notifyListeners();
  }

  void clearChat() {
    _messages.clear();
    _ai.clearHistory();
    _inputText = '';
    notifyListeners();
  }

  void deleteMessage(int index) {
    if (index >= 0 && index < _messages.length) {
      _messages.removeAt(index);
      notifyListeners();
    }
  }

  // ============================================================
  // ✅ إحصائيات
  // ============================================================
  int get messageCount => _messages.length;
  int get userMessageCount => _messages.where((m) => m.isUser).length;
  int get aiMessageCount => _messages.where((m) => !m.isUser).length;
  int get voiceMessageCount => _messages.where((m) => m.isVoice).length;

  ChatMessage? get lastMessage {
    return _messages.isNotEmpty ? _messages.last : null;
  }

  bool get lastMessageIsAI {
    return lastMessage != null && !lastMessage!.isUser;
  }

  bool get hasVoiceMessages => voiceMessageCount > 0;

  // ============================================================
  // ✅ التخلص من الموارد
  // ============================================================
  @override
  void dispose() {
    _messages.clear();
    super.dispose();
  }
}
