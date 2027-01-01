import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/local_store.dart';
import '../app_state.dart';
import '../theme.dart';

/// 课表与调整页共用的背景渲染层（支持位置平移、缩放、高斯模糊、遮罩浓度）
class TimetableBackgroundLayer extends StatelessWidget {
  final AppearanceConfig cfg;
  final Brightness brightness;

  const TimetableBackgroundLayer({
    super.key,
    required this.cfg,
    required this.brightness,
  });

  @override
  Widget build(BuildContext context) {
    final path = cfg.bgImagePath;
    if (path == null || !File(path).existsSync()) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (_, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final matrix = Matrix4.identity()
          ..translateByDouble(cfg.bgOffsetX * w, cfg.bgOffsetY * h, 0.0, 1.0)
          ..scaleByDouble(cfg.bgScale, cfg.bgScale, 1.0, 1.0);

        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Transform(
                alignment: Alignment.center,
                transform: matrix,
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  width: w,
                  height: h,
                ),
              ),
              if (cfg.bgBlur > 0.1)
                BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: cfg.bgBlur, sigmaY: cfg.bgBlur),
                  child: const SizedBox.expand(),
                ),
              if (cfg.bgDimOpacity > 0.0)
                Container(
                  color: (brightness == Brightness.dark ? Colors.black : Colors.white)
                      .withValues(alpha: cfg.bgDimOpacity),
                ),
            ],
          ),
        );
      },
    );
  }
}

class AppearanceScreen extends StatefulWidget {
  final AppState state;
  const AppearanceScreen({super.key, required this.state});

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  final ImagePicker _picker = ImagePicker();

  Future<void> _pickBackground() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (picked == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final target = File('${dir.path}/timetable_bg_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await File(picked.path).copy(target.path);

    final oldPath = widget.state.appearance.bgImagePath;
    if (oldPath != null && oldPath != target.path) {
      try {
        final f = File(oldPath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }

    final nextCfg = widget.state.appearance.copyWith(
      bgImagePath: target.path,
      bgScale: 1.0,
      bgOffsetX: 0.0,
      bgOffsetY: 0.0,
    );
    await widget.state.updateAppearance(nextCfg);

    // 选完图后直接进入全屏拖拽/缩放调整页
    if (mounted) {
      await _openBgAdjuster();
    }
  }

  Future<void> _openBgAdjuster() async {
    final res = await Navigator.of(context).push<AppearanceConfig>(
      MaterialPageRoute<AppearanceConfig>(
        builder: (_) => _BgAdjustScreen(initial: widget.state.appearance),
      ),
    );
    if (res != null) {
      await widget.state.updateAppearance(res);
    }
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
              height: 156,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(color: Theme.of(context).scaffoldBackgroundColor),
                  if (hasBg) TimetableBackgroundLayer(cfg: cfg, brightness: brightness),
                  Center(
                    child: SizedBox(
                      width: 112,
                      height: 118,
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
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _openBgAdjuster,
                        icon: const Icon(Icons.crop_free),
                        label: const Text('拖动调整背景位置与缩放'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _sliderRow(
                      '背景遮罩浓度',
                      cfg.bgDimOpacity,
                      0.0,
                      0.85,
                      '${(cfg.bgDimOpacity * 100).round()}%',
                      (v) => widget.state.updateAppearance(cfg.copyWith(bgDimOpacity: v)),
                    ),
                    _sliderRow(
                      '背景模糊度',
                      cfg.bgBlur,
                      0.0,
                      12.0,
                      cfg.bgBlur.toStringAsFixed(1),
                      (v) => widget.state.updateAppearance(cfg.copyWith(bgBlur: v)),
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
                    cfg.courseFontSize.toStringAsFixed(1),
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

/// 全屏背景位置与缩放交互调整器（单指拖动平移 + 双指捏合/滑块缩放 + 实时课表线框参考）
class _BgAdjustScreen extends StatefulWidget {
  final AppearanceConfig initial;
  const _BgAdjustScreen({required this.initial});

  @override
  State<_BgAdjustScreen> createState() => _BgAdjustScreenState();
}

class _BgAdjustScreenState extends State<_BgAdjustScreen> {
  late double _scale;
  late double _offsetX;
  late double _offsetY;
  late double _dim;
  late double _blur;

  double _startScale = 1.0;
  Offset _startFocal = Offset.zero;
  double _startOffsetX = 0.0;
  double _startOffsetY = 0.0;

  @override
  void initState() {
    super.initState();
    _scale = widget.initial.bgScale;
    _offsetX = widget.initial.bgOffsetX;
    _offsetY = widget.initial.bgOffsetY;
    _dim = widget.initial.bgDimOpacity;
    _blur = widget.initial.bgBlur;
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final previewCfg = widget.initial.copyWith(
      bgScale: _scale,
      bgOffsetX: _offsetX,
      bgOffsetY: _offsetY,
      bgDimOpacity: _dim,
      bgBlur: _blur,
    );

    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (ctx, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          return Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                onScaleStart: (d) {
                  _startScale = _scale;
                  _startFocal = d.focalPoint;
                  _startOffsetX = _offsetX;
                  _startOffsetY = _offsetY;
                },
                onScaleUpdate: (d) {
                  setState(() {
                    _scale = (_startScale * d.scale).clamp(1.0, 3.0);
                    final delta = d.focalPoint - _startFocal;
                    final maxPan = ((_scale - 1.0) * 0.6 + 0.35).clamp(0.35, 1.5);
                    _offsetX = (_startOffsetX + delta.dx / w).clamp(-maxPan, maxPan);
                    _offsetY = (_startOffsetY + delta.dy / h).clamp(-maxPan, maxPan);
                  });
                },
                child: TimetableBackgroundLayer(cfg: previewCfg, brightness: brightness),
              ),

              // 顶部操作栏
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    color: Colors.black.withValues(alpha: 0.45),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                        const Expanded(
                          child: Text(
                            '单指拖动 · 双指缩放调整背景',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _scale = 1.0;
                            _offsetX = 0.0;
                            _offsetY = 0.0;
                          }),
                          child: const Text('重置', style: TextStyle(color: Colors.white70)),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, previewCfg),
                          child: const Text('保存'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 底部精调控制条
              Positioned(
                left: 12,
                right: 12,
                bottom: 16,
                child: SafeArea(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _miniSlider('缩放', _scale, 1.0, 3.0, '${_scale.toStringAsFixed(2)}x',
                            (v) => setState(() => _scale = v)),
                        _miniSlider('遮罩', _dim, 0.0, 0.85, '${(_dim * 100).round()}%',
                            (v) => setState(() => _dim = v)),
                        _miniSlider('模糊', _blur, 0.0, 12.0, _blur.toStringAsFixed(1),
                            (v) => setState(() => _blur = v)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _miniSlider(
    String label,
    double val,
    double min,
    double max,
    String text,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(width: 36, child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 12))),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2.5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            ),
            child: Slider(value: val, min: min, max: max, onChanged: onChanged),
          ),
        ),
        SizedBox(
          width: 42,
          child: Text(text, textAlign: TextAlign.end, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ),
      ],
    );
  }
}
