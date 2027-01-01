/// 银川科技学院精确作息时间表
///
/// 规则（无夏/冬令时切换）：
/// - 单节 45 分钟
/// - 上午每小节之间休息 10 分钟（1-2 节: 08:00-09:40）
/// - 上午 2-3 节大课间按教学楼错峰：
///   - A1–A6：休息 20 分钟 → 3-4 节 10:00–11:40
///   - A7–A9 / G1–G2：休息 30 分钟 → 3-4 节 10:10–11:50
/// - 下午/晚上每小节之间休息 5 分钟（一大节 95 分钟）
class PeriodTime {
  final String code;
  final String label;
  final String start;
  final String end;
  final String detail;
  final String tag;

  const PeriodTime({
    required this.code,
    required this.label,
    required this.start,
    required this.end,
    required this.detail,
    this.tag = '',
  });
}

class BellSchedule {
  static const List<String> periodCodes = ['0102', '0304', '0506', '0708', '0910'];
  static const List<String> periodLabels = ['1-2', '3-4', '5-6', '7-8', '9-10'];
  static const List<String> axisLabels = ['08:00', '10:00\n10:10', '14:00', '15:55', '19:00'];

  static final RegExp _staggered30 = RegExp(r'^(A[789]|G[12])', caseSensitive: false);
  static final RegExp _regular20 = RegExp(r'^A[1-6]', caseSensitive: false);

  static PeriodTime forSlot(int periodIndex, [String room = '']) {
    final r = room.trim();
    switch (periodIndex) {
      case 0:
        return const PeriodTime(
          code: '0102',
          label: '1-2',
          start: '08:00',
          end: '09:40',
          detail: '08:00-08:45 / 休10分 / 08:55-09:40',
        );
      case 1:
        if (_staggered30.hasMatch(r)) {
          return const PeriodTime(
            code: '0304',
            label: '3-4',
            start: '10:10',
            end: '11:50',
            detail: '10:10-10:55 / 休10分 / 11:05-11:50',
            tag: '错峰30分',
          );
        }
        return PeriodTime(
          code: '0304',
          label: '3-4',
          start: '10:00',
          end: '11:40',
          detail: '10:00-10:45 / 休10分 / 10:55-11:40',
          tag: _regular20.hasMatch(r) ? '常规20分' : '',
        );
      case 2:
        return const PeriodTime(
          code: '0506',
          label: '5-6',
          start: '14:00',
          end: '15:35',
          detail: '14:00-14:45 / 休5分 / 14:50-15:35',
        );
      case 3:
        return const PeriodTime(
          code: '0708',
          label: '7-8',
          start: '15:55',
          end: '17:30',
          detail: '15:55-16:40 / 休5分 / 16:45-17:30',
        );
      default:
        return const PeriodTime(
          code: '0910',
          label: '9-10',
          start: '19:00',
          end: '20:35',
          detail: '19:00-19:45 / 休5分 / 19:50-20:35',
        );
    }
  }
}
