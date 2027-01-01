import 'package:flutter/material.dart';

import '../../core/bell_schedule.dart';
import '../../core/jw_client.dart';
import '../../core/models.dart';
import '../app_state.dart';

class QueryScreen extends StatefulWidget {
  final AppState state;
  const QueryScreen({super.key, required this.state});

  @override
  State<QueryScreen> createState() => _QueryScreenState();
}

class _QueryScreenState extends State<QueryScreen> {
  int _tab = 0; // 0 空教室, 1 考试, 2 蹭课, 3 作息

  int _roomWeek = 1;
  int _roomDay = DateTime.now().weekday - 1;
  int _roomPeriod = 0; // 0..4, -1 全天无人, -2 上午全空, -3 下午全空
  String _building = '';
  bool _loadingRooms = false;
  List<String> _freeRooms = const [];
  String? _roomErr;

  bool _loadingExams = false;
  List<ExamRecord> _exams = const [];
  String? _examErr;

  int _matrixMode = 0; // 0 教师, 1 班级, 2 课程
  bool _matrixSearched = false;
  final _searchCtrl = TextEditingController();
  bool _loadingMatrix = false;
  List<MatrixScheduleItem> _matrixItems = const [];
  String? _matrixErr;

  static const _days = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  static const _buildings = [
    '',
    'A1',
    'A2',
    'A3',
    'A4',
    'A5',
    'A6',
    'A7',
    'A8',
    'A9',
    'G1',
    'G2',
  ];

  static const List<({int value, String label})> _periodOptions = [
    (value: -1, label: '全天无人 (1-10节)'),
    (value: -2, label: '上午全空 (1-4节)'),
    (value: -3, label: '下午全空 (5-8节)'),
    (value: 0, label: '第 1-2 节'),
    (value: 1, label: '第 3-4 节'),
    (value: 2, label: '第 5-6 节'),
    (value: 3, label: '第 7-8 节'),
    (value: 4, label: '第 9-10 节'),
  ];

