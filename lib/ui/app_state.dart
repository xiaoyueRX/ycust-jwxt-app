import 'package:flutter/material.dart';

import '../core/jw_client.dart';
import '../core/local_store.dart';
import '../core/models.dart';

class AppState extends ChangeNotifier {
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

  Future<void> init() async {
    themeMode = await store.loadThemeMode();
    final (savedUid, savedPwd) = await store.readCredentials();
    uid = savedUid;

    final tt = await store.loadTimetableCache();
    term = tt.term;
    availableTerms = tt.terms;
    slots = tt.slots;
    week1Monday = tt.week1Monday;
    grades = await store.loadGradesCache();

    if (savedUid != null && savedUid.isNotEmpty && savedPwd != null && savedPwd.isNotEmpty) {
      loggedIn = true;
      initialized = true;
      notifyListeners();
      // 后台静默续期并刷新，离线时仍可看缓存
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

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    await store.saveThemeMode(mode);
    notifyListeners();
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
    notifyListeners();
  }
}
