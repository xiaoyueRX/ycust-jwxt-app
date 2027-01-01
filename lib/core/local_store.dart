import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class AppearanceConfig {
  final int seedColorValue;
  final double cardOpacity;
  final double cardRadius;
  final double courseFontSize;
  final String paletteStyle; // morandi | vivid | mono
  final String? bgImagePath;
  final double bgDimOpacity;
  final double bgScale;
  final double bgOffsetX; // normalized fraction of viewport width (-1..1)
  final double bgOffsetY; // normalized fraction of viewport height (-1..1)
  final double bgBlur;
  final Map<String, int> courseColors;

  const AppearanceConfig({
    this.seedColorValue = 0xFF2563EB,
    this.cardOpacity = 0.92,
    this.cardRadius = 12.0,
    this.courseFontSize = 11.5,
    this.paletteStyle = 'morandi',
    this.bgImagePath,
    this.bgDimOpacity = 0.35,
    this.bgScale = 1.0,
    this.bgOffsetX = 0.0,
    this.bgOffsetY = 0.0,
    this.bgBlur = 0.0,
    this.courseColors = const {},
  });

  AppearanceConfig copyWith({
    int? seedColorValue,
    double? cardOpacity,
    double? cardRadius,
    double? courseFontSize,
    String? paletteStyle,
    String? bgImagePath,
    bool clearBgImage = false,
    double? bgDimOpacity,
    double? bgScale,
    double? bgOffsetX,
    double? bgOffsetY,
    double? bgBlur,
    Map<String, int>? courseColors,
  }) =>
      AppearanceConfig(
        seedColorValue: seedColorValue ?? this.seedColorValue,
        cardOpacity: cardOpacity ?? this.cardOpacity,
        cardRadius: cardRadius ?? this.cardRadius,
        courseFontSize: courseFontSize ?? this.courseFontSize,
        paletteStyle: paletteStyle ?? this.paletteStyle,
        bgImagePath: clearBgImage ? null : (bgImagePath ?? this.bgImagePath),
        bgDimOpacity: bgDimOpacity ?? this.bgDimOpacity,
        bgScale: clearBgImage ? 1.0 : (bgScale ?? this.bgScale),
        bgOffsetX: clearBgImage ? 0.0 : (bgOffsetX ?? this.bgOffsetX),
        bgOffsetY: clearBgImage ? 0.0 : (bgOffsetY ?? this.bgOffsetY),
        bgBlur: clearBgImage ? 0.0 : (bgBlur ?? this.bgBlur),
        courseColors: courseColors ?? this.courseColors,
      );

  Map<String, dynamic> toJson() => {
        'seedColorValue': seedColorValue,
        'cardOpacity': cardOpacity,
        'cardRadius': cardRadius,
        'courseFontSize': courseFontSize,
        'paletteStyle': paletteStyle,
        'bgImagePath': bgImagePath,
        'bgDimOpacity': bgDimOpacity,
        'bgScale': bgScale,
        'bgOffsetX': bgOffsetX,
        'bgOffsetY': bgOffsetY,
        'bgBlur': bgBlur,
        'courseColors': courseColors,
      };

  factory AppearanceConfig.fromJson(Map<String, dynamic> j) {
    final rawMap = j['courseColors'] as Map<String, dynamic>? ?? const {};
    return AppearanceConfig(
      seedColorValue: (j['seedColorValue'] as num?)?.toInt() ?? 0xFF2563EB,
      cardOpacity: (j['cardOpacity'] as num?)?.toDouble() ?? 0.92,
      cardRadius: (j['cardRadius'] as num?)?.toDouble() ?? 12.0,
      courseFontSize: (j['courseFontSize'] as num?)?.toDouble() ?? 11.5,
      paletteStyle: j['paletteStyle'] as String? ?? 'morandi',
      bgImagePath: j['bgImagePath'] as String?,
      bgDimOpacity: (j['bgDimOpacity'] as num?)?.toDouble() ?? 0.35,
      bgScale: (j['bgScale'] as num?)?.toDouble() ?? 1.0,
      bgOffsetX: (j['bgOffsetX'] as num?)?.toDouble() ?? 0.0,
      bgOffsetY: (j['bgOffsetY'] as num?)?.toDouble() ?? 0.0,
      bgBlur: (j['bgBlur'] as num?)?.toDouble() ?? 0.0,
      courseColors: rawMap.map((k, v) => MapEntry(k, (v as num).toInt())),
    );
  }
}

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
  static const _kAppearance = 'jw_appearance_json';

  // Android 桌面小组件共享键（SharedPreferences 默认加 flutter. 前缀）
  static const kWidgetTitle = 'widget_today_title';
  static const kWidgetBody = 'widget_today_body';
  static const kWidgetSubtitle = 'widget_today_subtitle';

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

  Future<void> saveAppearance(AppearanceConfig cfg) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAppearance, jsonEncode(cfg.toJson()));
  }

  Future<AppearanceConfig> loadAppearance() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kAppearance);
    if (raw == null || raw.isEmpty) return const AppearanceConfig();
    try {
      return AppearanceConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppearanceConfig();
    }
  }

  Future<void> saveWidgetData({
    required String title,
    required String subtitle,
    required String body,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kWidgetTitle, title);
    await prefs.setString(kWidgetSubtitle, subtitle);
    await prefs.setString(kWidgetBody, body);
  }
}
