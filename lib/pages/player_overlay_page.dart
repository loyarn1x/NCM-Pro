import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/audio/lyrics.dart';
import '../../core/net/models.dart';
import '../ui/motion/curves.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/frost.dart';
import '../ui/widgets/song_actions.dart';

/// 播放页（App 内全屏覆盖层）：封面/控制 + 歌词/队列/评论页签。
class PlayerOverlayPage extends StatefulWidget {
  const PlayerOverlayPage({super.key});

  @override
  State<PlayerOverlayPage> createState() => _PlayerOverlayPageState();
}

class _PlayerOverlayPageState extends State<PlayerOverlayPage> {
  @override
  void initState() {
    super.initState();
    // 每次打开播放页刷新收藏状态（可能在其他设备上收藏过）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppServices.instance.player.refreshLikedState();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final player = context.player;
    final song = player.current;

    return Scaffold(
      body: song == null
          ? const EmptyState(text: '暂无播放', icon: Icons.music_off)
          : Stack(
              fit: StackFit.expand,
              children: [
                // 封面模糊背景
                AnimatedSwitcher(
                  duration: MotionDur.slow,
                  child: song.picUrl.isNotEmpty
                      ? NetImage(
                          key: ValueKey(song.picUrl),
                          url: song.picUrl,
                          fit: BoxFit.cover,
                        )
                      : const SizedBox(),
                ),
                Frost(
                  radius: 0,
                  sigma: 60,
                  opacity: 0.86,
                  child: const SizedBox.expand(),
                ),
                DefaultTabController(
                  length: 4,
                  child: Column(
                    children: [
                      AppBar(
                        backgroundColor: Colors.transparent,
                        title: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              song.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              song.artistText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                        leading: IconButton(
                          icon: const Icon(Icons.keyboard_arrow_down),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        actions: [
                          AnimatedBuilder(
                            animation: player,
                            builder: (context, _) {
                              final liked = player.isLiked(song.id);
                              return IconButton(
                                tooltip: liked ? '取消收藏' : '收藏',
                                icon: AnimatedSwitcher(
                                  duration: MotionDur.fast,
                                  child: Icon(
                                    liked
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    key: ValueKey(liked),
                                    color: liked ? cs.primary : null,
                                  ),
                                ),
                                onPressed: () async {
                                  if (!context.auth.isLoggedIn) {
                                    _snack(context, '请先登录');
                                    return;
                                  }
                                  await player.toggleLike(song);
                                  if (!context.mounted) return;
                                  final err = player.loadError;
                                  if (err != null) _snack(context, err);
                                },
                              );
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.more_vert),
                            onPressed: () => SongActions.show(
                              context,
                              song,
                              contextSongs: player.queue,
                              startIndex: player.index,
                            ),
                          ),
                        ],
                        bottom: TabBar(
                          indicatorColor: cs.primary,
                          labelColor: cs.onSurface,
                          unselectedLabelColor: cs.onSurfaceVariant,
                          tabs: const [
                            Tab(text: '封面'),
                            Tab(text: '歌词'),
                            Tab(text: '队列'),
                            Tab(text: '评论'),
                          ],
                        ),
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _CoverView(song: song),
                            _LyricsView(songId: song.id),
                            const _QueueView(),
                            _CommentsView(songId: song.id),
                          ],
                        ),
                      ),
                      _PlayerControls(song: song),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  void _snack(BuildContext context, String msg) {
    showAppSnackBar(context, msg);
  }
}

/// 封面视图：大图 + 歌曲信息，打开播放页时的视觉主体。
class _CoverView extends StatelessWidget {
  const _CoverView({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final dim = math
            .min(
              constraints.maxWidth - Spacing.s48,
              constraints.maxHeight - 150,
            )
            .clamp(96.0, 340.0);
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Spacing.s24),
            child: TweenAnimationBuilder<double>(
              key: ValueKey(song.id),
              tween: Tween(begin: 0.92, end: 1),
              duration: MotionDur.slow,
              curve: MotionCurve.standard,
              builder: (context, v, child) => Opacity(
                opacity: ((v - 0.92) / 0.08).clamp(0.0, 1.0),
                child: Transform.scale(scale: v, child: child),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: dim,
                    height: dim,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.28),
                          blurRadius: 32,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      child: song.picUrl.isEmpty
                          ? ColoredBox(
                              color: cs.surfaceContainerHigh,
                              child: Icon(
                                Icons.music_note,
                                size: dim * 0.28,
                                color: cs.outline,
                              ),
                            )
                          : NetImage(url: song.picUrl, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(height: Spacing.s24),
                  Text(
                    song.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: Spacing.s8),
                  Text(
                    song.artistText,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  if (song.album.isNotEmpty) ...[
                    const SizedBox(height: Spacing.s4),
                    Text(
                      '专辑 · ${song.album}',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: cs.outline),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 播放控制区：进度条 + 播放模式/上一首/播放/下一首。
class _PlayerControls extends StatelessWidget {
  const _PlayerControls({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final player = context.player;
    return SafeArea(
      top: false,
      child: Frost(
        radius: 0,
        sigma: 40,
        opacity: 0.6,
        child: Padding(
          padding: const EdgeInsets.all(Spacing.s16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: player,
                builder: (context, _) {
                  final total = player.duration.inMilliseconds.toDouble();
                  final pos = player.position.inMilliseconds.clamp(
                    0,
                    total > 0 ? total : 1,
                  );
                  return Column(
                    children: [
                      SliderTheme(
                        data: SliderThemeData(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 12,
                          ),
                          activeTrackColor: cs.primary,
                          inactiveTrackColor: cs.surfaceContainerHighest,
                          thumbColor: cs.primary,
                          overlayColor: cs.primary.withValues(alpha: 0.16),
                        ),
                        child: Slider(
                          value: pos.toDouble(),
                          max: total > 0 ? total : 1,
                          onChanged: total > 0
                              ? (v) => player.seekTo(
                                  Duration(milliseconds: v.toInt()),
                                )
                              : null,
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            formatMs(player.position.inMilliseconds),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                          Text(
                            formatMs(player.duration.inMilliseconds),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    icon: Icon(switch (player.mode) {
                      PlayMode.sequence => Icons.repeat,
                      PlayMode.repeatOne => Icons.repeat_one,
                      PlayMode.random => Icons.shuffle,
                    }),
                    tooltip: '切换播放模式',
                    onPressed: player.nextMode,
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_previous, size: 36),
                    onPressed: player.prev,
                  ),
                  AnimatedBuilder(
                    animation: player,
                    builder: (context, _) {
                      final busy = player.loading;
                      final disabled = busy || player.current == null;
                      return SizedBox(
                        width: 64,
                        height: 64,
                        child: FilledButton(
                          onPressed: disabled ? null : player.togglePlay,
                          style: FilledButton.styleFrom(
                            shape: const CircleBorder(),
                            backgroundColor: cs.primary,
                            foregroundColor: cs.onPrimary,
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(64, 64),
                            fixedSize: const Size(64, 64),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: AnimatedSwitcher(
                            duration: MotionDur.fast,
                            child: busy
                                ? SizedBox(
                                    key: ValueKey('busy${player.current?.id}'),
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: cs.onPrimary,
                                    ),
                                  )
                                : Transform.translate(
                                    // 播放三角视觉重心偏左，向右微调 2px 使其居中。
                                    offset: player.isPlaying
                                        ? Offset.zero
                                        : const Offset(2, 0),
                                    child: Icon(
                                      player.isPlaying
                                          ? Icons.pause
                                          : Icons.play_arrow,
                                      key: ValueKey(player.isPlaying),
                                      size: 34,
                                    ),
                                  ),
                          ),
                        ),
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next, size: 36),
                    onPressed: player.next,
                  ),
                  IconButton(
                    icon: const Icon(Icons.playlist_play, size: 28),
                    onPressed: () =>
                        DefaultTabController.of(context).animateTo(2),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 歌词视图：逐字高亮（YRC）或整句高亮（LRC），自动滚动 + 翻译。
class _LyricsView extends StatefulWidget {
  const _LyricsView({required this.songId});

  final int songId;

  @override
  State<_LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<_LyricsView> {
  ParsedLyric? _lyric;
  bool _loading = true;
  final _controller = ScrollController();
  int _lastLine = -1;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _LyricsView old) {
    super.didUpdateWidget(old);
    if (old.songId != widget.songId) _load();
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    _lastLine = -1;
    setState(() => _loading = true);
    ParsedLyric? parsed;
    try {
      final data = await context.client.lyric(widget.songId);
      parsed = LyricParser.parse(
        raw: data.raw,
        trans: data.trans,
        yrc: data.yrc,
      );
    } catch (_) {
      parsed = null;
    }
    if (!mounted || token != _loadToken) return;
    _lyric = parsed;
    setState(() => _loading = false);
    if (_controller.hasClients) _controller.jumpTo(0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_loading) return const LoadingState();
    if (_lyric == null || _lyric!.isEmpty) {
      return const EmptyState(icon: Icons.lyrics_outlined, text: '暂无歌词');
    }
    final player = context.player;
    return AnimatedBuilder(
      animation: player,
      builder: (context, _) {
        final t = player.position.inMilliseconds / 1000;
        final idx = _lyric!.currentIndexAt(t);
        // 自动滚动：等当前帧布局完成后再滚动，避免 build 阶段无 position。
        if (idx != _lastLine && idx >= 0) {
          _lastLine = idx;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !_controller.hasClients) return;
            final max = _controller.position.maxScrollExtent;
            final target = (idx * _lineHeight - 160).clamp(0.0, max);
            _controller.animateTo(
              target,
              duration: MotionDur.normal,
              curve: MotionCurve.entrance,
            );
          });
        }
        return ListView.builder(
          controller: _controller,
          padding: const EdgeInsets.symmetric(vertical: 160),
          itemCount: _lyric!.lines.length,
          itemBuilder: (context, i) {
            final line = _lyric!.lines[i];
            final active = i == idx;
            final lineWidget = line.chars != null
                ? _charKaraoke(line, t, active, cs)
                : Text(
                    line.text,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: active ? cs.onSurface : cs.onSurfaceVariant,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    ),
                  );
            return Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.s24,
                vertical: Spacing.s8,
              ),
              child: Column(
                children: [
                  AnimatedOpacity(
                    duration: MotionDur.fast,
                    opacity: active ? 1 : 0.6,
                    child: lineWidget,
                  ),
                  if (line.trans != null && active)
                    AnimatedOpacity(
                      duration: MotionDur.fast,
                      opacity: 0.75,
                      child: Text(
                        line.trans!,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: cs.primary),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  static const double _lineHeight = 48;

  /// 逐字卡拉OK渲染：已唱字亮色，未唱字暗色。
  Widget _charKaraoke(LyricLine line, double t, bool active, ColorScheme cs) {
    final chars = line.chars!;
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        for (final c in chars)
          Text(
            c.ch,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: c.time <= t
                  ? (active ? cs.primary : cs.onSurfaceVariant)
                  : cs.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

/// 队列视图：当前队列列表，点击切歌、移除。
class _QueueView extends StatelessWidget {
  const _QueueView();

  @override
  Widget build(BuildContext context) {
    final player = context.player;
    final cs = Theme.of(context).colorScheme;
    if (!player.hasQueue) {
      return const EmptyState(text: '队列为空', icon: Icons.queue_music);
    }
    return AnimatedBuilder(
      animation: player,
      builder: (context, _) => ListView.builder(
        padding: const EdgeInsets.only(bottom: 140),
        itemCount: player.queue.length,
        itemBuilder: (context, i) {
          final s = player.queue[i];
          final active = i == player.index;
          return ListTile(
            leading: Text(
              '${i + 1}',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: active ? cs.primary : cs.outline),
            ),
            title: Text(
              s.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: active ? cs.primary : cs.onSurface),
            ),
            subtitle: Text(
              s.artistText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              icon: Icon(Icons.close, size: 18, color: cs.onSurfaceVariant),
              tooltip: '从队列移除',
              onPressed: () => player.removeAt(i),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            onTap: () => player.playAt(i),
          );
        },
      ),
    );
  }
}

/// 评论视图（热评）。
class _CommentsView extends StatefulWidget {
  const _CommentsView({required this.songId});

  final int songId;

  @override
  State<_CommentsView> createState() => _CommentsViewState();
}

class _CommentsViewState extends State<_CommentsView> {
  List<MusicComment> _comments = [];
  bool _loading = true;
  String? _error;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _CommentsView old) {
    super.didUpdateWidget(old);
    if (old.songId != widget.songId) _load();
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final comments = await context.client.comments(widget.songId);
      if (!mounted || token != _loadToken) return;
      _comments = comments;
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      _error = e.toString();
    }
    if (mounted && token == _loadToken) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_loading) return const LoadingState();
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('评论获取失败'),
              const SizedBox(height: Spacing.s4),
              Text(
                _error!,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: Spacing.s12),
              FilledButton(onPressed: _load, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    if (_comments.isEmpty) {
      return const EmptyState(text: '暂无热评', icon: Icons.chat_bubble_outline);
    }
    return ListView.builder(
      padding: const EdgeInsets.all(Spacing.s16),
      itemCount: _comments.length,
      itemBuilder: (context, i) {
        final c = _comments[i];
        return Padding(
          padding: const EdgeInsets.only(bottom: Spacing.s16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CoverImage(url: httpsUrl(c.avatarUrl), size: 32, radius: 16),
              const SizedBox(width: Spacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.nickname,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ),
                        Icon(
                          Icons.thumb_up_alt_outlined,
                          size: 14,
                          color: cs.outline,
                        ),
                        const SizedBox(width: Spacing.s4),
                        Text(
                          '${c.likeCount}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: cs.outline),
                        ),
                      ],
                    ),
                    const SizedBox(height: Spacing.s4),
                    Text(
                      c.content,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
