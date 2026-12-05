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
import 'ui/navigation/app_route_observer.dart';
import 'ui/tokens.dart';

/// 根导航：播放页需要从任意页面打开，因此用全局 key 统一 push。
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void openPlayerPage() {
  final nav = appNavigatorKey.currentState;
  if (nav == null || AppRouteObserver.instance.playerOpen) return;
  nav.push<void>(AppPlayerRoute(builder: (_) => const PlayerOverlayPage()));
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
class _GlobalMiniPlayer extends StatelessWidget {
  const _GlobalMiniPlayer({this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        AppServices.instance.player,
        AppRouteObserver.instance,
      ]),
      builder: (context, _) {
        final player = AppServices.instance.player;
        final routes = AppRouteObserver.instance;
        final wide = windowSizeOf(context) != WindowSize.compact;
        final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
        final show =
            player.hasQueue &&
            !routes.playerOpen &&
            !routes.modalOpen &&
            !keyboardOpen;

        final double bottom;
        final double left;
        final double right;
        if (routes.isRoot && !wide) {
          // 紧贴底部导航栏上沿，不再留过大空隙。
          final navHeight = Theme.of(context).navigationBarTheme.height ?? 72;
          bottom =
              navHeight +
              MediaQuery.paddingOf(context).bottom +
              AppLayout.miniPlayerGap;
          left = Spacing.s12;
          right = Spacing.s12;
        } else if (routes.isRoot && wide) {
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
            ?child,
            if (show)
              Positioned(
                left: left,
                right: right,
                bottom: bottom,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: GestureDetector(
                      onTap: openPlayerPage,
                      child: const MiniPlayerBar(),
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
    AdaptiveDestination(icon: Icons.library_music_outlined, label: '音乐库'),
    AdaptiveDestination(icon: Icons.travel_explore_outlined, label: '发现'),
    AdaptiveDestination(icon: Icons.settings_outlined, label: '设置'),
  ];

  static const _pages = [
    HomePage(),
    LibraryPage(),
    SearchPage(),
    SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return const AdaptiveScaffold(destinations: _destinations, pages: _pages);
  }
}
