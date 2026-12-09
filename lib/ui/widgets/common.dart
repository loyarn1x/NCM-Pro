import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/net/models.dart';
import '../layout/breakpoints.dart';
import '../motion/curves.dart';
import '../navigation/app_route_observer.dart';
import '../tokens.dart';

/// 全局统一浮动提示：始终避开迷你播放条，避免下载等通知遮挡控制条。
void showAppSnackBar(
  BuildContext context,
  String message, {
  SnackBarAction? action,
  Duration duration = const Duration(seconds: 2),
}) {
  var lifted = false;
  var lift = 0.0;
  try {
    final player = AppServices.instance.player;
    final routes = AppRouteObserver.instance;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (player.hasQueue &&
        !routes.playerOpen &&
        !keyboardOpen &&
        !routes.modalOpen) {
      lifted = true;
      // floating SnackBar 的基准位置已避开底部导航与系统安全区，
      // 这里只需再抬过迷你条本身。
      final hasNav =
          Scaffold.maybeOf(context)?.widget.bottomNavigationBar != null;
      if (routes.isRoot && hasNav) {
        lift =
            AppLayout.miniPlayerGap + AppLayout.miniPlayerHeight + Spacing.s8;
      } else if (routes.isRoot) {
        lift = Spacing.s16 + AppLayout.miniPlayerHeight + Spacing.s8;
      } else {
        lift = Spacing.s8 + AppLayout.miniPlayerHeight + Spacing.s8;
      }
    }
  } catch (_) {
    // 服务未就绪（极端启动阶段）时按普通位置展示。
  }
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: duration,
        action: action,
        margin: EdgeInsets.fromLTRB(
          Spacing.s16,
          0,
          Spacing.s16,
          lifted ? lift : Spacing.s16,
        ),
      ),
    );
}

/// 网易 CDN 对无 UA（dart:io 默认头）的请求一律 403，
/// 图片必须带浏览器 UA + Referer 拉取。全局唯一加载器 + 内存缓存。
class _NetImageFetcher {
  _NetImageFetcher._();

  static final instance = _NetImageFetcher._();

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 12),
      responseType: ResponseType.bytes,
      headers: {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 12) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        'Referer': 'https://music.163.com/',
      },
    ),
  );

  final Map<String, Uint8List> _mem = {};
  final Map<String, Future<Uint8List>> _inflight = {};

  Future<Uint8List> fetch(String url) {
    final hit = _mem[url];
    if (hit != null) return SynchronousFuture<Uint8List>(hit);
    final inflight = _inflight[url];
    if (inflight != null) return inflight;
    final task = () async {
      try {
        Object? lastError;
        // 弱网/CDN 抖动重试一次。
        for (var attempt = 0; attempt < 2; attempt++) {
          try {
            final r = await _dio.get<List<int>>(url);
            final bytes = Uint8List.fromList(r.data ?? []);
            if (bytes.isEmpty) throw StateError('empty image');
            _mem[url] = bytes;
            while (_mem.length > 400) {
              _mem.remove(_mem.keys.first);
            }
            return bytes;
          } catch (e) {
            lastError = e;
            if (attempt == 0) {
              await Future<void>.delayed(const Duration(milliseconds: 300));
            }
          }
        }
        throw lastError ?? StateError('image load failed');
      } finally {
        _inflight.remove(url);
      }
    }();
    _inflight[url] = task;
    return task;
  }
}

/// 网络封面（统一圆角/占位/错误处理）。
class CoverImage extends StatelessWidget {
  const CoverImage({
    super.key,
    required this.url,
    this.size = 48,
    this.radius = AppRadius.sm,
    this.placeholderIcon = Icons.music_note,
  });

  final String url;
  final double size;
  final double radius;
  final IconData placeholderIcon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final normalized = httpsUrl(url.trim());
    Widget box(Widget child) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
    if (normalized.isEmpty) {
      return box(Icon(placeholderIcon, size: size * 0.5, color: cs.outline));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: FutureBuilder<Uint8List>(
        future: _NetImageFetcher.instance.fetch(normalized),
        builder: (context, snap) {
          if (snap.hasData) {
            return Image.memory(
              snap.data!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            );
          }
          if (snap.hasError) {
            debugPrint('[cover] 加载失败: $normalized -> ${snap.error}');
            return box(
              Icon(
                Icons.broken_image_outlined,
                size: size * 0.4,
                color: cs.outline,
              ),
            );
          }
          return box(const SizedBox.shrink());
        },
      ),
    );
  }
}

