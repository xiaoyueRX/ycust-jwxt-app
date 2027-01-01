import 'package:flutter/material.dart';

import '../../core/jw_parsers.dart';
import '../../core/models.dart';
import '../app_state.dart';

class GradesScreen extends StatefulWidget {
  final AppState state;
  const GradesScreen({super.key, required this.state});

  @override
  State<GradesScreen> createState() => _GradesScreenState();
}

class _GradesScreenState extends State<GradesScreen> {
  String _selectedTerm = '全部';
  bool _dedup = true;
  bool _checking = false;

  Future<void> _watchGrades() async {
    setState(() => _checking = true);
    try {
      final newOnes = await widget.state.checkNewGrades();
      if (!mounted) return;
      final msg = newOnes.isEmpty
          ? '已刷新，暂无新出成绩'
          : '发现 ${newOnes.length} 门新成绩：${newOnes.map((e) => '${e.name}(${e.score})').join('、')}';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('查询失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final raw = widget.state.grades;
    final terms = <String>['全部', ...{for (final g in raw) if (g.term.isNotEmpty) g.term}];
    final filteredRaw = _selectedTerm == '全部'
        ? raw
        : raw.where((g) => g.term == _selectedTerm).toList();
    final displayList = _dedup ? JwParsers.deduplicateGrades(filteredRaw) : filteredRaw;

    final gpa = JwParsers.weightedGpa(displayList);
    final totalCredit = displayList.fold<double>(0, (a, b) => a + b.credit);

    return Scaffold(
      appBar: AppBar(
        title: const Text('成绩与绩点', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: '蹲新成绩',
            icon: _checking
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.notifications_active_outlined),
            onPressed: _checking ? null : _watchGrades,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _watchGrades,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            // GPA Hero 卡
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [cs.primary, cs.primary.withValues(alpha: 0.8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _selectedTerm == '全部' ? '总加权平均绩点' : '$_selectedTerm 绩点',
                        style: TextStyle(color: cs.onPrimary.withValues(alpha: 0.85), fontSize: 13),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: cs.onPrimary.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _dedup ? '已去重重修取最高' : '原始全部记录',
                          style: TextStyle(color: cs.onPrimary, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        gpa.toStringAsFixed(3),
                        style: TextStyle(
                          color: cs.onPrimary,
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          '${displayList.length} 门课程 · ${totalCredit.toStringAsFixed(1)} 学分',
                          style: TextStyle(color: cs.onPrimary.withValues(alpha: 0.9), fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 重修去重开关
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: const Text('跨学期重修/补考去重（按最高绩点）', style: TextStyle(fontSize: 14)),
              value: _dedup,
              onChanged: (v) => setState(() => _dedup = v),
            ),

            // 学期筛选
            if (terms.length > 1)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: terms.map((t) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(t),
                        selected: _selectedTerm == t,
                        onSelected: (_) => setState(() => _selectedTerm = t),
                      ),
                    );
                  }).toList(),
                ),
              ),

            if (displayList.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: Center(child: Text('暂无成绩记录，下拉刷新或点击右上角蹲新成绩')),
              )
            else
              ...displayList.map((g) => _gradeTile(context, g)),
          ],
        ),
      ),
    );
  }

  Widget _gradeTile(BuildContext context, GradeRecord g) {
    final cs = Theme.of(context).colorScheme;
    final numScore = double.tryParse(g.score);
    final isFail = (numScore != null && numScore < 60) || g.score.contains('不及格');

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${g.term} · ${g.credit.toStringAsFixed(1)}学分 · 绩点 ${g.gpa.toStringAsFixed(2)}'
            '${g.attr.isNotEmpty ? ' · ${g.attr}' : ''}',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isFail
                ? cs.errorContainer
                : cs.primaryContainer.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            g.score,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: isFail ? cs.onErrorContainer : cs.onPrimaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}
