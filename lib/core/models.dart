class CourseSlot {
  final String name;
  final String meta;
  final String teacher;
  final String room;
  final String weekText;
  final List<int> weeks;
  final int dayIndex; // 0 = 周一 .. 6 = 周日
  final int periodIndex; // 0 = 1-2节 .. 4 = 9-10节

  const CourseSlot({
    required this.name,
    required this.meta,
    required this.teacher,
    required this.room,
    required this.weekText,
    required this.weeks,
    required this.dayIndex,
    required this.periodIndex,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'meta': meta,
        'teacher': teacher,
        'room': room,
        'weekText': weekText,
        'weeks': weeks,
        'dayIndex': dayIndex,
        'periodIndex': periodIndex,
      };

  factory CourseSlot.fromJson(Map<String, dynamic> j) => CourseSlot(
        name: j['name'] as String? ?? '',
        meta: j['meta'] as String? ?? '',
        teacher: j['teacher'] as String? ?? '',
        room: j['room'] as String? ?? '',
        weekText: j['weekText'] as String? ?? '',
        weeks: (j['weeks'] as List<dynamic>? ?? []).map((e) => (e as num).toInt()).toList(),
        dayIndex: (j['dayIndex'] as num?)?.toInt() ?? 0,
        periodIndex: (j['periodIndex'] as num?)?.toInt() ?? 0,
      );
}

class GradeRecord {
  final String term;
  final String code;
  final String name;
  final String score;
  final double credit;
  final double hours;
  final double gpa;
  final String exam;
  final String attr;
  final String mod;

  const GradeRecord({
    required this.term,
    required this.code,
    required this.name,
    required this.score,
    required this.credit,
    required this.hours,
    required this.gpa,
    required this.exam,
    required this.attr,
    required this.mod,
  });

  Map<String, dynamic> toJson() => {
        'term': term,
        'code': code,
        'name': name,
        'score': score,
        'credit': credit,
        'hours': hours,
        'gpa': gpa,
        'exam': exam,
        'attr': attr,
        'mod': mod,
      };

  factory GradeRecord.fromJson(Map<String, dynamic> j) => GradeRecord(
        term: j['term'] as String? ?? '',
        code: j['code'] as String? ?? '',
        name: j['name'] as String? ?? '',
        score: j['score'] as String? ?? '',
        credit: (j['credit'] as num?)?.toDouble() ?? 0,
        hours: (j['hours'] as num?)?.toDouble() ?? 0,
        gpa: (j['gpa'] as num?)?.toDouble() ?? 0,
        exam: j['exam'] as String? ?? '',
        attr: j['attr'] as String? ?? '',
        mod: j['mod'] as String? ?? '',
      );
}

class ExamRecord {
  final String session;
  final String code;
  final String course;
  final String time;
  final String room;
  final String seat;

  const ExamRecord({
    required this.session,
    required this.code,
    required this.course,
    required this.time,
    required this.room,
    required this.seat,
  });
}

class EvalEntry {
  final String label;
  final String editUrl;
  final String saveAction;
  final List<MapEntry<String, String>> hiddenFields;
  final List<String> radioGroups;
  final Map<String, List<String>> radioOptions;
  final List<String> textAreaNames;

  const EvalEntry({
    required this.label,
    required this.editUrl,
    required this.saveAction,
    required this.hiddenFields,
    required this.radioGroups,
    required this.radioOptions,
    required this.textAreaNames,
  });
}

class MissingCreditItem {
  final String term;
  final String name;
  final String code;
  final String attr;
  final double credit;
  final String status;

  const MissingCreditItem({
    required this.term,
    required this.name,
    required this.code,
    required this.attr,
    required this.credit,
    required this.status,
  });
}

class TrainingPlanItem {
  final String code;
  final String name;
  final String type;
  final double credit;

  const TrainingPlanItem({
    required this.code,
    required this.name,
    required this.type,
    required this.credit,
  });
}
