import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// تخزين بسيط للقوائم غير الحساسة (مفتاح → نص JSON). لا توجد بيانات افتراضية:
/// أول تشغيل يبدأ فارغًا تمامًا، وكل ما يظهر في الشاشات أدخله المستخدم بنفسه.
class DatabaseService {
  /// عدد صفحات المصحف (طبعة المدينة) لمتتبع الورد.
  static const int quranPages = 604;

  /// مفاتيح SharedPreferences التي تدخل النسخة الاحتياطية المشفّرة (BackupService): القوائم
  /// المخزّنة كنص JSON وصفحة الورد. مفتاح Gemini خارجها عمدًا: سرّ لا يُكتب في ملف.
  /// أي مجال جديد يُضاف هنا ليدخل النسخة.
  static const List<String> backupListKeys = [
    'daily_tasks',
    'goals',
    'pantry',
    'recipes',
    'laundry_schedule',
    'shopping',
    coachSeenQuestionsKey,
    focusResultsKey,
  ];

  /// أسئلة المدرب التي ظهرت ({id, at})، حتى لا يتكرر سؤال قبل أن تظهر كل أسئلة مجاله.
  /// معرّفات فقط بلا نص المستخدم، وتدخل النسخة حتى لا تبدأ الدورة من أولها بعد الاستعادة.
  static const String coachSeenQuestionsKey = 'coach_seen_questions';
  static const String quranPageKey = 'quran_page';

  static DatabaseService? _instance;
  static SharedPreferences? _prefs;

  DatabaseService._();

  static Future<DatabaseService> getInstance() async {
    _instance ??= DatabaseService._();
    if (_prefs == null) {
      final prefs = await SharedPreferences.getInstance();
      // ملاحظات المطوّر القديمة: الزر حُذف (صار "تواصل معنا" يفتح البريد) ولا شاشة تقرؤها.
      await prefs.remove('feedback_entries');
      _prefs = prefs;
    }
    return _instance!;
  }

  /// Clears the cached singleton so tests can start from a fresh
  /// SharedPreferences.setMockInitialValues() state between cases.
  @visibleForTesting
  static void resetForTesting() {
    _instance = null;
    _prefs = null;
  }

