import 'dart:math';

/// نتيجة ضغطة على خانة في «جدول الأرقام».
enum SchulteTap {
  /// الرقم التالي المطلوب.
  correct,

  /// رقم آخر لم يأتِ دوره: يُعدّ خطأ.
  wrong,

  /// رقم وُجد من قبل، أو بعد انتهاء الجدول: لا شيء يحدث ولا يُعدّ خطأ.
  ignored,
}

/// منطق «جدول الأرقام»: الأرقام من 1 إلى size×size مخلوطة في شبكة، تُضغط بالترتيب.
class SchulteGame {
  SchulteGame({required this.size, Random? random}) : cells = _shuffled(size, random ?? Random()) {
    if (!sizes.contains(size)) throw ArgumentError.value(size, 'size');
  }

  /// أحجام الشبكة المتاحة، والمستوى يُحفظ بهذا الرقم.
  static const List<int> sizes = [3, 4, 5];
  static const int defaultSize = 4;

  final int size;

  /// الرقم في كل خانة، صفًا بعد صف.
  final List<int> cells;

  int _next = 1;
  int _mistakes = 0;

  int get total => size * size;

  /// الرقم المطلوب الآن.
  int get next => _next;
  int get mistakes => _mistakes;
  bool get isComplete => _next > total;

  /// هل وُجد رقم هذه الخانة من قبل.
  bool isFound(int index) => cells[index] < _next;

  SchulteTap tap(int index) {
    if (isComplete) return SchulteTap.ignored;
    final value = cells[index];
    if (value == _next) {
      _next++;
      return SchulteTap.correct;
    }
    if (value < _next) return SchulteTap.ignored;
    _mistakes++;
    return SchulteTap.wrong;
  }

  static List<int> _shuffled(int size, Random random) =>
      List<int>.generate(size * size, (i) => i + 1)..shuffle(random);
}
