import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../../core/platform/download_directory.dart';
import '../tokens.dart';
import 'common.dart';

/// 歌曲长按操作面板：播放 / 下载 / 收藏 / 加入本地歌单。
class SongActions {
  SongActions._();

  static void show(
    BuildContext context,
    Song song, {
    required List<Song> contextSongs,
    int startIndex = 0,
    VoidCallback? onRemove,
  }) {
    final cs = Theme.of(context).colorScheme;
    unawaited(context.player.refreshLikedState());
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.s16,
                Spacing.s16,
                Spacing.s16,
                Spacing.s8,
              ),
              child: Row(
                children: [
                  CoverRef(url: song.picUrl),
                  const SizedBox(width: Spacing.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(sheetCtx).textTheme.titleMedium,
                        ),
                        Text(
                          song.artistText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(sheetCtx).textTheme.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            _action(sheetCtx, Icons.play_circle_outlined, '播放', () {
              Navigator.pop(sheetCtx);
              context.player.playQueue(contextSongs, start: startIndex);
            }),
            _action(sheetCtx, Icons.download_outlined, '下载', () {
              Navigator.pop(sheetCtx);
              _download(context, song);
            }),
            AnimatedBuilder(
              animation: context.player,
              builder: (_, _) {
                final liked = context.player.isLiked(song.id);
                return _action(
                  sheetCtx,
                  liked ? Icons.favorite : Icons.favorite_border,
                  liked ? '取消收藏' : '收藏',
                  () {
                    Navigator.pop(sheetCtx);
                    _toggleLike(context, song);
                  },
                );
              },
            ),
            _action(sheetCtx, Icons.playlist_add, '加入本地歌单', () {
              Navigator.pop(sheetCtx);
              _addToLocalPlaylist(context, song);
            }),
            if (onRemove != null)
              _action(sheetCtx, Icons.remove_circle_outline, '从歌单移除', () {
                Navigator.pop(sheetCtx);
                onRemove();
              }),
            const SizedBox(height: Spacing.s8),
          ],
        ),
      ),
    );
  }

  static Widget _action(
    BuildContext ctx,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    return ListTile(
      leading: Icon(icon),
      title: Text(label, style: Theme.of(ctx).textTheme.bodyMedium),
      onTap: onTap,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
    );
  }

  static void _toast(BuildContext context, String msg) {
    if (!context.mounted) return;
    showAppSnackBar(context, msg);
  }

  static Future<void> _toggleLike(BuildContext root, Song song) async {
    final auth = root.auth;
    if (!auth.isLoggedIn) {
      _toast(root, '请先登录');
      return;
    }
    final player = root.player;
    await player.toggleLike(song);
    if (!root.mounted) return;
    final err = player.loadError;
    _toast(root, err ?? '已切换收藏状态');
  }

  static Future<void> _download(BuildContext root, Song song) async {
    final storage = root.storage;
    final client = root.client;
    final quality = root.settings.quality;
    _toast(root, '开始下载…');
    try {
      final ddir = await DownloadDirectory.ensure();
      final file = File(p.join(ddir.path, '${song.id}.mp3'));
      if (file.existsSync()) {
        if (root.mounted) _toast(root, '已下载过');
        return;
      }
      final url = await client.songUrl(song.id, br: quality);
      if (url == null) {
        if (root.mounted) _toast(root, '无版权或需要 VIP，无法下载');
        return;
      }
      final dio = Dio()..options.headers['Cookie'] = storage.cookieString;
      await dio.download(url, file.path);
      final list = storage.downloads.where((e) => e['id'] != song.id).toList();
      list.insert(0, {
        'id': song.id,
        'name': song.name,
        'artists': song.artists,
        'album': song.album,
        'picUrl': song.picUrl,
        'duration': song.duration,
        'path': file.path,
      });
      await storage.saveDownloads(list);
      if (root.mounted) _toast(root, '下载完成');
    } catch (e) {
      if (root.mounted) _toast(root, '下载失败：$e');
    }
  }

  static Future<void> _addToLocalPlaylist(BuildContext root, Song song) async {
    final storage = root.storage;
    final playlists = storage.localPlaylists
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: root,
      useSafeArea: true,
      builder: (sheetCtx) {
        final cs = Theme.of(sheetCtx).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(Spacing.s16),
                child: Text(
                  '加入歌单',
                  style: Theme.of(sheetCtx).textTheme.titleMedium,
                ),
              ),
              ListTile(
                leading: Icon(Icons.add, color: cs.primary),
                title: const Text('新建歌单'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                onTap: () => Navigator.pop(sheetCtx, <String, dynamic>{
                  'id': -1,
                  'is_new': true,
                }),
              ),
              for (final pl in playlists)
                ListTile(
                  leading: const Icon(Icons.queue_music),
                  title: Text(
                    pl['name'] as String? ?? '未命名歌单',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${((pl['tracks'] as List?) ?? const []).length} 首',
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  onTap: () => Navigator.pop(sheetCtx, pl),
                ),
              const SizedBox(height: Spacing.s8),
            ],
          ),
        );
      },
    );
    if (selected == null) return;

    if (selected['is_new'] == true) {
      if (!root.mounted) return;
      final name = await _inputName(root, '新建歌单名称', '我的收藏');
      if (name == null || name.isEmpty) return;
      final id = DateTime.now().millisecondsSinceEpoch;
      final next = [
        ...playlists,
        {
          'id': id,
          'name': name,
          'created': DateTime.now().toIso8601String(),
          'tracks': [song.toJson()],
        },
      ];
      await storage.saveLocalPlaylists(next);
      if (root.mounted) _toast(root, '已创建「$name」并加入');
      return;
    }

    final id = selected['id'];
    final next = playlists.map((e) {
      final m = Map<String, dynamic>.from(e);
      if (m['id'] == id) {
        final tracks = ((m['tracks'] as List?) ?? const [])
            .where((t) => t is Map && t['id'] != song.id)
            .map((t) => Map<String, dynamic>.from(t as Map))
            .toList();
        tracks.add(song.toJson());
        m['tracks'] = tracks;
      }
      return m;
    }).toList();
    await storage.saveLocalPlaylists(next);
    if (root.mounted) _toast(root, '已加入「${selected['name']}」');
  }

  static Future<String?> _inputName(
    BuildContext context,
    String title,
    String defaultValue,
  ) async {
    final ctrl = TextEditingController(text: defaultValue);
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: Text(title),
          content: TextField(controller: ctrl, autofocus: true),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogCtx, ctrl.text.trim()),
              child: const Text('确定'),
            ),
          ],
        ),
      );
    } finally {
      ctrl.dispose();
    }
  }
}

/// 封面小引用（操作面板头部用）。
class CoverRef extends StatelessWidget {
  const CoverRef({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return CoverImage(url: url, size: 48);
  }
}
