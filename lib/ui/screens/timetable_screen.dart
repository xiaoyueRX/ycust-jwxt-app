import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/bell_schedule.dart';
import '../../core/jw_parsers.dart';
import '../../core/models.dart';
import '../app_state.dart';
import '../theme.dart';
import 'appearance_screen.dart';

class TimetableScreen extends StatefulWidget {
  final AppState state;
  const TimetableScreen({super.key, required this.state});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  int _selectedWeek = 1;
  bool _dayView = false;
  bool _showWeekend = false;
  int _selectedDayIndex = DateTime.now().weekday - 1;
  bool _weekInitialized = false;

  static const _dayNames = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_weekInitialized) {
      _selectedWeek = widget.state.currentWeek;
      _weekInitialized = true;
    }
  }

  List<CourseSlot> _slotsForWeek(int week) {
    return widget.state.slots.where((s) => s.weeks.isEmpty || s.weeks.contains(week)).toList();
  }

  DateTime? _dateFor(int week, int dayIdx) {
    final w1 = widget.state.week1Monday;
    if (w1 == null) return null;
    return w1.add(Duration(days: (week - 1) * 7 + dayIdx));
  }

  CourseSlot? _findNextTodayClass() {
    final now = DateTime.now();
    final todayIdx = now.weekday - 1;
    final todaySlots = _slotsForWeek(widget.state.currentWeek)
        .where((s) => s.dayIndex == todayIdx)
        .toList()
      ..sort((a, b) => a.periodIndex.compareTo(b.periodIndex));
    final nowMin = now.hour * 60 + now.minute;
    for (final s in todaySlots) {
      final pt = BellSchedule.forSlot(s.periodIndex, s.room);
      final ep = pt.end.split(':').map(int.parse).toList();
      if (ep[0] * 60 + ep[1] > nowMin) return s;
    }
    return null;
  }

  Future<void> _exportIcs() async {
    final slots = widget.state.slots;
    if (slots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('当前没有可导出的课程数据')),
      );
      return;
    }
    final w1 = widget.state.week1Monday ?? DateTime.now();
    final ics = JwParsers.generateIcs(
      term: widget.state.term.isEmpty ? 'current' : widget.state.term,
      week1Monday: w1,
      slots: slots,
    );
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/ycust_schedule_${widget.state.term}.ics');
    await file.writeAsString(ics);
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'text/calendar')],
      subject: '银川科技学院课表 ${widget.state.term}',
    );
  }

  void _showCourseDetail(CourseSlot slot) {
    final pt = BellSchedule.forSlot(slot.periodIndex, slot.room);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final currentOverride = widget.state.appearance.courseColors[slot.name];
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                slot.name,
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              _detailRow(Icons.meeting_room_outlined, '上课地点', slot.room.isEmpty ? '未安排' : slot.room),
              _detailRow(
                Icons.schedule_outlined,
                '上课时间',
                '${_dayNames[slot.dayIndex]} 第${pt.label}节  ${pt.start}–${pt.end}'
                    '${pt.tag.isNotEmpty ? '（${pt.tag}）' : ''}',
              ),
              _detailRow(Icons.timer_outlined, '小节拆分', pt.detail),
              _detailRow(Icons.person_outline, '授课教师', slot.teacher.isEmpty ? '未知' : slot.teacher),
              _detailRow(Icons.date_range_outlined, '上课周次', slot.weekText.isEmpty ? '全学期' : slot.weekText),
              if (slot.meta.isNotEmpty) _detailRow(Icons.info_outline, '备注', slot.meta),
              const SizedBox(height: 14),
              const Text('自定义本课程卡片颜色', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    label: const Text('自动', style: TextStyle(fontSize: 12)),
                    onPressed: () {
                      widget.state.setCourseColor(slot.name, null);
                      Navigator.pop(ctx);
                    },
                  ),
                  ...AppTheme.customCourseSwatches.map((val) {
                    final sel = currentOverride == val;
                    return GestureDetector(
                      onTap: () {
                        widget.state.setCourseColor(slot.name, val);
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Color(val),
                          shape: BoxShape.circle,
                          border: sel
                              ? Border.all(color: Theme.of(ctx).colorScheme.onSurface, width: 2.5)
                              : null,
                        ),
                        child: sel ? const Icon(Icons.check, color: Colors.white, size: 16) : null,
                      ),
                    );
                  }),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _detailRow(IconData icon, String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          SizedBox(
            width: 72,
            child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final cfg = widget.state.appearance;
    final hasBg = cfg.bgImagePath != null && File(cfg.bgImagePath!).existsSync();
    final weekSlots = _slotsForWeek(_selectedWeek);
    final nextClass = _findNextTodayClass();
    final daysCount = _showWeekend ? 7 : 5;
    final today = DateTime.now();

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (hasBg) TimetableBackgroundLayer(cfg: cfg, brightness: brightness),
          SafeArea(
            child: Column(
              children: [
                // 顶部紧凑控制栏（永不溢出）
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left, size: 22),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: _selectedWeek > 1 ? () => setState(() => _selectedWeek--) : null,
                      ),
                      GestureDetector(
                        onTap: _pickWeekOrTerm,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '第$_selectedWeek周',
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                            ),
                            const Icon(Icons.arrow_drop_down, size: 18),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right, size: 22),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: _selectedWeek < 20 ? () => setState(() => _selectedWeek++) : null,
                      ),
                      if (_selectedWeek != widget.state.currentWeek)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => setState(() => _selectedWeek = widget.state.currentWeek),
                          child: const Text('本周', style: TextStyle(fontSize: 12)),
                        ),
                      const Spacer(),
                      FilterChip(
                        label: Text(_dayView ? '周' : '日', style: const TextStyle(fontSize: 12)),
                        selected: _dayView,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        onSelected: (v) => setState(() => _dayView = v),
                      ),
                      const SizedBox(width: 4),
                      if (!_dayView)
                        FilterChip(
                          label: Text(_showWeekend ? '7天' : '5天', style: const TextStyle(fontSize: 12)),
                          selected: _showWeekend,
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          onSelected: (v) => setState(() => _showWeekend = v),
                        ),
                      PopupMenuButton<String>(
                        icon: widget.state.busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.more_vert, size: 21),
                        onSelected: (v) {
                          switch (v) {
                            case 'refresh':
                              widget.state.refreshAll();
                            case 'ics':
                              _exportIcs();
                            case 'appearance':
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => AppearanceScreen(state: widget.state),
                                ),
                              );
                            case 'widget':
                              widget.state.syncHomeWidget();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('已刷新桌面课表小组件')),
                              );
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'refresh', child: Text('刷新课表与成绩')),
                          PopupMenuItem(value: 'appearance', child: Text('自定义背景/颜色/透明度')),
                          PopupMenuItem(value: 'ics', child: Text('导出 .ics 日历文件')),
                          PopupMenuItem(value: 'widget', child: Text('刷新桌面小组件')),
                        ],
                      ),
                    ],
                  ),
                ),

                // 下一节课横幅
                if (nextClass != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _showCourseDetail(nextClass),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer.withValues(alpha: cfg.cardOpacity * 0.7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              BellSchedule.forSlot(nextClass.periodIndex, nextClass.room).start,
                              style: TextStyle(fontWeight: FontWeight.w700, color: cs.primary),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                nextClass.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              nextClass.room,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: cs.primary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                Expanded(
                  child: _dayView
                      ? _buildDayView(weekSlots)
                      : _buildWeekGrid(weekSlots, daysCount, today),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeekGrid(List<CourseSlot> weekSlots, int daysCount, DateTime today) {
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final monthDate = _dateFor(_selectedWeek, 0);
    final monthLabel = monthDate != null ? '${monthDate.month}月' : '';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 6, 6),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                child: Text(
                  monthLabel,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant),
                ),
              ),
              for (var d = 0; d < daysCount; d++)
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final dt = _dateFor(_selectedWeek, d);
                      final isToday = dt != null &&
                          dt.year == today.year &&
                          dt.month == today.month &&
                          dt.day == today.day;
                      return Column(
                        children: [
                          Text(
                            _dayNames[d].substring(1),
                            style: TextStyle(
                              fontSize: 11,
                              color: isToday ? cs.primary : cs.onSurfaceVariant,
                              fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isToday ? cs.primary : Colors.transparent,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              dt != null ? '${dt.day}' : '${d + 1}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isToday ? cs.onPrimary : cs.onSurface,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.4)),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(4, 6, 6, 16),
            child: Column(
              children: [
                for (var p = 0; p < 5; p++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 36,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${p * 2 + 1}',
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  BellSchedule.axisLabels[p],
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 9,
                                    height: 1.15,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  '${p * 2 + 2}',
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                          for (var d = 0; d < daysCount; d++)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 2),
                                child: _buildCell(weekSlots, d, p, brightness),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCell(List<CourseSlot> weekSlots, int dayIndex, int periodIndex, Brightness brightness) {
    final matches = weekSlots
        .where((s) => s.dayIndex == dayIndex && s.periodIndex == periodIndex)
        .toList();
    if (matches.isEmpty) {
      return const SizedBox(height: 112);
    }
    final slot = matches.first;
    final cfg = widget.state.appearance;
    final spec = AppTheme.colorForCourse(slot.name, brightness, cfg);
    final pt = BellSchedule.forSlot(periodIndex, slot.room);

    return InkWell(
      borderRadius: BorderRadius.circular(cfg.cardRadius),
      onTap: () => _showCourseDetail(slot),
      child: Container(
        constraints: const BoxConstraints(minHeight: 112),
        padding: const EdgeInsets.all(5.5),
        decoration: BoxDecoration(
          color: spec.bg.withValues(alpha: cfg.cardOpacity),
          borderRadius: BorderRadius.circular(cfg.cardRadius),
          border: Border.all(color: spec.border.withValues(alpha: cfg.cardOpacity)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              slot.name,
              style: TextStyle(
                fontSize: cfg.courseFontSize,
                height: 1.22,
                fontWeight: FontWeight.w700,
                color: spec.title,
              ),
            ),
            const SizedBox(height: 5),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (slot.room.isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    decoration: BoxDecoration(
                      color: spec.pillBg.withValues(alpha: cfg.cardOpacity),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        slot.room,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: spec.pillText,
                        ),
                      ),
                    ),
                  ),
                if (periodIndex == 1 && pt.tag.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      pt.start,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: spec.pillText,
                      ),
                    ),
                  ),
                if (slot.teacher.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      slot.teacher,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.8,
                        color: spec.title.withValues(alpha: 0.78),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDayView(List<CourseSlot> weekSlots) {
    final daySlots = weekSlots.where((s) => s.dayIndex == _selectedDayIndex).toList()
      ..sort((a, b) => a.periodIndex.compareTo(b.periodIndex));
    final cfg = widget.state.appearance;

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              for (var d = 0; d < 7; d++)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(_dayNames[d]),
                    selected: _selectedDayIndex == d,
                    onSelected: (_) => setState(() => _selectedDayIndex = d),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: daySlots.isEmpty
              ? const Center(child: Text('今天没课，好好休息或去图书馆吧'))
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: daySlots.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final slot = daySlots[idx];
                    final pt = BellSchedule.forSlot(slot.periodIndex, slot.room);
                    final spec = AppTheme.colorForCourse(
                      slot.name,
                      Theme.of(context).brightness,
                      cfg,
                    );
                    return InkWell(
                      borderRadius: BorderRadius.circular(cfg.cardRadius + 4),
                      onTap: () => _showCourseDetail(slot),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: spec.bg.withValues(alpha: cfg.cardOpacity),
                          borderRadius: BorderRadius.circular(cfg.cardRadius + 4),
                          border: Border.all(color: spec.border.withValues(alpha: cfg.cardOpacity)),
                        ),
                        child: Row(
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pt.start,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: spec.title,
                                  ),
                                ),
                                Text(
                                  pt.end,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: spec.title.withValues(alpha: 0.7),
                                  ),
                                ),
                                if (pt.tag.isNotEmpty)
                                  Text(
                                    pt.tag,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: spec.pillText,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    slot.name,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: spec.title,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      if (slot.room.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: spec.pillBg.withValues(alpha: cfg.cardOpacity),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            slot.room,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: spec.pillText,
                                            ),
                                          ),
                                        ),
                                      if (slot.teacher.isNotEmpty)
                                        Text(
                                          slot.teacher,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: spec.title.withValues(alpha: 0.8),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _pickWeekOrTerm() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.state.availableTerms.isNotEmpty) ...[
                  const Text('切换学期', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: widget.state.availableTerms.take(8).map((t) {
                      return ChoiceChip(
                        label: Text(t),
                        selected: t == widget.state.term,
                        onSelected: (_) {
                          Navigator.pop(ctx);
                          widget.state.switchTerm(t);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                ],
                const Text('跳转周次', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(20, (i) {
                    final w = i + 1;
                    return ChoiceChip(
                      label: Text('第$w周'),
                      selected: w == _selectedWeek,
                      onSelected: (_) {
                        setState(() => _selectedWeek = w);
                        Navigator.pop(ctx);
                      },
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