  /// قائمة مخزّنة كنص JSON. غير الموجود أو التالف يرجع قائمة فارغة بدل أن يوقف التطبيق.
  List<Map<String, dynamic>> _readList(String key) {
    final raw = _prefs?.getString(key);
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeList(String key, List<Map<String, dynamic>> items) async {
    await _prefs?.setString(key, jsonEncode(items));
  }

  // --- Daily Tasks ---
  List<Map<String, dynamic>> getDailyTasks() => _readList('daily_tasks');

  Future<void> saveDailyTasks(List<Map<String, dynamic>> tasks) => _writeList('daily_tasks', tasks);

  // --- Goals (title, type, progress 0..1) ---
  List<Map<String, dynamic>> getGoals() => _readList('goals');

  Future<void> saveGoals(List<Map<String, dynamic>> goals) => _writeList('goals', goals);

  // --- Quran Page ---
  int getQuranPage() {
    return (_prefs?.getInt(quranPageKey) ?? 0).clamp(0, quranPages);
  }

  Future<void> saveQuranPage(int page) async {
    await _prefs?.setInt(quranPageKey, page.clamp(0, quranPages));
  }

  // --- Pantry Inventory ---
  List<Map<String, dynamic>> getPantry() => _readList('pantry');

  Future<void> savePantry(List<Map<String, dynamic>> pantry) => _writeList('pantry', pantry);

  // --- Recipes (title, category, ingredients) ---
  List<Map<String, dynamic>> getRecipes() => _readList('recipes');

  Future<void> saveRecipes(List<Map<String, dynamic>> recipes) => _writeList('recipes', recipes);

  // --- Laundry schedule (day, type, care) ---
  List<Map<String, dynamic>> getLaundrySchedule() => _readList('laundry_schedule');

  Future<void> saveLaundrySchedule(List<Map<String, dynamic>> items) =>
      _writeList('laundry_schedule', items);

  // --- Shopping list (name, qty, done, source) ---
  List<Map<String, dynamic>> getShopping() => _readList('shopping');

  Future<void> saveShopping(List<Map<String, dynamic>> items) => _writeList('shopping', items);

  // --- إعداد مزوّد الذكاء الاصطناعي (AiSettingsService) ---
  // الإعداد غير سرّي (عناوين وأسماء موديلات). **المفاتيح لا تُخزَّن هنا أبدًا**: مكانها
  // flutter_secure_storage، لأن SharedPreferences غير مشفّرة وتدخل النسخ التلقائي لـ Google.
  String getAiConfigJson() => _prefs?.getString('ai_config') ?? '';

  Future<void> saveAiConfigJson(String json) async {
    await _prefs?.setString('ai_config', json);
  }

  /// مفتاح Gemini القديم (كان هنا قبل نقل المفاتيح للتخزين الآمن). يُقرأ لمرة واحدة ويُمسح.
  String readLegacyGeminiKey() => (_prefs?.getString(legacyGeminiKeyName) ?? '').trim();

  Future<void> removeLegacyGeminiKey() async {
    await _prefs?.remove(legacyGeminiKeyName);
  }

  static const String legacyGeminiKeyName = 'gemini_api_key';

  // --- أسئلة المدرب التي ظهرت (CoachSessionService) ---
  /// null إن لم يُحفظ المفتاح أبدًا (للترقية من الجلسات القديمة)، وقائمة فارغة إن كان تالفًا.
  List<Map<String, dynamic>>? getCoachSeenQuestions() {
    if (_prefs?.containsKey(coachSeenQuestionsKey) != true) return null;
    return _readList(coachSeenQuestionsKey);
  }

  Future<void> saveCoachSeenQuestions(List<Map<String, dynamic>> entries) =>
      _writeList(coachSeenQuestionsKey, entries);

  // --- نتائج تمارين «التركيز» (FocusResultsStore) ---
  /// {game, level, at, durationMs, score, mistakes}: أرقام فقط بلا نص يكتبه المستخدم. تقدّم
  /// المستخدم، فتدخل النسخة الاحتياطية وتنتقل معه لجوال جديد.
  static const String focusResultsKey = 'focus_results';

  List<Map<String, dynamic>> getFocusResults() => _readList(focusResultsKey);

  Future<void> saveFocusResults(List<Map<String, dynamic>> results) => _writeList(focusResultsKey, results);

  // --- ملاحظات السلامة في التأمل ---
  // تظهر مرة واحدة لكل نوع (جاما، الحركي). إعداد خاص بالجهاز خارج النسخة الاحتياطية عمدًا،
  // و«مسح كل بياناتي» يعيدها.
  static const String meditationNoticesKey = 'meditation_notices_seen';

  bool hasSeenMeditationNotice(String kind) =>
      _prefs?.getStringList(meditationNoticesKey)?.contains(kind) ?? false;

  Future<void> markMeditationNoticeSeen(String kind) async {
    final seen = {...?_prefs?.getStringList(meditationNoticesKey), kind}.toList()..sort();
    await _prefs?.setStringList(meditationNoticesKey, seen);
  }

  // --- لغة التطبيق (AppLocale) ---
  // إعداد خاص بهذا الجهاز، خارج [backupListKeys] مثل جولة التعريف. «مسح كل بياناتي» يعيده للغة الجوال.
  static const String appLanguageKey = 'app_language';

  String? getAppLanguage() => _prefs?.getString(appLanguageKey);

  Future<void> saveAppLanguage(String language) async {
    await _prefs?.setString(appLanguageKey, language);
  }

  // --- جولة التعريف (AppTour) ---
  // إعداد خاص بهذا الجهاز لا من بيانات المستخدم، فهو خارج [backupListKeys] عمدًا.
  // «مسح كل بياناتي» يمسحه مع SharedPreferences كلها، فتعود الجولة بعد المسح.
  static const String appTourVersionKey = 'app_tour_version';

  /// رقم آخر جولة رآها المستخدم على هذا الجهاز، و0 إن لم يرَ أي جولة.
  int getAppTourVersion() => _prefs?.getInt(appTourVersionKey) ?? 0;

  Future<void> saveAppTourVersion(int version) async {
    await _prefs?.setInt(appTourVersionKey, version);
  }

  // --- Backup (BackupService) ---
  /// القيم الموجودة فقط من [backupListKeys] وصفحة الورد، كما هي مخزّنة.
  Map<String, Object> exportBackupData() {
    final data = <String, Object>{};
    for (final key in backupListKeys) {
      final raw = _prefs?.getString(key);
      if (raw != null) data[key] = raw;
    }
    final page = _prefs?.getInt(quranPageKey);
    if (page != null) data[quranPageKey] = page;
    return data;
  }

  /// يستبدل مفاتيح النسخة الاحتياطية بما في [data]؛ الغائب منها يُمسح. لا يمسّ مفتاح Gemini.
  Future<void> replaceBackupData(Map<String, Object> data) async {
    for (final key in backupListKeys) {
      final raw = data[key];
      if (raw is String) {
        await _prefs?.setString(key, raw);
      } else {
        await _prefs?.remove(key);
      }
    }
    final page = data[quranPageKey];
    if (page is int) {
      await _prefs?.setInt(quranPageKey, page.clamp(0, quranPages));
    } else {
      await _prefs?.remove(quranPageKey);
    }
  }

  /// يمسح كل ما في SharedPreferences: المهام والأهداف والمطبخ والملاحظات والمفتاح وغيرها.
  Future<void> eraseAll() async {
    await _prefs?.clear();
  }
}
