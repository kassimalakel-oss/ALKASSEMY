// lib/screens/ai_chat/widgets/chat_message.dart

import 'package:material_ui/material_ui.dart';

import '../providers/chat_provider.dart';

/// عرض رسالة محادثة واحدة
class ChatMessageWidget extends StatelessWidget {
  final ChatMessage message;
  final bool isLast;
  final VoidCallback? onRetry;

  const ChatMessageWidget({
    super.key,
    required this.message,
    this.isLast = false,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // أيقونة الذكاء الاصطناعي (يسار)
          if (!isUser) ...[
            CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              radius: 18,
              child: Icon(
                Icons.auto_awesome,
                size: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
          ],
          // محتوى الرسالة
          Flexible(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.75,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              decoration: BoxDecoration(
                color: isUser ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: isUser
                    ? const BorderRadius.only(
                        topLeft: Radius.circular(16),
                        topRight: Radius.circular(16),
                        bottomLeft: Radius.circular(16),
                      )
                    : const BorderRadius.only(
                        topLeft: Radius.circular(16),
                        topRight: Radius.circular(16),
                        bottomRight: Radius.circular(16),
                      ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // النص
                  isUser
                      ? Text(
                          message.text,
                          style: const TextStyle(
                            color: Theme.of(context).colorScheme.onPrimary,
                            fontSize: 15,
                          ),
                        )
                      : _buildAIMessage(context, message.text),
                  // الوقت
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: isUser
                        ? MainAxisAlignment.end
                        : MainAxisAlignment.start,
                    children: [
                      Text(
                        _formatTime(message.timestamp),
                        style: TextStyle(
                          fontSize: 10,
                          color: isUser ? Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.7) : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (isLast && !isUser && onRetry != null) ...[
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: onRetry,
                          child: const Icon(
                            Icons.refresh,
                            size: 14,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          // أيقونة المستخدم (يمين)
          if (isUser) ...[
            const SizedBox(width: 8),
            const CircleAvatar(
              backgroundColor: Colors.blue,
              radius: 18,
              child: Icon(
                Icons.person,
                size: 18,
                color: Theme.of(context).colorScheme.onPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// بناء رسالة الذكاء الاصطناعي مع تنسيق بسيط
  Widget _buildAIMessage(BuildContext context, String text) {
    // تقسيم النص حسب الأسطر
    final lines = text.split('\n');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines.map((line) {
        // التحقق من وجود علامات التنسيق البسيطة
        if (line.startsWith('✅')) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              line,
              style: const TextStyle(
                color: Colors.green,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          );
        } else if (line.startsWith('❌')) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              line,
              style: const TextStyle(
                color: Colors.red,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          );
        } else if (line.startsWith('•') ||
            line.startsWith('📋') ||
            line.startsWith('📊')) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Text(
              line,
              style: const TextStyle(
                color: Colors.black87,
                fontSize: 14,
              ),
            ),
          );
        } else if (line.startsWith('💰') ||
            line.startsWith('📦') ||
            line.startsWith('👤')) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              line,
              style: const TextStyle(
                color: Colors.blue,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          );
        } else if (line.startsWith('🔐')) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              line,
              style: const TextStyle(
                color: Colors.orange,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          );
        } else if (line.trim().isEmpty) {
          return const SizedBox(height: 4);
        } else if (line.contains('**') && line.contains(':**')) {
          // عناوين مثل "**الميزانية:**"
          final parts = line.split('**:');
          if (parts.length >= 2) {
            final title = parts[0].replaceAll('**', '').trim();
            final value = parts.sublist(1).join('**:').trim();
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: RichText(
                text: TextSpan(
                  style: const TextStyle(
                    color: Colors.black87,
                    fontSize: 15,
                  ),
                  children: [
                    TextSpan(
                      text: '$title: ',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextSpan(
                      text: value,
                    ),
                  ],
                ),
              ),
            );
          }
          return Text(
            line,
            style: const TextStyle(
              color: Colors.black87,
              fontSize: 15,
            ),
          );
        } else {
          return Text(
            line,
            style: const TextStyle(
              color: Colors.black87,
              fontSize: 15,
            ),
          );
        }
      }).toList(),
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}
