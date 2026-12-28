// lib/screens/ai_chat/providers/chat_provider.dart

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:easy_localization/easy_localization.dart';
import '../../../ai/ai.dart';

class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final bool isVoice;

  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.isVoice = false,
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
  String? _branchId;
  String? _userId;

  final List<ChatMessage> _messages = [];
  bool _isLoading = false;
  String _inputText = '';
  bool _isVoiceMode = false;
  bool _isAdmin = false;
  bool _isOwner = false;
  List<String> _permissions = const [];
  String? _lastSubmittedText;
  DateTime? _lastSubmittedAt;

  ChatProvider(
    this._ai, {
    String companyId = '',
    String? branchId,
    String? userId,
  })  : _companyId = companyId,
        _branchId = branchId,
        _userId = userId;

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get isLoading => _isLoading;
  String get inputText => _inputText;
  bool get isVoiceMode => _isVoiceMode;
  bool get hasMessages => _messages.isNotEmpty;
  String get companyId => _companyId;
  String? get branchId => _branchId;
  String? get userId => _userId;
  bool get isAdmin => _isAdmin;
  bool get isOwner => _isOwner;
  List<String> get permissions => List.unmodifiable(_permissions);

  void updateCompanyId(String newCompanyId) {
    if (_companyId != newCompanyId) {
      _companyId = newCompanyId;
      _resetSubmissionDeduplication();
      _ai.updateContext(companyId: newCompanyId);
      notifyListeners();
    }
  }

  void updateBranchId(String? newBranchId) {
    if (_branchId != newBranchId) {
      _branchId = newBranchId;
      _resetSubmissionDeduplication();
      _ai.updateContext(
        branchId: newBranchId,
        clearBranchId: newBranchId == null,
      );
      notifyListeners();
    }
  }

  void updateUserId(String? newUserId) {
    if (_userId != newUserId) {
      _userId = newUserId;
      _resetSubmissionDeduplication();
      _ai.updateContext(
        userId: newUserId,
        clearUserId: newUserId == null,
      );
      notifyListeners();
    }
  }

  void updateAuthorization({
    required bool isAdmin,
    required bool isOwner,
    required List<String> permissions,
  }) {
    final nextPermissions = List<String>.unmodifiable(permissions);
    if (_isAdmin == isAdmin &&
        _isOwner == isOwner &&
        listEquals(_permissions, nextPermissions)) {
      return;
    }
    _isAdmin = isAdmin;
    _isOwner = isOwner;
    _permissions = nextPermissions;
    _ai.updateAuthorizationContext(
      isAdmin: _isAdmin,
      isOwner: _isOwner,
      permissions: _permissions,
    );
    notifyListeners();
  }

  void updateContext({
    String? companyId,
    String? branchId,
    String? userId,
    bool clearBranchId = false,
    bool clearUserId = false,
  }) {
    bool updated = false;
    if (companyId != null && _companyId != companyId) {
      _companyId = companyId;
      updated = true;
    }
    if (clearBranchId && _branchId != null) {
      _branchId = null;
      updated = true;
    } else if (branchId != null && _branchId != branchId) {
      _branchId = branchId;
      updated = true;
    }
    if (clearUserId && _userId != null) {
      _userId = null;
      updated = true;
    } else if (userId != null && _userId != userId) {
      _userId = userId;
      updated = true;
    }
    if (updated) {
      _ai.updateContext(
        companyId: _companyId,
        branchId: _branchId,
        userId: _userId,
        clearBranchId: _branchId == null,
        clearUserId: _userId == null,
      );
      notifyListeners();
    }
  }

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

  void addMessage(ChatMessage message) {
    _messages.add(message);
    notifyListeners();
  }

  void addUserMessage(String text, {bool isVoice = false}) {
    final normalized = text.trim();
    if (normalized.isEmpty) return;
    if (_messages.isNotEmpty) {
      final previous = _messages.last;
      if (previous.isUser &&
          previous.text.trim() == normalized &&
          DateTime.now().difference(previous.timestamp) <
              const Duration(milliseconds: 1500)) {
        return;
      }
    }
    addMessage(ChatMessage.user(normalized, isVoice: isVoice));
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

  bool _isDuplicateSubmission(String text) {
    final now = DateTime.now();
    final lastAt = _lastSubmittedAt;
    if (_lastSubmittedText == text &&
        lastAt != null &&
        now.difference(lastAt) < const Duration(milliseconds: 1500)) {
      return true;
    }
    _lastSubmittedText = text;
    _lastSubmittedAt = now;
    return false;
  }

  void _resetSubmissionDeduplication() {
    _lastSubmittedText = null;
    _lastSubmittedAt = null;
  }

  Future<void> sendMessage(String text) async {
    await _sendMessage(text);
  }

  Future<void> sendVoiceMessage(String text) async {
    await _sendMessage(text, isVoice: true);
  }

  Future<void> _sendMessage(String text, {bool isVoice = false}) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty || _isLoading) return;
    if (_isDuplicateSubmission(trimmedText)) return;
    if (_companyId.trim().isEmpty) {
      addUserMessage(trimmedText, isVoice: isVoice);
      addAIMessage('تعذر تنفيذ الطلب: لا توجد شركة نشطة مرتبطة بجلسة المستخدم.');
      clearInputText();
      return;
    }

    _isLoading = true;
    addUserMessage(trimmedText, isVoice: isVoice);
    clearInputText();
    notifyListeners();

    try {
      final response = await _ai.chat(
        trimmedText,
        companyId: _companyId,
        branchId: _branchId,
        userId: _userId,
        additionalContext: {
          'isAdmin': _isAdmin,
          'isOwner': _isOwner,
          'permissions': _permissions,
        },
      );
      addAIMessage(response);
    } catch (e) {
      addAIMessage('lbl_عذرا_حدث_خطأ'.tr(args: [e.toString()]));
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> sendMessageWithRetry(String text, {int maxRetries = 2}) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty || _isLoading) return;

    // Retry is an explicit user action; it must bypass duplicate-submit suppression.
    _resetSubmissionDeduplication();
    _isLoading = true;
    addUserMessage(trimmedText);
    clearInputText();
    notifyListeners();

    int attempts = 0;
    String? lastError;

    try {
      while (attempts < maxRetries) {
        try {
          attempts++;
          final response = await _ai.chat(
            trimmedText,
            companyId: _companyId,
            branchId: _branchId,
            userId: _userId,
            additionalContext: {
              'isAdmin': _isAdmin,
              'isOwner': _isOwner,
              'permissions': _permissions,
            },
          );
          addAIMessage(response);
          return;
        } catch (e) {
          lastError = e.toString();
          if (attempts < maxRetries) {
            await Future.delayed(Duration(seconds: attempts));
          }
        }
      }

      addAIMessage(
        'lbl_فشل_إرسال_الرسالة_بعد_محاولات'
            .tr(args: [maxRetries.toString(), lastError.toString()]),
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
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

  @override
  void dispose() {
    _messages.clear();
    super.dispose();
  }
}