import 'dart:convert';
import 'dart:typed_data';

import 'package:charset/charset.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';

import 'jw_parsers.dart';
import 'models.dart';

class JwException implements Exception {
  final String message;
  const JwException(this.message);
  @override
  String toString() => message;
}

class TimetableResult {
  final String term;
  final List<String> availableTerms;
  final List<CourseSlot> slots;
  const TimetableResult({
    required this.term,
    required this.availableTerms,
    required this.slots,
  });
}

class MatrixScheduleItem {
  final String title;
  final int dayIndex;
  final int periodIndex;
  final String content;
  const MatrixScheduleItem({
    required this.title,
    required this.dayIndex,
    required this.periodIndex,
    required this.content,
  });
}

class GrabCourseItem {
  final String id;
  final String name;
  final String teacher;
  final String timeRoom;
  final String remain;
  const GrabCourseItem({
    required this.id,
    required this.name,
    required this.teacher,
    required this.timeRoom,
    required this.remain,
  });
}

class JwClient {
  static const String baseUrl = 'http://jw.ycust.com/yckjxy_jsxsd';

  static const Map<String, String> xkTypes = {
    'ggxxk': '公选课',
    'bxxk': '必修课',
    'xxxk': '选修课',
    'bxqjhxk': '本学期计划选课',
    'knjxk': '跨年级选课',
    'cxxk': '重修选课',
  };

  final CookieJar _cookieJar = CookieJar();
  late final Dio _dio;

