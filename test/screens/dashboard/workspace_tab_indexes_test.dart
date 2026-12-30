import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemy_soft/screens/dashboard/workspace_tab_indexes.dart';

void main() {
  group('WorkspaceTabIndexes.isClosable', () {
    test('keeps the dashboard tab pinned', () {
      expect(
        WorkspaceTabIndexes.isClosable(index: 0, module: 'dashboard'),
        isFalse,
      );
    });

    test('keeps every core navigation destination pinned', () {
      for (final entry in <MapEntry<int, String>>[
        const MapEntry(1, 'accounts'),
        const MapEntry(2, 'journals'),
        const MapEntry(3, 'customers'),
        const MapEntry(6, 'inventory'),
        const MapEntry(13, 'settings'),
        const MapEntry(14, 'profile'),
      ]) {
        expect(
          WorkspaceTabIndexes.isClosable(
            index: entry.key,
            module: entry.value,
          ),
          isFalse,
          reason: 'Core module ${entry.value} must remain pinned.',
        );
      }
    });

    test('allows closing dynamically-created workspace pages only', () {
      expect(
        WorkspaceTabIndexes.isClosable(
          index: 15,
          module: 'workspace.extra.JournalDetailsScreen.0',
        ),
        isTrue,
      );
    });

    test('rejects non-extra modules even when their index is positive', () {
      expect(
        WorkspaceTabIndexes.isClosable(index: 2, module: 'journals'),
        isFalse,
      );
    });
  });
}
