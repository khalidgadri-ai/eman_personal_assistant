import 'package:eman_life_app/core/ai/ai_models.dart';
import 'package:eman_life_app/features/ai_assistant/ai_assistant_screen.dart';
import 'package:eman_life_app/features/ai_assistant/assistant_chat_service.dart';
import 'package:eman_life_app/features/settings/data_reset_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'helpers/test_storage.dart';
import 'helpers/widget_helpers.dart';

final _t0 = DateTime(2026, 12, 3, 9);

AssistantChatMessage _user(String text, [int minute = 0]) =>
    AssistantChatMessage(fromUser: true, text: text, at: _t0.add(Duration(minutes: minute)));

AssistantChatMessage _reply(String text, {int minute = 0, bool failed = false}) =>
    AssistantChatMessage(fromUser: false, text: text, at: _t0.add(Duration(minutes: minute)), failed: failed);

void main() {
  group('saved conversation', () {
    late TestStorage storage;
    setUp(() => storage = TestStorage.create());
    tearDown(() => storage.dispose());

    /// إعادة تشغيل التطبيق: تُنسى الخدمة والصندوق المفتوح، والملف المشفّر يبقى على القرص.
    Future<AssistantChatService> restartApp() async {
      await Hive.close();
      AssistantChatService.resetForTesting();
      return AssistantChatService.getInstance();
    }

    test('messages survive closing and reopening the app, in order, with the failed mark', () async {
      final chat = await AssistantChatService.getInstance();
      await chat.add(_user('سؤال'));
      await chat.add(_reply('جواب', minute: 1));
      await chat.add(_reply('خطأ', minute: 2, failed: true));

      final reopened = await restartApp();

      final messages = reopened.messages();
      expect([for (final m in messages) m.text], ['سؤال', 'جواب', 'خطأ']);
      expect([for (final m in messages) m.fromUser], [true, false, false]);
      expect([for (final m in messages) m.failed], [false, false, true]);
      expect(messages.first.at, _t0);
    });

    test('only the newest messages are kept past the limit', () async {
      final chat = await AssistantChatService.getInstance();
      for (var i = 0; i < AssistantChatService.maxStored + 5; i++) {
        await chat.add(_user('رسالة $i', i));
      }

      final messages = chat.messages();
      expect(messages, hasLength(AssistantChatService.maxStored));
      expect(messages.first.text, 'رسالة 5');
      expect(messages.last.text, 'رسالة ${AssistantChatService.maxStored + 4}');
    });

    test('clear empties the conversation', () async {
      final chat = await AssistantChatService.getInstance();
      await chat.add(_user('سؤال'));

      await chat.clear();

      expect((await restartApp()).messages(), isEmpty);
    });

    test('a damaged entry is skipped instead of breaking the screen', () async {
      final chat = await AssistantChatService.getInstance();
      await chat.add(_user('سليم'));
      final box = Hive.box('${AssistantChatService.boxName}_enc');
      await box.add('نص بلا شكل');
      await box.add({'role': 'system', 'text': 'x', 'at': _t0});
      await box.add({'role': 'user', 'text': '', 'at': _t0});
      await box.add({'role': 'user', 'text': 'بلا تاريخ'});

      expect([for (final m in chat.messages()) m.text], ['سليم']);
    });

    test('"erase all my data" deletes the conversation', () async {
      final chat = await AssistantChatService.getInstance();
      await chat.add(_user('سر'));

      await DataResetService.eraseEverything();

      expect((await AssistantChatService.getInstance()).messages(), isEmpty);
    });
  });

  group('context sent with a new question', () {
    List<String> texts(List<AiMessage> messages) => [for (final m in messages) m.text];
    List<AiRole> roles(List<AiMessage> messages) => [for (final m in messages) m.role];

    test('complete question-and-answer pairs, oldest first, starting with the user', () {
      final context = AssistantChatService.contextFrom([
        _user('س1'),
        _reply('ج1'),
        _user('س2'),
        _reply('ج2'),
      ]);

      expect(texts(context), ['س1', 'ج1', 'س2', 'ج2']);
      expect(roles(context), [AiRole.user, AiRole.assistant, AiRole.user, AiRole.assistant]);
    });

    test('an error reply is never sent, and neither is the question it failed to answer', () {
      final context = AssistantChatService.contextFrom([
        _user('س1'),
        _reply('خوادم المزوّد مزدحمة', failed: true),
        _user('س2'),
        _reply('ج2'),
        _user('س3 بلا رد'),
      ]);

      expect(texts(context), ['س2', 'ج2']);
    });

    test('at most ten messages: the five newest pairs', () {
      final history = [
        for (var i = 1; i <= 8; i++) ...[_user('س$i'), _reply('ج$i')],
      ];

      final context = AssistantChatService.contextFrom(history);

      expect(context, hasLength(AssistantChatService.contextMessages));
      expect(context.first.text, 'س4');
      expect(context.last.text, 'ج8');
    });

    test('at most 6000 characters, dropping the oldest pairs first', () {
      // زوجان طويلان (3000 حرف لكل رد) لا يتسعان معًا في 6000 حرف مع الزوج الأحدث.
      final long = 'ن' * 3000;
      final context = AssistantChatService.contextFrom([
        _user('قديم'),
        _reply(long),
        _user('وسط'),
        _reply(long),
        _user('جديد'),
        _reply('قصير'),
      ]);

      expect(texts(context), ['وسط', long, 'جديد', 'قصير']);
      expect(texts(context).join().length, lessThanOrEqualTo(AssistantChatService.contextChars));
    });

    test('nothing to send when the chat is empty or has no answered question yet', () {
      expect(AssistantChatService.contextFrom(const []), isEmpty);
      expect(AssistantChatService.contextFrom([_user('أول سؤال')]), isEmpty);
    });
  });

  group('assistant screen', () {
    late TestStorage storage;
    setUp(() async => storage = await TestStorage.inMemory());
    tearDown(() => storage.dispose());

    Future<void> openAssistant(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(home: const AIAssistantScreen()));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester);
    }

    Future<void> saveEarlierChat(WidgetTester tester) => tester.runAsync(() async {
          final chat = await AssistantChatService.getInstance();
          await chat.add(_user('ما أفضل وقت للمشي؟'));
          await chat.add(_reply('بعد العصر مناسب لكثير من الناس.', minute: 1));
        });

    IconButton newChatButton(WidgetTester tester) =>
        tester.widget<IconButton>(find.byKey(const Key('assistant_new_chat')));

    testWidgets('the earlier conversation is there after reopening, under the greeting', (tester) async {
      await saveEarlierChat(tester);

      await openAssistant(tester);

      expect(find.textContaining('أهلًا بك!'), findsOneWidget);
      expect(find.text('ما أفضل وقت للمشي؟'), findsOneWidget);
      expect(find.text('بعد العصر مناسب لكثير من الناس.'), findsOneWidget);
      expect(newChatButton(tester).onPressed, isNotNull);
    });

    testWidgets('"New chat" asks first, then clears the saved conversation', (tester) async {
      await saveEarlierChat(tester);
      await openAssistant(tester);

      await tester.tap(find.byKey(const Key('assistant_new_chat')));
      await tester.pumpAndSettle();
      expect(find.text('بدء محادثة جديدة؟'), findsOneWidget);

      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(find.text('ما أفضل وقت للمشي؟'), findsOneWidget, reason: 'cancel keeps everything');

      await tester.tap(find.byKey(const Key('assistant_new_chat')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'محادثة جديدة'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await settle(tester);

      expect(find.text('ما أفضل وقت للمشي؟'), findsNothing);
      expect(find.textContaining('أهلًا بك!'), findsOneWidget, reason: 'the greeting is not part of the saved chat');
      final left = await tester.runAsync(() async => (await AssistantChatService.getInstance()).messages());
      expect(left, isEmpty);
      expect(newChatButton(tester).onPressed, isNull, reason: 'nothing left to clear');
    });

    testWidgets('with nothing saved, "New chat" is disabled', (tester) async {
      await openAssistant(tester);

      expect(newChatButton(tester).onPressed, isNull);
    });
  });
}
