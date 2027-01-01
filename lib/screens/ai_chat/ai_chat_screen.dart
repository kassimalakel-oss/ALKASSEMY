// lib/screens/ai_chat/ai_chat_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../utils/theme_helper.dart';
import 'providers/chat_provider.dart';
import 'widgets/chat_message.dart';
import 'widgets/chat_input.dart';
import 'widgets/quick_actions.dart';

// ✅ Extension لقراءة الثيم من Context بسهولة
extension ThemeExtensions on BuildContext {
  Color get primaryColor => Theme.of(this).colorScheme.primary;
  Color get scaffoldBackgroundColor => Theme.of(this).scaffoldBackgroundColor;
  Brightness get brightness => Theme.of(this).brightness;
  bool get isDark => brightness == Brightness.dark;
  Color get cardColor => Theme.of(this).colorScheme.surface;
  Color get borderColor =>
      isDark ? const Color(0xFF334155) : Colors.grey.shade200;
  Color get textPrimary => Theme.of(this).colorScheme.onSurface;
  Color get textSecondary => Theme.of(this).colorScheme.onSurfaceVariant;
  Color get textHint => Theme.of(this).colorScheme.onSurfaceVariant;
}

/// شاشة المحادثة مع الذكاء الاصطناعي
class AIChatScreen extends StatefulWidget {
  const AIChatScreen({super.key});

  @override
  State<AIChatScreen> createState() => _AIChatScreenState();
}

class _AIChatScreenState extends State<AIChatScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ✅ قراءة الثيم من context مباشرة
        return Scaffold(
      backgroundColor: context.scaffoldBackgroundColor,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          // رسائل المحادثة
          Expanded(
            child: Consumer<ChatProvider>(
              builder: (context, provider, child) {
                if (provider.messages.isEmpty) {
                  return _buildWelcomeScreen();
                }
                return _buildMessagesList(provider);
              },
            ),
          ),
          // الأزرار السريعة (تظهر فقط عند عدم وجود رسائل)
          Consumer<ChatProvider>(
            builder: (context, provider, child) {
              if (provider.messages.isEmpty) {
                return const QuickActions();
              }
              return const SizedBox.shrink();
            },
          ),
          // مدخل النص
          const ChatInput(),
        ],
      ),
    );
  }

  // ============================================================
  // 🏗️ بناء التطبيق
  // ============================================================

  PreferredSizeWidget _buildAppBar() {
    final pc = context.primaryColor;

    return AppBar(
      backgroundColor: pc,
      title: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.auto_awesome,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'smart_assistant'.tr(),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              Text(
                'Gemini AI',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        // زر مسح المحادثة
        Consumer<ChatProvider>(
          builder: (context, provider, child) {
            return IconButton(
              icon: Icon(
                Icons.delete_outline_rounded,
                color: provider.messages.isEmpty
                    ? Colors.white.withValues(alpha: 0.3)
                    : Colors.white,
              ),
              onPressed: provider.messages.isEmpty ? null : provider.clearChat,
              tooltip: 'clear_chat'.tr(),
            );
          },
        ),
        // زر إحصائيات
        IconButton(
          icon: Icon(Icons.info_outline_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant),
          onPressed: _showStatsDialog,
          tooltip: 'info'.tr(),
        ),
      ],
    );
  }

  Widget _buildWelcomeScreen() {
    final pc = context.primaryColor;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(50),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  width: 2,
                ),
              ),
              child: Icon(
                Icons.auto_awesome,
                size: 50,
                color: pc,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'welcome_to_smart_assistant'.tr(),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: context.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'ask_anything_qasemisoft'.tr(),
              style: TextStyle(
                fontSize: 16,
                color: context.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            _buildExampleChip('📊 ${'example_financial_reports'.tr()}'),
            const SizedBox(height: 8),
            _buildExampleChip('📈 ${'example_profit_analysis'.tr()}'),
            const SizedBox(height: 8),
            _buildExampleChip('💰 ${'example_cash_flow'.tr()}'),
            const SizedBox(height: 8),
            _buildExampleChip('📋 ${'example_voucher_management'.tr()}'),
          ],
        ),
      ),
    );
  }

  Widget _buildExampleChip(String text) {

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.borderColor,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          color: context.textSecondary,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildMessagesList(ChatProvider provider) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(16),
      itemCount: provider.messages.length,
      itemBuilder: (context, index) {
        final message = provider.messages[index];
        final isLast = index == provider.messages.length - 1;
        return ChatMessageWidget(
          message: message,
          isLast: isLast,
          onRetry: isLast && !message.isUser && provider.isLoading
              ? () => provider.sendMessageWithRetry(
                    provider.messages[index - 1].text,
                  )
              : null,
        );
      },
    );
  }

  // ============================================================
  // 📊 دوال مساعدة
  // ============================================================

  void _showStatsDialog() {
    final provider = context.read<ChatProvider>();
    final pc = context.primaryColor;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              color: pc,
              size: 28,
            ),
            const SizedBox(width: 12),
            Text(
              'chat_info'.tr(),
              style: TextStyle(
                color: context.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStatRow('total_messages'.tr(), provider.messageCount),
            _buildStatRow('user_messages'.tr(), provider.userMessageCount),
            _buildStatRow('ai_messages'.tr(), provider.aiMessageCount),
            const Divider(),
            _buildStatRow(
              'loading_status'.tr(),
              provider.isLoading ? '⏳ ${'loading'.tr()}' : '✅ ${'ready'.tr()}',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: pc,
            ),
            child: Text('close'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildStatRow(String label, dynamic value) {

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: context.textSecondary,
            ),
          ),
          Text(
            value.toString(),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: context.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
