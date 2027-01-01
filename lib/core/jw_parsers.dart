import 'bell_schedule.dart';
import 'models.dart';

class JwParsers {
  static String unescapeHtml(String s) {
    return s
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('\u00a0', ' ');
  }

  static String cleanCell(String htmlStr) {
    var t = htmlStr.replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), '');
    t = t.replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), '');
    t = t.replaceAll(RegExp(r'<[^>]+>'), '');
    t = unescapeHtml(t);
    return t.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static List<int> parseWeekList(String weekStr) {
    if (weekStr.isEmpty) return const [];
    int? parity;
    if (weekStr.contains('单')) {
      parity = 1;
    } else if (weekStr.contains('双')) {
      parity = 0;
    }
    final core = weekStr.replaceAll(RegExp(r'\[[^\]]*\]'), '').replaceAll(RegExp(r'\([^)]*\)'), '').replaceAll('周', '');
    final weeks = <int>{};
    for (final rawPart in core.split(',')) {
      final part = rawPart.trim();
      if (part.isEmpty) continue;
      if (part.contains('-')) {
        final seg = part.split('-');
        final a = int.tryParse(seg[0].trim());
        final b = seg.length > 1 ? int.tryParse(seg[1].trim()) : null;
        if (a != null && b != null) {
          for (var w = a; w <= b; w++) {
            if (parity == null || w % 2 == parity) weeks.add(w);
          }
        }
      } else {
        final w = int.tryParse(part);
        if (w != null && (parity == null || w % 2 == parity)) {
          weeks.add(w);
        }
      }
    }
    final out = weeks.toList()..sort();
    return out;
  }

  static String? detectSelectedTerm(String html) {
    final re = RegExp(
      r'''<option[^>]*selected[^>]*value=["'](\d{4}-\d{4}-\d)["']|<option[^>]*value=["'](\d{4}-\d{4}-\d)["'][^>]*selected''',
      caseSensitive: false,
    );
    final m = re.firstMatch(html);
    return m?.group(1) ?? m?.group(2);
  }

  /// 成绩行列右对齐解析（防止「成绩标志」空列导致整体错位）
  static GradeRecord? alignGradeRow(List<String> cs) {
    if (cs.isEmpty || !RegExp(r'^\d+$').hasMatch(cs[0]) || cs.length < 9) {
      return null;
    }
    String mod, attr, exam, gpaStr, hoursStr, creditStr;
    List<String> head;
    if (cs.length >= 11) {
      mod = cs[cs.length - 1];
      attr = cs[cs.length - 2];
      exam = cs[cs.length - 3];
      gpaStr = cs[cs.length - 4];
      hoursStr = cs[cs.length - 5];
      creditStr = cs[cs.length - 6];
      head = cs.sublist(0, cs.length - 6);
    } else {
      mod = cs.length >= 10 ? cs[cs.length - 1] : '';
      attr = cs.length >= 10 ? cs[cs.length - 2] : '';
      exam = '';
      gpaStr = cs[cs.length - 3];
      hoursStr = cs[cs.length - 4];
      creditStr = cs[cs.length - 5];
      head = cs.sublist(0, cs.length - 5);
    }
    if (head.length < 5) return null;
    return GradeRecord(
      term: head[1],
      code: head[2],
      name: head[3],
      score: head[4],
      credit: double.tryParse(creditStr) ?? 0.0,
      hours: double.tryParse(hoursStr) ?? 0.0,
      gpa: double.tryParse(gpaStr) ?? 0.0,
      exam: exam,
      attr: attr,
      mod: mod,
    );
  }

  static List<GradeRecord> parseGradesHtml(String html) {
    final recs = <GradeRecord>[];
    final trRe = RegExp(r'<tr[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final tdRe = RegExp(r'<t[dh][^>]*>([\s\S]*?)</t[dh]>', caseSensitive: false);
    for (final tr in trRe.allMatches(html)) {
      final cs = tdRe
          .allMatches(tr.group(1)!)
          .map((m) => cleanCell(m.group(1)!))
          .where((c) => c.isNotEmpty)
          .toList();
      final r = alignGradeRow(cs);
      if (r != null) recs.add(r);
    }
    return recs;
  }

  /// 跨学期重修去重：同课号保留最高绩点（同绩点取较新学期）
  static List<GradeRecord> deduplicateGrades(List<GradeRecord> raw) {
    final best = <String, GradeRecord>{};
    for (final r in raw) {
      final prev = best[r.code];
      if (prev == null ||
          r.gpa > prev.gpa ||
          (r.gpa == prev.gpa && r.term.compareTo(prev.term) > 0)) {
        best[r.code] = r;
      }
    }
    final list = best.values.toList();
    list.sort((a, b) {
      final t = b.term.compareTo(a.term);
      return t != 0 ? t : a.name.compareTo(b.name);
    });
    return list;
  }

  static double weightedGpa(List<GradeRecord> grades) {
    double tc = 0, tg = 0;
    for (final g in grades) {
      tc += g.credit;
      tg += g.credit * g.gpa;
    }
    return tc > 0 ? tg / tc : 0.0;
  }

  /// 解析二维课表（优先读取隐藏 class="kbcontent" 提取任课教师、教室与精确周次）
  static List<CourseSlot> parseTimetableHtml(String html) {
    final tbMatch = RegExp(r'<table[^>]*id="kbtable"[^>]*>([\s\S]*?)</table>', caseSensitive: false).firstMatch(html);
    if (tbMatch == null) return const [];
    final trs = RegExp(r'<tr[^>]*>([\s\S]*?)</tr>', caseSensitive: false)
        .allMatches(tbMatch.group(1)!)
        .toList();
    if (trs.length < 2) return const [];

    final slots = <CourseSlot>[];
    final thRe = RegExp(r'<th[^>]*>([\s\S]*?)</th>', caseSensitive: false);
    final tdRe = RegExp(r'<td[^>]*>([\s\S]*?)</td>', caseSensitive: false);
    final kbcRe = RegExp(r'<div[^>]*class="kbcontent"[^>]*>([\s\S]*?)</div>', caseSensitive: false);
    final kbc1Re = RegExp(r'<div[^>]*class="kbcontent1"[^>]*>([\s\S]*?)</div>', caseSensitive: false);

    for (var rowIdx = 1; rowIdx < trs.length; rowIdx++) {
      final trHtml = trs[rowIdx].group(1)!;
      final th = thRe.firstMatch(trHtml);
      final periodLabel = th != null ? cleanCell(th.group(1)!) : '';
      if (periodLabel.contains('备注')) continue;
      final periodIdx = rowIdx - 1;
      if (periodIdx > 4) continue;

      final tds = tdRe.allMatches(trHtml).toList();
      for (var di = 0; di < tds.length && di < 7; di++) {
        final tdHtml = tds[di].group(1)!;
        var divs = kbcRe.allMatches(tdHtml).map((m) => m.group(1)!).where((d) => cleanCell(d).isNotEmpty).toList();
        if (divs.isEmpty) {
          divs = kbc1Re.allMatches(tdHtml).map((m) => m.group(1)!).where((d) => cleanCell(d).isNotEmpty).toList();
        }
        for (final div in divs) {
          for (final ch in div.split(RegExp(r'-{5,}'))) {
            final plain = cleanCell(ch);
            if (plain.isEmpty) continue;
            final tMatch = RegExp(r'''<font[^>]*title=['"]老师['"][^>]*>([\s\S]*?)</font>''', caseSensitive: false).firstMatch(ch);
            final rMatch = RegExp(r'''<font[^>]*title=['"](?:上课地点|教室)['"][^>]*>([\s\S]*?)</font>''', caseSensitive: false).firstMatch(ch);
            final wfMatch = RegExp(r'''<font[^>]*title=['"]周次[^'"]*['"][^>]*>([\s\S]*?)</font>''', caseSensitive: false).firstMatch(ch);
            final wMatch = RegExp(r'(\d[\d,\-]*(?:\((?:全部|单周|双周|单|双)\)))\s*(?:\[[\d\-]+节\])?').firstMatch(plain);

            final teacher = tMatch != null ? cleanCell(tMatch.group(1)!) : '';
            final room = rMatch != null ? cleanCell(rMatch.group(1)!) : '';
            String weekText = '';
            if (wfMatch != null) {
              final wt = cleanCell(wfMatch.group(1)!);
              final m2 = RegExp(r'(\d[\d,\-]*(?:\([^)]+\))?)').firstMatch(wt);
              weekText = m2?.group(1) ?? wt;
            } else if (wMatch != null) {
              weekText = wMatch.group(1)!;
            }

            final firstLine = ch.split(RegExp(r'<br\s*/?>', caseSensitive: false)).first;
            var name = cleanCell(firstLine);
            var meta = '';
            final metaMatch = RegExp(r'(\[\d+\](?:\[[^\]]+\])?)$').firstMatch(name);
            if (metaMatch != null) {
              meta = metaMatch.group(1)!;
              name = name.substring(0, metaMatch.start).trim();
            }
            if (name.isEmpty) continue;

            slots.add(CourseSlot(
              name: name,
              meta: meta,
              teacher: teacher,
              room: room,
              weekText: weekText,
              weeks: parseWeekList(weekText),
              dayIndex: di,
              periodIndex: periodIdx,
            ));
          }
        }
      }
    }
    return slots;
  }

  /// 从教学周历反推第 1 周周一日期
  static DateTime? parseWeek1Monday(String html, String term) {
    final mYr = RegExp(r'(\d{4})-(\d{4})-(\d)').firstMatch(term);
    final startYear = mYr != null
        ? (mYr.group(3) == '1' ? int.parse(mYr.group(1)!) : int.parse(mYr.group(2)!))
        : DateTime.now().year;

    final trRe = RegExp(r'<tr[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final tdRe = RegExp(r'<t[dh][^>]*>([\s\S]*?)</t[dh]>', caseSensitive: false);
    for (final tr in trRe.allMatches(html)) {
      final cs = tdRe.allMatches(tr.group(1)!).map((m) => cleanCell(m.group(1)!)).where((c) => c.isNotEmpty).toList();
      if (cs.isNotEmpty && cs[0] == '1' && cs.length >= 7) {
        for (var idx = 1; idx < cs.length && idx < 8; idx++) {
          final m = RegExp(r'(\d{1,2})月(\d{1,2})日').firstMatch(cs[idx]);
          if (m != null) {
            final d = DateTime(startYear, int.parse(m.group(1)!), int.parse(m.group(2)!));
            return d.subtract(Duration(days: idx - 1));
          }
        }
      }
    }
    return null;
  }

  /// 解析全校教室课表矩阵，返回空闲教室列表
  /// periodIndex: 0..4 单大节；-1 全天无人(1-10节)；-2 上午全空(1-4节)；-3 下午全空(5-8节)
  static List<String> parseEmptyRooms(
    String html, {
    required int dayIndex, // 0..6
    required int periodIndex, // 0..4, -1 all day, -2 morning, -3 afternoon
    String buildingFilter = '',
  }) {
    final free = <String>[];
    final trRe = RegExp(r'<tr[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final tdRe = RegExp(r'<t[dh][^>]*>([\s\S]*?)</t[dh]>', caseSensitive: false);
    final bUpper = buildingFilter.trim().toUpperCase();

    final periodsToCheck = switch (periodIndex) {
      -1 => const [0, 1, 2, 3, 4],
      -2 => const [0, 1],
      -3 => const [2, 3],
      _ => [periodIndex],
    };

    for (final tr in trRe.allMatches(html)) {
      final tds = tdRe.allMatches(tr.group(1)!).toList();
      if (tds.length < 36) continue;
      final room = cleanCell(tds[0].group(1)!);
      if (room.isEmpty || room.contains('教室')) continue;
      if (bUpper.isNotEmpty && !room.toUpperCase().contains(bUpper)) continue;
      final allFree = periodsToCheck.every(
        (p) => cleanCell(tds[1 + dayIndex * 5 + p].group(1)!).isEmpty,
      );
      if (allFree) {
        free.add(room);
      }
    }
    return free;
  }

  static List<ExamRecord> parseExamsHtml(String html) {
    final out = <ExamRecord>[];
    final trRe = RegExp(r'<tr[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final tdRe = RegExp(r'<t[dh][^>]*>([\s\S]*?)</t[dh]>', caseSensitive: false);
    for (final tr in trRe.allMatches(html)) {
      final cs = tdRe.allMatches(tr.group(1)!).map((m) => cleanCell(m.group(1)!)).where((c) => c.isNotEmpty).toList();
      if (cs.length >= 5 && RegExp(r'^\d+$').hasMatch(cs[0])) {
        out.add(ExamRecord(
          session: cs.length > 1 ? cs[1] : '',
          code: cs.length > 2 ? cs[2] : '',
          course: cs.length > 3 ? cs[3] : '',
          time: cs.length > 4 ? cs[4] : '',
          room: cs.length > 5 ? cs[5] : '',
          seat: cs.length > 6 ? cs[6] : '',
        ));
      }
    }
    return out;
  }

  static List<MissingCreditItem> parseMissingCreditsHtml(String html) {
    final uniq = <String, MissingCreditItem>{};
    final trRe = RegExp(r'<tr[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final tdRe = RegExp(r'<t[dh][^>]*>([\s\S]*?)</t[dh]>', caseSensitive: false);
    for (final tr in trRe.allMatches(html)) {
      final cs = tdRe.allMatches(tr.group(1)!).map((m) => cleanCell(m.group(1)!)).where((c) => c.isNotEmpty).toList();
      if (cs.length >= 9 && RegExp(r'^\d+$').hasMatch(cs[0])) {
        uniq.putIfAbsent(
          cs[2],
          () => MissingCreditItem(
            term: cs[1],
            name: cs[2],
            code: cs[3],
            attr: cs[5],
            credit: double.tryParse(cs[6]) ?? 0.0,
            status: cs[8],
          ),
        );
      }
    }
    return uniq.values.toList();
  }

  static List<String> extractLinks(String html, String pattern) {
    final urls = <String>[];
    final re = RegExp('''(?:href|onclick)\\s*=\\s*["']([^"']*$pattern[^"']*)["']''', caseSensitive: false);
    final subRe = RegExp('''(/[^\\s'"()]*?$pattern[^\\s'"()]*)''', caseSensitive: false);
    for (final m in re.allMatches(html)) {
      final raw = unescapeHtml(m.group(1)!);
      final sm = subRe.firstMatch(raw);
      final u = sm?.group(1) ?? raw;
      if (!urls.contains(u)) urls.add(u);
    }
    return urls;
  }

  /// 生成 RFC 5545 .ics 日历文件（自动按教学楼套用 3-4 节错峰时间）
  static String generateIcs({
    required String term,
    required DateTime week1Monday,
    required List<CourseSlot> slots,
  }) {
    String two(int n) => n.toString().padLeft(2, '0');
    String fmt(DateTime d) => '${d.year}${two(d.month)}${two(d.day)}T${two(d.hour)}${two(d.minute)}00';
    final now = DateTime.now().toUtc();
    final stamp = '${now.year}${two(now.month)}${two(now.day)}T${two(now.hour)}${two(now.minute)}${two(now.second)}Z';

    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//ycust-jwxt-app//Schedule//ZH',
      'CALSCALE:GREGORIAN',
      'X-WR-CALNAME:银川科技学院课表 $term',
      'X-WR-TIMEZONE:Asia/Shanghai',
    ];
    var cnt = 0;
    for (final c in slots) {
      final pt = BellSchedule.forSlot(c.periodIndex, c.room);
      final sp = pt.start.split(':').map(int.parse).toList();
      final ep = pt.end.split(':').map(int.parse).toList();
      for (final w in c.weeks) {
        final day = week1Monday.add(Duration(days: (w - 1) * 7 + c.dayIndex));
        final ds = DateTime(day.year, day.month, day.day, sp[0], sp[1]);
        final de = DateTime(day.year, day.month, day.day, ep[0], ep[1]);
        final desc = [
          '第$w周 ${pt.label}节 (${pt.start}-${pt.end})',
          if (c.teacher.isNotEmpty) '教师: ${c.teacher}',
          if (pt.tag.isNotEmpty) pt.tag,
        ].join(' | ');
        lines.addAll([
          'BEGIN:VEVENT',
          'UID:$term-w$w-d${c.dayIndex}-${pt.code}-$cnt@ycust-jwxt-app',
          'DTSTAMP:$stamp',
          'DTSTART;TZID=Asia/Shanghai:${fmt(ds)}',
          'DTEND;TZID=Asia/Shanghai:${fmt(de)}',
          'SUMMARY:${c.name}',
          'LOCATION:${c.room}',
          'DESCRIPTION:$desc',
          'END:VEVENT',
        ]);
        cnt++;
      }
    }
    lines.add('END:VCALENDAR');
    return '${lines.join('\r\n')}\r\n';
  }
}
