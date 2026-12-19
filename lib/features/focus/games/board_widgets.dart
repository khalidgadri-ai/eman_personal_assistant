import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// شبكة مربعة تملأ العرض المتاح، وكل خانة مربعة.
class SquareGrid extends StatelessWidget {
  const SquareGrid({super.key, required this.size, required this.cellBuilder});

  /// عدد الخانات في كل صف وفي كل عمود.
  final int size;
  final Widget Function(int index) cellBuilder;

  @override
  Widget build(BuildContext context) {
    final spacing = size >= 6 ? 6.0 : 8.0;
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: GridView.count(
            crossAxisCount: size,
            mainAxisSpacing: spacing,
            crossAxisSpacing: spacing,
            physics: const NeverScrollableScrollPhysics(),
            children: [for (var i = 0; i < size * size; i++) cellBuilder(i)],
          ),
        ),
      ),
    );
  }
}

/// خانة تُضغط في الشبكة. [wrong] تومض بالأحمر، و[done] تخفت لأنها انتهت.
class GameCell extends StatelessWidget {
  const GameCell({
    super.key,
    required this.text,
    required this.fontSize,
    required this.onTap,
    this.wrong = false,
    this.done = false,
  });

  final String text;
  final double fontSize;
  final VoidCallback onTap;
  final bool wrong;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final color = wrong
        ? Colors.red.shade400
        : done
            ? AppTheme.surfaceColor.withValues(alpha: 0.35)
            : AppTheme.cardColor;
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Center(
          child: Text(
            text,
            style: TextStyle(
              color: done ? AppTheme.subTextColor.withValues(alpha: 0.5) : AppTheme.textColor,
              fontSize: fontSize,
              fontWeight: FontWeight.bold,
              height: 1.1,
            ),
          ),
        ),
      ),
    );
  }
}
