import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

class ColdUpdateInfo {
  final String version;
  final int buildNumber;
  final String apkUrl;
  final int size;
  final String sha256;
  final bool force;
  final String notes;

  const ColdUpdateInfo({
    required this.version,
    required this.buildNumber,
    required this.apkUrl,
    required this.size,
    required this.sha256,
    required this.force,
    required this.notes,
  });

  factory ColdUpdateInfo.fromJson(Map<String, dynamic> j) => ColdUpdateInfo(
        version: (j['version'] ?? '').toString(),
        buildNumber: (j['build_number'] as num?)?.toInt() ?? 0,
        apkUrl: (j['apk_url'] ?? '').toString(),
        size: (j['size'] as num?)?.toInt() ?? 0,
        sha256: (j['sha256'] ?? '').toString().toLowerCase(),
        force: j['force'] == true,
        notes: (j['notes'] ?? '').toString(),
      );
}

class HotPatchState {
  final bool available;
  final int? currentPatchNumber;
  final UpdateStatus status;

  const HotPatchState({
    required this.available,
    required this.currentPatchNumber,
    required this.status,
  });
}

class AppUpdater {
  static const String currentVersion =
      String.fromEnvironment('APP_VERSION', defaultValue: '0.3.1');
  static const int currentBuildNumber =
      int.fromEnvironment('APP_BUILD_NUMBER', defaultValue: 7);
  static ({String version, int buildNumber})? _cachedVersion;

