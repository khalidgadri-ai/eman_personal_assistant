import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/l10n.dart';
import '../focus_game_scaffold.dart';
import '../focus_results.dart';
import 'board_widgets.dart';
import 'schulte_game.dart';
import 'wrong_flash.dart';

/// «جدول الأرقام»: اضغط الأرقام بالترتيب بأسرع ما يمكن.
class SchulteScreen extends StatelessWidget {
  /// [random] و[now] يُستبدلان في الاختبارات فقط.
  const SchulteScreen({super.key, this.random, this.now = DateTime.now});

  final Random? random;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FocusGameScaffold(
      game: FocusGame.schulte,
      title: l10n.focusSchulteTitle,
      description: l10n.focusSchulteHow,
      levels: SchulteGame.sizes,
      initialLevel: SchulteGame.defaultSize,
      levelLabel: (size) => '$size×$size',
      formatScore: formatFocusSeconds,
      now: now,
      buildGame: (context, level, run) => _SchulteBoard(size: level, random: random, run: run),
    );
  }
}

class _SchulteBoard extends StatefulWidget {
  const _SchulteBoard({required this.size, required this.random, required this.run});

  final int size;
  final Random? random;
  final FocusRun run;

  @override
  State<_SchulteBoard> createState() => _SchulteBoardState();
}

class _SchulteBoardState extends State<_SchulteBoard> with WrongFlash {
  late final SchulteGame _game = SchulteGame(size: widget.size, random: widget.random);

  void _onTap(int index) {
    final outcome = _game.tap(index);
    if (outcome == SchulteTap.ignored) return;
    widget.run.report(score: _game.next - 1, mistakes: _game.mistakes);
    if (outcome == SchulteTap.wrong) {
      flashWrong(index);
      return;
    }
    setState(() {});
    if (_game.isComplete) widget.run.complete();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          context.l10n.focusNext(_game.isComplete ? _game.total : _game.next),
          style: const TextStyle(color: AppTheme.accentColor, fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: SquareGrid(
            size: widget.size,
            cellBuilder: (i) => GameCell(
              key: Key('schulte_cell_${_game.cells[i]}'),
              text: '${_game.cells[i]}',
              fontSize: widget.size == 5 ? 24 : 30,
              done: _game.isFound(i),
              wrong: isWrong(i),
              onTap: () => _onTap(i),
            ),
          ),
        ),
      ],
    );
  }
}
