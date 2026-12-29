import 'package:flutter/widgets.dart';

/// Navigation bridge between module screens and the dashboard workspace.
class WorkspaceNavigationScope extends InheritedWidget {
  const WorkspaceNavigationScope({
    super.key,
    required this.openPage,
    required super.child,
  });

  final void Function(
    Widget screen,
    String title, {
    VoidCallback? onClosed,
  }) openPage;

  static WorkspaceNavigationScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WorkspaceNavigationScope>();

  @override
  bool updateShouldNotify(WorkspaceNavigationScope oldWidget) =>
      openPage != oldWidget.openPage;
}