  static Future<({String version, int buildNumber})> getInstalledVersion() async {
    if (_cachedVersion != null) return _cachedVersion!;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      final v = (res?['version'] as String?)?.trim() ?? '';
      final b = (res?['buildNumber'] as num?)?.toInt() ?? 0;
      if (v.isNotEmpty && b > 0) {
        _cachedVersion = (version: v, buildNumber: b);
        return _cachedVersion!;
      }
    } catch (_) {}
    _cachedVersion = (version: currentVersion, buildNumber: currentBuildNumber);
    return _cachedVersion!;
  }
  static const String manifestUrl =
      String.fromEnvironment('UPDATE_MANIFEST_URL');

  static const MethodChannel _channel = MethodChannel('com.ycust.jwxt/widget');
  static final ShorebirdUpdater _shorebird = ShorebirdUpdater();
  static bool _autoCheckedThisSession = false;

  static Future<int?> getCurrentPatchNumber() async {
    try {
      if (!_shorebird.isAvailable) return null;
      final patch = await _shorebird.readCurrentPatch();
      return patch?.number;
    } catch (_) {
      return null;
    }
  }

  static Future<HotPatchState> checkHotPatch() async {
    try {
      if (!_shorebird.isAvailable) {
        return const HotPatchState(
          available: false,
          currentPatchNumber: null,
          status: UpdateStatus.unavailable,
        );
      }
      final current = await _shorebird.readCurrentPatch();
      final status = await _shorebird.checkForUpdate();
      return HotPatchState(
        available: true,
        currentPatchNumber: current?.number,
        status: status,
      );
    } catch (_) {
      return const HotPatchState(
        available: false,
        currentPatchNumber: null,
        status: UpdateStatus.unavailable,
      );
    }
  }

  static Future<void> downloadHotPatch() async {
    await _shorebird.update();
  }

  static Future<ColdUpdateInfo?> checkColdUpdate() async {
    if (manifestUrl.isEmpty) return null;
    try {
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 8),
      ));
      final resp = await dio.get<Map<String, dynamic>>(
        manifestUrl,
        options: Options(responseType: ResponseType.json),
      );
      final data = resp.data;
      if (data == null) return null;
      final info = ColdUpdateInfo.fromJson(data);
      if (info.apkUrl.isEmpty) return null;
      final installed = await getInstalledVersion();
      if (info.buildNumber > installed.buildNumber) return info;
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<File> downloadApk(
    ColdUpdateInfo info, {
    required void Function(double progress, String speedText) onProgress,
    CancelToken? cancelToken,
  }) async {
    final cacheDir = await getTemporaryDirectory();
    final updateDir = Directory('${cacheDir.path}/updates');
    if (!await updateDir.exists()) await updateDir.create(recursive: true);

    final targetFile = File('${updateDir.path}/ycust-jwxt-v${info.version}.apk');
    if (await targetFile.exists()) {
      if (info.sha256.isNotEmpty) {
        final existingSha = await _sha256File(targetFile);
        if (existingSha == info.sha256) {
          onProgress(1.0, '已缓存，校验通过');
          return targetFile;
        }
      }
      await targetFile.delete();
    }

    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 60),
    ));

    var totalSize = info.size;
    var supportsRange = false;
    try {
      final head = await dio.head<void>(info.apkUrl, cancelToken: cancelToken);
      final cl = int.tryParse(head.headers.value('content-length') ?? '');
      if (cl != null && cl > 0) totalSize = cl;
      final ar = (head.headers.value('accept-ranges') ?? '').toLowerCase();
      supportsRange = ar.contains('bytes') && totalSize > 1024 * 1024;
    } catch (_) {
      supportsRange = false;
    }

    final sw = Stopwatch()..start();

    if (supportsRange && totalSize > 0) {
      const threads = 4;
      final chunkSize = (totalSize / threads).ceil();
      final received = List<int>.filled(threads, 0);
      final partFiles = <File>[];

      void emitProgress() {
        final sum = received.fold<int>(0, (a, b) => a + b);
        final sec = sw.elapsedMilliseconds / 1000.0;
        final speed = sec > 0.2 ? sum / sec : 0.0;
        onProgress((sum / totalSize).clamp(0.0, 0.99), _fmtSpeed(speed));
      }

      try {
        final futures = <Future<void>>[];
        for (var i = 0; i < threads; i++) {
          final start = i * chunkSize;
          if (start >= totalSize) break;
          final end = ((i + 1) * chunkSize - 1).clamp(start, totalSize - 1);
          final expectedLen = end - start + 1;
          final partFile = File('${updateDir.path}/v${info.version}.part$i');
          partFiles.add(partFile);

          futures.add(() async {
            var existingLen = 0;
            if (await partFile.exists()) {
              existingLen = await partFile.length();
              if (existingLen == expectedLen) {
                received[i] = expectedLen;
                emitProgress();
                return;
              }
              if (existingLen > expectedLen) {
                await partFile.delete();
                existingLen = 0;
              }
            }
            received[i] = existingLen;
            final rangeStart = start + existingLen;
            final resp = await dio.get<ResponseBody>(
              info.apkUrl,
              cancelToken: cancelToken,
              options: Options(
                responseType: ResponseType.stream,
                headers: {'Range': 'bytes=$rangeStart-$end'},
              ),
            );
            final sink = partFile.openWrite(
              mode: existingLen > 0 ? FileMode.append : FileMode.write,
            );
            try {
              await for (final chunk in resp.data!.stream) {
                sink.add(chunk);
                received[i] += chunk.length;
                emitProgress();
              }
            } finally {
              await sink.close();
            }
          }());
        }

        await Future.wait(futures);

        final out = targetFile.openWrite(mode: FileMode.write);
        try {
          for (final pf in partFiles) {
            await out.addStream(pf.openRead());
          }
        } finally {
          await out.close();
        }
        for (final pf in partFiles) {
          if (await pf.exists()) await pf.delete();
        }
      } catch (e) {
        if (cancelToken?.isCancelled == true) rethrow;
        await _downloadSingle(dio, info, targetFile, totalSize, sw, onProgress, cancelToken);
      }
    } else {
      await _downloadSingle(dio, info, targetFile, totalSize, sw, onProgress, cancelToken);
    }

    onProgress(0.99, '正在校验文件完整性...');
    if (info.sha256.isNotEmpty) {
      final actualSha = await _sha256File(targetFile);
      if (actualSha != info.sha256) {
        await targetFile.delete();
        throw Exception('安装包校验失败，请重试');
      }
    }
    onProgress(1.0, '校验通过');
    return targetFile;
  }

  static Future<void> _downloadSingle(
    Dio dio,
    ColdUpdateInfo info,
    File targetFile,
    int fallbackTotal,
    Stopwatch sw,
    void Function(double progress, String speedText) onProgress,
    CancelToken? cancelToken,
  ) async {
    await dio.download(
      info.apkUrl,
      targetFile.path,
      cancelToken: cancelToken,
      onReceiveProgress: (rec, tot) {
        final denom = tot > 0 ? tot : fallbackTotal;
        final p = denom > 0 ? (rec / denom).clamp(0.0, 0.99) : 0.0;
        final sec = sw.elapsedMilliseconds / 1000.0;
        final speed = sec > 0.2 ? rec / sec : 0.0;
        onProgress(p, _fmtSpeed(speed));
      },
    );
  }

  static Future<String> _sha256File(File f) async {
    final digest = await sha256.bind(f.openRead()).first;
    return digest.toString().toLowerCase();
  }

  static String _fmtSpeed(double bytesPerSec) {
    if (bytesPerSec <= 0) return '连接中...';
    if (bytesPerSec >= 1024 * 1024) {
      return '${(bytesPerSec / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    return '${(bytesPerSec / 1024).toStringAsFixed(0)} KB/s';
  }

  static Future<String> triggerAndroidInstall(File apkFile) async {
    final res = await _channel.invokeMethod<String>('installApk', {'path': apkFile.path});
    return res ?? 'UNKNOWN';
  }

  static Future<void> autoCheckOnStartup(BuildContext context) async {
    if (_autoCheckedThisSession) return;
    _autoCheckedThisSession = true;
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final info = await checkColdUpdate();
    if (info != null && context.mounted) {
      await showColdUpdateDialog(context, info);
    }
  }

  static Future<void> showColdUpdateDialog(BuildContext context, ColdUpdateInfo info) async {
    final installed = await getInstalledVersion();
    if (!context.mounted) return;
    final sizeMb = info.size > 0 ? ' (${(info.size / (1024 * 1024)).toStringAsFixed(2)} MB)' : '';
    final go = await showDialog<bool>(
      context: context,
      barrierDismissible: !info.force,
      builder: (ctx) => PopScope(
        canPop: !info.force,
        child: AlertDialog(
        title: Text('发现新版本 v${info.version}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '当前版本：v${installed.version} → 最新版本：v${info.version}$sizeMb',
              style: TextStyle(fontSize: 12, color: Theme.of(ctx).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            Text(
              info.notes.isEmpty ? '优化体验并修复已知问题，支持直接覆盖安装。' : info.notes,
              style: const TextStyle(height: 1.5),
            ),
          ],
        ),
        actions: [
          if (!info.force)
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('稍后再说')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('立即更新'),
          ),
        ],
      ),
      ),
    );
    if (go != true || !context.mounted) return;
    await _runDownloadAndInstall(context, info);
  }

  static Future<void> _runDownloadAndInstall(BuildContext context, ColdUpdateInfo info) async {
    final cancelToken = CancelToken();
    var progress = 0.0;
    var statusText = '准备下载...';
    StateSetter? dialogSetState;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          dialogSetState = setState;
          return AlertDialog(
            title: Text('正在下载 v${info.version}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: progress > 0 ? progress : null),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${(progress * 100).toStringAsFixed(0)}%', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(statusText, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  cancelToken.cancel();
                  Navigator.pop(ctx);
                },
                child: const Text('取消'),
              ),
            ],
          );
        },
      ),
    );

    try {
      final apk = await downloadApk(
        info,
        cancelToken: cancelToken,
        onProgress: (p, sp) {
          progress = p;
          statusText = sp;
          dialogSetState?.call(() {});
        },
      );
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
      final res = await triggerAndroidInstall(apk);
      if (res == 'NEED_PERMISSION' && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请允许「安装未知应用」权限后，再次点击「检查更新」即可秒装（安装包已缓存）')),
        );
      }
    } catch (e) {
      if (!cancelToken.isCancelled && context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('更新下载失败：$e')),
        );
      }
    }
  }
}
