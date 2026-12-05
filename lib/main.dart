import 'package:material_ui/material_ui.dart';

import 'app_services.dart';
import 'pages/home_page.dart';
import 'pages/library_page.dart';
import 'pages/search_page.dart';
import 'pages/settings_page.dart';
import 'pages/mini_player_bar.dart';
import 'pages/player_overlay_page.dart';
import 'ui/layout/adaptive_scaffold.dart';
import 'ui/layout/breakpoints.dart';
import 'ui/motion/curves.dart';
import 'ui/tokens.dart';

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
            theme: buildLightTheme(),
            darkTheme: buildDarkTheme(),
            themeMode: settings.isDark ? ThemeMode.dark : ThemeMode.light,
            home: const RootShell(),
          ),
        );
      },
    );
  }
}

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
    final player = context.player;
    final wide = windowSizeOf(context) != WindowSize.compact;
    return AnimatedBuilder(
      animation: player,
      builder: (context, _) {
        final overlay = player.showOverlay;
        return PopScope(
          // 播放页是覆盖层而非路由：返回键应先关闭播放页。
          canPop: !overlay,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && player.showOverlay) {
              player.showOverlayPage(false);
            }
          },
          child: Stack(
            children: [
              const AdaptiveScaffold(
                destinations: _destinations,
                pages: _pages,
              ),
              if (!overlay && player.hasQueue)
                Positioned(
                  left: wide ? 92 : 12,
                  right: 12,
                  bottom: wide ? 16 : 96,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: GestureDetector(
                        onTap: () => player.showOverlayPage(true),
                        child: const MiniPlayerBar(),
                      ),
                    ),
                  ),
                ),
              // 播放页覆盖层：入场快速上滑，关闭即移除（无退场等待）。
              if (overlay)
                const _SlideIn(
                  key: ValueKey('overlay'),
                  child: PlayerOverlayPage(),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// 入场专用上滑（150ms，easeOutCubic）：无退场动画，关闭即移除。
class _SlideIn extends StatefulWidget {
  const _SlideIn({required this.child, super.key});

  final Widget child;

  @override
  State<_SlideIn> createState() => _SlideInState();
}

class _SlideInState extends State<_SlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: MotionDur.normal)..forward();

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
        final v = CurvedAnimation(parent: _c, curve: MotionCurve.standard).value;
        return Transform.translate(
          offset: Offset(0, (1 - v) * 80),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
