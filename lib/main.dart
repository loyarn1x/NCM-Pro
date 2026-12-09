import 'dart:math' show pow;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'app_services.dart';
import 'pages/home_page.dart';
import 'pages/library_page.dart';
import 'pages/mini_player_bar.dart';
import 'pages/player_overlay_page.dart';
import 'pages/search_page.dart';
import 'pages/settings_page.dart';
import 'ui/layout/adaptive_scaffold.dart';
import 'ui/layout/breakpoints.dart';
import 'ui/motion/app_page_route.dart';
import 'ui/motion/cover_fly.dart';
import 'ui/motion/curves.dart';
import 'ui/navigation/app_route_observer.dart';
import 'ui/tokens.dart';

/// 根导航：播放页需要从任意页面打开，因此用全局 key 统一 push。
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// 打开播放页并返回路由实例（上滑跟手手势需要直接驱动它的转场控制器）。
/// 返回 null 表示当前已有播放页 / 无导航器。
AppPlayerRoute<void>? openPlayerRoute() {
  final nav = appNavigatorKey.currentState;
  if (nav == null ||
      AppRouteObserver.instance.playerOpen ||
      AppPlayerRoute.active.value) {
    return null;
  }
  // 捕获迷你条整体位置（sheet 展开起点）与封面位置（封面衔接起点）。
  CoverFly.captureBar(MiniPlayerBar.barKey);
  CoverFly.capture(MiniPlayerBar.coverKey);
  final route =
      AppPlayerRoute<void>(builder: (_) => const PlayerOverlayPage());
  nav.push<void>(route);
  return route;
}

void openPlayerPage() {
  openPlayerRoute();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppServices.instance.init();
  runApp(const NcmProApp());
}

class NcmProApp extends StatelessWidget {
  const NcmProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppServices.instance.settings,
      builder: (context, _) {
        final settings = AppServices.instance.settings;
        // ServiceScope 必须包在 MaterialApp 外层：
        // push 出来的二级路由不在 home 子树内，否则继承服务不可达（空指针崩溃）。
        return ServiceScope(
          child: MaterialApp(
            title: 'NCM Pro',
            debugShowCheckedModeBanner: false,
            navigatorKey: appNavigatorKey,
            theme: buildLightTheme(),
            darkTheme: buildDarkTheme(),
            themeMode: settings.isDark ? ThemeMode.dark : ThemeMode.light,
            navigatorObservers: [AppRouteObserver.instance],
            // 迷你播放条放在 Navigator 之上：所有页面（歌单/每日推荐/搜索等）
            // 都能看到播放状态，并且不影响各页面自身布局。
            builder: (context, child) => _GlobalMiniPlayer(child: child),
            home: const RootShell(),
          ),
        );
      },
    );
  }
}

/// 全应用常驻迷你播放条。
class _GlobalMiniPlayer extends StatefulWidget {
  const _GlobalMiniPlayer({this.child});

  final Widget? child;

  @override
  State<_GlobalMiniPlayer> createState() => _GlobalMiniPlayerState();
}

