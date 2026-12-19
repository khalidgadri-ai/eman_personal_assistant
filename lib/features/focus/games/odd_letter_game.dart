import 'dart:math';

/// جولة واحدة: شبكة من [base] فيها خانة واحدة هي [odd] في [oddIndex].
class OddLetterRound {
  const OddLetterRound({required this.base, required this.odd, required this.size, required this.oddIndex});

  final String base;
  final String odd;

  /// عدد الخانات في كل صف.
  final int size;
  final int oddIndex;

  int get cellCount => size * size;

  String letterAt(int index) => index == oddIndex ? odd : base;
}

/// منطق «الحرف المختلف»: في كل جولة حرف واحد يختلف عن بقية الحروف المتشابهة في الشبكة.
/// الإجابة الصحيحة تبدأ جولة جديدة، والشبكة تكبر كل [correctPerSize] إجابات صحيحة.
class OddLetterGame {
  OddLetterGame({required this.lang, Random? random}) : _random = random ?? Random() {
    _round = _nextRound();
  }

  /// حروف لها الشكل نفسه تقريبًا في صورتها المنفردة، وتختلف في النقاط.
  static const List<List<String>> arabicGroups = [
    ['ب', 'ت', 'ث'],
    ['ج', 'ح', 'خ'],
    ['د', 'ذ'],
    ['ر', 'ز'],
    ['س', 'ش'],
    ['ص', 'ض'],
    ['ط', 'ظ'],
    ['ع', 'غ'],
    ['ف', 'ق'],
  ];

  /// للغات غير العربية: حروف لاتينية متشابهة الشكل. لا I ولا l: يتطابقان في بعض الخطوط.
  static const List<List<String>> latinGroups = [
    ['b', 'd'],
    ['p', 'q'],
    ['E', 'F'],
    ['O', 'Q'],
    ['M', 'N'],
    ['C', 'G'],
  ];

  /// أحجام الشبكة بالترتيب؛ تبقى على آخرها.
  static const List<int> sizes = [3, 4, 5, 6];
  static const int correctPerSize = 3;

  static List<List<String>> groupsFor(String lang) => lang == 'ar' ? arabicGroups : latinGroups;

  /// لغة الواجهة ('ar' أو غيرها) تختار الحروف.
  final String lang;
  final Random _random;

  int _correct = 0;
  int _mistakes = 0;
  int? _lastGroup;
  late OddLetterRound _round;

  OddLetterRound get round => _round;
  int get correct => _correct;
  int get mistakes => _mistakes;

  /// true إن كانت الخانة هي المختلفة، وعندها تبدأ جولة جديدة. الخطأ يُعدّ ولا تتغير الجولة.
  bool tap(int index) {
    if (index != _round.oddIndex) {
      _mistakes++;
      return false;
    }
    _correct++;
    _round = _nextRound();
    return true;
  }

  int get _size => sizes[min(_correct ~/ correctPerSize, sizes.length - 1)];

  OddLetterRound _nextRound() {
    final groups = groupsFor(lang);
    // مجموعة غير مجموعة الجولة السابقة، بالتساوي بين الباقي: جولتان متتاليتان لا تتشابهان.
    var index = _random.nextInt(_lastGroup == null ? groups.length : groups.length - 1);
    if (_lastGroup != null && index >= _lastGroup!) index++;
    _lastGroup = index;
    final group = groups[index];
    final base = _random.nextInt(group.length);
    // حرف آخر من المجموعة نفسها.
    final odd = (base + 1 + _random.nextInt(group.length - 1)) % group.length;
    final size = _size;
    return OddLetterRound(
      base: group[base],
      odd: group[odd],
      size: size,
      oddIndex: _random.nextInt(size * size),
    );
  }
}