/// 铺满父容器的网络图片（播放页背景 / 歌单大图），
/// 复用 [CoverImage] 的 UA/Referer 加载器，避免网易 CDN 403。
class NetImage extends StatelessWidget {
  const NetImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.errorWidget,
    this.placeholder,
  });

  final String url;
  final BoxFit fit;
  final Widget? errorWidget;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    final normalized = httpsUrl(url.trim());
    if (normalized.isEmpty) return errorWidget ?? const SizedBox.shrink();
    return FutureBuilder<Uint8List>(
      future: _NetImageFetcher.instance.fetch(normalized),
      builder: (context, snap) {
        if (snap.hasData) {
          return Image.memory(snap.data!, fit: fit, gaplessPlayback: true);
        }
        if (snap.hasError) {
          debugPrint('[image] 加载失败: $normalized -> ${snap.error}');
          return errorWidget ?? const SizedBox.shrink();
        }
        return placeholder ?? const SizedBox.shrink();
      },
    );
  }
}

/// 歌曲列表行：封面 + 标题/歌手 + 时长 + 尾部插槽。
class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.song,
    this.index,
    this.trailing,
    this.onTap,
    this.onLongPress,
  });

  final Song song;
  final int? index;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final player = context.player;
    final playing = player.isPlayingSong(song);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.s16,
          vertical: Spacing.s8,
        ),
        child: Row(
          children: [
            if (index != null)
              SizedBox(
                width: 28,
                child: playing
                    ? Icon(Icons.equalizer, size: 18, color: cs.primary)
                    : Text(
                        '$index',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: cs.outline),
                      ),
              ),
            CoverImage(url: song.picUrl, size: 48),
            const SizedBox(width: Spacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: playing ? cs.primary : cs.onSurface,
                      fontWeight: playing ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    song.artistText.isEmpty ? song.album : song.artistText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Spacing.s8),
            Text(
              _fmt(song.duration),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: cs.outline),
            ),
            if (trailing != null) ...[
              const SizedBox(width: Spacing.s4),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }

  static String _fmt(int ms) {
    final s = ms ~/ 1000;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }
}

String formatMs(int ms) {
  final s = ms ~/ 1000;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
}

/// 歌单封面卡片（横向流式）。
class PlaylistCard extends StatelessWidget {
  const PlaylistCard({super.key, required this.playlist, this.onTap});

  final Playlist playlist;
  final VoidCallback? onTap;

  /// 卡片所在横向列表应有的高度（封面 + 两行标题 + 作者）。
  static double heightOf(BuildContext context) =>
      windowSizeOf(context) == WindowSize.compact ? 176 : 208;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final wide = windowSizeOf(context) != WindowSize.compact;
    final size = wide ? 120.0 : 88.0;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: ConstrainedBox(
        constraints: BoxConstraints.tightFor(width: size),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: CoverImage(url: playlist.picUrl, size: size, radius: 0),
            ),
            const SizedBox(height: Spacing.s4),
            Text(
              playlist.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 2),
            Text(
              playlist.author.isNotEmpty ? playlist.author : '网易云音乐',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// 区块标题。
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.action,
    this.onAction,
  });

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.s16,
        Spacing.s16,
        Spacing.s16,
        Spacing.s12,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(color: cs.onSurface),
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Text(action!, style: TextStyle(color: cs.primary)),
            ),
        ],
      ),
    );
  }
}

/// 空状态。
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.icon = Icons.inbox_outlined,
    required this.text,
    this.buttonText,
    this.onButton,
  });

  final IconData icon;
  final String text;
  final String? buttonText;
  final VoidCallback? onButton;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.s32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: cs.outline),
            const SizedBox(height: Spacing.s16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (buttonText != null) ...[
              const SizedBox(height: Spacing.s16),
              FilledButton(onPressed: onButton, child: Text(buttonText!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// 加载指示。
class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.text});

  final String? text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          if (text != null) ...[
            const SizedBox(height: Spacing.s16),
            Text(
              text!,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

/// 错误状态。
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_outlined,
      text: message,
      buttonText: onRetry != null ? '重试' : null,
      onButton: onRetry,
    );
  }
}

/// 级联入场列表包装：为子项提供错峰淡入上浮（非滚动，嵌入已有列表）。
class StaggeredList extends StatelessWidget {
  const StaggeredList({super.key, required this.children, this.stagger = 1});

  final List<Widget> children;
  final int stagger;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < children.length; i++)
          _StaggeredItem(index: i * stagger, child: children[i]),
      ],
    );
  }
}

