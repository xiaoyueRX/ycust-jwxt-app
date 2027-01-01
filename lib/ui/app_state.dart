import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/bell_schedule.dart';
import '../core/jw_client.dart';
import '../core/local_store.dart';
import '../core/models.dart';

class AppState extends ChangeNotifier {
  static const _widgetChannel = MethodChannel('com.ycust.jwxt/widget');

  final JwClient client = JwClient();
  final LocalStore store = LocalStore();

  bool initialized = false;
  bool loggedIn = false;
  bool busy = false;
  String? uid;
  String term = '';
  List<String> availableTerms = const [];
  List<CourseSlot> slots = const [];
  DateTime? week1Monday;
  List<GradeRecord> grades = const [];
  List<GradeRecord> newlyFoundGrades = const [];
  ThemeMode themeMode = ThemeMode.system;
  AppearanceConfig appearance = const AppearanceConfig();

  Future<void> init() async {
    themeMode = await store.loadThemeMode();
    appearance = await store.loadAppearance();
    final (savedUid, savedPwd) = await store.readCredentials();
    uid = savedUid;

    final tt = await store.loadTimetableCache();
    term = tt.term;
    availableTerms = tt.terms;
    slots = tt.slots;
    week1Monday = tt.week1Monday;
    grades = await store.loadGradesCache();

    await syncHomeWidget();

    if (savedUid != null && savedUid.isNotEmpty && savedPwd != null && savedPwd.isNotEmpty) {
      loggedIn = true;
      initialized = true;
      notifyListeners();
      try {
        await client.login(savedUid, savedPwd);
        await refreshAll(silent: true);
      } catch (_) {}
      return;
    }

    initialized = true;
    notifyListeners();
  }

  Future<void> login(String inputUid, String inputPwd) async {
    busy = true;
    notifyListeners();
    try {
      await client.login(inputUid, inputPwd);
      await store.saveCredentials(inputUid.trim(), inputPwd);
      uid = inputUid.trim();
      loggedIn = true;
      await refreshAll(silent: true);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> ensureSession() async {
    if (await client.isAlive()) return;
    final (u, p) = await store.readCredentials();
    if (u == null || p == null || u.isEmpty || p.isEmpty) {
      throw const JwException('登录会话已过期，请重新登录');
    }
    await client.login(u, p);
  }

  Future<void> refreshAll({bool silent = false}) async {
    if (!silent) {
      busy = true;
      notifyListeners();
    }
    try {
      await ensureSession();
      final tt = await client.fetchTimetable(term: term);
      term = tt.term;
      availableTerms = tt.availableTerms;
      slots = tt.slots;
      if (term.isNotEmpty) {
        week1Monday = await client.fetchWeek1Monday(term) ?? week1Monday;
      }
      await store.saveTimetableCache(
        term: term,
        terms: availableTerms,
        slots: slots,
        week1Monday: week1Monday,
      );
      await syncHomeWidget();

      final freshGrades = await client.fetchGrades();
      grades = freshGrades;
      newlyFoundGrades = await store.saveGradesAndDiff(freshGrades);
    } finally {
      if (!silent) busy = false;
      notifyListeners();
    }
  }

  Future<void> switchTerm(String nextTerm) async {
    busy = true;
    notifyListeners();
    try {
      await ensureSession();
      final tt = await client.fetchTimetable(term: nextTerm);
      term = tt.term;
      availableTerms = tt.availableTerms.isNotEmpty ? tt.availableTerms : availableTerms;
      slots = tt.slots;
      week1Monday = await client.fetchWeek1Monday(term) ?? week1Monday;
      await store.saveTimetableCache(
        term: term,
        terms: availableTerms,
        slots: slots,
        week1Monday: week1Monday,
      );
      await syncHomeWidget();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<List<GradeRecord>> checkNewGrades() async {
    await ensureSession();
    final fresh = await client.fetchGrades();
    grades = fresh;
    newlyFoundGrades = await store.saveGradesAndDiff(fresh);
    notifyListeners();
    return newlyFoundGrades;
  }

  int get currentWeek {
    final w1 = week1Monday;
    if (w1 == null) return 1;
    final diff = DateTime.now().difference(w1).inDays;
    if (diff < 0) return 1;
    final w = (diff ~/ 7) + 1;
    return w.clamp(1, 20);
  }

  Future<void> syncHomeWidget() async {
    const days = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final now = DateTime.now();
    final dayIdx = now.weekday - 1;
    final week = currentWeek;
    final todaySlots = slots
        .where((s) => s.dayIndex == dayIdx && (s.weeks.isEmpty || s.weeks.contains(week)))
        .toList()
      ..sort((a, b) => a.periodIndex.compareTo(b.periodIndex));

    final title = '银科教务 · 第$week周 ${days[dayIdx]}';
    final subtitle = todaySlots.isEmpty ? '今日无课' : '今日共 ${todaySlots.length} 节大课';
    final body = todaySlots.isEmpty
        ? '今天没有排课，好好休息或去自习吧'
        : todaySlots.map((s) {
            final pt = BellSchedule.forSlot(s.periodIndex, s.room);
            final room = s.room.isEmpty ? '' : ' @${s.room}';
            return '${pt.start}  ${s.name}$room';
          }).join('\n');

    await store.saveWidgetData(title: title, subtitle: subtitle, body: body);
    try {
      await _widgetChannel.invokeMethod<void>('refresh');
    } catch (_) {
      // 非 Android 或测试环境忽略
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    await store.saveThemeMode(mode);
    notifyListeners();
  }

  Future<void> updateAppearance(AppearanceConfig next) async {
    appearance = next;
    await store.saveAppearance(next);
    notifyListeners();
  }

  Future<void> setCourseColor(String courseName, int? colorValue) async {
    final nextMap = Map<String, int>.from(appearance.courseColors);
    if (colorValue == null) {
      nextMap.remove(courseName);
    } else {
      nextMap[courseName] = colorValue;
    }
    await updateAppearance(appearance.copyWith(courseColors: nextMap));
  }

  Future<void> logout() async {
    await client.clearSession();
    await store.clearAll();
    uid = null;
    loggedIn = false;
    term = '';
    availableTerms = const [];
    slots = const [];
    week1Monday = null;
    grades = const [];
    newlyFoundGrades = const [];
    appearance = const AppearanceConfig();
    notifyListeners();
  }
}
