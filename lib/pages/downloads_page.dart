import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../../core/platform/download_directory.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';

/// 下载管理页。
class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    setState(() {
      // 过滤已被系统删除的文件。
      _items = context.storage.downloads
          .where((e) => File(e['path'] as String? ?? '').existsSync())
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('下载管理'),
        actions: [
          IconButton(
            icon: const Icon(Icons.folder_open_outlined),
            tooltip: '打开下载目录',
            onPressed: _openDirectory,
          ),
        ],
      ),
      body: _items.isEmpty
          ? EmptyState(
              icon: Icons.download_outlined,
              text: '暂无下载',
              buttonText: '打开下载目录',
              onButton: _openDirectory,
            )
          : StaggeredListView(
              children: [
                for (var i = 0; i < _items.length; i++)
                  ListTile(
                    leading: const Icon(Icons.audiotrack),
                    title: Text(
                      _items[i]['name'] as String? ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      (((_items[i]['artists'] as List?) ?? []).join(' / ')),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        Icons.delete_outline,
                        color: cs.onSurfaceVariant,
                      ),
                      tooltip: '删除下载',
                      onPressed: () => _delete(i),
                    ),
                    onTap: () {
                      final s = _items[i];
                      // 下载文件用本地路径播放，不能再次请求在线地址。
                      context.player.playQueue([
                        Song.fromJson({
                          ...s,
                          'playUrl': s['path'] as String? ?? '',
                        }),
                      ]);
                    },
                  ),
              ],
            ),
    );
  }

  Future<void> _openDirectory() async {
    final dir = await DownloadDirectory.ensure();
    final opened = await DownloadDirectory.open();
    if (!mounted || opened) return;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('下载目录'),
        content: SelectableText(dir.path),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: dir.path));
              if (!dialogCtx.mounted) return;
              ScaffoldMessenger.of(dialogCtx)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text('目录路径已复制'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
            },
            child: const Text('复制路径'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(int i) async {
    final item = _items[i];
    final storage = context.storage;
    final file = File(item['path'] as String? ?? '');
    try {
      if (file.existsSync()) await file.delete();
    } catch (_) {
      // 文件被系统占用/已删除时仍然移除索引。
    }
    await storage.saveDownloads(
      storage.downloads.where((e) => e['id'] != item['id']).toList(),
    );
    if (mounted) _load();
  }
}