  @override
  void initState() {
    super.initState();
    _roomWeek = widget.state.currentWeek;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _queryRooms() async {
    setState(() {
      _loadingRooms = true;
      _roomErr = null;
    });
    try {
      await widget.state.ensureSession();
      final term = widget.state.term.isEmpty ? '2026-2027-1' : widget.state.term;
      final res = await widget.state.client.fetchEmptyRooms(
        term: term,
        week: _roomWeek,
        dayIndex: _roomDay,
        periodIndex: _roomPeriod,
        building: _building,
      );
      if (mounted) setState(() => _freeRooms = res);
    } catch (e) {
      if (mounted) setState(() => _roomErr = e.toString());
    } finally {
      if (mounted) setState(() => _loadingRooms = false);
    }
  }

  Future<void> _queryExams() async {
    setState(() {
      _loadingExams = true;
      _examErr = null;
    });
    try {
      await widget.state.ensureSession();
      final term = widget.state.term.isEmpty ? '2026-2027-1' : widget.state.term;
      final res = await widget.state.client.fetchExams(term);
      if (mounted) setState(() => _exams = res);
    } catch (e) {
      if (mounted) setState(() => _examErr = e.toString());
    } finally {
      if (mounted) setState(() => _loadingExams = false);
    }
  }

  Future<void> _queryMatrix() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) {
      final hint = switch (_matrixMode) {
        1 => '请输入班级名称关键词',
        2 => '请输入课程名称关键词',
        _ => '请输入教师姓名关键词',
      };
      setState(() => _matrixErr = hint);
      return;
    }
    setState(() {
      _loadingMatrix = true;
      _matrixErr = null;
      _matrixSearched = true;
    });
    try {
      await widget.state.ensureSession();
      final term = widget.state.term.isEmpty ? '2026-2027-1' : widget.state.term;
      final modeStr = switch (_matrixMode) {
        1 => 'class',
        2 => 'course',
        _ => 'teacher',
      };
      final res = await widget.state.client.fetchTeacherOrClassSchedule(
        term: term,
        week: _roomWeek,
        query: q,
        mode: modeStr,
      );
      if (mounted) setState(() => _matrixItems = res);
    } catch (e) {
      if (mounted) setState(() => _matrixErr = e.toString());
    } finally {
      if (mounted) setState(() => _loadingMatrix = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('校园查询', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 0, label: Text('空教室', maxLines: 1)),
                  ButtonSegment(value: 1, label: Text('考试', maxLines: 1)),
                  ButtonSegment(value: 2, label: Text('蹭课', maxLines: 1)),
                  ButtonSegment(value: 3, label: Text('作息', maxLines: 1)),
                ],
                selected: {_tab},
                onSelectionChanged: (s) {
                  setState(() => _tab = s.first);
                  if (s.first == 1 && _exams.isEmpty) _queryExams();
                },
              ),
            ),
          ),
          Expanded(
            child: switch (_tab) {
              0 => _buildEmptyRooms(),
              1 => _buildExams(),
              2 => _buildMatrixSearch(),
              _ => _buildBellScheduleInfo(),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyRooms() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _roomWeek,
                        decoration: const InputDecoration(labelText: '周次', isDense: true),
                        items: List.generate(
                          20,
                          (i) => DropdownMenuItem(value: i + 1, child: Text('第 ${i + 1} 周')),
                        ),
                        onChanged: (v) => setState(() => _roomWeek = v ?? 1),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _roomDay,
                        decoration: const InputDecoration(labelText: '星期', isDense: true),
                        items: List.generate(
                          7,
                          (i) => DropdownMenuItem(value: i, child: Text(_days[i])),
                        ),
                        onChanged: (v) => setState(() => _roomDay = v ?? 0),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<int>(
                        initialValue: _roomPeriod,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: '时段 / 节次', isDense: true),
                        items: _periodOptions
                            .map((o) => DropdownMenuItem(
                                  value: o.value,
                                  child: Text(o.label, overflow: TextOverflow.ellipsis),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _roomPeriod = v ?? 0),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        initialValue: _building,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: '教学楼', isDense: true),
                        items: _buildings
                            .map((b) => DropdownMenuItem(
                                  value: b,
                                  child: Text(b.isEmpty ? '全部教学楼' : '$b 楼'),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _building = v ?? ''),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _loadingRooms ? null : _queryRooms,
                    icon: const Icon(Icons.search),
                    label: Text(_loadingRooms ? '正在实时查询...' : '查询空教室'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_roomErr != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_roomErr!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        if (_freeRooms.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text(
              '共找到 ${_freeRooms.length} 间${_roomPeriod == -1 ? "全天无人" : "空闲"}教室',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _freeRooms
                .map((r) => Chip(label: Text(r, style: const TextStyle(fontWeight: FontWeight.w600))))
                .toList(),
          ),
        ],
      ],
    );
  }

  Widget _buildExams() {
    if (_loadingExams) return const Center(child: CircularProgressIndicator());
    if (_examErr != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_examErr!),
            const SizedBox(height: 8),
            FilledButton(onPressed: _queryExams, child: const Text('重试')),
          ],
        ),
      );
    }
    if (_exams.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('当前学期暂无已公布的考试安排'),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _queryExams,
              icon: const Icon(Icons.refresh),
              label: const Text('重新查询'),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _exams.length,
      itemBuilder: (_, i) {
        final e = _exams[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            title: Text(e.course, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${e.time}\n考场：${e.room}  座位：${e.seat}'),
            isThreeLine: true,
          ),
        );
      },
    );
  }

  Widget _buildMatrixSearch() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('查教师课表'),
                        selected: _matrixMode == 0,
                        onSelected: (_) => setState(() => _matrixMode = 0),
                      ),
                      ChoiceChip(
                        label: const Text('查班级课表'),
                        selected: _matrixMode == 1,
                        onSelected: (_) => setState(() => _matrixMode = 1),
                      ),
                      ChoiceChip(
                        label: const Text('查课程课表'),
                        selected: _matrixMode == 2,
                        onSelected: (_) => setState(() => _matrixMode = 2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    IconButton.outlined(
                      tooltip: '上一周',
                      onPressed: _roomWeek > 1 ? () => setState(() => _roomWeek--) : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _roomWeek,
                        decoration: const InputDecoration(
                          labelText: '查询周次',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: List.generate(
                          20,
                          (i) => DropdownMenuItem(value: i + 1, child: Text('第 ${i + 1} 周')),
                        ),
                        onChanged: (v) {
                          if (v != null) setState(() => _roomWeek = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: '下一周',
                      onPressed: _roomWeek < 20 ? () => setState(() => _roomWeek++) : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    labelText: _matrixMode == 0 ? '教师姓名关键词' : (_matrixMode == 1 ? '班级名称关键词' : '课程名称关键词'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _queryMatrix(),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _loadingMatrix ? null : _queryMatrix,
                    child: Text(_loadingMatrix ? '查询中...' : '查询第 $_roomWeek 周课表'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_matrixErr != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_matrixErr!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        const SizedBox(height: 10),
        if (_matrixSearched && !_loadingMatrix && _matrixErr == null && _matrixItems.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: Text('该周次下未查到相关课表，可换个周次或关键词试试')),
          ),
        ..._matrixItems.map(
          (m) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(
                '${m.title} · ${_days[m.dayIndex]} 第${BellSchedule.periodLabels[m.periodIndex]}节',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              subtitle: Text(m.content),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBellScheduleInfo() {
    final rows = [
      ('第 1–2 节', '08:00–09:40', '08:00-08:45 / 休10分 / 08:55-09:40'),
      ('第 3–4 节（A1–A6）', '10:00–11:40', '10:00-10:45 / 休10分 / 10:55-11:40'),
      ('第 3–4 节（A7–A9 / G1–G2）', '10:10–11:50', '10:10-10:55 / 休10分 / 11:05-11:50'),
      ('第 5–6 节', '14:00–15:35', '14:00-14:45 / 休5分 / 14:50-15:35'),
      ('第 7–8 节', '15:55–17:30', '15:55-16:40 / 休5分 / 16:45-17:30'),
      ('第 9–10 节', '19:00–20:35', '19:00-19:45 / 休5分 / 19:50-20:35'),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text('当前学期：${widget.state.term.isEmpty ? "未同步" : widget.state.term}'),
            subtitle: Text(
              widget.state.week1Monday != null
                  ? '第 1 周周一：${widget.state.week1Monday!.toIso8601String().substring(0, 10)}（当前第 ${widget.state.currentWeek} 周）'
                  : '刷新课表后自动同步校历第 1 周日期',
            ),
          ),
        ),
        const SizedBox(height: 8),
        ...rows.map(
          (r) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(r.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(r.$3),
              trailing: Text(
                r.$2,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
