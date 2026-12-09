import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/song_actions.dart';

/// 本地歌单详情。
class LocalPlaylistDetailPage extends StatefulWidget {
  const LocalPlaylistDetailPage({super.key, required this.localId});

  final int localId;

  @override
  State<LocalPlaylistDetailPage> createState() =>
      _LocalPlaylistDetailPageState();
}

class _LocalPlaylistDetailPageState extends State<LocalPlaylistDetailPage> {
  Map<String, dynamic>? _pl;
  List<Song> _songs = [];
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _load() {
    final list = context.storage.localPlaylists;
    final pl = list.where((p) => p['id'] == widget.localId).toList();
    if (pl.isEmpty) return;
    setState(() {
      _pl = pl.first;
      _songs = ((pl.first['tracks'] as List?) ?? [])
          .map((e) => Song.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    });
  }

  Future<void> _removeSong(int i) async {
    final song = _songs[i];
    final storage = context.storage;
    final list = storage.localPlaylists.map((e) {
      final m = Map<String, dynamic>.from(e);
      if (m['id'] == widget.localId) {
        final tracks = ((m['tracks'] as List?) ?? const [])
            .where((t) => t is Map && t['id'] != song.id)
            .map((t) => Map<String, dynamic>.from(t as Map))
            .toList();
        m['tracks'] = tracks;
      }
      return m;
    }).toList();
    await storage.saveLocalPlaylists(list);
    if (mounted) {
      _load();
      showAppSnackBar(context, '已从歌单移除「${song.name}」');
    }
  }

  Future<void> _editInfo() async {
    final info = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _InfoDialog(
        title: '编辑歌单信息',
        name: _pl!['name'] as String? ?? '',
        desc: _pl!['desc'] as String? ?? '',
      ),
    );
    if (info == null || info.$1.isEmpty || !mounted) return;
    final storage = context.storage;
    final list = storage.localPlaylists.map((e) {
      final m = Map<String, dynamic>.from(e);
      if (m['id'] == widget.localId) {
        m['name'] = info.$1;
        m['desc'] = info.$2;
      }
      return m;
    }).toList();
    await storage.saveLocalPlaylists(list);
    if (mounted) {
      _load();
      showAppSnackBar(context, '已更新歌单信息');
    }
  }

  Future<void> _delete() async {
    final name = _pl!['name'] as String? ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除歌单'),
        content: Text('确定删除「$name」？歌单记录将被移除（歌曲文件不受影响）。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final storage = context.storage;
    await storage.saveLocalPlaylists(
      storage.localPlaylists.where((e) => e['id'] != widget.localId).toList(),
    );
    if (mounted) {
      showAppSnackBar(context, '已删除歌单「$name」');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_pl == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(text: '歌单不存在'),
      );
    }
    final name = _pl!['name'] as String? ?? '';
    final desc = _pl!['desc'] as String? ?? '';
    return Scaffold(
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 180,
            backgroundColor: cs.surfaceContainer,
            title: ScrollRevealTitle(
              controller: _scrollController,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16),
              ),
            ),
            actions: [
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, color: cs.onSurface),
                tooltip: '歌单操作',
                onSelected: (v) => v == 'edit' ? _editInfo() : _delete(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('编辑信息')),
                  PopupMenuItem(value: 'delete', child: Text('删除歌单')),
                ],
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                color: cs.primaryContainer.withValues(alpha: 0.35),
                child: Icon(Icons.queue_music, size: 72, color: cs.primary),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(Spacing.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '本地歌单 · ${_songs.length} 首',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _songs.isEmpty
                            ? null
                            : () => context.player.playQueue(_songs),
                        icon: const Icon(Icons.play_arrow, size: 18),
                        label: const Text('播放全部'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                      ),
                    ],
                  ),
                  if (desc.isNotEmpty) ...[
                    const SizedBox(height: Spacing.s8),
                    Text(
                      desc,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_songs.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: Spacing.s32),
                child: EmptyState(
                  icon: Icons.queue_music,
                  text: '歌单还没有歌曲\n长按其他页面的歌曲可加入本地歌单',
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => SongTile(
                  song: _songs[i],
                  index: i + 1,
                  onTap: () => context.player.playQueue(_songs, start: i),
                  onLongPress: () => SongActions.show(
                    context,
                    _songs[i],
                    contextSongs: _songs,
                    startIndex: i,
                    onRemove: () => _removeSong(i),
                  ),
                ),
                childCount: _songs.length,
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
  }
}

/// 歌单信息编辑对话框（控制器随对话框自身销毁，避免退场动画期引用已释放对象）。
class _InfoDialog extends StatefulWidget {
  const _InfoDialog({
    required this.title,
    required this.name,
    required this.desc,
  });

  final String title;
  final String name;
  final String desc;

  @override
  State<_InfoDialog> createState() => _InfoDialogState();
}

class _InfoDialogState extends State<_InfoDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.name,
  );
  late final TextEditingController _desc = TextEditingController(
    text: widget.desc,
  );

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 60,
            decoration: const InputDecoration(labelText: '歌单名称'),
          ),
          const SizedBox(height: Spacing.s8),
          TextField(
            controller: _desc,
            minLines: 2,
            maxLines: 4,
            maxLength: 200,
            decoration: const InputDecoration(labelText: '简介（可选）'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            (_name.text.trim(), _desc.text.trim()),
          ),
          child: const Text('保存'),
        ),
      ],
    );
  }
}
