import 'package:flutter/material.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

import '../../core/app_updater.dart';
import '../app_state.dart';
import 'appearance_screen.dart';
import 'tools_screen.dart';

class MeScreen extends StatefulWidget {
  final AppState state;
  const MeScreen({super.key, required this.state});

  @override
  State<MeScreen> createState() => _MeScreenState();
}

class _MeScreenState extends State<MeScreen> {
  String _appVersion = AppUpdater.currentVersion;
  int? _patchNumber;
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    _loadPatchInfo();
  }

  Future<void> _loadPatchInfo() async {
    final v = await AppUpdater.getInstalledVersion();
    final p = await AppUpdater.getCurrentPatchNumber();
    if (mounted) setState(() { _appVersion = v.version; _patchNumber = p; });
  }

  String _themeLabel(ThemeMode m) => switch (m) {
        ThemeMode.system => '跟随系统',
        ThemeMode.light => '浅色模式',
        ThemeMode.dark => '深色模式',
      };

  Future<void> _pickThemeMode(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('选择深浅模式', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            for (final mode in const [ThemeMode.system, ThemeMode.light, ThemeMode.dark])
              ListTile(
                leading: Icon(
                  switch (mode) {
                    ThemeMode.system => Icons.brightness_auto_outlined,
                    ThemeMode.light => Icons.light_mode_outlined,
                    ThemeMode.dark => Icons.dark_mode_outlined,
                  },
                ),
                title: Text(_themeLabel(mode)),
                trailing: widget.state.themeMode == mode
                    ? Icon(Icons.check, color: Theme.of(ctx).colorScheme.primary)
                    : null,
                onTap: () {
                  widget.state.setThemeMode(mode);
                  Navigator.pop(ctx);
                },
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Future<void> _checkAllUpdates() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    try {
      // 1. 先检查自家东京分发源是否有新版本整包（冷更新兜底）
      final cold = await AppUpdater.checkColdUpdate();
      if (cold != null && mounted) {
        setState(() => _checkingUpdate = false);
        await AppUpdater.showColdUpdateDialog(context, cold);
        return;
      }

      // 2. 再检查 Shorebird 热更新补丁
      final hot = await AppUpdater.checkHotPatch();
      if (mounted) setState(() => _patchNumber = hot.currentPatchNumber);
      if (hot.available && hot.status == UpdateStatus.outdated) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('发现新内容，正在后台下载...')),
          );
        }
        await AppUpdater.downloadHotPatch();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('更新已就绪，重启应用即可生效')),
          );
        }
        return;
      }
      if (hot.available && hot.status == UpdateStatus.restartRequired) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('更新已就绪，重启应用即可生效')),
          );
        }
        return;
      }

      if (mounted) {
        final patchStr = _patchNumber != null ? ' (#$_patchNumber)' : '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已是最新版本（v$_appVersion$patchStr）')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('检查更新失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final state = widget.state;
    final versionSubtitle = _patchNumber != null
        ? '当前版本 v$_appVersion (#$_patchNumber)'
        : '当前版本 v$_appVersion';

    return Scaffold(
      appBar: AppBar(
        title: const Text('我的', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: CircleAvatar(
                radius: 26,
                backgroundColor: cs.primaryContainer,
                child: Icon(Icons.person, color: cs.onPrimaryContainer),
              ),
              title: Text(
                '学号：${state.uid ?? "未登录"}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                '当前学期：${state.term.isEmpty ? "待同步" : state.term} · 缓存 ${state.slots.length} 节课程 / ${state.grades.length} 条成绩',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => StudentInfoPage(state: state)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.brightness_6_outlined),
                  title: const Text('深浅模式'),
                  subtitle: Text(_themeLabel(state.themeMode)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _pickThemeMode(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('个性化外观'),
                  subtitle: const Text('主题色、背景与卡片样式'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => AppearanceScreen(state: state)),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.widgets_outlined),
                  title: const Text('刷新桌面课表卡片'),
                  subtitle: const Text('同步桌面今日课表小组件'),
                  onTap: () async {
                    await state.syncHomeWidget();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('已同步今日课表到桌面小组件')),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.sync),
                  title: const Text('立即同步教务数据'),
                  subtitle: const Text('刷新课表、校历与成绩'),
                  onTap: state.busy
                      ? null
                      : () async {
                          try {
                            await state.refreshAll();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('同步完成')),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('同步失败：$e')),
                              );
                            }
                          }
                        },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.system_update_outlined),
                  title: const Text('检查更新'),
                  subtitle: Text(versionSubtitle),
                  trailing: _checkingUpdate
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: _checkingUpdate ? null : _checkAllUpdates,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('关于与隐私', style: TextStyle(fontWeight: FontWeight.w800)),
                  SizedBox(height: 6),
                  Text(
                    '银川科技学院非官方开源客户端（MIT 协议）\n'
                    '教务数据直连学校教务系统，账号密码仅加密保存在本机，退出即清除。',
                    style: TextStyle(fontSize: 13, height: 1.5),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: cs.error,
              side: BorderSide(color: cs.error.withValues(alpha: 0.4)),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('退出登录'),
                  content: const Text('将清除本机加密保存的账号密码与离线课表/成绩缓存，确认退出吗？'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确认退出')),
                  ],
                ),
              );
              if (ok == true) {
                await state.logout();
              }
            },
            icon: const Icon(Icons.logout),
            label: const Text('退出登录并清除本地数据'),
          ),
        ],
      ),
    );
  }
}
