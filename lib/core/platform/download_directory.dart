import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 下载目录的统一定位 / 打开入口。
///
/// Android 使用应用支持目录（filesDir）下的 downloads，便于通过
/// FileProvider 授权给系统文件管理器；桌面端沿用文档目录。
class DownloadDirectory {
  DownloadDirectory._();

  static const MethodChannel _channel = MethodChannel('ncm_pro/files');
  static Directory? _cached;

  static Future<Directory> resolve() async {
    final cached = _cached;
    if (cached != null) return cached;
    final base = Platform.isAndroid
        ? await getApplicationSupportDirectory()
        : await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'downloads'));
    _cached = dir;
    return dir;
  }

  static Future<Directory> ensure() async {
    final dir = await resolve();
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 调用系统文件管理器打开下载目录；不支持或失败时返回 false。
  static Future<bool> open() async {
    final dir = await ensure();
    try {
      if (Platform.isWindows) {
        await Process.start('explorer.exe', [
          dir.path,
        ], mode: ProcessStartMode.detached);
        return true;
      }
      if (Platform.isMacOS) {
        await Process.start('open', [dir.path]);
        return true;
      }
      if (Platform.isLinux) {
        await Process.start('xdg-open', [dir.path]);
        return true;
      }
      if (Platform.isAndroid) {
        return await _channel.invokeMethod<bool>('openDirectory', {
              'path': dir.path,
            }) ??
            false;
      }
    } catch (_) {
      // 交给调用方展示目录路径并提供复制兜底。
    }
    return false;
  }
}
