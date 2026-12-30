class WorkspaceTabCloseResult {
  final List<int> openedIndexes;
  final int selectedIndex;

  const WorkspaceTabCloseResult({
    required this.openedIndexes,
    required this.selectedIndex,
  });
}

/// Pure index transition used by the dashboard workspace and its unit tests.
class WorkspaceTabIndexes {
  const WorkspaceTabIndexes._();

  static bool isClosable({required int index, required String module}) {
    // Core navigation entries have fixed drawer indices and must never be
    // removed. Only dynamically-created workspace pages can be closed.
    return index > 0 && module.startsWith('workspace.extra.');
  }

  static WorkspaceTabCloseResult close({
    required List<int> openedIndexes,
    required int selectedIndex,
    required int closedIndex,
  }) {
    if (closedIndex <= 0) {
      return WorkspaceTabCloseResult(
        openedIndexes: List<int>.unmodifiable(openedIndexes),
        selectedIndex: selectedIndex,
      );
    }

    final nextOpened = List<int>.of(openedIndexes)..remove(closedIndex);
    for (var i = 0; i < nextOpened.length; i++) {
      if (nextOpened[i] > closedIndex) nextOpened[i]--;
    }

    final nextSelected = selectedIndex == closedIndex
        ? (nextOpened.isNotEmpty ? nextOpened.last : 0)
        : (selectedIndex > closedIndex ? selectedIndex - 1 : selectedIndex);

    return WorkspaceTabCloseResult(
      openedIndexes: List<int>.unmodifiable(nextOpened),
      selectedIndex: nextSelected,
    );
  }
}
