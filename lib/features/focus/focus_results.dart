import 'package:flutter/foundation.dart';

import '../../core/services/database_service.dart';

/// تمارين «التركيز». [id] هو ما يُحفظ في النتائج، فلا يتغير بعد النشر.
enum FocusGame {
  schulte('schulte', lowerIsBetter: true),
  oddLetter('odd_letter'),
  colorWord('color_word');

  const FocusGame(this.id, {this.lowerIsBetter = false});

  final String id;

  /// «جدول الأرقام» نتيجته زمن، فالأقل أفضل. الباقي عدد إجابات صحيحة، فالأكثر أفضل.
  final bool lowerIsBetter;

  static FocusGame? fromId(Object? id) {
    for (final game in values) {
      if (game.id == id) return game;
    }
    return null;
  }
}

/// نتيجة تمرين واحد اكتمل. أرقام فقط، بلا أي نص يكتبه المستخدم.
@immutable
class FocusResult {
  const FocusResult({
    required this.game,
    required this.level,
    required this.at,
    required this.durationMs,
    required this.score,
    this.mistakes = 0,
  });

  final FocusGame game;

  /// مستوى التمرين، مثل حجم الشبكة في «جدول الأرقام» (3 أو 4 أو 5). صفر إن لم يكن له مستويات.
  final int level;

  /// وقت الانتهاء بالتوقيت المحلي.
  final DateTime at;
  final int durationMs;

  /// في «جدول الأرقام» يساوي [durationMs]، وفي غيره عدد الإجابات الصحيحة.
  final int score;
  final int mistakes;

  Map<String, dynamic> toMap() => {
        'game': game.id,
        'level': level,
        'at': at.toIso8601String(),
        'durationMs': durationMs,
        'score': score,
        'mistakes': mistakes,
      };

  /// قيمة لا تُقرأ (تمرين غير معروف، تاريخ تالف، أرقام سالبة) تُتجاهل بدل أن توقف القسم.
  static FocusResult? fromMap(Map<String, dynamic> map) {
    final game = FocusGame.fromId(map['game']);
    final at = map['at'] is String ? DateTime.tryParse(map['at'] as String) : null;
    final level = map['level'];
    final duration = map['durationMs'];
    final score = map['score'];
    final mistakes = map['mistakes'] ?? 0;
    if (game == null || at == null) return null;
    if (level is! int || duration is! int || score is! int || mistakes is! int) return null;
    if (level < 0 || duration < 0 || score < 0 || mistakes < 0) return null;
    return FocusResult(
      game: game,
      level: level,
      at: at.toLocal(),
      durationMs: duration,
      score: score,
      mistakes: mistakes,
    );
  }
}

/// حسابات صافية فوق قائمة النتائج.
class FocusResults {
  const FocusResults(this.items);

  final List<FocusResult> items;

  /// أفضل نتيجة للتمرين في هذا المستوى، أو null إن لم يُلعب بعد.
  FocusResult? best(FocusGame game, int level) {
    FocusResult? best;
    for (final r in items) {
      if (r.game != game || r.level != level) continue;
      if (best == null) {
        best = r;
      } else if (game.lowerIsBetter ? r.score < best.score : r.score > best.score) {
        best = r;
      }
    }
    return best;
  }

  /// آخر نتيجة لهذا التمرين، أو null.
  FocusResult? latest(FocusGame game) {
    FocusResult? latest;
    for (final r in items) {
      if (r.game == game && (latest == null || r.at.isAfter(latest.at))) latest = r;
    }
    return latest;
  }

  /// الأيام المتتالية التي اكتمل في كل منها تمرين واحد على الأقل، بالتاريخ المحلي. تُعدّ من
  /// اليوم، أو من أمس إن لم يُلعب اليوم بعد (السلسلة لا تنقطع قبل أن ينتهي اليوم).
  int streakDays(DateTime now) {
    final days = {for (final r in items) _day(r.at)};
    var day = _day(now);
    if (!days.contains(day)) day = _previous(day);
    var count = 0;
    while (days.contains(day)) {
      count++;
      day = _previous(day);
    }
    return count;
  }

  /// عدد التمارين المكتملة منذ [start].
  int countSince(DateTime start) => items.where((r) => !r.at.isBefore(start)).length;

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  // بالتقويم لا بطرح 24 ساعة، حتى لا يخطئ يوم تغيير التوقيت الصيفي.
  static DateTime _previous(DateTime day) => DateTime(day.year, day.month, day.day - 1);
}

/// حفظ النتائج في `focus_results` (عبر [DatabaseService]).
class FocusResultsStore {
  FocusResultsStore._();

  /// أقصى عدد محفوظ؛ الأقدم يُحذف أولًا.
  static const int maxStored = 500;

  static Future<FocusResults> load() async {
    final db = await DatabaseService.getInstance();
    return FocusResults([
      for (final map in db.getFocusResults()) ?FocusResult.fromMap(map),
    ]);
  }

  static Future<void> add(FocusResult result) async {
    final db = await DatabaseService.getInstance();
    final all = [...db.getFocusResults(), result.toMap()];
    final kept = all.length > maxStored ? all.sublist(all.length - maxStored) : all;
    await db.saveFocusResults(kept);
  }
}
