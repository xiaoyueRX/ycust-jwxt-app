import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class LocalStore {
  static const _kUid = 'jw_uid';
  static const _kPwd = 'jw_pwd';
  static const _kTerm = 'jw_term';
  static const _kTerms = 'jw_terms';
  static const _kWeek1 = 'jw_week1_monday';
  static const _kSlots = 'jw_slots_json';
  static const _kGrades = 'jw_grades_json';
  static const _kGradeKeys = 'jw_grade_keys';
  static const _kThemeMode = 'jw_theme_mode';

  final FlutterSecureStorage _secure = const FlutterSecureStorage();

  Future<void> saveCredentials(String uid, String pwd) async {
    await _secure.write(key: _kUid, value: uid);
    await _secure.write(key: _kPwd, value: pwd);
  }

  Future<(String?, String?)> readCredentials() async {
    final u = await _secure.read(key: _kUid);
    final p = await _secure.read(key: _kPwd);
    return (u, p);
  }

  Future<void> clearAll() async {
    await _secure.deleteAll();
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }

  Future<void> saveTimetableCache({
    required String term,
    required List<String> terms,
    required List<CourseSlot> slots,
    DateTime? week1Monday,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTerm, term);
    await prefs.setStringList(_kTerms, terms);
    await prefs.setString(_kSlots, jsonEncode(slots.map((e) => e.toJson()).toList()));
    if (week1Monday != null) {
      await prefs.setString(_kWeek1, week1Monday.toIso8601String());
    }
  }

  Future<({String term, List<String> terms, List<CourseSlot> slots, DateTime? week1Monday})>
      loadTimetableCache() async {
    final prefs = await SharedPreferences.getInstance();
    final term = prefs.getString(_kTerm) ?? '';
    final terms = prefs.getStringList(_kTerms) ?? const [];
    final rawSlots = prefs.getString(_kSlots);
    final slots = <CourseSlot>[];
    if (rawSlots != null && rawSlots.isNotEmpty) {
      try {
        final list = jsonDecode(rawSlots) as List<dynamic>;
        for (final item in list) {
          slots.add(CourseSlot.fromJson(item as Map<String, dynamic>));
        }
      } catch (_) {}
    }
    final w1Raw = prefs.getString(_kWeek1);
    final w1 = w1Raw != null ? DateTime.tryParse(w1Raw) : null;
    return (term: term, terms: terms, slots: slots, week1Monday: w1);
  }

  Future<List<GradeRecord>> saveGradesAndDiff(List<GradeRecord> grades) async {
    final prefs = await SharedPreferences.getInstance();
    final oldKeys = (prefs.getStringList(_kGradeKeys) ?? const []).toSet();
    final newOnes = <GradeRecord>[];
    final nextKeys = <String>[];
    for (final g in grades) {
      final k = '${g.term}|${g.code}|${g.score}';
      nextKeys.add(k);
      if (oldKeys.isNotEmpty && !oldKeys.contains(k)) {
        newOnes.add(g);
      }
    }
    await prefs.setStringList(_kGradeKeys, nextKeys);
    await prefs.setString(_kGrades, jsonEncode(grades.map((e) => e.toJson()).toList()));
    return newOnes;
  }

  Future<List<GradeRecord>> loadGradesCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kGrades);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => GradeRecord.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kThemeMode, mode.index);
  }

  Future<ThemeMode> loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final idx = prefs.getInt(_kThemeMode);
    if (idx == null || idx < 0 || idx >= ThemeMode.values.length) {
      return ThemeMode.system;
    }
    return ThemeMode.values[idx];
  }
}
