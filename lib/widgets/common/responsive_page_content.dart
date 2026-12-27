import 'package:material_ui/material_ui.dart';

/// Constrains ERP workspaces to a readable width while keeping mobile layouts
/// edge-to-edge enough for touch interaction.
class ResponsivePageContent extends StatelessWidget {
  const ResponsivePageContent({
    super.key,
    required this.child,
    this.maxWidth = 1440,
    this.mobilePadding = 12,
    this.tabletPadding = 20,
    this.desktopPadding = 28,
  });

  final Widget child;
  final double maxWidth;
  final double mobilePadding;
  final double tabletPadding;
  final double desktopPadding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final horizontalPadding = width < 600
            ? mobilePadding
            : width < 1024
                ? tabletPadding
                : desktopPadding;
        final contentWidth = width < maxWidth ? width : maxWidth;

        return Center(
          child: SizedBox(
            width: contentWidth,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: width < 600 ? 8 : 16,
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
