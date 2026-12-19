import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/l10n.dart';
import '../focus_game_scaffold.dart';
import '../focus_results.dart';
import 'board_widgets.dart';
import 'odd_letter_game.dart';
import 'wrong_flash.dart';

/// «الحرف المختلف»: دقيقة واحدة، والنتيجة عدد الإجابات الصحيحة.
class OddLetterScreen extends StatelessWidget {
  /// [random] و[now] يُستبدلان في الاختبارات فقط.
  const OddLetterScreen({super.key, this.random, this.now = DateTime.now});

  final Random? random;
  final DateTime Function() now;

  static const Duration timeLimit = Duration(seconds: 60);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lang = context.appLang;
    return FocusGameScaffold(
      game: FocusGame.oddLetter,
      title: l10n.focusOddTitle,
      description: l10n.focusOddHow,
      timeLimit: timeLimit,
      formatScore: formatFocusCorrect,
      now: now,
      buildGame: (context, level, run) => _OddLetterBoard(lang: lang, random: random, run: run),
    );
  }
}

class _OddLetterBoard extends StatefulWidget {
  const _OddLetterBoard({required this.lang, required this.random, required this.run});

  final String lang;
  final Random? random;
  final FocusRun run;

  @override
  State<_OddLetterBoard> createState() => _OddLetterBoardState();
}

class _OddLetterBoardState extends State<_OddLetterBoard> with WrongFlash {
  late final OddLetterGame _game = OddLetterGame(lang: widget.lang, random: widget.random);

  void _onTap(int index) {
    final right = _game.tap(index);
    widget.run.report(score: _game.correct, mistakes: _game.mistakes);
    if (right) {
      setState(clearWrong);
    } else {
      flashWrong(index);
    }
  }

  static double _fontSize(int size) => switch (size) {
        3 => 44,
        4 => 36,
        5 => 30,
        _ => 24,
      };

  @override
  Widget build(BuildContext context) {
    final round = _game.round;
    return Column(
      children: [
        Text(
          formatFocusCorrect(context, _game.correct),
          style: const TextStyle(color: AppTheme.accentColor, fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: SquareGrid(
            size: round.size,
            cellBuilder: (i) => GameCell(
              key: Key('odd_cell_$i'),
              text: round.letterAt(i),
              fontSize: _fontSize(round.size),
              wrong: isWrong(i),
              onTap: () => _onTap(i),
            ),
          ),
        ),
      ],
    );
  }
}
