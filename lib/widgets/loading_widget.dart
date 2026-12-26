// lib/widgets/loading_widget.dart
// ============================================================
// ⏳ عنصر تحميل مع رسالة
// ============================================================

import 'package:material_ui/material_ui.dart';

class LoadingWidget extends StatelessWidget {
  final String? message;
  final double size;
  final Color? color;
  final bool fullScreen;

  const LoadingWidget({
    super.key,
    this.message,
    this.size = 40,
    this.color,
    this.fullScreen = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loadingColor = color ?? theme.primaryColor;

    final content = Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: loadingColor,
            ),
          ),
          if (message != null && message!.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              message!,
              style: TextStyle(
                fontSize: 14,
                color: theme.textTheme.bodyMedium?.color,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );

    if (fullScreen) {
      return Scaffold(
        body: content,
      );
    }

    return content;
  }
}

// ============================================================
// ⏳ عنصر تحميل صغير (Inline)
// ============================================================

class LoadingInline extends StatelessWidget {
  final double size;
  final Color? color;

  const LoadingInline({
    super.key,
    this.size = 20,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: color ?? theme.primaryColor,
      ),
    );
  }
}

// ============================================================
// ⏳ عنصر تحميل في بطاقة
// ============================================================

class LoadingCard extends StatelessWidget {
  final String? message;
  final double height;

  const LoadingCard({
    super.key,
    this.message,
    this.height = 200,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 2,
      child: SizedBox(
        height: height,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const LoadingInline(size: 30),
              if (message != null) ...[
                const SizedBox(height: 12),
                Text(
                  message!,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// ⏳ عنصر تحميل مع شريط تقدم
// ============================================================

class LoadingProgress extends StatelessWidget {
  final String? message;
  final double progress;
  final double? total;

  const LoadingProgress({
    super.key,
    this.message,
    required this.progress,
    this.total,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percentage = total != null && total! > 0
        ? (progress / total! * 100).clamp(0, 100)
        : progress.clamp(0, 100);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (message != null) ...[
            Text(
              message!,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
          ],
          SizedBox(
            width: 200,
            child: LinearProgressIndicator(
              value: percentage / 100,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${percentage.toStringAsFixed(0)}%',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
