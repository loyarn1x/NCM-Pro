import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/song_actions.dart';

/// 歌单详情：封面头 + 播放全部 + 歌曲列表（懒加载 SliverList）。
class PlaylistDetailPage extends StatefulWidget {
  const PlaylistDetailPage({super.key, required this.playlist});

  final Playlist playlist;

  @override
  State<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends State<PlaylistDetailPage> {
  List<Song> _songs = [];
  bool _loading = true;
  String? _error;
  String? _headerText;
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await context.client.playlistDetail(widget.playlist.id);
      if (!mounted) return;
      _songs = d.tracks;
      _headerText = d.playlist.desc.isNotEmpty ? d.playlist.desc : null;
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.playlist.name)),
        body: const LoadingState(),
      );
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.playlist.name)),
        body: ErrorState(message: _error!, onRetry: _load),
      );
    }
    return Scaffold(
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 260,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            title: ScrollRevealTitle(
              controller: _scrollController,
              child: Text(
                widget.playlist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: Stack(
                fit: StackFit.expand,
                children: [
                  _HeaderCover(url: widget.playlist.picUrl),
                  // 磨砂顶栏：内容滚过时对底层列表做模糊 + 半透明表面着色，
                  // 与 ScrollRevealTitle 的标题渐显共用同一滚动区间。
                  _FrostHeaderBar(controller: _scrollController),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(Spacing.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.playlist.name,
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontSize: 22),
                  ),
                  const SizedBox(height: Spacing.s4),
                  Text(
                    '${widget.playlist.author.isNotEmpty ? widget.playlist.author : '网易云音乐'} · ${_songs.length} 首',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  if (_headerText != null) ...[
                    const SizedBox(height: Spacing.s8),
                    Text(
                      _headerText!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                  const SizedBox(height: Spacing.s12),
                  FilledButton.icon(
                    onPressed: _songs.isEmpty
                        ? null
                        : () => context.player.playQueue(
                              _songs,
                              source: widget.playlist.name,
                            ),
                    icon: const Icon(Icons.play_arrow, size: 18),
                    label: const Text('播放全部'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_songs.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: Spacing.s32),
                child: EmptyState(text: '歌单为空'),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => SongTile(
                  song: _songs[i],
                  index: i + 1,
                  onTap: () => context.player.playQueue(
                        _songs,
                        start: i,
                        source: widget.playlist.name,
                      ),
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
          const SliverToBoxAdapter(child: SizedBox(height: 140)),
        ],
      ),
    );
  }
}

/// 顶部大图：图片铺满宽度，底部渐隐到主题表面色，保证标题可读。
class _HeaderCover extends StatelessWidget {
  const _HeaderCover({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (url.isEmpty)
          ColoredBox(
            color: cs.surfaceContainerHigh,
            child: Icon(Icons.queue_music, size: 72, color: cs.outline),
          )
        else
          NetImage(
            url: url,
            fit: BoxFit.cover,
            errorWidget: ColoredBox(
              color: cs.surfaceContainerHigh,
              child: Icon(Icons.music_note, size: 72, color: cs.outline),
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                cs.surface.withValues(alpha: 0.35),
                cs.surface,
              ],
              stops: const [0.45, 0.8, 1],
            ),
          ),
        ),
      ],
    );
  }
}

/// 折叠头图顶部磨砂条：滚动越过阈值后渐显，
/// 对从下方滚过的歌曲列表做模糊（frost），保证 pinned 标题可读。
class _FrostHeaderBar extends StatefulWidget {
  const _FrostHeaderBar({required this.controller});

  final ScrollController controller;

  @override
  State<_FrostHeaderBar> createState() => _FrostHeaderBarState();
}

class _FrostHeaderBarState extends State<_FrostHeaderBar> {
  static const double _threshold = 90;
  static const double _fadeRange = 60;

  double _t = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_recalc);
    _recalc();
  }

  @override
  void didUpdateWidget(_FrostHeaderBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_recalc);
      widget.controller.addListener(_recalc);
      _recalc();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_recalc);
    super.dispose();
  }

  void _recalc() {
    final o = widget.controller.hasClients ? widget.controller.offset : 0.0;
    final t = ((o - _threshold) / _fadeRange).clamp(0.0, 1.0);
    if (t != _t && mounted) setState(() => _t = t);
  }

  @override
  Widget build(BuildContext context) {
    if (_t <= 0) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final top = MediaQuery.paddingOf(context).top;
    final height = top + kToolbarHeight;
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: ColoredBox(color: cs.surface.withValues(alpha: 0.55 * _t)),
          ),
        ),
      ),
    );
  }
}
