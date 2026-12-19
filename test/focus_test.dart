import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:eman_life_app/core/config/app_locale.dart';
import 'package:eman_life_app/core/services/database_service.dart';
import 'package:eman_life_app/core/theme/app_theme.dart';
import 'package:eman_life_app/features/focus/focus_results.dart';
import 'package:eman_life_app/features/focus/focus_tab.dart';
import 'package:eman_life_app/features/focus/games/board_widgets.dart';
import 'package:eman_life_app/features/focus/games/color_word_game.dart';
import 'package:eman_life_app/features/focus/games/color_word_screen.dart';
import 'package:eman_life_app/features/focus/games/odd_letter_game.dart';
import 'package:eman_life_app/features/focus/games/odd_letter_screen.dart';
import 'package:eman_life_app/features/focus/games/schulte_game.dart';
import 'package:eman_life_app/features/focus/games/schulte_screen.dart';
import 'package:eman_life_app/features/focus/games/wrong_flash.dart';
import 'package:eman_life_app/features/health_and_fitness/health_fitness_screen.dart';
import 'package:eman_life_app/features/settings/backup_service.dart';
import 'package:eman_life_app/features/settings/data_reset_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/test_storage.dart';
import 'helpers/widget_helpers.dart';

/// ساعة يدوية: الوقت لا يتقدم إلا حين يطلب الاختبار.
class _Clock {
  DateTime value = DateTime(2026, 12, 18, 10);
  DateTime now() => value;
  void advance(Duration d) => value = value.add(d);
}

