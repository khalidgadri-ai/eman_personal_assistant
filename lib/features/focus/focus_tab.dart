import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import '../awareness/usage_service.dart';
import '../coach/coach_signal_service.dart';
import 'focus_game_scaffold.dart';
import 'focus_results.dart';
import 'games/color_word_screen.dart';
import 'games/odd_letter_screen.dart';
import 'games/schulte_screen.dart';

/// هل تجاوز وقت تطبيقات التواصل اليوم ساعتين. لا يطلب إذن الاستخدام ولا يفتح الإعدادات:
/// يقرأ من النظام إن كان الإذن مفعّلًا، وإلا آخر قراءة محفوظة لليوم.
Future<bool> _socialUsageIsHigh() async {
  if (!UsageService.isSupported) return false;
  try {
    return await CoachSignalService().getUsageSignal();
  } catch (e) {
    debugPrint('FocusTab: usage signal unavailable (${e.runtimeType})');
    return false;
  }
}

/// قسم «التركيز» في الصحة واللياقة: تمارين قصيرة للانتباه، بلا إنترنت ولا ذكاء اصطناعي.
class FocusTab extends StatefulWidget {
  /// تُستبدل في الاختبارات فقط.
  const FocusTab({super.key, this.usageSignal = _socialUsageIsHigh, this.now = DateTime.now});

  final Future<bool> Function() usageSignal;
  final DateTime Function() now;

  @override
  State<FocusTab> createState() => _FocusTabState();
}

class _FocusTabState extends State<FocusTab> with AutomaticKeepAliveClientMixin {
  FocusResults _results = const FocusResults([]);
  bool _usageHigh = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var results = const FocusResults([]);
    try {
      results = await FocusResultsStore.load();
    } catch (e) {
      debugPrint('FocusTab: could not read results (${e.runtimeType})');
    }
    final usageHigh = await widget.usageSignal();
    if (!mounted) return;
    setState(() {
      _results = results;
      _usageHigh = usageHigh;
    });
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = context.l10n;
    final now = widget.now();
    final weekStart = DateTime(now.year, now.month, now.day - 6);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Text(
          l10n.focusIntro,
          style: const TextStyle(color: AppTheme.subTextColor, fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            Text(
              l10n.focusStreak(_results.streakDays(now)),
              style: const TextStyle(color: AppTheme.accentColor, fontSize: 15, fontWeight: FontWeight.w600),
            ),
            Text(
              l10n.focusWeekCount(_results.countSince(weekStart)),
              style: const TextStyle(color: AppTheme.accentColor, fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_usageHigh)
          Card(
            key: const Key('focus_usage_hint'),
            color: AppTheme.primaryColor.withValues(alpha: 0.18),
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(Icons.phone_android_rounded, color: AppTheme.accentColor),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l10n.focusUsageHint,
                      style: const TextStyle(color: AppTheme.textColor, fontSize: 14, height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        _GameCard(
          key: const Key('focus_card_schulte'),
          icon: Icons.grid_view_rounded,
          title: l10n.focusSchulteTitle,
          description: l10n.focusSchulteCard,
          best: _bestLine(context, FocusGame.schulte, formatFocusSeconds),
          onTap: () => _open(const SchulteScreen()),
        ),
        _GameCard(
          key: const Key('focus_card_odd_letter'),
          icon: Icons.search_rounded,
          title: l10n.focusOddTitle,
          description: l10n.focusOddCard,
          best: _bestLine(context, FocusGame.oddLetter, formatFocusCorrect),
          onTap: () => _open(const OddLetterScreen()),
        ),
        _GameCard(
          key: const Key('focus_card_color_word'),
          icon: Icons.palette_rounded,
          title: l10n.focusColorTitle,
          description: l10n.focusColorCard,
          best: _bestLine(context, FocusGame.colorWord, formatFocusCorrect),
          onTap: () => _open(const ColorWordScreen()),
        ),
      ],
    );
  }

  /// أفضل نتيجة في مستوى آخر محاولة، مثل «أفضل نتيجة: 23.4 ث (4×4)».
  String? _bestLine(
    BuildContext context,
    FocusGame game,
    String Function(BuildContext, int) format,
  ) {
    final latest = _results.latest(game);
    if (latest == null) return null;
    final best = _results.best(game, latest.level);
    if (best == null) return null;
    final value = format(context, best.score);
    return game == FocusGame.schulte
        ? context.l10n.focusBestAtLevel(value, '${best.level}×${best.level}')
        : context.l10n.focusBest(value);
  }
}

class _GameCard extends StatelessWidget {
  const _GameCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.best,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? best;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 32, color: AppTheme.accentColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(color: AppTheme.textColor, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: const TextStyle(color: AppTheme.subTextColor, fontSize: 13, height: 1.5),
                    ),
                    if (best != null) ...[
                      const SizedBox(height: 6),
                      Text(best!, style: const TextStyle(color: AppTheme.accentColor, fontSize: 12)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