  JwClient() {
    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 20),
        responseType: ResponseType.bytes,
        followRedirects: true,
        validateStatus: (s) => s != null && s < 500,
        headers: const {
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
          'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          'Accept-Language': 'zh-CN,zh;q=0.9',
        },
      ),
    );
    _dio.interceptors.add(CookieManager(_cookieJar));
  }

  String _decodeBytes(Uint8List bytes, String? contentType) {
    final ct = (contentType ?? '').toLowerCase();
    if (ct.contains('gbk') || ct.contains('gb2312') || ct.contains('gb18030')) {
      return gbk.decode(bytes);
    }
    try {
      return utf8.decode(bytes);
    } catch (_) {
      return gbk.decode(bytes);
    }
  }

  Future<String> _requestText(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? query,
    Map<String, dynamic>? form,
    String? referer,
    int retries = 2,
  }) async {
    Object? lastErr;
    for (var attempt = 0; attempt <= retries; attempt++) {
      try {
        final resp = await _dio.request<List<int>>(
          path,
          queryParameters: query,
          data: form,
          options: Options(
            method: method,
            contentType: form != null ? Headers.formUrlEncodedContentType : null,
            headers: referer != null ? {'Referer': referer} : null,
          ),
        );
        final bytes = Uint8List.fromList(resp.data ?? const []);
        final ct = resp.headers.value('content-type');
        final text = _decodeBytes(bytes, ct);
        if (resp.statusCode == 502 || resp.statusCode == 503) {
          lastErr = JwException('教务系统网关繁忙 (${resp.statusCode})');
          await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
          continue;
        }
        return text;
      } on DioException catch (e) {
        lastErr = e;
        if (attempt < retries) {
          await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
          continue;
        }
      }
    }
    throw JwException('连接教务系统失败：$lastErr');
  }

  Future<void> clearSession() async {
    await _cookieJar.deleteAll();
  }

  /// 直连登录：GET / 拿 JSESSIONID -> POST /xk/LoginToXk (Base64 uid%%%pwd)
  Future<void> login(String uid, String pwd) async {
    await clearSession();
    await _requestText('/');

    final encoded = '${base64Encode(utf8.encode(uid.trim()))}%%%${base64Encode(utf8.encode(pwd))}';
    final resp = await _dio.post<List<int>>(
      '/xk/LoginToXk',
      data: {'encoded': encoded, 'jzmmid': '1'},
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        followRedirects: false,
        validateStatus: (s) => s != null && s < 500,
        headers: const {'Referer': '$baseUrl/'},
      ),
    );

    if (resp.statusCode == 302) {
      final ok = await isAlive();
      if (ok) return;
    }

    final body = _decodeBytes(
      Uint8List.fromList(resp.data ?? const []),
      resp.headers.value('content-type'),
    );
    final errMatch = RegExp(r'<font[^>]*color=["' "'" r']?red["' "'" r']?[^>]*>(.*?)</font>',
            caseSensitive: false, dotAll: true)
        .firstMatch(body);
    final reason = errMatch != null ? JwParsers.cleanCell(errMatch.group(1)!) : '学号或密码错误，请重试';
    throw JwException(reason.isEmpty ? '登录失败，请检查学号密码或校园网状态' : reason);
  }

  Future<bool> isAlive() async {
    try {
      final html = await _requestText('/framework/xsMain.jsp', retries: 1);
      return html.contains('学生个人中心') || html.contains('xsMain');
    } catch (_) {
      return false;
    }
  }

  /// 6 字节极简保活接口，用于抢课前维持会话
  Future<bool> keepalive() async {
    try {
      final text = await _requestText('/framework/blankPage.jsp', retries: 0);
      return text.length <= 200;
    } catch (_) {
      return false;
    }
  }

  Future<TimetableResult> fetchTimetable({String term = ''}) async {
    final html = await _requestText(
      '/xskb/xskb_list.do',
      query: term.isEmpty ? null : {'xnxq01id': term},
    );
    final detected = JwParsers.detectSelectedTerm(html) ?? term;
    final terms = <String>[];
    final optRe = RegExp(r'<option[^>]*value=["' "'" r']([^"' "'" r']+)["' "'" r'][^>]*>', caseSensitive: false);
    for (final m in optRe.allMatches(html)) {
      final v = m.group(1)!.trim();
      if (RegExp(r'^\d{4}-\d{4}-[12]$').hasMatch(v) && !terms.contains(v)) {
        terms.add(v);
      }
    }
    final slots = JwParsers.parseTimetableHtml(html);
    return TimetableResult(
      term: detected.isEmpty && terms.isNotEmpty ? terms.first : detected,
      availableTerms: terms,
      slots: slots,
    );
  }

  Future<DateTime?> fetchWeek1Monday(String term) async {
    final html = await _requestText(
      '/jxzl/jxzl_query',
      method: 'POST',
      form: {'xnxq01id': term},
    );
    return JwParsers.parseWeek1Monday(html, term);
  }

  Future<List<GradeRecord>> fetchGrades({String term = ''}) async {
    final html = await _requestText(
      '/kscj/cjcx_list',
      method: 'POST',
      form: {
        'kksj': term,
        'kcxz': '',
        'kcmc': '',
        'xsfs': 'all',
      },
    );
    return JwParsers.parseGradesHtml(html);
  }

  Future<List<String>> fetchEmptyRooms({
    required String term,
    required int week,
    required int dayIndex,
    required int periodIndex,
    String building = '',
  }) async {
    final html = await _requestText(
      '/kbcx/kbxx_classroom_ifr',
      method: 'POST',
      form: {
        'xnxqh': term,
        'skyx': '',
        'xqid': '',
        'jzwid': '',
        'zc1': '$week',
        'zc2': '$week',
        'jc1': '',
        'jc2': '',
      },
    );
    return JwParsers.parseEmptyRooms(
      html,
      dayIndex: dayIndex,
      periodIndex: periodIndex,
      buildingFilter: building,
    );
  }

  Future<List<MatrixScheduleItem>> fetchTeacherOrClassSchedule({
    required String term,
    required int week,
    required String query,
    bool isTeacher = true,
    String? mode,
  }) async {
    final m = mode ?? (isTeacher ? 'teacher' : 'class');
    final endpoint = switch (m) {
      'course' => '/kbcx/kbxx_kc_ifr',
      'class' => '/kbcx/kbxx_xzb_ifr',
      _ => '/kbcx/kbxx_teacher_ifr',
    };
    final form = <String, String>{
      'xnxqh': term,
      'skyx': '',
      'zc1': '$week',
      'zc2': '$week',
      'jc1': '',
      'jc2': '',
      if (m == 'course') ...{
        'kkyx': '',
        'zzdKcSX': '',
        'kc': query,
      } else if (m == 'class') ...{
        'skbj': query,
      } else ...{
        'skjs': query,
      },
    };
    final html = await _requestText(endpoint, method: 'POST', form: form);
    final qLower = query.trim().toLowerCase();
    final out = <MatrixScheduleItem>[];
    final trRe = RegExp(r'<tr[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final tdRe = RegExp(r'<t[dh][^>]*>([\s\S]*?)</t[dh]>', caseSensitive: false);
    for (final tr in trRe.allMatches(html)) {
      final tds = tdRe.allMatches(tr.group(1)!).toList();
      if (tds.length < 36) continue;
      final rowTitle = JwParsers.cleanCell(tds[0].group(1)!);
      if (rowTitle.isEmpty ||
          rowTitle.contains('教师') ||
          rowTitle.contains('班级') ||
          rowTitle.contains('课程\\节次') ||
          rowTitle.contains('课程/节次')) {
        continue;
      }
      if (qLower.isNotEmpty && !rowTitle.toLowerCase().contains(qLower)) continue;
      for (var d = 0; d < 7; d++) {
        for (var p = 0; p < 5; p++) {
          final cell = JwParsers.cleanCell(tds[1 + d * 5 + p].group(1)!);
          if (cell.isNotEmpty) {
            out.add(MatrixScheduleItem(
              title: rowTitle,
              dayIndex: d,
              periodIndex: p,
              content: cell,
            ));
          }
        }
      }
      if (out.length >= 60) break;
    }
    return out;
  }

  Future<List<ExamRecord>> fetchExams(String term) async {
    final html = await _requestText(
      '/xsks/xsksap_list',
      method: 'POST',
      form: {'xnxq01id': term, 'xqlb': ''},
    );
    return JwParsers.parseExamsHtml(html);
  }

  Future<List<TrainingPlanItem>> fetchTrainingPlan() async {
    final html = await _requestText('/pyfa/topyfamx');
    final stripped = html
        .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<[^>]+>'), '\x01')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"');
    final cells = stripped
        .split('\x01')
        .map((c) => c.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((c) => c.isNotEmpty)
        .toList();
    final codeRe = RegExp(r'^\d{9}$');
    final out = <TrainingPlanItem>[];
    var i = 0;
    while (i < cells.length) {
      if (codeRe.hasMatch(cells[i])) {
        final code = cells[i];
        final name = i + 1 < cells.length ? cells[i + 1] : '';
        final type = i + 2 < cells.length ? cells[i + 2] : '';
        final credit = i + 3 < cells.length
            ? (double.tryParse(cells[i + 3]) ?? 0.0)
            : 0.0;
        if (name.isNotEmpty) {
          out.add(TrainingPlanItem(
            code: code,
            name: name,
            type: type.isEmpty ? '其他' : type,
            credit: credit,
          ));
        }
        i += 4;
      } else {
        i += 1;
      }
    }
    return out;
  }

  Future<List<MissingCreditItem>> fetchMissingCredits() async {
    final html = await _requestText(
      '/kscj/whdxfcx_list',
      method: 'POST',
      form: {'kksj': '', 'kcxz': '', 'kcmc': ''},
    );
    return JwParsers.parseMissingCreditsHtml(html);
  }

  /// 自动扫描待评教课程列表及表单结构
  Future<List<EvalEntry>> fetchEvalEntries() async {
    final findHtml = await _requestText('/xspj/xspj_find.do');
    final listLinks = JwParsers.extractLinks(findHtml, 'xspj_list.do');
    final entries = <EvalEntry>[];

    for (final listUrl in listLinks) {
      final relList = listUrl.replaceFirst('/yckjxy_jsxsd', '');
      final listHtml = await _requestText(relList);
      final editLinks = JwParsers.extractLinks(listHtml, 'xspj_edit.do');
      for (final editUrl in editLinks) {
        final relEdit = editUrl.replaceFirst('/yckjxy_jsxsd', '');
        final editHtml = await _requestText(relEdit);

        final actionMatch = RegExp(r'<form[^>]*action=["' "'" r']([^"' "'" r']+)["' "'" r']',
                caseSensitive: false)
            .firstMatch(editHtml);
        final saveAction = (actionMatch?.group(1) ?? '/xspj/xspj_save.do')
            .replaceFirst('/yckjxy_jsxsd', '');

        final hiddenFields = <MapEntry<String, String>>[];
        final hiddenRe = RegExp(r'<input[^>]*type=["' "'" r']hidden["' "'" r'][^>]*>',
            caseSensitive: false);
        for (final m in hiddenRe.allMatches(editHtml)) {
          final tag = m.group(0)!;
          final name = RegExp(r'name=["' "'" r']([^"' "'" r']+)["' "'" r']', caseSensitive: false)
              .firstMatch(tag)
              ?.group(1);
          final val = RegExp(r'value=["' "'" r']([^"' "'" r']*)["' "'" r']', caseSensitive: false)
                  .firstMatch(tag)
                  ?.group(1) ??
              '';
          if (name != null) hiddenFields.add(MapEntry(name, JwParsers.unescapeHtml(val)));
        }

        final radioGroups = <String>[];
        final radioOptions = <String, List<String>>{};
        final radioRe = RegExp(r'<input[^>]*type=["' "'" r']radio["' "'" r'][^>]*>',
            caseSensitive: false);
        for (final m in radioRe.allMatches(editHtml)) {
          final tag = m.group(0)!;
          final name = RegExp(r'name=["' "'" r']([^"' "'" r']+)["' "'" r']', caseSensitive: false)
              .firstMatch(tag)
              ?.group(1);
          final val = RegExp(r'value=["' "'" r']([^"' "'" r']*)["' "'" r']', caseSensitive: false)
              .firstMatch(tag)
              ?.group(1);
          if (name != null && val != null) {
            if (!radioGroups.contains(name)) radioGroups.add(name);
            radioOptions.putIfAbsent(name, () => []).add(val);
          }
        }

        final textAreas = <String>[];
        final taRe = RegExp(r'<textarea[^>]*name=["' "'" r']([^"' "'" r']+)["' "'" r']',
            caseSensitive: false);
        for (final m in taRe.allMatches(editHtml)) {
          textAreas.add(m.group(1)!);
        }

        final titleMatch = RegExp(r'课程名称[：:]\s*([^<\n]+)').firstMatch(editHtml);
        final teacherMatch = RegExp(r'授课教师[：:]\s*([^<\n]+)').firstMatch(editHtml);
        final label = [
          if (titleMatch != null) JwParsers.cleanCell(titleMatch.group(1)!),
          if (teacherMatch != null) JwParsers.cleanCell(teacherMatch.group(1)!),
        ].where((s) => s.isNotEmpty).join(' · ');

        entries.add(EvalEntry(
          label: label.isEmpty ? '待评教课程 #${entries.length + 1}' : label,
          editUrl: relEdit,
          saveAction: saveAction,
          hiddenFields: hiddenFields,
          radioGroups: radioGroups,
          radioOptions: radioOptions,
          textAreaNames: textAreas,
        ));
      }
    }
    return entries;
  }

  /// 提交单门评教（high 模式自动在最后一项选次高分以绕过全满分校验）
  Future<String> submitEvalEntry(
    EvalEntry entry, {
    bool perfect = false,
    bool commit = false,
    String comment = '老师授课认真负责，内容清晰，收获很大。',
  }) async {
    final form = <String, String>{};
    for (final kv in entry.hiddenFields) {
      form[kv.key] = kv.value;
    }
    for (var i = 0; i < entry.radioGroups.length; i++) {
      final group = entry.radioGroups[i];
      final opts = entry.radioOptions[group] ?? const [];
      if (opts.isEmpty) continue;
      final isLast = i == entry.radioGroups.length - 1;
      if (!perfect && isLast && opts.length >= 2) {
        form[group] = opts[1];
      } else {
        form[group] = opts[0];
      }
    }
    for (final ta in entry.textAreaNames) {
      form[ta] = comment;
    }
    form['issubmit'] = commit ? '1' : '0';

    final resp = await _requestText(
      entry.saveAction,
      method: 'POST',
      form: form,
      referer: '$baseUrl${entry.editUrl}',
    );
    if (resp.contains('成功') || resp.contains('已保存') || resp.contains('已提交')) {
      return commit ? '已提交' : '已保存草稿';
    }
    return '已发送 (${resp.length}B)';
  }

  Future<Map<String, String>> fetchStudentInfo({bool maskSensitive = true}) async {
    final html = await _requestText('/grxx/xsxx');
    final info = <String, String>{};
    final trRe = RegExp(r'<tr[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final tdRe = RegExp(r'<t[dh][^>]*>([\s\S]*?)</t[dh]>', caseSensitive: false);
    const labelMap = {
      '姓名': '姓名',
      '学号': '学号',
      '性别': '性别',
      '院系': '院系',
      '学院': '院系',
      '专业': '专业',
      '班级': '班级',
      '所在年级': '年级',
      '入学年份': '入学年份',
      '学制': '学制',
      '民族': '民族',
      '身份证号': '身份证号',
      '身份证件号': '身份证号',
      '联系电话': '联系电话',
      '手机号码': '联系电话',
      '本人电话': '联系电话',
    };
    const skipVals = {'原专业', '原年级', '原院系', '原班级', '变动原因', '异动类别', '无'};

    for (final tr in trRe.allMatches(html)) {
      final cells = tdRe.allMatches(tr.group(1)!).map((m) => JwParsers.cleanCell(m.group(1)!)).toList();
      for (var i = 0; i < cells.length; i++) {
        final raw = cells[i];
        // 支持 "院系：xxx" 单格内冒号写法
        final colonIdx = raw.contains('：') ? raw.indexOf('：') : raw.indexOf(':');
        if (colonIdx > 0 && colonIdx < raw.length - 1) {
          final k = raw.substring(0, colonIdx).trim();
          final v = raw.substring(colonIdx + 1).trim();
          final mapped = labelMap[k];
          if (mapped != null && v.isNotEmpty && !skipVals.contains(v)) {
            info.putIfAbsent(mapped, () => _maskIfNeeded(mapped, v, maskSensitive));
            continue;
          }
        }
        final k = raw.replaceAll(RegExp(r'[：:\s]'), '');
        final mapped = labelMap[k];
        if (mapped != null && i + 1 < cells.length) {
          final v = cells[i + 1].trim();
          if (v.isNotEmpty && v != k && !skipVals.contains(v) && !labelMap.containsKey(v.replaceAll(RegExp(r'[：:\s]'), ''))) {
            info.putIfAbsent(mapped, () => _maskIfNeeded(mapped, v, maskSensitive));
          }
        }
      }
    }
    return info;
  }

  String _maskIfNeeded(String key, String value, bool maskSensitive) {
    if (maskSensitive && (key.contains('身份证') || key.contains('电话')) && value.length >= 7) {
      return '${value.substring(0, 3)}****${value.substring(value.length - 4)}';
    }
    return value;
  }

  /// 通用长尾表格读取（实践选课、预选、辅修、实验课表、社会考试、教材、公告）
  Future<List<List<String>>> fetchGenericTable(
    String path, {
    bool isPost = false,
    Map<String, String>? form,
  }) async {
    final html = await _requestText(
      path,
      method: isPost ? 'POST' : 'GET',
      form: form,
    );
    final rows = <List<String>>[];
    final trRe = RegExp(r'<tr[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final tdRe = RegExp(r'<t[dh][^>]*>([\s\S]*?)</t[dh]>', caseSensitive: false);
    for (final tr in trRe.allMatches(html)) {
      final cs = tdRe
          .allMatches(tr.group(1)!)
          .map((m) => JwParsers.cleanCell(m.group(1)!))
          .where((s) => s.isNotEmpty)
          .toList();
      if (cs.length >= 2) rows.add(cs);
      if (rows.length >= 60) break;
    }
    return rows;
  }

  /// 选课轮次检测
  Future<List<String>> fetchGrabWindows() async {
    final html = await _requestText('/xsxk/xklc_list');
    final links = JwParsers.extractLinks(html, 'xklc_view');
    return links.map((u) => u.replaceFirst('/yckjxy_jsxsd', '')).toList();
  }

  /// 进入选课通道并按关键词搜索可选课程
  Future<List<GrabCourseItem>> searchGrabCourses({
    required String typeKey,
    String keyword = '',
  }) async {
    final windows = await fetchGrabWindows();
    if (windows.isEmpty) {
      throw const JwException('当前无开放的选课轮次');
    }
    final viewHtml = await _requestText(windows.first);
    final idxLinks = JwParsers.extractLinks(viewHtml, 'xsxk_index');
    if (idxLinks.isNotEmpty) {
      await _requestText(idxLinks.first.replaceFirst('/yckjxy_jsxsd', ''));
    }

    final comeIn = '/xsxkkc/comeIn${typeKey[0].toUpperCase()}${typeKey.substring(1)}';
    await _requestText(comeIn);

    final listPath = '/xsxkkc/xsxk${typeKey[0].toUpperCase()}${typeKey.substring(1)}';
    final raw = await _requestText(
      listPath,
      method: 'POST',
      form: {
        'sEcho': '1',
        'iColumns': '12',
        'iDisplayStart': '0',
        'iDisplayLength': '30',
        'kcxx': keyword,
      },
    );

    final out = <GrabCourseItem>[];
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final list = decoded['aaData'] as List<dynamic>? ?? const [];
      for (final item in list) {
        if (item is Map<String, dynamic>) {
          out.add(GrabCourseItem(
            id: (item['jx0404id'] ?? '').toString(),
            name: (item['kcmc'] ?? '').toString(),
            teacher: (item['skls'] ?? '').toString(),
            timeRoom: '${item['sksj'] ?? ''} ${item['skdd'] ?? ''}'.trim(),
            remain: (item['syrs'] ?? '').toString(),
          ));
        }
      }
    } catch (_) {
      // 非 JSON 响应说明当前未到该类型选课时间
    }
    return out;
  }

  /// 执行单次抢课提交
  Future<String> grabCourse({
    required String typeKey,
    required String jx0404id,
  }) async {
    final operPath = '/xsxkkc/${typeKey}Oper';
    final resp = await _requestText(
      operPath,
      query: {'jx0404id': jx0404id, 'xkzy': '', 'trjf': ''},
    );
    try {
      final m = jsonDecode(resp) as Map<String, dynamic>;
      final ok = m['success'] == true;
      final msg = (m['message'] ?? '').toString();
      return ok ? '抢课成功：$msg' : '未成功：$msg';
    } catch (_) {
      return resp.length > 120 ? resp.substring(0, 120) : resp;
    }
  }
}