class _GlobalMiniPlayerState extends State<_GlobalMiniPlayer>
    with SingleTickerProviderStateMixin {
  // ── 上滑跟手拖起播放页（与播放页下拉收回共用同一套控制器）──
  double? _pullStartY;
  double _pullBarTop = 0;
  AnimationController? _pullCtl;

  /// mini 条自身透明度：**与路由进度解耦**，用固定 150ms 补间过渡。
  /// 路由尾段只剩几十毫秒，若仍按进度做淡入会被压成两帧 = "透明度炸满"；
  /// 固定时长保证无论松手时进度剩多少，都是一个完整的淡入动画。
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
    value: 1,
  );
  double _fadeTarget = 1;

  @override
  void initState() {
    super.initState();
    AppPlayerRoute.progress.addListener(_syncFade);
    AppPlayerRoute.active.addListener(_syncFade);
  }

  @override
  void dispose() {
    AppPlayerRoute.progress.removeListener(_syncFade);
    AppPlayerRoute.active.removeListener(_syncFade);
    _fade.dispose();
    super.dispose();
  }

  /// 只在"路由已收回到接近 mini 条"时露出；其余时刻收起。
  /// 目标变化时用固定时长补间，而不是直接跟随进度。
  void _syncFade() {
    final active = AppPlayerRoute.active.value;
    final raw = AppPlayerRoute.progress.value;
    final vis = AppPlayerRoute.userDragging
        ? raw
        : MotionCurve.standard.transform(raw);
    final target = (active && vis > 0.12) ? 0.0 : 1.0;
    if (target == _fadeTarget) return;
    _fadeTarget = target;
    _fade.animateTo(target, curve: Curves.easeOutCubic);
  }

  void _onPullStart(DragStartDetails d) {
    if (AppRouteObserver.instance.playerOpen) return;
    final route = openPlayerRoute();
    if (route == null) return;
    final c = route.dragController;
    // 接管：停掉 push 时的自动展开，从 0 开始跟手。
    c.stop();
    c.value = 0;
    _pullCtl = c;
    _pullStartY = d.globalPosition.dy;
    _pullBarTop = CoverFly.peekBar()?.top ??
        MediaQuery.sizeOf(context).height - 96;
    AppPlayerRoute.userDragging = true;
  }

  void _onPullUpdate(DragUpdateDetails d) {
    final c = _pullCtl;
    final y0 = _pullStartY;
    if (c == null || y0 == null) return;
    // 向上为负位移；拖满 mini 条顶边距离即全屏，1:1 跟手。
    final dy = d.globalPosition.dy - y0;
    c.value = (-dy / _pullBarTop).clamp(0.0, 1.0);
  }

  void _onPullEnd(DragEndDetails d) {
    final c = _pullCtl;
    if (c == null) return;
    final v = d.primaryVelocity ?? 0;
    final t = c.value;
    _pullCtl = null;
    _pullStartY = null;
    AppPlayerRoute.userDragging = false;
    // 视觉位置不变地交还缓动曲线域。
    c.value = 1 - pow(1 - t, 1 / 3).toDouble();
    if (t > 0.45 || v < -500) {
      c.forward();
    } else {
      appNavigatorKey.currentState?.pop();
    }
  }

  void _onPullCancel() {
    final c = _pullCtl;
    if (c == null) return;
    _pullCtl = null;
    _pullStartY = null;
    AppPlayerRoute.userDragging = false;
    c.value = 0;
    appNavigatorKey.currentState?.pop();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        AppServices.instance.player,
        AppRouteObserver.instance,
        AppPlayerRoute.active,
        AppPlayerRoute.progress,
      ]),
      builder: (context, _) {
        final player = AppServices.instance.player;
        final routes = AppRouteObserver.instance;
        final wide = windowSizeOf(context) != WindowSize.compact;
        final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
        // mini 条是否允许出现（队列/弹层/键盘）。透明度由 _fade 补间负责。
        final base = player.hasQueue &&
            !routes.modalOpen &&
            !keyboardOpen;

        final double bottom;
        final double left;
        final double right;
        if ((routes.isRoot || routes.playerOpen) && !wide) {
          // 紧贴底部导航栏上沿，不再留过大空隙。
          // 播放页打开/收回期间停在原位，保证收回动画落点与此完全一致。
          final navHeight = Theme.of(context).navigationBarTheme.height ?? 72;
          bottom =
              navHeight +
              MediaQuery.paddingOf(context).bottom +
              AppLayout.miniPlayerGap;
          left = Spacing.s12;
          right = Spacing.s12;
        } else if ((routes.isRoot || routes.playerOpen) && wide) {
          bottom = Spacing.s16;
          left = 92;
          right = Spacing.s16;
        } else {
          bottom = MediaQuery.paddingOf(context).bottom + Spacing.s8;
          left = Spacing.s12;
          right = Spacing.s12;
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            ?widget.child,
            // mini 条常驻节点：透明度走 _fade 固定时长补间（淡入 + 模糊退去）。
            Positioned(
              left: left,
              right: right,
              bottom: bottom,
              child: AnimatedBuilder(
                animation: _fade,
                builder: (context, child) {
                  final f = _fade.value;
                  return IgnorePointer(
                    ignoring: !base || f < 0.5,
                    child: Opacity(
                      opacity: base ? f : 0.0,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: 6 * (1 - f),
                          sigmaY: 6 * (1 - f),
                        ),
                        child: child,
                      ),
                    ),
                  );
                },
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: GestureDetector(
                      onTap: openPlayerPage,
                      // 上滑跟手拖起播放页（与播放页下拉收回对称）。
                      onVerticalDragStart: _onPullStart,
                      onVerticalDragUpdate: _onPullUpdate,
                      onVerticalDragEnd: _onPullEnd,
                      onVerticalDragCancel: _onPullCancel,
                      child: const MiniPlayerBar(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 主 Tab 容器：四个一级页面由 [AdaptiveScaffold] 负责动画切换。
class RootShell extends StatelessWidget {
  const RootShell({super.key});

  static const _destinations = [
    AdaptiveDestination(icon: Icons.home_outlined, label: '首页'),
    AdaptiveDestination(icon: Icons.travel_explore_outlined, label: '发现'),
    AdaptiveDestination(icon: Icons.library_music_outlined, label: '音乐库'),
    AdaptiveDestination(icon: Icons.settings_outlined, label: '设置'),
  ];

  static const _pages = [
    HomePage(),
    SearchPage(),
    LibraryPage(),
    SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return const AdaptiveScaffold(destinations: _destinations, pages: _pages);
  }
}
