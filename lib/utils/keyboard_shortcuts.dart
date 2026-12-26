// lib/utils/keyboard_shortcuts.dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class KeyboardShortcuts {
  /// إضافة اختصارات لوحة المفاتيح لشاشة
  static Widget addShortcuts({
    required BuildContext context,
    required Widget child,
    Map<LogicalKeySet, VoidCallback>? customShortcuts,
    VoidCallback? onAdd,
    VoidCallback? onSave,
    VoidCallback? onSearch,
    VoidCallback? onPrint,
    VoidCallback? onEdit,
    VoidCallback? onDelete,
    VoidCallback? onRefresh,
    VoidCallback? onEscape,
  }) {
    final shortcuts = <LogicalKeySet, Intent>{
      // اختصارات عامة
      LogicalKeySet(LogicalKeyboardKey.escape): const EscapeIntent(),
      LogicalKeySet(LogicalKeyboardKey.f5): const RefreshIntent(),

      // Ctrl + اختصارات
      LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyN):
          const AddIntent(),
      LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyS):
          const SaveIntent(),
      LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyF):
          const SearchIntent(),
      LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyP):
          const PrintIntent(),
      LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyE):
          const EditIntent(),
      LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyD):
          const DeleteIntent(),
      LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyR):
          const RefreshIntent(),
    };

    // إضافة اختصارات مخصصة
    if (customShortcuts != null) {
      for (var entry in customShortcuts.entries) {
        shortcuts[entry.key] = CustomIntent(entry.value);
      }
    }

    return Shortcuts(
      shortcuts: shortcuts,
      child: Actions(
        actions: <Type, Action<Intent>>{
          EscapeIntent: CallbackAction<EscapeIntent>(
            onInvoke: (intent) {
              if (onEscape != null) {
                onEscape();
              } else {
                Navigator.maybePop(context);
              }
              return null;
            },
          ),
          RefreshIntent: CallbackAction<RefreshIntent>(
            onInvoke: (intent) {
              onRefresh?.call();
              return null;
            },
          ),
          AddIntent: CallbackAction<AddIntent>(
            onInvoke: (intent) {
              onAdd?.call();
              return null;
            },
          ),
          SaveIntent: CallbackAction<SaveIntent>(
            onInvoke: (intent) {
              onSave?.call();
              return null;
            },
          ),
          SearchIntent: CallbackAction<SearchIntent>(
            onInvoke: (intent) {
              onSearch?.call();
              return null;
            },
          ),
          PrintIntent: CallbackAction<PrintIntent>(
            onInvoke: (intent) {
              onPrint?.call();
              return null;
            },
          ),
          EditIntent: CallbackAction<EditIntent>(
            onInvoke: (intent) {
              onEdit?.call();
              return null;
            },
          ),
          DeleteIntent: CallbackAction<DeleteIntent>(
            onInvoke: (intent) {
              onDelete?.call();
              return null;
            },
          ),
        },
        child: child,
      ),
    );
  }
}

// ============================================================
// ✅ تعريف Intents مخصصة
// ============================================================
class EscapeIntent extends Intent {
  const EscapeIntent();
}

class RefreshIntent extends Intent {
  const RefreshIntent();
}

class AddIntent extends Intent {
  const AddIntent();
}

class SaveIntent extends Intent {
  const SaveIntent();
}

class SearchIntent extends Intent {
  const SearchIntent();
}

class PrintIntent extends Intent {
  const PrintIntent();
}

class EditIntent extends Intent {
  const EditIntent();
}

class DeleteIntent extends Intent {
  const DeleteIntent();
}

class CustomIntent extends Intent {
  final VoidCallback callback;
  const CustomIntent(this.callback);
}
