import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import 'focus_results.dart';

/// الزمن بعُشر ثانية، مثل «23.4 ث».
String formatFocusSeconds(BuildContext context, int ms) =>
    context.l10n.focusSeconds((ms / 1000).toStringAsFixed(1));

/// عدد الإجابات الصحيحة نصًّا، مثل «12 إجابة صحيحة». للتمارين ذات الوقت المحدد.
String formatFocusCorrect(BuildContext context, int count) => context.l10n.focusCorrect(count);

/// يبني لوحة التمرين لمحاولة واحدة. [level] هو المستوى المختار، و[run] لإبلاغ الإطار بالنتيجة.
typedef FocusGameBuilder = Widget Function(BuildContext context, int level, FocusRun run);

/// ما يبلغ به التمرين الإطار أثناء اللعب.
class FocusRun {
  FocusRun._(this._report, this._complete);

  final void Function(int score, int mistakes) _report;
  final VoidCallback _complete;

  /// النتيجة حتى الآن. تمارين الوقت المحدد تبلغ بعد كل إجابة، فتُحفظ آخر قيمة حين ينتهي الوقت.
  void report({required int score, required int mistakes}) => _report(score, mistakes);

  /// انتهى التمرين قبل الوقت، مثل اكتمال «جدول الأرقام».
  void complete() => _complete();
}

enum _Phase { intro, countdown, playing, result }

/// الإطار المشترك لكل تمارين «التركيز»: الشرح واختيار المستوى، ثم عد تنازلي، ثم اللعب مع الوقت
/// والإيقاف المؤقت، ثم النتيجة. الخروج قبل النهاية لا يحفظ شيئًا.
class FocusGameScaffold extends StatefulWidget {
  const FocusGameScaffold({
    super.key,
    required this.game,
    required this.title,
    required this.description,
    required this.buildGame,
    required this.formatScore,
    this.resultExtra,
    this.levels = const [],
    this.initialLevel = 0,
    this.levelLabel,
    this.timeLimit,
    this.now = DateTime.now,
  });

  final FocusGame game;
  final String title;
  final String description;
  final FocusGameBuilder buildGame;

  /// النتيجة نصًّا بلغة التطبيق، مثل «23.4 ث» أو «12 إجابة صحيحة».
  final String Function(BuildContext context, int score) formatScore;

  /// سطر إضافي اختياري في شاشة النتيجة، للمعلومة فقط (لا يُحفظ).
  final String? Function(BuildContext context, FocusResult result)? resultExtra;

  /// المستويات المتاحة؛ فارغة إن لم يكن للتمرين مستويات.
  final List<int> levels;
  final int initialLevel;
  final String Function(int level)? levelLabel;

  /// للتمارين ذات الوقت المحدد (عدّ تنازلي). null: يعدّ الوقت تصاعديًا حتى يكتمل التمرين.
  final Duration? timeLimit;

  /// تُستبدل في الاختبارات فقط.
  final DateTime Function() now;

  static const int countdownFrom = 3;

  @override
  State<FocusGameScaffold> createState() => _FocusGameScaffoldState();
}

class _FocusGameScaffoldState extends State<FocusGameScaffold> with WidgetsBindingObserver {
  _Phase _phase = _Phase.intro;
  late int _level = widget.initialLevel;
  int _countdown = FocusGameScaffold.countdownFrom;
  Timer? _timer;

  /// يتغير مع كل محاولة، فتبدأ لوحة التمرين من جديد.
  int _runId = 0;
  Duration _accumulated = Duration.zero;
  DateTime? _resumedAt;
  bool _paused = false;
  int _score = 0;
  int _mistakes = 0;

  FocusResults _results = const FocusResults([]);
  FocusResult? _last;
  FocusResult? _previousBest;
  bool _newBest = false;

