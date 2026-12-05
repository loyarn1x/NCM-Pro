import 'package:material_ui/material_ui.dart';

import 'curves.dart';

/// 全应用统一页面转场：轻微横向滑动 + 渐显，进出同曲线同时长。
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final enter = CurvedAnimation(
      parent: animation,
      curve: MotionCurve.standard,
      reverseCurve: MotionCurve.standard,
    );
    final exit = CurvedAnimation(
      parent: secondaryAnimation,
      curve: MotionCurve.standard,
      reverseCurve: MotionCurve.standard,
    );
    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.05, 0),
        end: Offset.zero,
      ).animate(enter),
      child: FadeTransition(
        opacity: Tween<double>(begin: 0, end: 1).animate(enter),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: Offset.zero,
            end: const Offset(-0.02, 0),
          ).animate(exit),
          child: child,
        ),
      ),
    );
  }
}

/// 统一路由：过渡曲线/时长与全局转场保持一致。
class AppPageRoute<T> extends MaterialPageRoute<T> {
  AppPageRoute({
    required super.builder,
    super.settings,
    super.maintainState,
    super.fullscreenDialog,
  });

  @override
  Duration get transitionDuration => MotionDur.normal;

  @override
  Duration get reverseTransitionDuration => MotionDur.normal;
}

/// 播放页专用路由：自下而上滑入 + 渐显，退出反向。
/// 曲线仍与全局一致，只把位移方向换成底部展开（与迷你条封面呼应）。
class AppPlayerRoute<T> extends PageRouteBuilder<T> {
  AppPlayerRoute({required WidgetBuilder builder})
    : super(
        transitionDuration: MotionDur.slow,
        reverseTransitionDuration: MotionDur.slow,
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: MotionCurve.standard,
            reverseCurve: MotionCurve.standard,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(curved),
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.97, end: 1).animate(curved),
                child: child,
              ),
            ),
          );
        },
      );
}
