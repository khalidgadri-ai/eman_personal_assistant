import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// وميض قصير واهتزاز خفيف عند ضغطة خاطئة، تشترك فيه كل لوحات تمارين «التركيز».
/// الاهتزاز عبر [HapticFeedback] ولا يحتاج إذنًا.
mixin WrongFlash<T extends StatefulWidget> on State<T> {
  static const Duration flashDuration = Duration(milliseconds: 250);

  Timer? _flashTimer;
  int? _wrongIndex;

  /// هل تومض هذه الخانة الآن.
  bool isWrong(int index) => _wrongIndex == index;

  void flashWrong(int index) {
    HapticFeedback.lightImpact();
    _flashTimer?.cancel();
    setState(() => _wrongIndex = index);
    _flashTimer = Timer(flashDuration, () {
      if (mounted) setState(() => _wrongIndex = null);
    });
  }

  /// جولة جديدة: لا يبقى وميض من الجولة السابقة على خانة في الجديدة.
  void clearWrong() {
    _flashTimer?.cancel();
    _wrongIndex = null;
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    super.dispose();
  }
}
