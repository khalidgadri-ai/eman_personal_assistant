import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../../core/ai/ai_models.dart';
import '../../core/services/encrypted_boxes.dart';

/// رسالة محفوظة من محادثة المساعد. الترحيب وإشعار التفعيل لا يُحفظان: يُكتبان عند العرض.
class AssistantChatMessage {
  const AssistantChatMessage({
    required this.fromUser,
    required this.text,
    required this.at,
    this.failed = false,
  });

  final bool fromUser;
  final String text;
  final DateTime at;

  /// رد فاشل (رسالة خطأ ثابتة من التطبيق، لا من الموديل): يُعرض، ولا يُرسل سياقًا أبدًا.
  final bool failed;

  Map<String, Object> toMap() => {
        'role': fromUser ? 'user' : 'assistant',
        'text': text,
        'at': at,
        'failed': failed,
      };

  /// قراءة متحفظة: أي قيمة لا تطابق الشكل المتوقع تُتجاهل بدل أن توقف الشاشة.
  static AssistantChatMessage? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final role = raw['role'];
    final text = raw['text'];
    final at = raw['at'];
    if ((role != 'user' && role != 'assistant') || text is! String || text.isEmpty || at is! DateTime) {
      return null;
    }
    return AssistantChatMessage(
      fromUser: role == 'user',
      text: text,
      at: at,
      failed: raw['failed'] == true,
    );
  }
}

/// محادثة المساعد العام، محفوظة في صندوق مشفّر (`assistant_chat`) فتبقى بعد إغلاق التطبيق.
/// تدخل ملف النسخة الاحتياطية، و«مسح كل بياناتي» يحذفها، ولا تخرج من الجهاز إلا إلى المزوّد
/// الذي اختاره المستخدم، وفقط آخر رسائلها سياقًا للسؤال الجديد ([contextFrom]).
class AssistantChatService {
  AssistantChatService._(this._box);

  static const String boxName = 'assistant_chat';

  /// أقصى عدد رسائل محفوظة؛ الأقدم يُحذف أولًا.
  static const int maxStored = 300;

  /// السياق المرسل مع كل سؤال: آخر رسائل مكتملة (سؤال وجوابه) بهذين الحدّين.
  static const int contextMessages = 10;
  static const int contextChars = 6000;

  static Future<AssistantChatService>? _instance;

  final Box _box;

  static Future<AssistantChatService> getInstance() => _instance ??= _create();

  static Future<AssistantChatService> _create() async {
    try {
      return AssistantChatService._(await EncryptedBoxes.open(boxName));
    } catch (_) {
      _instance = null;
      rethrow;
    }
  }

  /// يُنسى الصندوق المفتوح (بعد «مسح كل بياناتي»، وفي الاختبارات).
  static void reset() => _instance = null;

  @visibleForTesting
  static void resetForTesting() => reset();

  /// الرسائل بترتيب كتابتها (مفاتيح Hive التلقائية تتزايد).
  List<AssistantChatMessage> messages() {
    final keys = _box.keys.whereType<int>().toList()..sort();
    return [
      for (final key in keys) ?AssistantChatMessage.fromMap(_box.get(key)),
    ];
  }

  Future<void> add(AssistantChatMessage message) async {
    await _box.add(message.toMap());
    final extra = _box.length - maxStored;
    if (extra > 0) {
      final keys = _box.keys.toList()
        ..sort((a, b) => a is int && b is int ? a.compareTo(b) : 0);
      await _box.deleteAll(keys.take(extra));
    }
  }

  Future<void> clear() => _box.clear();

  /// السياق الذي يُرسل مع السؤال الجديد: أزواج مكتملة فقط (سؤال يتبعه رد غير فاشل)، من الأحدث
  /// إلى الأقدم حتى [contextMessages] رسالة و[contextChars] حرفًا، ثم بترتيبها الزمني. فيبدأ دائمًا
  /// بالمستخدم ويتناوب، كما يشترط Gemini، ويليه السؤال الجديد من المستخدم. السؤال الذي فشل رده
  /// يُترك مع رده، فلا يُرسل سؤال بلا جواب ولا رسالة خطأ.
  static List<AiMessage> contextFrom(List<AssistantChatMessage> history) {
    final pairs = <(AssistantChatMessage, AssistantChatMessage)>[];
    for (var i = 0; i + 1 < history.length; i++) {
      final question = history[i];
      final answer = history[i + 1];
      if (question.fromUser && !answer.fromUser && !answer.failed) {
        pairs.add((question, answer));
        i++;
      }
    }
    final kept = <(AssistantChatMessage, AssistantChatMessage)>[];
    var chars = 0;
    for (final pair in pairs.reversed) {
      final size = pair.$1.text.length + pair.$2.text.length;
      if ((kept.length + 1) * 2 > contextMessages || chars + size > contextChars) break;
      kept.add(pair);
      chars += size;
    }
    return [
      for (final (question, answer) in kept.reversed) ...[
        AiMessage.user(question.text),
        AiMessage.assistant(answer.text),
      ],
    ];
  }
}
