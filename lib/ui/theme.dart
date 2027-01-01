import 'package:flutter/material.dart';

import '../core/local_store.dart';

class CourseColorSpec {
  final Color bg;
  final Color border;
  final Color title;
  final Color pillBg;
  final Color pillText;

  const CourseColorSpec({
    required this.bg,
    required this.border,
    required this.title,
    required this.pillBg,
    required this.pillText,
  });
}

class AppTheme {
  static const List<({String name, int value})> presetSeeds = [
    (name: '经典蓝', value: 0xFF2563EB),
    (name: '薄荷绿', value: 0xFF059669),
    (name: '樱花粉', value: 0xFFE11D48),
    (name: '薰衣草', value: 0xFF7C3AED),
    (name: '琥珀橙', value: 0xFFD97706),
    (name: '青碧蓝', value: 0xFF0891B2),
    (name: '靛青紫', value: 0xFF4F46E5),
    (name: '极简灰', value: 0xFF475569),
  ];

  static const List<int> customCourseSwatches = [
    0xFF2563EB,
    0xFF059669,
    0xFFE11D48,
    0xFFD97706,
    0xFF7C3AED,
    0xFF0891B2,
    0xFFDB2777,
    0xFF4F46E5,
    0xFF65A30D,
    0xFFEA580C,
  ];

  static ThemeData light(int seedValue) => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Color(seedValue),
          brightness: Brightness.light,
          surface: const Color(0xFFF8FAFC),
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF8FAFC),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
      );

  static ThemeData dark(int seedValue) => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Color(seedValue),
          brightness: Brightness.dark,
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
          ),
        ),
      );

  static CourseColorSpec _fromSeed(Color base, Brightness brightness, bool vivid) {
    final hsl = HSLColor.fromColor(base);
    if (brightness == Brightness.dark) {
      final bg = hsl
          .withSaturation((vivid ? 0.65 : 0.45).clamp(0.0, 1.0))
          .withLightness(vivid ? 0.28 : 0.20)
          .toColor();
      final border = hsl
          .withSaturation((vivid ? 0.72 : 0.55).clamp(0.0, 1.0))
          .withLightness(vivid ? 0.46 : 0.36)
          .toColor();
      final pillBg = hsl.withLightness(vivid ? 0.38 : 0.28).toColor();
      final title = hsl.withSaturation(0.25).withLightness(0.93).toColor();
      final pillText = hsl.withSaturation(0.65).withLightness(0.84).toColor();
      return CourseColorSpec(
        bg: bg,
        border: border,
        title: title,
        pillBg: pillBg,
        pillText: pillText,
      );
    } else {
      final bg = hsl
          .withSaturation((vivid ? 0.85 : 0.65).clamp(0.0, 1.0))
          .withLightness(vivid ? 0.88 : 0.94)
          .toColor();
      final border = hsl
          .withSaturation((vivid ? 0.75 : 0.60).clamp(0.0, 1.0))
          .withLightness(vivid ? 0.72 : 0.83)
          .toColor();
      final title = hsl.withSaturation(0.75).withLightness(0.26).toColor();
      final pillText = hsl.withSaturation(0.80).withLightness(0.34).toColor();
      return CourseColorSpec(
        bg: bg,
        border: border,
        title: title,
        pillBg: Colors.white,
        pillText: pillText,
      );
    }
  }

  static CourseColorSpec colorForCourse(
    String name,
    Brightness brightness,
    AppearanceConfig cfg,
  ) {
    final override = cfg.courseColors[name];
    if (override != null) {
      return _fromSeed(Color(override), brightness, cfg.paletteStyle == 'vivid');
    }
    if (cfg.paletteStyle == 'mono') {
      return _fromSeed(Color(cfg.seedColorValue), brightness, false);
    }
    final hash = name.codeUnits.fold<int>(0, (a, b) => a * 31 + b).abs();
    final base = Color(customCourseSwatches[hash % customCourseSwatches.length]);
    return _fromSeed(base, brightness, cfg.paletteStyle == 'vivid');
  }
}
