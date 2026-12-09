import 'dart:math' show pow;
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../ui/motion/app_page_route.dart';
import '../ui/motion/cover_fly.dart';
import '../ui/motion/curves.dart';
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
          key: CoverFly.pageRootKey,
          fit: StackFit.expand,
          children: [
            _Background(coverUrl: song?.picUrl ?? ''),
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  const _DragHandle(),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: MotionCurve.standard,
                      switchOutCurve: MotionCurve.standard,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.025),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      ),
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
        return song == null ? const _EmptyPane() : _MainView(song: song);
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
// 顶部拖动柄：跟手拖拽——页面（sheet 窗口）随手指实时收缩，
// 停住不松手则停在当前进度；松手时按甩动速度/当前位置决定关闭或弹回。
// ═══════════════════════════════════════════════════════════════════════════

class _DragHandle extends StatefulWidget {
  const _DragHandle();

  @override
  State<_DragHandle> createState() => _DragHandleState();
}

class _DragHandleState extends State<_DragHandle> {
  /// 拖动开始时的转场进度（1=全屏，0=收回到 mini 播放条）。
  double? _dragStartT;

  /// 拖动开始时手指的屏幕 y 坐标（位移用 position 差值累计，不用帧增量）。
  double? _dragStartY;

  /// 窗口收缩全程对应的拖动距离（mini 条顶边的屏幕 y 坐标）。
  double _barTop = 0;

  /// 当前 route 的转场控制器（可直接逆向驱动 value）。
  AnimationController? _controller;

