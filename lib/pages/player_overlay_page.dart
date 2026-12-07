import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../ui/tokens.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/lyrics_view.dart';
import '../ui/widgets/song_actions.dart';

/// 播放页三个主视图。
enum PlayerView { main, lyrics, queue }

class PlayerOverlayPage extends StatefulWidget {
  const PlayerOverlayPage({super.key});

  @override
  State<PlayerOverlayPage> createState() => _PlayerOverlayPageState();
}

class _PlayerOverlayPageState extends State<PlayerOverlayPage> {
  PlayerView _view = PlayerView.main;
  double _volume = 1.0;

  void _setView(PlayerView v) {
    if (_view == v) return;
    setState(() => _view = v);
  }

  @override
  Widget build(BuildContext context) {
    final player = context.player;
    final song = player.current;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            _Background(coverUrl: song?.picUrl ?? ''),
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  _DragHandle(),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      child: KeyedSubtree(
                        key: ValueKey('${_view.name}-${song?.id ?? 0}'),
                        child: _buildPane(song, player),
                      ),
                    ),
                  ),
                  if (_view != PlayerView.lyrics)
                    _BottomControls(
                      view: _view,
                      volume: _volume,
                      onVolumeChanged: (v) {
                        setState(() => _volume = v);
                        AppServices.instance.player.setVolume(v);
                      },
                      onView: _setView,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPane(Song? song, dynamic player) {
    switch (_view) {
      case PlayerView.main:
        return song == null
            ? const _EmptyPane()
            : _MainView(song: song);
      case PlayerView.lyrics:
        return song == null
            ? const _EmptyPane()
            : _LyricsPane(song: song);
      case PlayerView.queue:
        return const _QueuePane();
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 背景：封面主色 + 大模糊封面叠加 + 暗色渐变（图1 品红 / 图3 灰调都由主色驱动）
// ═══════════════════════════════════════════════════════════════════════════

class _Background extends StatefulWidget {
  const _Background({required this.coverUrl});
  final String coverUrl;

  @override
  State<_Background> createState() => _BackgroundState();
}

class _BackgroundState extends State<_Background> {
  Color _base = const Color(0xFF33343A);
  String? _loadedUrl;

  @override
  void initState() {
    super.initState();
    _compute();
  }

  @override
  void didUpdateWidget(_Background oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coverUrl != widget.coverUrl) _compute();
  }

  Future<void> _compute() async {
    final url = widget.coverUrl;
    if (url.isEmpty || url == _loadedUrl) return;
    _loadedUrl = url;
    final color = await dominantCoverColor(url);
    if (mounted && color != null && url == widget.coverUrl) {
      setState(() => _base = color);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 600),
          color: _base,
        ),
        if (widget.coverUrl.isNotEmpty)
          Opacity(
            opacity: 0.38,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
              child: NetImage(url: widget.coverUrl, fit: BoxFit.cover),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x22000000),
                Color(0x00000000),
                Color(0x66000000),
              ],
              stops: [0, 0.45, 1],
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 顶部拖动柄（下拉关闭）
// ═══════════════════════════════════════════════════════════════════════════

class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v > 350) Navigator.of(context).maybePop();
      },
      child: Center(
        child: Container(
          width: 40,
          height: 5,
          margin: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 通用小组件
// ═══════════════════════════════════════════════════════════════════════════

/// 歌手/来源胶囊：小头像 + 名字（图1 "Rigo Rangel" / 图3 "Jasmine Garcia"）。
class _ArtistPill extends StatelessWidget {
  const _ArtistPill({required this.song, this.compact = false});
  final Song song;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final pic = song.firstArtistPic;
    final name = song.artists.isNotEmpty ? song.artists.first : '';
    if (name.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipOval(
            child: SizedBox(
              width: compact ? 16 : 20,
              height: compact ? 16 : 20,
              child: pic.isNotEmpty
                  ? NetImage(url: pic, fit: BoxFit.cover)
                  : ColoredBox(
                      color: Colors.white24,
                      child: Icon(Icons.person, size: compact ? 10 : 13, color: Colors.white),
                    ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            name,
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 11 : 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// 圆形半透明按钮：星标 / 更多（图1、图3 右上角）。
class _CircleAction extends StatelessWidget {
  const _CircleAction({required this.icon, required this.onTap, this.iconSize = 18});
  final IconData icon;
  final VoidCallback onTap;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.25),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: iconSize, color: Colors.white),
      ),
    );
  }
}

/// 星标收藏按钮。
class _StarButton extends StatefulWidget {
  const _StarButton({required this.song});
  final Song song;

  @override
  State<_StarButton> createState() => _StarButtonState();
}

class _StarButtonState extends State<_StarButton> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    final player = context.player;
    final liked = player.isLiked(widget.song.id);
    return _CircleAction(
      icon: liked ? Icons.star_rounded : Icons.star_border_rounded,
      iconSize: 22,
      onTap: _loading
          ? () {}
          : () async {
              setState(() => _loading = true);
              try {
                await player.toggleLike(widget.song);
              } finally {
                if (mounted) setState(() => _loading = false);
              }
            },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 紧凑头部（队列/歌词视图顶部）：小封面 + 歌名/歌手 + 星标 + 更多
// ═══════════════════════════════════════════════════════════════════════════

class _CompactHeader extends StatelessWidget {
  const _CompactHeader({required this.song, this.showPill = false});
  final Song song;
  final bool showPill;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 64,
              height: 64,
              child: song.picUrl.isNotEmpty
                  ? NetImage(url: song.picUrl, fit: BoxFit.cover)
                  : ColoredBox(
                      color: Colors.white24,
                      child: const Icon(Icons.music_note, color: Colors.white70),
                    ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showPill) _ArtistPill(song: song, compact: true),
                if (showPill) const SizedBox(height: 4),
                Text(
                  song.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  song.artistText.isEmpty ? song.album : song.artistText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _StarButton(song: song),
          const SizedBox(width: 10),
          _CircleAction(
            icon: Icons.more_horiz,
            onTap: () => SongActions.show(
              context,
              song,
              contextSongs: context.player.queue,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 主视图（图3）：大封面 + 胶囊 + 信息行
// ═══════════════════════════════════════════════════════════════════════════

class _MainView extends StatelessWidget {
  const _MainView({required this.song});
  final Song song;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, cons) {
        final coverSize = (cons.maxWidth - 56).clamp(140.0, cons.maxHeight - 190.0);
        return Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: coverSize,
              height: coverSize,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    blurRadius: 36,
                    offset: const Offset(0, 16),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: song.picUrl.isNotEmpty
                    ? NetImage(url: song.picUrl, fit: BoxFit.cover)
                    : ColoredBox(
                        color: Colors.white24,
                        child: const Icon(Icons.music_note, color: Colors.white70, size: 64),
                      ),
              ),
            ),
            const SizedBox(height: 20),
            // 歌手胶囊
            _ArtistPill(song: song),
            const SizedBox(height: 10),
            // 歌名 / 歌手 / 星标 / 更多
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          song.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          song.artistText.isEmpty ? song.album : song.artistText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _StarButton(song: song),
                  const SizedBox(width: 10),
                  _CircleAction(
                    icon: Icons.more_horiz,
                    onTap: () => SongActions.show(
                      context,
                      song,
                      contextSongs: context.player.queue,
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
          ],
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 歌词面板（图2）：紧凑头部 + 左对齐渐变歌词，无底部控制区
// ═══════════════════════════════════════════════════════════════════════════

class _LyricsPane extends StatelessWidget {
  const _LyricsPane({required this.song});
  final Song song;

  @override
  Widget build(BuildContext context) {
    final player = context.player;
    return Column(
      children: [
        _CompactHeader(song: song),
        const SizedBox(height: 8),
        Expanded(
          child: LyricsView(
            songId: song.id,
            position: player.position,
            style: LyricsStyle.hero,
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 队列面板（图1）：紧凑头部 + 模式胶囊 + Continue Playing + 圆形封面列表
// ═══════════════════════════════════════════════════════════════════════════

class _QueuePane extends StatelessWidget {
  const _QueuePane();

  @override
  Widget build(BuildContext context) {
    final player = context.player;
    final queue = player.queue;
    final song = player.current;

    if (queue.isEmpty) return const _EmptyPane();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (song != null) _CompactHeader(song: song, showPill: true),
        const SizedBox(height: 14),
        // 模式胶囊行：随机 / 列表循环 / 无限播放 / 音质
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              _ModePill(
                icon: Icons.shuffle_rounded,
                active: player.mode == PlayMode.random,
                onTap: () => _setMode(player, PlayMode.random),
              ),
              const SizedBox(width: 10),
              _ModePill(
                icon: Icons.repeat_rounded,
                active: player.mode == PlayMode.sequence,
                onTap: () => _setMode(player, PlayMode.sequence),
              ),
              const SizedBox(width: 10),
              _ModePill(
                icon: Icons.all_inclusive_rounded,
                active: player.mode == PlayMode.repeatOne,
                onTap: () => _setMode(player, PlayMode.repeatOne),
              ),
              const SizedBox(width: 10),
              const _QualityPill(),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Continue Playing',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                player.queueSource.isEmpty
                    ? '来自当前队列'
                    : 'From ${player.queueSource}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 12),
            itemCount: queue.length,
            itemBuilder: (context, i) {
              final s = queue[i];
              final current = i == player.index;
              return _QueueRow(
                song: s,
                current: current,
                onTap: () => player.playAt(i),
                onLongPress: () => SongActions.show(
                  context,
                  s,
                  contextSongs: queue,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _setMode(dynamic player, PlayMode target) {
    var guard = 0;
    while (player.mode != target && guard < 3) {
      player.nextMode();
      guard++;
    }
  }
}

/// 模式胶囊（图1 顶部四个胶囊之一）。
class _ModePill extends StatelessWidget {
  const _ModePill({required this.icon, required this.active, required this.onTap});
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            color: active
                ? Colors.white.withValues(alpha: 0.32)
                : Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Icon(
            icon,
            size: 20,
            color: active ? Colors.white : Colors.white.withValues(alpha: 0.75),
          ),
        ),
      ),
    );
  }
}

/// 音质胶囊（图1 第四个胶囊）：显示当前歌曲音质标签。
class _QualityPill extends StatelessWidget {
  const _QualityPill();

  @override
  Widget build(BuildContext context) {
    final song = context.player.current;
    final label = switch (song?.level ?? '') {
      'hires' => 'Hi-Res',
      'lossless' => '无损',
      'exhigh' => '极高',
      'higher' => '较高',
      'standard' => '标准',
      _ => '',
    };
    return Expanded(
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Center(
          child: Text(
            label.isEmpty ? '音质' : label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// 队列行（图1）：圆形封面 + 歌名/歌手 + 拖动柄样式图标。
class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.song,
    required this.current,
    required this.onTap,
    this.onLongPress,
  });
  final Song song;
  final bool current;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
        child: Row(
          children: [
            ClipOval(
              child: SizedBox(
                width: 44,
                height: 44,
                child: song.picUrl.isNotEmpty
                    ? NetImage(url: song.picUrl, fit: BoxFit.cover)
                    : ColoredBox(
                        color: Colors.white24,
                        child: const Icon(Icons.music_note, size: 20, color: Colors.white70),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    song.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: current ? 1.0 : 0.9),
                      fontSize: 15,
                      fontWeight: current ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    song.artistText.isEmpty ? song.album : song.artistText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.reorder_rounded,
              size: 20,
              color: Colors.white.withValues(alpha: 0.45),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 底部控制区（主/队列视图共享）：进度 → ⏪⏸⏩ → 音量 → 功能行
// ═══════════════════════════════════════════════════════════════════════════

class _BottomControls extends StatelessWidget {
  const _BottomControls({
    required this.view,
    required this.volume,
    required this.onVolumeChanged,
    required this.onView,
  });
  final PlayerView view;
  final double volume;
  final ValueChanged<double> onVolumeChanged;
  final ValueChanged<PlayerView> onView;

  @override
  Widget build(BuildContext context) {
    final player = context.player;
    final song = player.current;
    final posMs = player.position.inMilliseconds;
    final durMs = player.duration.inMilliseconds;
    final remaining = durMs - posMs;
    final progress = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── 进度条 ──
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white.withValues(alpha: 0.3),
              thumbColor: Colors.white,
              overlayColor: Colors.white24,
            ),
            child: Slider(
              value: progress,
              onChanged: (v) {
                if (durMs <= 0) return;
                player.seekTo(Duration(milliseconds: (v * durMs).round()));
              },
            ),
          ),
          // ── 时间行（队列视图中间插音质标签，对应图1 Dolby Atmos）──
          SizedBox(
            width: double.infinity,
            child: Row(
              children: [
                Text(
                  _fmt(posMs),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 12,
                  ),
                ),
                Expanded(
                  child: view == PlayerView.queue
                      ? _QualityLabel(song: song)
                      : const SizedBox.shrink(),
                ),
                Text(
                  '-${_fmt(remaining)}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          // ── 主控制：iOS 风格 ⏪ ⏸ ⏩，无圆底 ──
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  icon: const Icon(Icons.fast_rewind_rounded),
                  iconSize: 36,
                  color: Colors.white,
                  onPressed: () => player.prev(),
                ),
                IconButton(
                  icon: Icon(player.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded),
                  iconSize: 52,
                  color: Colors.white,
                  onPressed: () => player.togglePlay(),
                ),
                IconButton(
                  icon: const Icon(Icons.fast_forward_rounded),
                  iconSize: 36,
                  color: Colors.white,
                  onPressed: () => player.next(),
                ),
              ],
            ),
          ),
          // ── 音量条 ──
          Row(
            children: [
              Icon(Icons.volume_down_rounded,
                  size: 18, color: Colors.white.withValues(alpha: 0.6)),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
                    activeTrackColor: Colors.white.withValues(alpha: 0.85),
                    inactiveTrackColor: Colors.white.withValues(alpha: 0.2),
                    thumbColor: Colors.white.withValues(alpha: 0.85),
                    overlayColor: Colors.white24,
                  ),
                  child: Slider(value: volume, onChanged: onVolumeChanged),
                ),
              ),
              Icon(Icons.volume_up_rounded,
                  size: 18, color: Colors.white.withValues(alpha: 0.6)),
            ],
          ),
          const SizedBox(height: 6),
          // ── 功能行：歌词 / 歌词胶囊(位置角标) / 队列 ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _BottomTab(
                icon: Icons.chat_bubble_outline_rounded,
                active: view == PlayerView.lyrics,
                onTap: () => onView(PlayerView.lyrics),
              ),
              _CenterPill(
                badge: player.index >= 0 ? '${player.index + 1}' : '',
                onTap: () => onView(PlayerView.lyrics),
              ),
              _BottomTab(
                icon: Icons.format_list_bulleted_rounded,
                active: view == PlayerView.queue,
                onTap: () => onView(PlayerView.queue),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _fmt(int ms) {
    final s = (ms.abs() ~/ 1000);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
}

/// 底部功能行圆钮（激活 = 白底黑图标，对应图1 右下角）。
class _BottomTab extends StatelessWidget {
  const _BottomTab({required this.icon, required this.active, required this.onTap});
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: active
              ? Colors.white.withValues(alpha: 0.9)
              : Colors.transparent,
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 20,
          color: active ? Colors.black87 : Colors.white.withValues(alpha: 0.85),
        ),
      ),
    );
  }
}

/// 中间胶囊：© 歌词入口 + 队列位置角标（图3 "© | ③"）。
class _CenterPill extends StatelessWidget {
  const _CenterPill({required this.badge, required this.onTap});
  final String badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.copyright_rounded,
              size: 16,
              color: Colors.white.withValues(alpha: 0.9),
            ),
            if (badge.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    badge,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 音质标签（进度条中间，对应图1 "Dolby Atmos"）。
class _QualityLabel extends StatelessWidget {
  const _QualityLabel({required this.song});
  final Song? song;

  @override
  Widget build(BuildContext context) {
    final label = switch (song?.level ?? '') {
      'hires' => 'Hi-Res',
      'lossless' => '无损',
      'exhigh' => '极高',
      'higher' => '较高',
      'standard' => '标准',
      _ => '',
    };
    if (label.isEmpty) return const SizedBox.shrink();
    return Center(
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.75),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 空状态
// ═══════════════════════════════════════════════════════════════════════════

class _EmptyPane extends StatelessWidget {
  const _EmptyPane();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.music_off_rounded,
              size: 48, color: Colors.white.withValues(alpha: 0.4)),
          const SizedBox(height: 12),
          Text(
            '队列为空',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.6),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
