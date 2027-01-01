// lib/screens/ai_chat/widgets/quick_actions.dart

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/chat_provider.dart';

import 'package:easy_localization/easy_localization.dart';

/// أزرار سريعة للأوامر الشائعة
class QuickActions extends StatelessWidget {
  const QuickActions({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: actions.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final action = actions[index];
          return ActionChip(
            label: Text(
              action['label'] as String,
              style: const TextStyle(fontSize: 13),
            ),
            avatar: Icon(
              action['icon'] as IconData,
              size: 16,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            onPressed: () {
              final provider = context.read<ChatProvider>();
              if (provider.isLoading) return;
              provider.sendMessage(action['text'] as String);
            },
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          );
        },
      ),
    );
  }

  static final List<Map<String, dynamic>> actions = [
    {
      'label': 'tr_local_bce692'.tr(),
      'icon': Icons.receipt_long,
      'text': 'tr_local_99c7aa'.tr(),
    },
    {
      'label': 'tr_local_d58d11'.tr(),
      'icon': Icons.list_alt,
      'text': 'tr_local_55f82b'.tr(),
    },
    {
      'label': 'tr_local_c1fd26'.tr(),
      'icon': Icons.payments,
      'text': 'tr_local_89f63c'.tr(),
    },
    {
      'label': 'tr_local_edc39f'.tr(),
      'icon': Icons.inventory_2,
      'text': 'tr_local_edb3ba'.tr(),
    },
    {
      'label': 'tr_local_b87925'.tr(),
      'icon': Icons.people,
      'text': 'tr_local_f6c821'.tr(),
    },
    {
      'label': 'tr_local_5df4b9'.tr(),
      'icon': Icons.analytics,
      'text': 'tr_local_123560'.tr(),
    },
  ];
}