/// 可滚动版级联列表：用于页面主体（历史/下载/云盘/榜单等长列表）。
class StaggeredListView extends StatelessWidget {
  const StaggeredListView({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.only(bottom: 140),
    this.physics,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: padding,
      physics: physics,
      itemCount: children.length,
      itemBuilder: (context, i) => _StaggeredItem(index: i, child: children[i]),
    );
  }
}

class _StaggeredItem extends StatefulWidget {
  const _StaggeredItem({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_StaggeredItem> createState() => _StaggeredItemState();
}

class _StaggeredItemState extends State<_StaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: MotionDur.normal,
  );

  @override
  void initState() {
    super.initState();
    // 长列表最多错峰 12 项，避免后面的内容等太久才出现。
    final step = widget.index > 12 ? 12 : widget.index;
    Future.delayed(MotionDur.staggerStep * step, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = CurvedAnimation(
          parent: _c,
          curve: MotionCurve.entrance,
        ).value;
        // 淡入 + 上浮 + 轻微缩放，层次更柔和。
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, (1 - v) * 16),
            child: Transform.scale(
              scale: 0.94 + 0.06 * v,
              child: child,
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// 折叠头图页面的顶栏标题：未滚动时隐藏，
/// 滚动越过 [threshold] 后在 [fadeRange] 区间内随顶栏背景一同渐显。
class ScrollRevealTitle extends StatefulWidget {
  const ScrollRevealTitle({
    super.key,
    required this.controller,
    required this.child,
    this.threshold = 90,
    this.fadeRange = 60,
  });

  /// 页面 CustomScrollView 的 controller。
  final ScrollController controller;
  final Widget child;
  final double threshold;
  final double fadeRange;

  @override
  State<ScrollRevealTitle> createState() => _ScrollRevealTitleState();
}

class _ScrollRevealTitleState extends State<ScrollRevealTitle> {
  double _t = 0;

  void _recalc() {
    final o = widget.controller.hasClients ? widget.controller.offset : 0.0;
    final t = ((o - widget.threshold) / widget.fadeRange).clamp(0.0, 1.0);
    if (t != _t && mounted) setState(() => _t = t);
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_recalc);
    _recalc();
  }

  @override
  void didUpdateWidget(ScrollRevealTitle oldWidget) {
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

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: _t < 1,
      child: Opacity(opacity: _t, child: widget.child),
    );
  }
}

/// 计算封面图的主色（平均色 + 提升饱和度），用于播放页沉浸背景。
/// 图片字节走全局缓存加载器；解码按 16x16 缩略进行，开销可忽略。
Future<Color?> dominantCoverColor(String url) async {
  final normalized = httpsUrl(url.trim());
  if (normalized.isEmpty) return null;
  try {
    final bytes = await _NetImageFetcher.instance.fetch(normalized);
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 16,
      targetHeight: 16,
    );
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    frame.image.dispose();
    if (data == null) return null;
    final px = data.buffer.asUint8List();
    final n = px.length ~/ 4;
    if (n == 0) return null;
    var r = 0, g = 0, b = 0;
    for (var i = 0; i < px.length; i += 4) {
      r += px[i];
      g += px[i + 1];
      b += px[i + 2];
    }
    final avg = Color.fromARGB(255, r ~/ n, g ~/ n, b ~/ n);
    final hsl = HSLColor.fromColor(avg);
    // 提升饱和度并压住明度区间，保证前景白字可读（参考图1的品红效果）。
    return hsl
        .withSaturation((hsl.saturation * 1.7).clamp(0.35, 0.85))
        .withLightness(hsl.lightness.clamp(0.28, 0.52))
        .toColor();
  } catch (_) {
    return null;
  }
}
