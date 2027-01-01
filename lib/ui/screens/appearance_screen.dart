import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/local_store.dart';
import '../app_state.dart';
import '../theme.dart';

class AppearanceScreen extends StatefulWidget {
  final AppState state;
  const AppearanceScreen({super.key, required this.state});

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  final ImagePicker _picker = ImagePicker();

  Future<void> _pickBackground() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 88);
    if (picked == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final target = File('${dir.path}/timetable_bg_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await File(picked.path).copy(target.path);

    // 清理旧背景文件
    final oldPath = widget.state.appearance.bgImagePath;
    if (oldPath != null && oldPath != target.path) {
      try {
        final f = File(oldPath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }

    await widget.state.updateAppearance(
      widget.state.appearance.copyWith(bgImagePath: target.path),
    );
  }

  Future<void> _clearBackground() async {
    final oldPath = widget.state.appearance.bgImagePath;
    if (oldPath != null) {
      try {
        final f = File(oldPath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    await widget.state.updateAppearance(
      widget.state.appearance.copyWith(clearBgImage: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.state.appearance;
    final brightness = Theme.of(context).brightness;
    final previewSpec = AppTheme.colorForCourse('电力系统分析', brightness, cfg);
    final hasBg = cfg.bgImagePath != null && File(cfg.bgImagePath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: const Text('个性化外观', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          TextButton(
            onPressed: () async {
              await _clearBackground();
              await widget.state.updateAppearance(const AppearanceConfig());
            },
            child: const Text('恢复默认'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // 实时预览区
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 148,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasBg)
                    Image.file(File(cfg.bgImagePath!), fit: BoxFit.cover)
                  else
                    Container(color: Theme.of(context).scaffoldBackgroundColor),
                  if (hasBg)
                    Container(
                      color: (brightness == Brightness.dark ? Colors.black : Colors.white)
                          .withValues(alpha: cfg.bgDimOpacity),
                    ),
                  Center(
                    child: SizedBox(
                      width: 112,
                      height: 116,
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: previewSpec.bg.withValues(alpha: cfg.cardOpacity),
                          borderRadius: BorderRadius.circular(cfg.cardRadius),
                          border: Border.all(
                            color: previewSpec.border.withValues(alpha: cfg.cardOpacity),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '电力系统分析',
                              style: TextStyle(
                                fontSize: cfg.courseFontSize,
                                fontWeight: FontWeight.w700,
                                color: previewSpec.title,
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: previewSpec.pillBg.withValues(alpha: cfg.cardOpacity),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'A8-505',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: previewSpec.pillText,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '10:10 · 王老师',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    color: previewSpec.title.withValues(alpha: 0.8),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 主题色
          const Text('应用主题色', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: AppTheme.presetSeeds.map((item) {
              final selected = cfg.seedColorValue == item.value;
              return GestureDetector(
                onTap: () => widget.state.updateAppearance(cfg.copyWith(seedColorValue: item.value)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(item.value),
                        shape: BoxShape.circle,
                        border: selected
                            ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 2.5)
                            : null,
                      ),
                      child: selected ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
                    ),
                    const SizedBox(height: 4),
                    Text(item.name, style: const TextStyle(fontSize: 11)),
                  ],
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),

          // 课表背景图
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.wallpaper_outlined, size: 20),
                      const SizedBox(width: 8),
                      const Text('课表背景图片', style: TextStyle(fontWeight: FontWeight.w800)),
                      const Spacer(),
                      if (hasBg)
                        TextButton(onPressed: _clearBackground, child: const Text('移除')),
                      FilledButton.tonal(
                        onPressed: _pickBackground,
                        child: Text(hasBg ? '更换图片' : '从相册选择'),
                      ),
                    ],
                  ),
                  if (hasBg) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Text('背景遮罩浓度', style: TextStyle(fontSize: 13)),
                        Expanded(
                          child: Slider(
                            value: cfg.bgDimOpacity,
                            min: 0.0,
                            max: 0.85,
                            onChanged: (v) =>
                                widget.state.updateAppearance(cfg.copyWith(bgDimOpacity: v)),
                          ),
                        ),
                        SizedBox(
                          width: 40,
                          child: Text('${(cfg.bgDimOpacity * 100).round()}%'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 课程卡片样式
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('课程卡片样式', style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'morandi', label: Text('莫兰迪')),
                      ButtonSegment(value: 'vivid', label: Text('鲜明色')),
                      ButtonSegment(value: 'mono', label: Text('极简同色')),
                    ],
                    selected: {cfg.paletteStyle},
                    onSelectionChanged: (s) =>
                        widget.state.updateAppearance(cfg.copyWith(paletteStyle: s.first)),
                  ),
                  const SizedBox(height: 12),
                  _sliderRow(
                    '卡片不透明度',
                    cfg.cardOpacity,
                    0.30,
                    1.0,
                    '${(cfg.cardOpacity * 100).round()}%',
                    (v) => widget.state.updateAppearance(cfg.copyWith(cardOpacity: v)),
                  ),
                  _sliderRow(
                    '卡片圆角大小',
                    cfg.cardRadius,
                    4.0,
                    20.0,
                    '${cfg.cardRadius.round()}px',
                    (v) => widget.state.updateAppearance(cfg.copyWith(cardRadius: v)),
                  ),
                  _sliderRow(
                    '课程文字大小',
                    cfg.courseFontSize,
                    9.5,
                    13.5,
                    '${cfg.courseFontSize.toStringAsFixed(1)}',
                    (v) => widget.state.updateAppearance(cfg.copyWith(courseFontSize: v)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '提示：在课表页点击任意课程卡片，还能单独修改该门课程的专属颜色。',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sliderRow(
    String label,
    double value,
    double min,
    double max,
    String display,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(width: 92, child: Text(label, style: const TextStyle(fontSize: 13))),
        Expanded(child: Slider(value: value, min: min, max: max, onChanged: onChanged)),
        SizedBox(width: 44, child: Text(display, textAlign: TextAlign.end)),
      ],
    );
  }
}