  @override
  Widget build(BuildContext context) {
    // 手势区域加高到 48px：只给 25px 细条的话，从屏幕顶缘下滑
    // 会被系统通知栏抢走手势，页面收不回去。
    // 同时提供可见的下拉箭头（提示可下滑收起）与点按收起。
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).maybePop(),
      onVerticalDragStart: _onDragStart,
      onVerticalDragUpdate: _onDragUpdate,
      onVerticalDragEnd: _onDragEnd,
      onVerticalDragCancel: _onDragCancel,
      child: SizedBox(
        height: 48,
        width: double.infinity,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 4),
            const Icon(
              Icons.keyboard_arrow_down,
              size: 18,
              color: Colors.white70,
            ),
          ],
        ),
      ),
    );
  }

  void _onDragStart(DragStartDetails d) {
    final route = ModalRoute.of(context);
    final c = route?.controller;
    if (c is! AnimationController) return;
    _controller = c;
    // 拖拽期间窗口线性 1:1 跟手（转场层按此标志切换线性映射）。
    AppPlayerRoute.userDragging = true;
    // 手指位置 1:1 对应窗口顶边：拖满 mini 条顶边距离即完全收回。
    _barTop = CoverFly.peekBar()?.top ??
        MediaQuery.sizeOf(context).height - 96;
    // 拖动开始若转场还在播（极快点击场景），从当前进度接管。
    _dragStartT = c.value.clamp(0.0, 1.0);
    _dragStartY = d.globalPosition.dy;
  }

  void _onDragUpdate(DragUpdateDetails d) {
    final c = _controller;
    final t0 = _dragStartT;
    final y0 = _dragStartY;
    if (c == null || t0 == null || y0 == null) return;
    // 累计位移（当前手指 y - 起始 y），1:1 跟手；value setter 会停掉残余动画。
    final dy = d.globalPosition.dy - y0;
    final t = (t0 - dy / _barTop).clamp(0.0, 1.0);
    c.value = t;
  }

  /// 把线性视觉进度换算回缓动域原始值（easeOutCubic 反函数），
  /// 松手后缓动动画从同一视觉位置无缝接手，不跳变。
  double _curveDomain(double linear) =>
      1 - pow(1 - linear, 1 / 3).toDouble();

  void _release() {
    final c = _controller;
    if (c == null || _dragStartT == null) return;
    final v = _lastVelocity;
    final tLin = c.value;
    _dragStartT = null;
    _dragStartY = null;
    AppPlayerRoute.userDragging = false;
    // 视觉位置不变地交还缓动曲线域。
    c.value = _curveDomain(tLin);
    // 快速向下甩 → 直接关闭；拖过半程 → 关闭；否则弹回展开。
    if (v > 500 || tLin < 0.55) {
      Navigator.of(context).maybePop();
    } else {
      c.forward();
    }
  }

  double _lastVelocity = 0;

  void _onDragEnd(DragEndDetails d) {
    _lastVelocity = d.primaryVelocity ?? 0;
    _release();
  }

  void _onDragCancel() {
    _lastVelocity = 0;
    _release();
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 通用小组件
// ═══════════════════════════════════════════════════════════════════════════

/// 歌手/来源胶囊：小头像 + 名字（图1 "Rigo Rangel" / 图3 "Jasmine Garcia"）。
class _ArtistPill extends StatefulWidget {
  const _ArtistPill({required this.song, this.compact = false});
  final Song song;
  final bool compact;

  @override
  State<_ArtistPill> createState() => _ArtistPillState();
}

class _ArtistPillState extends State<_ArtistPill> {
  /// 歌手头像缓存：歌手头像接口只认 artist id，歌曲列表接口不给。
  static final Map<int, String> _picCache = {};

  String _pic = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_ArtistPill old) {
    super.didUpdateWidget(old);
    if (old.song.id != widget.song.id) _load();
  }

  Future<void> _load() async {
    final song = widget.song;
    // 歌曲接口本身带了真头像时直接用。
    final direct = song.firstArtistPic;
    if (direct.isNotEmpty) {
      if (mounted) setState(() => _pic = direct);
      return;
    }
    final id = song.firstArtistId;
    if (id == null) {
      if (mounted) setState(() => _pic = song.picUrl);
      return;
    }
    final cached = _picCache[id];
    if (cached != null) {
      if (mounted) setState(() => _pic = cached);
      return;
    }
    // 先兜底封面占位，再异步拉真头像。
    if (mounted) setState(() => _pic = song.picUrl);
    final pic = await AppServices.instance.client.artistPic(id);
    if (pic.isEmpty) return;
    _picCache[id] = pic;
    if (mounted && widget.song.id == song.id) setState(() => _pic = pic);
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final compact = widget.compact;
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
              child: _pic.isNotEmpty
                  ? NetImage(url: _pic, fit: BoxFit.cover)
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
    // 队列视图：封面对齐右侧文字块两端（顶=胶囊顶，底=歌手名下边距）。
    final coverSize = showPill ? 78.0 : 64.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(showPill ? 16 : 14),
            child: SizedBox(
              width: coverSize,
              height: coverSize,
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
            child: SizedBox(
              height: coverSize,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: showPill
                    ? MainAxisAlignment.spaceBetween
                    : MainAxisAlignment.center,
                children: [
                  if (showPill) _ArtistPill(song: song, compact: true),
                  // 歌名过长时横向滚动显示（不截断）。
                  _MarqueeText(
                    song.name,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: showPill ? 17 : 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    song.artistText.isEmpty ? song.album : song.artistText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontSize: showPill ? 12 : 13,
                    ),
                  ),
                ],
              ),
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

/// 单行文字：放不下时自动横向滚动（先停一下 → 滚到末尾 → 停一下 → 回滚）。
class _MarqueeText extends StatefulWidget {
  const _MarqueeText(this.text, {required this.style});
  final String text;
  final TextStyle style;

  @override
  State<_MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<_MarqueeText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  double _distance = 0;

  @override
  void didUpdateWidget(_MarqueeText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _ctl.stop();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, cons) {
        final tp = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: 1,
          textDirection: TextDirection.ltr,
        )..layout();
        final maxWidth =
            cons.maxWidth.isFinite ? cons.maxWidth : tp.width;
        final overflow = tp.width - maxWidth;
        if (overflow <= 0.5) {
          if (_ctl.isAnimating) _ctl.stop();
          return Text(
            widget.text,
            maxLines: 1,
            style: widget.style,
          );
        }
        const gap = 32.0;
        final distance = overflow + gap;
        if (distance != _distance) {
          _distance = distance;
          _ctl.duration = Duration(
            milliseconds: 2400 + (distance / 26 * 1000).round(),
          );
        }
        if (!_ctl.isAnimating) _ctl.repeat(reverse: true);
        return ClipRect(
          child: AnimatedBuilder(
            animation: _ctl,
            builder: (context, _) {
              // 两端各停留一会，中间匀速滚动。
              final p = const Interval(0.14, 0.86, curve: Curves.easeInOut)
                  .transform(_ctl.value);
              return Transform.translate(
                offset: Offset(-distance * p, 0),
                child: Text(
                  widget.text,
                  maxLines: 1,
                  softWrap: false,
                  style: widget.style,
                ),
              );
            },
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 主视图（图3）：大封面 + 胶囊 + 信息行
// ═══════════════════════════════════════════════════════════════════════════

class _MainView extends StatefulWidget {
  const _MainView({required this.song});
  final Song song;

  @override
  State<_MainView> createState() => _MainViewState();
}

class _MainViewState extends State<_MainView> {
  final GlobalKey _coverKey = GlobalKey();

  /// 转场进行中隐藏真封面（由转场层浮层封面呈现衔接），完成后显示。
  /// 按动画【状态】二值切换（仅在 forward/reverse/completed 边沿触发
  /// 一次重绘），绝不监听逐帧 value——Impeller 灰块 bug 的触发条件。
  bool _coverShown = false;

  Animation<double>? _routeAnim;

  @override
  void initState() {
    super.initState();
    // 首帧测量大封面位置，登记给转场层做封面衔接。
    // 关键：以页面根节点为参照测量（ancestor: pageRoot），得到的是
    // 内容坐标系——与转场窗口位置/进度完全无关，所以切歌重建、
    // 拖拽中重建都不会算歪。t=1 时内容坐标即屏幕坐标，转场层可直接用它。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ro = _coverKey.currentContext?.findRenderObject();
      if (ro is! RenderBox || !ro.attached || !ro.hasSize) return;
      final rootRO = CoverFly.pageRootKey.currentContext?.findRenderObject();
      final rect = rootRO is RenderBox
          ? ro.localToGlobal(Offset.zero, ancestor: rootRO) & ro.size
          : ro.localToGlobal(Offset.zero) & ro.size;
      CoverFly.registerTarget(rect);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final anim = ModalRoute.of(context)?.animation;
    if (anim == null || identical(anim, _routeAnim)) return;
    _routeAnim?.removeStatusListener(_onRouteStatus);
    _routeAnim = anim;
    anim.addStatusListener(_onRouteStatus);
    // 歌曲切换等中途重建时，直接按当前状态对齐（completed 即显示）。
    _coverShown = anim.status == AnimationStatus.completed;
  }

  void _onRouteStatus(AnimationStatus status) {
    final shown = status == AnimationStatus.completed;
    if (shown != _coverShown) setState(() => _coverShown = shown);
  }

  @override
  void dispose() {
    _routeAnim?.removeStatusListener(_onRouteStatus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    return LayoutBuilder(
      builder: (context, cons) {
        final coverSize = (cons.maxWidth - 56).clamp(140.0, cons.maxHeight - 190.0);
        final cover = Container(
          key: _coverKey,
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
        );
        return Column(
          children: [
            const SizedBox(height: 12),
            // 转场期间隐藏真封面（衔接由转场层浮层封面呈现，见 AppPlayerRoute）。
            // 封面尺寸全程固定：任何逐帧改尺寸/重绘都会触发 Impeller 的
            // 未初始化纹理灰块；显隐只按转场状态二值切换。
            Opacity(
              opacity: _coverShown ? 1 : 0,
              child: SizedBox(
                width: coverSize,
                height: coverSize,
                child: cover,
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
            // 标题与底部控制区保持紧凑间距；小屏时自动压缩防溢出。
            Flexible(child: const SizedBox(height: 10)),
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
        // 模式胶囊行：随机 / 列表循环 / 无限播放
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
                icon: Icons.repeat_one_rounded,
                active: player.mode == PlayMode.repeatOne,
                onTap: () => _setMode(player, PlayMode.repeatOne),
              ),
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
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── 进度条：自绘胶囊，两端与下方时间数字的边缘严格对齐 ──
          _BarSlider(
            value: progress,
            height: 5,
            onChanged: (v) {
              if (durMs <= 0) return;
              player.seekTo(Duration(milliseconds: (v * durMs).round()));
            },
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
          // ── 音量条（比进度条短，无 thumb 圆点）──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 44),
            child: Row(
              children: [
                Icon(Icons.volume_down_rounded,
                    size: 18, color: Colors.white.withValues(alpha: 0.6)),
                const SizedBox(width: 8),
                Expanded(
                  child: _BarSlider(
                    value: volume,
                    height: 3,
                    activeColor: Colors.white.withValues(alpha: 0.85),
                    inactiveColor: Colors.white.withValues(alpha: 0.2),
                    onChanged: onVolumeChanged,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.volume_up_rounded,
                    size: 18, color: Colors.white.withValues(alpha: 0.6)),
              ],
            ),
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

/// 自绘胶囊进度/音量条：无 thumb、无 Slider 内部留白，
/// 左右两端严格贴齐父级可用宽度（保证与时间数字边缘对齐）。
class _BarSlider extends StatelessWidget {
  const _BarSlider({
    required this.value,
    required this.onChanged,
    this.height = 5,
    this.activeColor = Colors.white,
    this.inactiveColor,
  });
  final double value;
  final ValueChanged<double> onChanged;
  final double height;
  final Color activeColor;
  final Color? inactiveColor;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, cons) {
        void update(Offset local) {
          final w = cons.maxWidth;
          if (w <= 0) return;
          onChanged((local.dx / w).clamp(0.0, 1.0));
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => update(d.localPosition),
          onHorizontalDragStart: (d) => update(d.localPosition),
          onHorizontalDragUpdate: (d) => update(d.localPosition),
          child: SizedBox(
            height: 26,
            width: double.infinity,
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(height / 2),
                child: SizedBox(
                  height: height,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: inactiveColor ??
                            Colors.white.withValues(alpha: 0.3),
                      ),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: v,
                        child: ColoredBox(color: activeColor),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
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
