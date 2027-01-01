// lib/screens/ai_chat/widgets/chat_input.dart

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/chat_provider.dart';
import 'voice_button.dart';

import 'package:easy_localization/easy_localization.dart';
/// مدخل النص والميكروفون
class ChatInput extends StatefulWidget {
  const ChatInput({super.key});

  @override
  State<ChatInput> createState() => _ChatInputState();
}

class _ChatInputState extends State<ChatInput> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ChatProvider>(
      builder: (context, provider, child) {
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
          ),
          child: Row(
            children: [
              // 🎤 زر الصوت
              VoiceButton(
                onListeningStart: () {
                  // بدء التسجيل
                },
                onListeningStop: () {
                  // إيقاف التسجيل
                },
                onError: (error) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('⚠️ $error'),
                      backgroundColor: Colors.orange,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
                enabled: !provider.isLoading,
              ),
              const SizedBox(width: 8),
              // 📝 حقل النص
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  enabled: !provider.isLoading,
                  onChanged: (text) {
                    provider.updateInputText(text);
                  },
                  onSubmitted: (_) {
                    _sendMessage(provider);
                  },
                  decoration: InputDecoration(
                    hintText: provider.isLoading
                        ? 'tr_local_c984e8'.tr()
                        : 'tr_local_c4d82d'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(25),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  maxLines: 3,
                  minLines: 1,
                ),
              ),
              const SizedBox(width: 8),
              // 📤 زر الإرسال
              CircleAvatar(
                backgroundColor:
                    provider.isLoading ? Theme.of(context).colorScheme.outlineVariant : Theme.of(context).colorScheme.primary,
                child: IconButton(
                  icon: provider.isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                        )
                      : const Icon(
                          Icons.send,
                          color: Theme.of(context).colorScheme.onPrimary,
                          size: 20,
                        ),
                  onPressed:
                      provider.isLoading ? null : () => _sendMessage(provider),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _sendMessage(ChatProvider provider) {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    _controller.clear();
    provider.sendMessage(text);

    // إغلاق لوحة المفاتيح
    _focusNode.unfocus();
  }
}
