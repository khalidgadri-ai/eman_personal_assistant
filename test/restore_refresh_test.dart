import 'dart:typed_data';

import 'package:eman_life_app/core/app_events.dart';
import 'package:eman_life_app/core/services/database_service.dart';
import 'package:eman_life_app/core/services/profile_service.dart';
import 'package:eman_life_app/features/ai_assistant/assistant_chat_service.dart';
import 'package:eman_life_app/features/budget/budget_plan_service.dart';
import 'package:eman_life_app/features/budget/models/budget_plan.dart';
import 'package:eman_life_app/features/health_and_fitness/health_service.dart';
import 'package:eman_life_app/features/onboarding/app_tour_screen.dart';
import 'package:eman_life_app/features/reminders/reminder_service.dart';
import 'package:eman_life_app/features/settings/backup_service.dart';
import 'package:eman_life_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_reminder_gateway.dart';
import 'helpers/test_storage.dart';
import 'helpers/widget_helpers.dart';

const String _password = 'كلمة سر قوية 2026';

/// استعادة نسخة احتياطية والتطبيق مفتوح: كل التبويبات تعرض بيانات النسخة فورًا، دون إغلاق التطبيق
/// وفتحه. وإلا بقيت القوائم القديمة في ذاكرة الشاشات، وأول إضافة تكتبها فوق ما استُعيد.
void main() {
  late TestStorage storage;
  late Uint8List backup;

  setUp(() async {
    ReminderService.gatewayOverride = FakeReminderGateway();

    // الجوال القديم: بيانات في كل تبويب، ثم نسخة احتياطية منها.
    storage = await TestStorage.inMemory();
    await (await ProfileService.getInstance()).save(const UserProfile(name: 'سارة'));
    final db = await DatabaseService.getInstance();
    await db.saveDailyTasks([
      {'id': 't1', 'title': 'مهمة مستعادة', 'category': 'شخصي', 'done': false},
    ]);
    await db.saveShopping([
      {'id': 's1', 'name': 'غرض مستعاد', 'qty': '2', 'done': false, 'source': ''},
    ]);
    await (await HealthService.getInstance()).addMedication(name: 'دواء مستعاد', time: 'صباحًا');
    await (await BudgetPlanService.getInstance()).save(const BudgetPlan(income: 7777));
    await (await AssistantChatService.getInstance()).add(
      AssistantChatMessage(fromUser: true, text: 'سؤال مستعاد', at: DateTime(2026, 12, 1)),
    );
    backup = await BackupService.createBackup(_password, iterations: 1000);
    await storage.dispose();

    // الجوال الجديد: مستخدم أنهى الترحيب والجولة، بلا أي بيانات.
    storage = await TestStorage.inMemory(prefs: {DatabaseService.appTourVersionKey: AppTour.version});
    await (await ProfileService.getInstance()).save(const UserProfile(name: 'خالد'));
  });

  tearDown(() async {
    ReminderService.gatewayOverride = null;
    await storage.dispose();
  });

  /// يفتح التطبيق فارغًا ثم يستعيد النسخة كما تفعل الإعدادات: الاستعادة ثم إشارة `dataRestored`.
  Future<void> openThenRestore(WidgetTester tester) async {
    await tester.pumpWidget(const EmanLifeApp());
    await settle(tester);
    expect(find.byType(BottomNavigationBar), findsOneWidget);
    expect(find.text('مهمة مستعادة'), findsNothing);

    await tester.runAsync(() => BackupService.restoreBackup(backup, _password));
    AppEvents.dataRestored.value++;
    await settle(tester);
  }

  testWidgets('every tab shows the restored data at once, without reopening the app', (tester) async {
    await openThenRestore(tester);

    expect(find.text('مهمة مستعادة'), findsOneWidget);

    await tester.tap(find.text('الصحة واللياقة'));
    await tester.pumpAndSettle();
    await openTab(tester, 'جدول الأدوية');
    expect(find.text('دواء مستعاد'), findsOneWidget);

    await tester.tap(find.text('المطبخ والمنزل'));
    await tester.pumpAndSettle();
    await openTab(tester, 'المشتريات');
    expect(find.text('غرض مستعاد'), findsOneWidget);

    await tester.tap(find.text('الميزانية'));
    await settle(tester);
    expect(find.textContaining('7,777'), findsWidgets);

    await tester.tap(find.text('المساعد الذكي').last);
    await settle(tester);
    expect(find.text('سؤال مستعاد'), findsOneWidget);
  });

  testWidgets('adding a task right after a restore keeps the restored tasks', (tester) async {
    await openThenRestore(tester);

    await tester.tap(find.byTooltip('إضافة مهمة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'مهمة جديدة');
    await tester.tap(find.text('إضافة'));
    await tester.pumpAndSettle();

    final titles = [for (final t in (await DatabaseService.getInstance()).getDailyTasks()) t['title']];
    expect(titles, ['مهمة مستعادة', 'مهمة جديدة']);
  });
}
