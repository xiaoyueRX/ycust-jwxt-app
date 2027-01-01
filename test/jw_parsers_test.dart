import 'package:flutter_test/flutter_test.dart';
import 'package:ycust_jwxt_app/core/bell_schedule.dart';
import 'package:ycust_jwxt_app/core/jw_parsers.dart';
import 'package:ycust_jwxt_app/core/models.dart';

void main() {
  group('BellSchedule staggered 3-4 periods', () {
    test('A1-A6 uses 20m break -> 10:00-11:40', () {
      final pt = BellSchedule.forSlot(1, 'A2-210');
      expect(pt.start, '10:00');
      expect(pt.end, '11:40');
      expect(pt.tag, '常规20分');
    });

    test('A7-A9 and J1-J2 use 30m break -> 10:10-11:50', () {
      for (final room in ['A7-101', 'A8-505', 'A9-409', 'J1-201', 'J2-305']) {
        final pt = BellSchedule.forSlot(1, room);
        expect(pt.start, '10:10', reason: room);
        expect(pt.end, '11:50', reason: room);
        expect(pt.tag, '错峰30分', reason: room);
      }
    });

    test('morning vs afternoon intra-block breaks', () {
      expect(BellSchedule.forSlot(0, 'A8-505').start, '08:00');
      expect(BellSchedule.forSlot(0, 'A8-505').end, '09:40');
      expect(BellSchedule.forSlot(2, 'A4-501').start, '14:00');
      expect(BellSchedule.forSlot(2, 'A4-501').end, '15:35');
      expect(BellSchedule.forSlot(3, 'A4-501').start, '15:55');
      expect(BellSchedule.forSlot(3, 'A4-501').end, '17:30');
      expect(BellSchedule.forSlot(4, 'A4-501').start, '19:00');
      expect(BellSchedule.forSlot(4, 'A4-501').end, '20:35');
    });
  });

  group('JwParsers', () {
    test('parseWeekList handles ranges, single weeks, odd/even', () {
      expect(JwParsers.parseWeekList('1,4-5,7-9(全部)[01-02节]'), [1, 4, 5, 7, 8, 9]);
      expect(JwParsers.parseWeekList('1-6(单周)'), [1, 3, 5]);
      expect(JwParsers.parseWeekList('1-6(双周)'), [2, 4, 6]);
    });

    test('deduplicateGrades keeps highest GPA across retakes', () {
      const g1 = GradeRecord(
        term: '2024-2025-1',
        code: 'CS101',
        name: '高等数学',
        score: '50',
        credit: 4.0,
        hours: 64,
        gpa: 0.0,
        exam: '正常考试',
        attr: '必修',
        mod: '通识',
      );
      const g2 = GradeRecord(
        term: '2024-2025-2',
        code: 'CS101',
        name: '高等数学',
        score: '82',
        credit: 4.0,
        hours: 64,
        gpa: 3.2,
        exam: '重修',
        attr: '必修',
        mod: '通识',
      );
      final dedup = JwParsers.deduplicateGrades([g1, g2]);
      expect(dedup.length, 1);
      expect(dedup.first.score, '82');
      expect(JwParsers.weightedGpa(dedup), closeTo(3.2, 0.001));
    });

    test('generateIcs applies staggered building start/end times', () {
      const s1 = CourseSlot(
        name: '形势与政策',
        meta: '',
        teacher: '潘老师',
        room: 'A2-210',
        weekText: '1(周)',
        weeks: [1],
        dayIndex: 0,
        periodIndex: 1,
      );
      const s2 = CourseSlot(
        name: '电气设备监测与故障诊断技术',
        meta: '',
        teacher: '汪老师',
        room: 'A9-409',
        weekText: '1(周)',
        weeks: [1],
        dayIndex: 1,
        periodIndex: 1,
      );
      final ics = JwParsers.generateIcs(
        term: '2026-2027-1',
        week1Monday: DateTime(2026, 8, 31),
        slots: const [s1, s2],
      );
      expect(ics, contains('DTSTART;TZID=Asia/Shanghai:20260831T100000'));
      expect(ics, contains('DTEND;TZID=Asia/Shanghai:20260831T114000'));
      expect(ics, contains('DTSTART;TZID=Asia/Shanghai:20260901T101000'));
      expect(ics, contains('DTEND;TZID=Asia/Shanghai:20260901T115000'));
    });

    test('parseEmptyRooms supports all-day, morning, afternoon & G1/G2', () {
      String makeRow(String room, Set<int> busyDay0Periods) {
        final tds = <String>['<td>$room</td>'];
        for (var d = 0; d < 7; d++) {
          for (var p = 0; p < 5; p++) {
            final busy = d == 0 && busyDay0Periods.contains(p);
            tds.add(busy ? '<td>高数</td>' : '<td>&nbsp;</td>');
          }
        }
        return '<tr>${tds.join()}</tr>';
      }

      final html = '<table>'
          '${makeRow('G1-201', {})}'
          '${makeRow('G2-305', {2})}'
          '${makeRow('A8-505', {0})}'
          '</table>';

      expect(JwParsers.parseEmptyRooms(html, dayIndex: 0, periodIndex: -1), ['G1-201']);
      expect(JwParsers.parseEmptyRooms(html, dayIndex: 0, periodIndex: -2, buildingFilter: 'G'), ['G1-201', 'G2-305']);
      expect(JwParsers.parseEmptyRooms(html, dayIndex: 0, periodIndex: -3), ['G1-201', 'A8-505']);
    });
  });
}
