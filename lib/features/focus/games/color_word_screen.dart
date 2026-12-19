import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/l10n.dart';
import '../focus_game_scaffold.dart';
import '../focus_results.dart';
import 'color_word_game.dart';
import 'wrong_flash.dart';

/// ألوان من لوحة Okabe-Ito، المختارة لتتمايز عند أكثر أنواع عمى الألوان، وبتباين لا يقل عن
/// 4.5:1 فوق لون البطاقة ([AppTheme.cardColor])، ويفحص ذلك `test/focus_test.dart`.
extension FocusInkDisplay on FocusInk {
  Color get color => switch (this) {
        FocusInk.blue => const Color(0xFF56B4E9),
        FocusInk.orange => const Color(0xFFE69F00),
        FocusInk.yellow => const Color(0xFFF0E442),
        FocusInk.pink => const Color(0xFFCC79A7),
      };

  String label(AppLocalizations l10n) => switch (this) {
        FocusInk.blue => l10n.focusColorBlue,
        FocusInk.orange => l10n.focusColorOrange,
        FocusInk.yellow => l10n.focusColorYellow,
        FocusInk.pink => l10n.focusColorPink,
      };
}

/// «لون الكلمة»: دقيقة واحدة، والمطلوب لون الحبر لا الكلمة المكتوبة.
class ColorWordScreen extends StatelessWidget {
  /// [random] و[now] يُستبدلان في الاختبارات فقط.
  const ColorWordScreen({super.key, this.random, this.now = DateTime.now});

  final Random? random;
  final DateTime Function() now;

  static const Duration timeLimit = Duration(seconds: 60);

  /// متوسط الزمن لكل إجابة، للمعلومة فقط. الوقت المحسوب بلا وقت الإيقاف المؤقت.
  static String? _average(BuildContext context, FocusResult result) {
    final answers = result.score + result.mistakes;
    if (answers == 0) return null;
    return context.l10n.focusAverageAnswer(formatFocusSeconds(context, result.durationMs ~/ answers));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FocusGameScaffold(
      game: FocusGame.colorWord,
      title: l10n.focusColorTitle,
      description: l10n.focusColorHow,
      timeLimit: timeLimit,
      formatScore: formatFocusCorrect,
      resultExtra: _average,
      now: now,
      buildGame: (context, level, run) => _ColorWordBoard(random: random, run: run),
    );
  }
}

class _ColorWordBoard extends StatefulWidget {
  const _ColorWordBoard({required this.random, required this.run});

  final Random? random;
  final FocusRun run;

  @override
  State<_ColorWordBoard> createState() => _ColorWordBoardState();
}

class _ColorWordBoardState extends State<_ColorWordBoard> with WrongFlash {
  late final ColorWordGame _game = ColorWordGame(random: widget.random);

  void _answer(FocusInk ink) {
    final right = _game.answer(ink);
    widget.run.report(score: _game.correct, mistakes: _game.mistakes);
    if (right) {
      setState(clearWrong);
    } else {
      flashWrong(ink.index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final round = _game.round;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        children: [
          Text(
            formatFocusCorrect(context, _game.correct),
            style: const TextStyle(color: AppTheme.accentColor, fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: SizedBox(
              width: double.infinity,
              child: Card(
                margin: EdgeInsets.zero,
                color: AppTheme.cardColor,
                child: Center(
                  child: FittedBox(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        round.word.label(l10n),
                        key: const Key('color_word'),
                        style: TextStyle(color: round.ink.color, fontSize: 72, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // ترتيب الأزرار ثابت طوال التمرين: البحث عن الزر ليس جزءًا من التحدي.
          for (final row in const [
            [FocusInk.blue, FocusInk.orange],
            [FocusInk.yellow, FocusInk.pink],
          ]) ...[
            Row(
              children: [
                for (final (i, ink) in row.indexed) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(
                    child: _InkButton(ink: ink, wrong: isWrong(ink.index), onTap: () => _answer(ink)),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

/// زر إجابة: اسم اللون ودائرة به، فلا يعتمد على اللون وحده.
class _InkButton extends StatelessWidget {
  const _InkButton({required this.ink, required this.wrong, required this.onTap});

  final FocusInk ink;
  final bool wrong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: Key('ink_button_${ink.name}'),
      color: wrong ? Colors.red.shade400 : AppTheme.surfaceColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(color: ink.color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Text(
                ink.label(context.l10n),
                style: const TextStyle(color: AppTheme.textColor, fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