FocusResult _result(DateTime at, {FocusGame game = FocusGame.schulte, int level = 4, int score = 20000}) =>
    FocusResult(game: game, level: level, at: at, durationMs: 20000, score: score);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  group('SchulteGame', () {
    test('every number appears exactly once in every size', () {
      for (final size in SchulteGame.sizes) {
        for (var seed = 0; seed < 5; seed++) {
          final game = SchulteGame(size: size, random: Random(seed));
          expect(game.cells.toSet(), {for (var n = 1; n <= size * size; n++) n});
          expect(game.cells, hasLength(size * size));
        }
      }
    });

    test('the right number moves on, another counts as a mistake, a found one is ignored', () {
      final game = SchulteGame(size: 3, random: Random(1));
      int at(int value) => game.cells.indexOf(value);

      expect(game.tap(at(2)), SchulteTap.wrong);
      expect(game.mistakes, 1);
      expect(game.tap(at(1)), SchulteTap.correct);
      expect(game.next, 2);
      expect(game.isFound(at(1)), isTrue);
      expect(game.tap(at(1)), SchulteTap.ignored);
      expect(game.mistakes, 1);
    });

    test('tapping every number in order completes the grid', () {
      final game = SchulteGame(size: 4, random: Random(3));
      for (var n = 1; n <= 16; n++) {
        expect(game.tap(game.cells.indexOf(n)), SchulteTap.correct);
      }
      expect(game.isComplete, isTrue);
      expect(game.tap(0), SchulteTap.ignored);
    });

    test('an unknown size is refused', () {
      expect(() => SchulteGame(size: 7), throwsArgumentError);
    });
  });

  group('OddLetterGame', () {
    test('every round hides exactly one look-alike letter from the same group', () {
      for (final lang in ['ar', 'en']) {
        final groups = OddLetterGame.groupsFor(lang);
        final game = OddLetterGame(lang: lang, random: Random(11));
        for (var i = 0; i < 300; i++) {
          final round = game.round;
          final group = groups.singleWhere((g) => g.contains(round.base));
          final letters = [for (var c = 0; c < round.cellCount; c++) round.letterAt(c)];
          expect(round.odd, isNot(round.base));
          expect(group, contains(round.odd));
          expect(letters.where((l) => l == round.odd), hasLength(1));
          expect(letters[round.oddIndex], round.odd);
          expect(game.tap(round.oddIndex), isTrue);
        }
      }
    });

    test('two rounds in a row never use the same letters, and every group comes up', () {
      for (final lang in ['ar', 'en']) {
        final groups = OddLetterGame.groupsFor(lang);
        final game = OddLetterGame(lang: lang, random: Random(8));
        final seen = <int>{};
        int? last;
        for (var i = 0; i < 200; i++) {
          final group = groups.indexWhere((g) => g.contains(game.round.base));
          expect(group, isNot(last));
          seen.add(group);
          last = group;
          game.tap(game.round.oddIndex);
        }
        expect(seen, hasLength(groups.length));
      }
    });

    test('the grid grows after every three right answers and stops at 6×6', () {
      final game = OddLetterGame(lang: 'ar', random: Random(2));
      final sizes = <int>[];
      for (var i = 0; i < 15; i++) {
        sizes.add(game.round.size);
        game.tap(game.round.oddIndex);
      }
      expect(sizes, [3, 3, 3, 4, 4, 4, 5, 5, 5, 6, 6, 6, 6, 6, 6]);
    });

    test('a wrong tap counts and keeps the same round', () {
      final game = OddLetterGame(lang: 'ar', random: Random(4));
      final round = game.round;
      final wrong = (round.oddIndex + 1) % round.cellCount;

      expect(game.tap(wrong), isFalse);
      expect(game.mistakes, 1);
      expect(game.correct, 0);
      expect(game.round, same(round));
    });

    test('Arabic uses Arabic letters, any other language Latin ones without I or l', () {
      expect(OddLetterGame.groupsFor('ar'), OddLetterGame.arabicGroups);
      expect(OddLetterGame.groupsFor('en'), OddLetterGame.latinGroups);
      expect(OddLetterGame.groupsFor('fr'), OddLetterGame.latinGroups);
      for (final groups in [OddLetterGame.arabicGroups, OddLetterGame.latinGroups]) {
        final letters = groups.expand((g) => g).toList();
        expect(letters.toSet(), hasLength(letters.length), reason: 'a letter in two groups makes a round ambiguous');
      }
      expect(OddLetterGame.latinGroups.expand((g) => g), isNot(contains(anyOf('I', 'l'))));
    });
  });

  group('ColorWordGame', () {
    test('the answer is always the ink, about 70% of rounds mismatch, and no word repeats in a row', () {
      final game = ColorWordGame(random: Random(13));
      var mismatches = 0;
      FocusInk? last;
      for (var i = 0; i < 1000; i++) {
        final round = game.round;
        expect(round.word, isNot(last));
        last = round.word;
        if (!round.matches) mismatches++;
        expect(game.answer(round.ink), isTrue);
      }
      expect(game.correct, 1000);
      expect(game.mistakes, 0);
      expect(mismatches / 1000, inInclusiveRange(0.6, 0.8));
    });

    test('answering with the written word is a mistake, and a new round starts', () {
      final game = ColorWordGame(random: Random(5));
      while (game.round.matches) {
        game.answer(game.round.ink);
      }
      final correct = game.correct;
      final round = game.round;

      expect(game.answer(round.word), isFalse);
      expect(game.mistakes, 1);
      expect(game.correct, correct);
      expect(game.round, isNot(same(round)));
    });

    test('every ink stands out from the card by at least 4.5:1', () {
      double contrast(Color a, Color b) {
        final la = a.computeLuminance(), lb = b.computeLuminance();
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
      }

      for (final ink in FocusInk.values) {
        expect(contrast(ink.color, AppTheme.cardColor), greaterThanOrEqualTo(4.5), reason: ink.name);
      }
    });
  });

  // ألعاب «تدريب الدماغ» غُرّمت لأنها وعدت بتحسين الذاكرة والتركيز دون دليل: هنا لا وعود.
  test('no focus text promises better focus, memory or intelligence', () {
    const banned = {
      'ar': ['يقوي', 'تقوية', 'يحسن', 'تحسين', 'ينمي', 'الدماغ', 'الذاكرة', 'علميا', 'علاج'],
      'en': [r'improv', r'boost', r'brain', r'memory', r'scientific', r'clinical', r'\biq\b', r'therap', r'sharpen'],
    };
    final tashkeel = RegExp('[\u064B-\u0652\u0670]');
    for (final lang in banned.keys) {
      final arb = jsonDecode(File('lib/l10n/app_$lang.arb').readAsStringSync()) as Map<String, dynamic>;
      final texts = {
        for (final e in arb.entries)
          if ((e.key.startsWith('focus') || e.key == 'tabFocus') && e.value is String) e.key: e.value as String,
      };
      expect(texts.length, greaterThan(20), reason: 'the focus texts moved to other keys');
      texts.forEach((key, text) {
        final plain = text.replaceAll(tashkeel, '').toLowerCase();
        for (final word in banned[lang]!) {
          expect(RegExp(word).hasMatch(plain), isFalse, reason: '$lang/$key contains "$word": $text');
        }
      });
    }
  });

  group('FocusResult', () {
    test('survives a round trip through its map', () {
      final r = FocusResult(
        game: FocusGame.schulte,
        level: 5,
        at: DateTime(2026, 12, 18, 9, 30),
        durationMs: 31200,
        score: 31200,
        mistakes: 2,
      );
      final back = FocusResult.fromMap(r.toMap())!;
      expect(back.game, FocusGame.schulte);
      expect(back.level, 5);
      expect(back.at, r.at);
      expect(back.durationMs, 31200);
      expect(back.mistakes, 2);
    });

    test('an unreadable entry is skipped instead of breaking the section', () {
      final good = _result(DateTime(2026, 12, 18)).toMap();
      expect(FocusResult.fromMap({...good, 'game': 'chess'}), isNull);
      expect(FocusResult.fromMap({...good, 'at': 'yesterday'}), isNull);
      expect(FocusResult.fromMap({...good, 'score': -1}), isNull);
      expect(FocusResult.fromMap({...good, 'level': '4'}), isNull);
    });
  });

  group('FocusResults', () {
    final now = DateTime(2026, 12, 18, 10);

    test('the number grid keeps the fastest time per level, the others the highest score', () {
      final results = FocusResults([
        _result(now, score: 30000),
        _result(now, score: 21000),
        _result(now, score: 15000, level: 3),
        _result(now, game: FocusGame.oddLetter, level: 0, score: 12),
        _result(now, game: FocusGame.oddLetter, level: 0, score: 18),
      ]);
      expect(results.best(FocusGame.schulte, 4)!.score, 21000);
      expect(results.best(FocusGame.schulte, 3)!.score, 15000);
      expect(results.best(FocusGame.schulte, 5), isNull);
      expect(results.best(FocusGame.oddLetter, 0)!.score, 18);
    });

    test('days in a row count back from today', () {
      final results = FocusResults([
        _result(DateTime(2026, 12, 18, 9)),
        _result(DateTime(2026, 12, 17, 22)),
        _result(DateTime(2026, 12, 16, 8)),
        _result(DateTime(2026, 12, 14, 8)),
      ]);
      expect(results.streakDays(now), 3);
    });

    test('a day not played yet today does not break the streak, a missed day does', () {
      expect(
        FocusResults([_result(DateTime(2026, 12, 17, 8)), _result(DateTime(2026, 12, 16, 8))]).streakDays(now),
        2,
      );
      expect(FocusResults([_result(DateTime(2026, 12, 18, 8)), _result(DateTime(2026, 12, 16, 8))]).streakDays(now), 1);
      expect(FocusResults([_result(DateTime(2026, 12, 15, 8))]).streakDays(now), 0);
      expect(const FocusResults([]).streakDays(now), 0);
    });

    test('two exercises either side of midnight are two days', () {
      final results = FocusResults([
        _result(DateTime(2026, 12, 17, 23, 59)),
        _result(DateTime(2026, 12, 18, 0, 1)),
      ]);
      expect(results.streakDays(now), 2);
    });

    test('counts exercises since a date', () {
      final results = FocusResults([
        _result(DateTime(2026, 12, 11, 23)),
        _result(DateTime(2026, 12, 12)),
        _result(DateTime(2026, 12, 18, 9)),
      ]);
      expect(results.countSince(DateTime(2026, 12, 12)), 2);
    });
  });

  group('FocusResultsStore', () {
    late TestStorage storage;
    setUp(() => storage = TestStorage.create());
    tearDown(() => storage.dispose());

    test('saves a result and reads it back', () async {
      await FocusResultsStore.add(_result(DateTime(2026, 12, 18, 9), score: 18500));
      final results = await FocusResultsStore.load();
      expect(results.items.single.score, 18500);
    });

    test('keeps at most 500 results, dropping the oldest', () async {
      final db = await DatabaseService.getInstance();
      await db.saveFocusResults([
        for (var i = 0; i < FocusResultsStore.maxStored; i++)
          _result(DateTime(2026, 1, 1).add(Duration(minutes: i)), score: i + 1).toMap(),
      ]);
      await FocusResultsStore.add(_result(DateTime(2026, 12, 18), score: 99999));

      final items = (await FocusResultsStore.load()).items;
      expect(items, hasLength(FocusResultsStore.maxStored));
      expect(items.first.score, 2);
      expect(items.last.score, 99999);
    });

    test('a corrupt value reads as empty and can be written again', () async {
      await storage.dispose();
      storage = TestStorage.create(prefs: {DatabaseService.focusResultsKey: 'not json'});

      expect((await FocusResultsStore.load()).items, isEmpty);
      await FocusResultsStore.add(_result(DateTime(2026, 12, 18)));
      expect((await FocusResultsStore.load()).items, hasLength(1));
    });

    test('results go into the encrypted backup and come back on a new phone', () async {
      expect(DatabaseService.backupListKeys, contains(DatabaseService.focusResultsKey));
      await FocusResultsStore.add(_result(DateTime(2026, 12, 18, 9), score: 17300));
      const password = 'كلمة سر قوية 2026';
      final bytes = await BackupService.createBackup(password, iterations: 1000);

      await storage.dispose();
      storage = TestStorage.create();
      expect((await FocusResultsStore.load()).items, isEmpty);

      await BackupService.restoreBackup(bytes, password);
      expect((await FocusResultsStore.load()).items.single.score, 17300);
    });

    test('"erase all my data" removes the results', () async {
      final cacheDir = Directory.systemTemp.createTempSync('eman_cache');
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'getTemporaryDirectory' ? cacheDir.path : null,
      );
      addTearDown(() {
        binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
        cacheDir.deleteSync(recursive: true);
      });

      await FocusResultsStore.add(_result(DateTime(2026, 12, 18)));
      await DataResetService.eraseEverything();

      expect((await FocusResultsStore.load()).items, isEmpty);
    });
  });

  group('screens', () {
    late TestStorage storage;
    late _Clock clock;

    setUp(() async {
      storage = await TestStorage.inMemory();
      clock = _Clock();
    });
    tearDown(() => storage.dispose());

    Future<void> startGrid(WidgetTester tester, {int size = 3}) async {
      await tester.tap(find.byKey(Key('focus_level_$size')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('focus_start')));
      await tester.pump();
      expect(find.byKey(const Key('focus_countdown')), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.byKey(const Key('focus_clock')), findsOneWidget);
    }

    Future<void> tapNumber(WidgetTester tester, int n) async {
      clock.advance(const Duration(seconds: 1));
      await tester.tap(find.byKey(Key('schulte_cell_$n')));
      await tester.pump();
    }

    testWidgets('the health screen has a fifth tab, Focus, with the number grid', (tester) async {
      await pumpScreen(tester, const HealthFitnessScreen());
      expect(find.text('التركيز'), findsOneWidget);

      // الشريط قابل للتمرير: الخامس قد يكون خارج الشاشة حتى يُسحب إليه.
      await tester.ensureVisible(find.text('التركيز'));
      await tester.pumpAndSettle();
      await openTab(tester, 'التركيز');

      expect(find.byKey(const Key('focus_card_schulte')), findsOneWidget);
      expect(find.text('جدول الأرقام'), findsOneWidget);
      expect(find.byKey(const Key('focus_card_odd_letter')), findsOneWidget);
      expect(find.byKey(const Key('focus_card_color_word')), findsOneWidget);
      expect(find.text('أيام متتالية: 0'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('finishing the grid saves one result with the time played', (tester) async {
      await pumpScreen(tester, SchulteScreen(random: Random(7), now: clock.now));
      await startGrid(tester);

      await tapNumber(tester, 1);
      await tapNumber(tester, 3); // خطأ
      for (var n = 2; n <= 9; n++) {
        await tapNumber(tester, n);
      }
      await settle(tester);

      expect(find.text('10.0 ث'), findsOneWidget);
      expect(find.text('الأخطاء: 1'), findsOneWidget);
      final saved = (await FocusResultsStore.load()).items.single;
      expect(saved.game, FocusGame.schulte);
      expect(saved.level, 3);
      expect(saved.durationMs, 10000);
      expect(saved.score, 10000);
      expect(saved.mistakes, 1);
    });

    testWidgets('a faster second try shows a new personal best', (tester) async {
      await FocusResultsStore.add(_result(DateTime(2026, 12, 17), level: 3, score: 30000));
      await pumpScreen(tester, SchulteScreen(random: Random(2), now: clock.now));
      expect(find.text('أفضل نتيجة: 30.0 ث'), findsNothing, reason: 'the best shown is for the chosen level, 4×4');
      await tester.tap(find.byKey(const Key('focus_level_3')));
      await tester.pump();
      expect(find.text('أفضل نتيجة: 30.0 ث'), findsOneWidget);

      await startGrid(tester);
      for (var n = 1; n <= 9; n++) {
        await tapNumber(tester, n);
      }
      await settle(tester);

      expect(find.text('أفضل نتيجة جديدة!'), findsOneWidget);
    });

    testWidgets('leaving before the end saves nothing', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => SchulteScreen(random: Random(4), now: clock.now)),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await startGrid(tester);
      await tapNumber(tester, 1);
      await tapNumber(tester, 2);

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('open'), findsOneWidget);
      expect((await FocusResultsStore.load()).items, isEmpty);
    });

    testWidgets('going to the background pauses, and paused time is not counted', (tester) async {
      await pumpScreen(tester, SchulteScreen(random: Random(9), now: clock.now));
      await startGrid(tester);
      await tapNumber(tester, 1);
      clock.advance(const Duration(seconds: 2));

      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.text('متوقف مؤقتًا'), findsOneWidget);

      clock.advance(const Duration(seconds: 30));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('متوقف مؤقتًا'), findsOneWidget);

      await tester.tap(find.text('تابع'));
      await tester.pump();
      for (var n = 2; n <= 9; n++) {
        await tapNumber(tester, n);
      }
      await settle(tester);

      expect((await FocusResultsStore.load()).items.single.durationMs, 11000);
    });

    testWidgets('ending from the pause screen saves nothing and goes back to the start', (tester) async {
      await pumpScreen(tester, SchulteScreen(random: Random(5), now: clock.now));
      await startGrid(tester);
      await tapNumber(tester, 1);

      await tester.tap(find.byTooltip('إيقاف مؤقت'));
      await tester.pump();
      await tester.tap(find.text('إنهاء دون حفظ'));
      await tester.pump();

      expect(find.byKey(const Key('focus_start')), findsOneWidget);
      expect((await FocusResultsStore.load()).items, isEmpty);
    });

    /// بعد العد التنازلي لتمرين بلا مستويات.
    Future<void> startTimed(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('focus_start')));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.byKey(const Key('focus_clock')), findsOneWidget);
    }

    List<String> shownLetters(WidgetTester tester) => [
          for (final cell in tester.widgetList<GameCell>(find.byType(GameCell))) cell.text,
        ];

    /// مكان الحرف الذي يظهر مرة واحدة في الشبكة.
    int oddIndex(WidgetTester tester) {
      final letters = shownLetters(tester);
      return letters.indexWhere((l) => letters.where((other) => other == l).length == 1);
    }

    Future<void> tapCell(WidgetTester tester, int index) async {
      await tester.tap(find.byKey(Key('odd_cell_$index')));
      await tester.pump();
    }

    testWidgets('odd letter: when the minute ends, the right answers are saved', (tester) async {
      await pumpScreen(tester, OddLetterScreen(random: Random(6), now: clock.now));
      await startTimed(tester);
      expect(find.text('60'), findsOneWidget);

      await tapCell(tester, oddIndex(tester));
      await tapCell(tester, (oddIndex(tester) + 1) % 9); // خطأ
      await tapCell(tester, oddIndex(tester));
      await tester.pump(WrongFlash.flashDuration);

      clock.advance(OddLetterScreen.timeLimit + const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 100));
      await settle(tester);

      expect(find.text('إجابتان صحيحتان'), findsOneWidget);
      expect(find.text('الأخطاء: 1'), findsOneWidget);
      final saved = (await FocusResultsStore.load()).items.single;
      expect(saved.game, FocusGame.oddLetter);
      expect(saved.score, 2);
      expect(saved.mistakes, 1);
      expect(saved.durationMs, 60000);
    });

    testWidgets('odd letter: a minute without any answer is not saved', (tester) async {
      await pumpScreen(tester, OddLetterScreen(random: Random(6), now: clock.now));
      await startTimed(tester);

      clock.advance(OddLetterScreen.timeLimit);
      await tester.pump(const Duration(milliseconds: 100));
      await settle(tester);

      expect(find.text('لا إجابات صحيحة'), findsOneWidget);
      expect((await FocusResultsStore.load()).items, isEmpty);
    });

    testWidgets('odd letter: an English screen shows Latin letters', (tester) async {
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocale.supported,
        localizationsDelegates: AppLocale.delegates,
        home: OddLetterScreen(random: Random(3), now: clock.now),
      ));
      await settle(tester);
      expect(find.text('Odd letter out'), findsOneWidget);
      await startTimed(tester);

      final latin = OddLetterGame.latinGroups.expand((g) => g).toSet();
      expect(shownLetters(tester).toSet().difference(latin), isEmpty);
    });

    testWidgets('color word: tapping the ink scores, and the result shows the average answer time', (tester) async {
      await pumpScreen(tester, ColorWordScreen(random: Random(21), now: clock.now));
      await startTimed(tester);
      for (final ink in FocusInk.values) {
        expect(
          find.descendant(of: find.byKey(Key('ink_button_${ink.name}')), matching: find.byType(Text)),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(of: find.byKey(const Key('ink_button_blue')), matching: find.text('أزرق')),
        findsOneWidget,
      );

      FocusInk shownInk() {
        final color = tester.widget<Text>(find.byKey(const Key('color_word'))).style!.color;
        return FocusInk.values.singleWhere((ink) => ink.color == color);
      }

      Future<void> answer(FocusInk ink) async {
        await tester.tap(find.byKey(Key('ink_button_${ink.name}')));
        await tester.pump();
      }

      for (var i = 0; i < 3; i++) {
        await answer(shownInk());
      }
      await answer(FocusInk.values.firstWhere((ink) => ink != shownInk()));
      await tester.pump(WrongFlash.flashDuration);

      clock.advance(ColorWordScreen.timeLimit);
      await tester.pump(const Duration(milliseconds: 100));
      await settle(tester);

      expect(find.text('3 إجابات صحيحة'), findsOneWidget);
      expect(find.text('الأخطاء: 1'), findsOneWidget);
      expect(find.text('متوسط الإجابة: 15.0 ث'), findsOneWidget);
      final saved = (await FocusResultsStore.load()).items.single;
      expect(saved.game, FocusGame.colorWord);
      expect(saved.score, 3);
      expect(saved.mistakes, 1);
    });

    testWidgets('the tab suggests a focus minute only after long social media use', (tester) async {
      await pumpScreen(tester, Scaffold(body: FocusTab(usageSignal: () async => true, now: clock.now)));
      expect(find.byKey(const Key('focus_usage_hint')), findsOneWidget);

      await pumpScreen(
        tester,
        Scaffold(body: FocusTab(key: UniqueKey(), usageSignal: () async => false, now: clock.now)),
      );
      expect(find.byKey(const Key('focus_usage_hint')), findsNothing);
    });

    testWidgets('the tab shows the streak, the week count and the best time', (tester) async {
      await FocusResultsStore.add(_result(DateTime(2026, 12, 17, 20), level: 3, score: 12400));
      await FocusResultsStore.add(_result(DateTime(2026, 12, 18, 9), level: 3, score: 15000));

      await pumpScreen(tester, Scaffold(body: FocusTab(usageSignal: () async => false, now: clock.now)));

      expect(find.text('أيام متتالية: 2'), findsOneWidget);
      expect(find.text('تمارين آخر 7 أيام: 2'), findsOneWidget);
      expect(find.text('أفضل نتيجة: 12.4 ث (3×3)'), findsOneWidget);
    });
  });
}
