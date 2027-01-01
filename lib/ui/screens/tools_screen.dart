import 'package:flutter/material.dart';

import '../../core/jw_client.dart';
import '../../core/models.dart';
import '../app_state.dart';

class ToolsScreen extends StatelessWidget {
  final AppState state;
  const ToolsScreen({super.key, required this.state});

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('教务工具箱', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          _toolCard(
            context,
            icon: Icons.rate_review_outlined,
            color: cs.primary,
            title: '一键教学评价',
            subtitle: '自动扫描未评教课程，支持高分防校验 / 满分模式、先保存草稿或直接提交',
            onTap: () => _open(context, _EvalPage(state: state)),
          ),
          _toolCard(
            context,
            icon: Icons.bolt_outlined,
            color: const Color(0xFFD97706),
            title: '选课与抢课助手',
            subtitle: '支持公选、必修、选修、重修等全通道检索与抢课',
            onTap: () => _open(context, _GrabPage(state: state)),
          ),
          _toolCard(
            context,
            icon: Icons.school_outlined,
            color: const Color(0xFF059669),
            title: '未获得学分 / 挂科预警',
            subtitle: '核对尚缺学分与未通过课程，提前规划重修与毕业进度',
            onTap: () => _open(context, _MissingCreditsPage(state: state)),
          ),
          _toolCard(
            context,
            icon: Icons.track_changes_outlined,
            color: const Color(0xFF4F46E5),
            title: '培养方案与毕业进度',
            subtitle: '对照培养方案核对必修、限选、选修学分完成度',
            onTap: () => _open(context, _TrainingPlanPage(state: state)),
          ),
          const SizedBox(height: 8),
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              leading: const Icon(Icons.more_horiz_rounded),
              title: const Text('更多教务服务', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: const Text('公告、实验课表、四六级等低频入口', style: TextStyle(fontSize: 12)),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _miniChip(
                        context,
                        Icons.campaign_outlined,
                        '教务公告',
                        () => _open(context, _GenericTablePage(state: state, title: '教务公告', path: '/ggly/ysgg_query')),
                      ),
                      _miniChip(
                        context,
                        Icons.science_outlined,
                        '实验课表',
                        () => _open(context, _GenericTablePage(state: state, title: '实验课表', path: '/syjx/toXskb.do')),
                      ),
                      _miniChip(
                        context,
                        Icons.card_membership_outlined,
                        '社会考试/四六级',
                        () => _open(context, _GenericTablePage(state: state, title: '社会考试报名', path: '/xsdjks/xsdjks_list')),
                      ),
                      _miniChip(
                        context,
                        Icons.menu_book_outlined,
                        '教材订购',
                        () => _open(context, _GenericTablePage(state: state, title: '教材信息', path: '/xsjc/xsjc')),
                      ),
                      _miniChip(
                        context,
                        Icons.engineering_outlined,
                        '实践选课',
                        () => _open(context, _GenericTablePage(state: state, title: '实践课程', path: '/syjx/findSyYyKc.do', isPost: true)),
                      ),
                      _miniChip(
                        context,
                        Icons.checklist_outlined,
                        '预选课程',
                        () => _open(context, _GenericTablePage(state: state, title: '预选课程', path: '/xkgl/xsyxxk', isPost: true)),
                      ),
                      _miniChip(
                        context,
                        Icons.auto_stories_outlined,
                        '辅修报名',
                        () => _open(context, _GenericTablePage(state: state, title: '辅修报名', path: '/fxgl/fxbmxx', isPost: true)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(subtitle, style: const TextStyle(fontSize: 12.5)),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  Widget _miniChip(BuildContext context, IconData icon, String label, VoidCallback onTap) {
    return ActionChip(
      avatar: Icon(icon, size: 17),
      label: Text(label),
      onPressed: onTap,
    );
  }
}

class _EvalPage extends StatefulWidget {
  final AppState state;
  const _EvalPage({required this.state});
  @override
  State<_EvalPage> createState() => _EvalPageState();
}

class _EvalPageState extends State<_EvalPage> {
  bool _loading = false;
  bool _perfect = false;
  bool _commit = false;
  List<EvalEntry> _entries = const [];
  final List<String> _logs = [];

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _logs.clear();
    });
    try {
      await widget.state.ensureSession();
      final list = await widget.state.client.fetchEvalEntries();
      if (mounted) {
        setState(() {
          _entries = list;
          _logs.add('扫描完成，共发现 ${list.length} 门待评教课程');
        });
      }
    } catch (e) {
      if (mounted) setState(() => _logs.add('扫描失败：$e'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runAll() async {
    if (_entries.isEmpty) return;
    setState(() => _loading = true);
    try {
      await widget.state.ensureSession();
      for (final e in _entries) {
        final res = await widget.state.client.submitEvalEntry(
          e,
          perfect: _perfect,
          commit: _commit,
        );
        if (mounted) setState(() => _logs.add('${e.label} → $res'));
      }
    } catch (e) {
      if (mounted) setState(() => _logs.add('执行中断：$e'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('一键教学评价')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile.adaptive(
            title: const Text('高分防全满分校验（推荐关闭满分）'),
            subtitle: Text(_perfect ? '当前：全部选最高分' : '当前：最后一项选次高分，避开系统全满分拦截'),
            value: _perfect,
            onChanged: (v) => setState(() => _perfect = v),
          ),
          SwitchListTile.adaptive(
            title: const Text('正式提交（关闭则仅保存草稿）'),
            subtitle: const Text('建议首次先保存草稿确认无误后再提交'),
            value: _commit,
            onChanged: (v) => setState(() => _commit = v),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : _scan,
                  icon: const Icon(Icons.search),
                  label: const Text('扫描待评课程'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: (_loading || _entries.isEmpty) ? null : _runAll,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(_commit ? '一键提交' : '一键存草稿'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ..._logs.map((l) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• $l', style: const TextStyle(fontSize: 13)),
              )),
        ],
      ),
    );
  }
}

class _GrabPage extends StatefulWidget {
  final AppState state;
  const _GrabPage({required this.state});
  @override
  State<_GrabPage> createState() => _GrabPageState();
}

class _GrabPageState extends State<_GrabPage> {
  String _typeKey = 'ggxxk';
  final _kwCtrl = TextEditingController();
  bool _loading = false;
  String _status = '可先检测登录状态，再检索当前可选课程';
  List<GrabCourseItem> _items = const [];

  @override
  void dispose() {
    _kwCtrl.dispose();
    super.dispose();
  }

  Future<void> _keepalive() async {
    final ok = await widget.state.client.keepalive();
    if (mounted) {
      setState(() => _status = ok ? '会话保活正常 (${DateTime.now().toIso8601String().substring(11, 19)})' : '会话已失效，请重新登录');
    }
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _status = '正在检索课程...';
    });
    try {
      await widget.state.ensureSession();
      final res = await widget.state.client.searchGrabCourses(
        typeKey: _typeKey,
        keyword: _kwCtrl.text.trim(),
      );
      if (mounted) {
        setState(() {
          _items = res;
          _status = res.isEmpty ? '未检索到可选课程（可能当前不在选课开放时段）' : '共找到 ${res.length} 门可选课程';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _status = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _grab(GrabCourseItem item) async {
    setState(() => _status = '正在尝试选课：${item.name}...');
    try {
      final msg = await widget.state.client.grabCourse(typeKey: _typeKey, jx0404id: item.id);
      if (mounted) setState(() => _status = '${item.name} → $msg');
    } catch (e) {
      if (mounted) setState(() => _status = '选课请求异常：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('选课与抢课助手'),
        actions: [
          TextButton.icon(
            onPressed: _keepalive,
            icon: const Icon(Icons.favorite_outline, size: 18),
            label: const Text('保持在线'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: JwClient.xkTypes.entries
                .map((e) => ChoiceChip(
                      label: Text(e.value),
                      selected: _typeKey == e.key,
                      onSelected: (_) => setState(() => _typeKey = e.key),
                    ))
                .toList(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _kwCtrl,
                  decoration: const InputDecoration(
                    labelText: '课程名称关键词（可留空）',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _loading ? null : _search,
                child: const Text('检索'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(_status, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 13)),
          const SizedBox(height: 10),
          ..._items.map(
            (c) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${c.teacher} · ${c.timeRoom}\n余量：${c.remain}'),
                isThreeLine: true,
                trailing: FilledButton.tonal(
                  onPressed: () => _grab(c),
                  child: const Text('选课'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MissingCreditsPage extends StatefulWidget {
  final AppState state;
  const _MissingCreditsPage({required this.state});
  @override
  State<_MissingCreditsPage> createState() => _MissingCreditsPageState();
}

class _MissingCreditsPageState extends State<_MissingCreditsPage> {
  bool _loading = true;
  List<MissingCreditItem> _items = const [];
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      await widget.state.ensureSession();
      final res = await widget.state.client.fetchMissingCredits();
      if (mounted) setState(() => _items = res);
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _items.fold<double>(0, (a, b) => a + b.credit);
    return Scaffold(
      appBar: AppBar(title: const Text('未获得学分预警')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
              ? Center(child: Text(_err!))
              : _items.isEmpty
                  ? const Center(child: Text('太棒了！当前无未获得学分记录'))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
                            title: Text('共 ${_items.length} 门未获得学分'),
                            subtitle: Text('合计缺口 ${total.toStringAsFixed(1)} 学分'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        ..._items.map(
                          (it) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(it.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text('${it.term} · ${it.attr} · ${it.status}'),
                              trailing: Text('${it.credit} 分', style: const TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ),
                      ],
                    ),
    );
  }
}

class StudentInfoPage extends StatefulWidget {
  final AppState state;
  const StudentInfoPage({super.key, required this.state});
  @override
  State<StudentInfoPage> createState() => _StudentInfoPageState();
}

class _StudentInfoPageState extends State<StudentInfoPage> {
  bool _loading = true;
  bool _mask = true;
  Map<String, String> _info = const {};
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      await widget.state.ensureSession();
      final res = await widget.state.client.fetchStudentInfo(maskSensitive: _mask);
      if (mounted) setState(() => _info = res);
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('学籍信息'),
        actions: [
          IconButton(
            tooltip: _mask ? '显示敏感字段' : '脱敏隐藏',
            icon: Icon(_mask ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () {
              setState(() => _mask = !_mask);
              _load();
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
              ? Center(child: Text(_err!))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: _info.entries
                      .map((e) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(e.key, style: const TextStyle(fontSize: 13)),
                              trailing: Text(e.value, style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ))
                      .toList(),
                ),
    );
  }
}

class _GenericTablePage extends StatefulWidget {
  final AppState state;
  final String title;
  final String path;
  final bool isPost;
  const _GenericTablePage({
    required this.state,
    required this.title,
    required this.path,
    this.isPost = false,
  });
  @override
  State<_GenericTablePage> createState() => _GenericTablePageState();
}

class _GenericTablePageState extends State<_GenericTablePage> {
  bool _loading = true;
  List<List<String>> _rows = const [];
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      await widget.state.ensureSession();
      final res = await widget.state.client.fetchGenericTable(widget.path, isPost: widget.isPost);
      if (mounted) setState(() => _rows = res);
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
              ? Center(child: Text(_err!))
              : _rows.isEmpty
                  ? const Center(child: Text('当前暂无相关数据'))
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _rows.length,
                      itemBuilder: (_, i) {
                        final row = _rows[i];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Text(row.first, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                            subtitle: row.length > 1 ? Text(row.skip(1).join(' · ')) : null,
                          ),
                        );
                      },
                    ),
    );
  }
}

class _TrainingPlanPage extends StatefulWidget {
  final AppState state;
  const _TrainingPlanPage({required this.state});

  @override
  State<_TrainingPlanPage> createState() => _TrainingPlanPageState();
}

class _TrainingPlanPageState extends State<_TrainingPlanPage> {
  bool _loading = true;
  String? _err;
  List<TrainingPlanItem> _plan = const [];
  Set<String> _passedNames = const {};
  String _selectedType = '全部';
  int _statusFilter = 0; // 0 未修/未通过, 1 已通过, 2 全部

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      await widget.state.ensureSession();
      final plan = await widget.state.client.fetchTrainingPlan();
      var grades = widget.state.grades;
      if (grades.isEmpty) {
        grades = await widget.state.client.fetchGrades();
      }
      final passed = <String>{};
      for (final g in grades) {
        if (g.gpa > 0) passed.add(g.name.trim());
      }
      if (mounted) {
        setState(() {
          _plan = plan;
          _passedNames = passed;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final moduleOrder = <String>['必修', '限选', '选修'];
    final allTypes = <String>[
      ...moduleOrder.where((t) => _plan.any((p) => p.type == t)),
      ..._plan
          .map((p) => p.type)
          .where((t) => !moduleOrder.contains(t))
          .toSet(),
    ];

    final totalCredits = _plan.fold<double>(0, (sum, p) => sum + p.credit);
    final earnedCredits = _plan
        .where((p) => _passedNames.contains(p.name.trim()))
        .fold<double>(0, (sum, p) => sum + p.credit);
    final passedCount = _plan.where((p) => _passedNames.contains(p.name.trim())).length;

    final filtered = _plan.where((p) {
      if (_selectedType != '全部' && p.type != _selectedType) return false;
      final isPassed = _passedNames.contains(p.name.trim());
      if (_statusFilter == 0 && isPassed) return false;
      if (_statusFilter == 1 && !isPassed) return false;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('培养方案与毕业进度'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_err!, textAlign: TextAlign.center),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('总体完成度', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                Text(
                                  '已通过 $passedCount / ${_plan.length} 门',
                                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: totalCredits > 0 ? (earnedCredits / totalCredits).clamp(0.0, 1.0) : 0,
                                minHeight: 8,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '已修 ${earnedCredits.toStringAsFixed(1)} / ${totalCredits.toStringAsFixed(1)} 学分 · 还差 ${(totalCredits - earnedCredits).clamp(0, 9999).toStringAsFixed(1)} 学分',
                              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...allTypes.map((tp) {
                      final items = _plan.where((p) => p.type == tp).toList();
                      final modTotal = items.fold<double>(0, (s, p) => s + p.credit);
                      final modEarned = items
                          .where((p) => _passedNames.contains(p.name.trim()))
                          .fold<double>(0, (s, p) => s + p.credit);
                      final gap = (modTotal - modEarned).clamp(0.0, 9999.0);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('$tp（${items.length} 门）', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  Text(
                                    '已得 ${modEarned.toStringAsFixed(1)} / ${modTotal.toStringAsFixed(1)} · 缺 ${gap.toStringAsFixed(1)}',
                                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: modTotal > 0 ? (modEarned / modTotal).clamp(0.0, 1.0) : 0,
                                  minHeight: 6,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in const [(0, '未修/未通过'), (1, '已通过'), (2, '全部')])
                          ChoiceChip(
                            label: Text(entry.$2),
                            selected: _statusFilter == entry.$1,
                            onSelected: (_) => setState(() => _statusFilter = entry.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: ['全部', ...allTypes].map((tp) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(tp),
                              selected: _selectedType == tp,
                              onSelected: (_) => setState(() => _selectedType = tp),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (filtered.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(child: Text('当前筛选下没有课程')),
                      )
                    else
                      ...filtered.map((p) {
                        final ok = _passedNames.contains(p.name.trim());
                        return Card(
                          margin: const EdgeInsets.only(bottom: 6),
                          child: ListTile(
                            dense: true,
                            title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                            subtitle: Text('${p.type} · ${p.credit.toStringAsFixed(1)} 学分 · ${p.code}'),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: ok
                                    ? const Color(0xFF059669).withValues(alpha: 0.14)
                                    : cs.errorContainer.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                ok ? '已通过' : '未修',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: ok ? const Color(0xFF059669) : cs.onErrorContainer,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
    );
  }
}
