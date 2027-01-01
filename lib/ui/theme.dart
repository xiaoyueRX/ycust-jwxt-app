import 'package:flutter/material.dart';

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
  static const Color seed = Color(0xFF2563EB);

  static ThemeData light() => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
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

  static ThemeData dark() => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF60A5FA),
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

  static const List<CourseColorSpec> _lightPalette = [
    CourseColorSpec(
      bg: Color(0xFFEBF3FF),
      border: Color(0xFFBFDBFE),
      title: Color(0xFF1E3A8A),
      pillBg: Color(0xFFFFFFFF),
      pillText: Color(0xFF1D4ED8),
    ),
    CourseColorSpec(
      bg: Color(0xFFECFDF5),
      border: Color(0xFFA7F3D0),
      title: Color(0xFF065F46),
      pillBg: Color(0xFFFFFFFF),
      pillText: Color(0xFF047857),
    ),
    CourseColorSpec(
      bg: Color(0xFFFFF1F2),
      border: Color(0xFFFECDD3),
      title: Color(0xFF9F1239),
      pillBg: Color(0xFFFFFFFF),
      pillText: Color(0xFFBE123C),
    ),
    CourseColorSpec(
      bg: Color(0xFFFFFBEB),
      border: Color(0xFFFDE68A),
      title: Color(0xFF92400E),
      pillBg: Color(0xFFFFFFFF),
      pillText: Color(0xFFB45309),
    ),
    CourseColorSpec(
      bg: Color(0xFFF5F3FF),
      border: Color(0xFFDDD6FE),
      title: Color(0xFF5B21B6),
      pillBg: Color(0xFFFFFFFF),
      pillText: Color(0xFF6D28D9),
    ),
    CourseColorSpec(
      bg: Color(0xFFECFEFF),
      border: Color(0xFFA5F3FC),
      title: Color(0xFF155E75),
      pillBg: Color(0xFFFFFFFF),
      pillText: Color(0xFF0E7490),
    ),
  ];

  static const List<CourseColorSpec> _darkPalette = [
    CourseColorSpec(
      bg: Color(0xFF172554),
      border: Color(0xFF1E40AF),
      title: Color(0xFFDBEAFE),
      pillBg: Color(0xFF1E3A8A),
      pillText: Color(0xFF93C5FD),
    ),
    CourseColorSpec(
      bg: Color(0xFF064E3B),
      border: Color(0xFF047857),
      title: Color(0xFFD1FAE5),
      pillBg: Color(0xFF065F46),
      pillText: Color(0xFF6EE7B7),
    ),
    CourseColorSpec(
      bg: Color(0xFF4C0519),
      border: Color(0xFF9F1239),
      title: Color(0xFFFFE4E6),
      pillBg: Color(0xFF881337),
      pillText: Color(0xFFFDA4AF),
    ),
    CourseColorSpec(
      bg: Color(0xFF451A03),
      border: Color(0xFFB45309),
      title: Color(0xFFFEF3C7),
      pillBg: Color(0xFF78350F),
      pillText: Color(0xFFFCD34D),
    ),
    CourseColorSpec(
      bg: Color(0xFF2E1065),
      border: Color(0xFF6D28D9),
      title: Color(0xFFEDE9FE),
      pillBg: Color(0xFF4C1D95),
      pillText: Color(0xFFC4B5FD),
    ),
    CourseColorSpec(
      bg: Color(0xFF083344),
      border: Color(0xFF0E7490),
      title: Color(0xFFCFFAFE),
      pillBg: Color(0xFF155E75),
      pillText: Color(0xFF67E8F9),
    ),
  ];

  static CourseColorSpec colorForCourse(String name, Brightness brightness) {
    final hash = name.codeUnits.fold<int>(0, (a, b) => a * 31 + b).abs();
    final palette = brightness == Brightness.dark ? _darkPalette : _lightPalette;
    return palette[hash % palette.length];
  }
}