  late final FocusRun _run = FocusRun._(
    (score, mistakes) {
      _score = score;
      _mistakes = mistakes;
    },
    _finish,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadResults();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadResults() async {
    try {
      final results = await FocusResultsStore.load();
      if (mounted) setState(() => _results = results);
    } catch (e) {
      debugPrint('FocusGame: could not read results (${e.runtimeType})');
    }
  }

  /// التطبيق خرج من الواجهة (الخلفية، مكالمة، إطفاء الشاشة): يتوقف التمرين ولا يُحسب الوقت.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    if (_phase == _Phase.playing && !_paused) _pause();
    if (_phase == _Phase.countdown) {
      _timer?.cancel();
      setState(() => _phase = _Phase.intro);
    }
  }

  Duration get _elapsed {
    final since = _resumedAt;
    return since == null ? _accumulated : _accumulated + widget.now().difference(since);
  }

  void _start() {
    _timer?.cancel();
    setState(() {
      _phase = _Phase.countdown;
      _countdown = FocusGameScaffold.countdownFrom;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown <= 1) {
        timer.cancel();
        _beginPlay();
      } else {
        setState(() => _countdown--);
      }
    });
  }

  void _beginPlay() {
    setState(() {
      _runId++;
      _score = 0;
      _mistakes = 0;
      _accumulated = Duration.zero;
      _resumedAt = widget.now();
      _paused = false;
      _phase = _Phase.playing;
    });
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }

  void _tick() {
    final limit = widget.timeLimit;
    if (limit != null && !_paused && _elapsed >= limit) {
      _finish();
    } else if (mounted) {
      setState(() {});
    }
  }

  void _pause() {
    setState(() {
      _accumulated = _elapsed;
      _resumedAt = null;
      _paused = true;
    });
  }

  void _resume() {
    setState(() {
      _resumedAt = widget.now();
      _paused = false;
    });
  }

  void _endWithoutSaving() {
    _timer?.cancel();
    setState(() {
      _paused = false;
      _resumedAt = null;
      _phase = _Phase.intro;
    });
  }

  void _finish() {
    if (_phase != _Phase.playing || !mounted) return;
    _timer?.cancel();
    final limit = widget.timeLimit;
    var elapsed = _elapsed;
    if (limit != null && elapsed > limit) elapsed = limit;
    final durationMs = elapsed.inMilliseconds;
    final result = FocusResult(
      game: widget.game,
      level: _level,
      at: widget.now(),
      durationMs: durationMs,
      score: widget.game.lowerIsBetter ? durationMs : _score,
      mistakes: _mistakes,
    );
    final previous = _results.best(widget.game, _level);
    setState(() {
      _last = result;
      _previousBest = previous;
      _newBest = previous != null &&
          (widget.game.lowerIsBetter ? result.score < previous.score : result.score > previous.score);
      _paused = false;
      _resumedAt = null;
      _phase = _Phase.result;
    });
    // انتهى الوقت دون أي إجابة (الجوال تُرك مثلًا): ليس تمرينًا، فلا يُحفظ ولا يُعدّ يومًا.
    if (!widget.game.lowerIsBetter && _score == 0 && _mistakes == 0) return;
    unawaited(_save(result));
  }

  Future<void> _save(FocusResult result) async {
    try {
      await FocusResultsStore.add(result);
    } catch (e) {
      debugPrint('FocusGame: could not save the result (${e.runtimeType})');
    }
    await _loadResults();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: switch (_phase) {
          _Phase.intro => _buildIntro(context),
          _Phase.countdown => _buildCountdown(),
          _Phase.playing => _buildPlaying(context),
          _Phase.result => _buildResult(context),
        },
      ),
    );
  }

  Widget _buildIntro(BuildContext context) {
    final l10n = context.l10n;
    final best = _results.best(widget.game, _level);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          widget.description,
          style: const TextStyle(color: AppTheme.textColor, fontSize: 16, height: 1.6),
        ),
        if (widget.levels.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(l10n.focusLevel, style: const TextStyle(color: AppTheme.subTextColor, fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final level in widget.levels)
                ChoiceChip(
                  key: Key('focus_level_$level'),
                  label: Text(widget.levelLabel?.call(level) ?? '$level'),
                  selected: level == _level,
                  onSelected: (_) => setState(() => _level = level),
                ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        if (best != null)
          Text(
            l10n.focusBest(widget.formatScore(context, best.score)),
            style: const TextStyle(color: AppTheme.accentColor, fontSize: 14, fontWeight: FontWeight.w600),
          ),
        const SizedBox(height: 24),
        ElevatedButton(
          key: const Key('focus_start'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryColor,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: _start,
          child: Text(l10n.focusStart, style: const TextStyle(color: Colors.white, fontSize: 17)),
        ),
      ],
    );
  }

  Widget _buildCountdown() {
    return Center(
      child: Text(
        '$_countdown',
        key: const Key('focus_countdown'),
        style: const TextStyle(color: AppTheme.accentColor, fontSize: 96, fontWeight: FontWeight.bold),
      ),
    );
  }

  String _clockText() {
    final limit = widget.timeLimit;
    if (limit == null) return (_elapsed.inMilliseconds / 1000).toStringAsFixed(1);
    final leftMs = (limit - _elapsed).inMilliseconds.clamp(0, limit.inMilliseconds);
    return '${(leftMs / 1000).ceil()}';
  }

  Widget _buildPlaying(BuildContext context) {
    final l10n = context.l10n;
    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  const Icon(Icons.timer_outlined, color: AppTheme.subTextColor, size: 20),
                  const SizedBox(width: 6),
                  Text(
                    _clockText(),
                    key: const Key('focus_clock'),
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      color: AppTheme.textColor,
                      fontSize: 18,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: l10n.focusPause,
                    icon: const Icon(Icons.pause_rounded, color: AppTheme.textColor),
                    onPressed: _paused ? null : _pause,
                  ),
                ],
              ),
            ),
            Expanded(
              child: KeyedSubtree(
                key: ValueKey(_runId),
                child: widget.buildGame(context, _level, _run),
              ),
            ),
          ],
        ),
        if (_paused)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.7),
              child: Center(
                child: Card(
                  color: AppTheme.cardColor,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.focusPaused,
                          style: const TextStyle(color: AppTheme.textColor, fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryColor),
                              onPressed: _resume,
                              child: Text(l10n.focusResume, style: const TextStyle(color: Colors.white)),
                            ),
                            const SizedBox(width: 12),
                            TextButton(
                              onPressed: _endWithoutSaving,
                              child: Text(l10n.focusEnd, style: const TextStyle(color: AppTheme.subTextColor)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildResult(BuildContext context) {
    final l10n = context.l10n;
    final result = _last!;
    final previous = _previousBest;
    final extra = widget.resultExtra?.call(context, result);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          l10n.focusResultTitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.subTextColor, fontSize: 15),
        ),
        const SizedBox(height: 8),
        Text(
          widget.formatScore(context, result.score),
          key: const Key('focus_result_score'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.textColor, fontSize: 44, fontWeight: FontWeight.bold),
        ),
        if (_newBest)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.6, end: 1),
            duration: const Duration(milliseconds: 450),
            curve: Curves.elasticOut,
            builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l10n.focusNewBest,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.accentColor, fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          l10n.focusMistakes(result.mistakes),
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.subTextColor, fontSize: 15),
        ),
        if (extra != null) ...[
          const SizedBox(height: 6),
          Text(
            extra,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.subTextColor, fontSize: 15),
          ),
        ],
        if (previous != null && !_newBest) ...[
          const SizedBox(height: 6),
          Text(
            l10n.focusBest(widget.formatScore(context, previous.score)),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.subTextColor, fontSize: 15),
          ),
        ],
        const SizedBox(height: 32),
        ElevatedButton(
          key: const Key('focus_again'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryColor,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: _start,
          child: Text(l10n.focusAgain, style: const TextStyle(color: Colors.white, fontSize: 17)),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(l10n.back, style: const TextStyle(color: AppTheme.subTextColor)),
        ),
      ],
    );
  }
}
