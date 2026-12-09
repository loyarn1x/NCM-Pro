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
