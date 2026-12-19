import 'dart:math';

/// ألوان «لون الكلمة». قيمها اللونية في شاشة التمرين، والمنطق هنا لا يحتاجها.
enum FocusInk { blue, orange, yellow, pink }

/// جولة واحدة: كلمة لون [word] مكتوبة بحبر [ink]. الإجابة الصحيحة هي لون الحبر دائمًا.
class ColorWordRound {
  const ColorWordRound({required this.word, required this.ink});

  final FocusInk word;
  final FocusInk ink;

  bool get matches => word == ink;
}

/// منطق «لون الكلمة»: بعد كل إجابة، صحيحة أو خاطئة، تبدأ جولة جديدة.
class ColorWordGame {
  ColorWordGame({Random? random}) : _random = random ?? Random() {
    _round = _nextRound();
  }

  /// نسبة الجولات التي يخالف فيها الحبرُ الكلمةَ، والباقي يتطابقان.
  static const double mismatchShare = 0.7;

  final Random _random;
  int _correct = 0;
  int _mistakes = 0;
  late ColorWordRound _round;

  ColorWordRound get round => _round;
  int get correct => _correct;
  int get mistakes => _mistakes;

  /// true إن كان [answer] لون الحبر.
  bool answer(FocusInk answer) {
    final right = answer == _round.ink;
    if (right) {
      _correct++;
    } else {
      _mistakes++;
    }
    _round = _nextRound(after: _round.word);
    return right;
  }

  ColorWordRound _nextRound({FocusInk? after}) {
    // الكلمة لا تتكرر مرتين متتاليتين، وإلا بدت الجولة كأنها لم تتغير.
    final word = _pick(FocusInk.values, not: after);
    final ink = _random.nextDouble() < mismatchShare ? _pick(FocusInk.values, not: word) : word;
    return ColorWordRound(word: word, ink: ink);
  }

  /// اختيار متساوٍ من [from] دون [not].
  FocusInk _pick(List<FocusInk> from, {FocusInk? not}) {
    final choices = [for (final ink in from) if (ink != not) ink];
    return choices[_random.nextInt(choices.length)];
  }
}
