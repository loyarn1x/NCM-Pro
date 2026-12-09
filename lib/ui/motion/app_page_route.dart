import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../tokens.dart';
import '../widgets/common.dart';
import 'cover_fly.dart';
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

/// 播放页专用路由：sheet 式展开——可见窗口从迷你播放条的矩形
/// 向上生长至全屏，圆角同步收小；页面内容固定全屏布局、**底部锚定**窗口，
/// 观感即"播放页从 mini 播放器里长出来"（底部控制区先出现、贴着 mini 条，
/// 随窗口生长滑到屏幕底部），关闭时反向收缩。
///
/// 封面衔接（mini 封面 ↔ 大封面）由转场层单独绘制（窗口裁剪之外）：
/// 页面内容自身零重排零重绘——Impeller(Vulkan) 上转场期间逐帧重排/重绘
/// 会产生未初始化显存的灰色残影块（实测 bug）。
class AppPlayerRoute<T> extends PageRouteBuilder<T> {
  AppPlayerRoute({required WidgetBuilder builder})
    : super(
        transitionDuration: MotionDur.slow,
        reverseTransitionDuration: MotionDur.slow,
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final size = MediaQuery.sizeOf(context);
              // 拖拽期间用线性映射（窗口 1:1 跟手）；程序化开合用缓动曲线。
              final v = animation.value.clamp(0.0, 1.0);
              final t = userDragging
                  ? v
                  : MotionCurve.standard.transform(v);
              final settled = animation.status == AnimationStatus.completed;

              // 起点：mini 播放条的实际矩形；拿不到时用底部小卡片近似。
              final begin = CoverFly.peekBar() ??
                  Rect.fromLTWH(12, size.height - 96, size.width - 24, 64);
              final rect = Rect.lerp(begin, Offset.zero & size, t)!;
              final radius = lerpDouble(AppRadius.md, 0, t)!;

              // ── 封面衔接层：mini 封面 ↔ 大封面（窗口裁剪之外，浮层）──
              // 转场结束（settled）才交给页面封面；其余时刻（含 t=1 的
              // 刚起手一帧）都保留本层——否则"页面封面已隐藏、本层尚未绘制"
              // 的那一帧会露出背景，即返回/落底时的封面闪烁。
              // 圆角与阴影在 t=1 与页面大封面完全一致，交接零跳变。
              final miniCover = CoverFly.peekCover();
              final target = CoverFly.target;
              final picUrl = AppServices.instance.player.current?.picUrl ?? '';
              Rect? overlayRect;
              if (!settled && miniCover != null && target != null) {
                overlayRect = Rect.lerp(miniCover, target, t);
              }

              // 收尾交叉溶解：最后 18% 窗口线性淡出（斜率恒定，
              // 末尾不会突然"啪"一下消失），与外层迷你条的淡入严格同步。
              final windowOpacity = (t / 0.18).clamp(0.0, 1.0);

              return Stack(
                children: [
                  Opacity(
                    opacity: windowOpacity,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        rect.left,
                        rect.top,
                        size.width - rect.right,
                        size.height - rect.bottom,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(radius),
                        child: OverflowBox(
                          alignment: Alignment.bottomCenter,
                          // 强制页面始终按全屏尺寸布局（窗口约束钳不住它）：
                          // 转场/拖拽期间逐帧改窗口时，布局脏传播到此处截止，
                          // 页面内容零重排零重绘（RepaintBoundary 光栅只算一次）。
                          // 之前的 Align+SizedBox 会被窗口高度钳制，导致页面
                          // 逐帧重排——重排+重采样即灰色残影块 bug 的触发条件。
                          minWidth: size.width,
                          maxWidth: size.width,
                          minHeight: size.height,
                          maxHeight: size.height,
                          // RepaintBoundary：窗口生长只改裁剪/位置（纯合成），
                          // 页面内容（含 80σ 背景模糊）只绘制一次，不逐帧重算。
                          child: RepaintBoundary(child: child),
                        ),
                      ),
                    ),
                  ),
                  // 浮层封面：大封面从原位平滑缩向 mini 封面（或反向飞回），
                  // 页面自身的大封面在转场期间隐藏（由 _MainView 按转场
                  // 状态二值切换，避免逐帧重绘）。
                  if (overlayRect != null)
                    Positioned.fromRect(
                      rect: overlayRect,
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          // t=0 与 mini 封面一致（8px、无阴影），
                          // t=1 与页面大封面一致（14px、0.4/36/(0,16) 阴影），
                          // 两端都不跳变。
                          borderRadius: BorderRadius.circular(
                            lerpDouble(AppRadius.sm, 14, t)!,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.4 * t),
                              blurRadius: 36 * t,
                              offset: Offset(0, 16 * t),
                            ),
                          ],
                        ),
                        child: picUrl.isNotEmpty
                            ? NetImage(url: picUrl, fit: BoxFit.cover)
                            : ColoredBox(
                                color: Colors.white24,
                                child: const Icon(
                                  Icons.music_note,
                                  color: Colors.white70,
                                ),
                              ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      );

  /// 手势正在拖拽（窗口线性 1:1 跟手，不用缓动曲线）。
  /// 播放页拖柄与 mini 条上滑手势共用。
  static bool userDragging = false;

  /// 播放页路由是否存在（含收回动画期间）。迷你条据此避让/显形。
  static final ValueNotifier<bool> active = ValueNotifier<bool>(false);

  /// 当前转场进度（0=迷你条，1=全屏）。mini 条只在末尾 1% 显形。
  static final ValueNotifier<double> progress = ValueNotifier<double>(0);

  /// 供 mini 条上滑手势直接驱动转场（与播放页拖柄同一套控制器）。
  AnimationController get dragController => controller!;

  void _reportProgress() {
    progress.value = animation?.value ?? 0;
  }

  @override
  TickerFuture didPush() {
    final future = super.didPush();
    active.value = true;
    animation?.addListener(_reportProgress);
    _reportProgress();
    return future;
  }

  @override
  void dispose() {
    animation?.removeListener(_reportProgress);
    active.value = false;
    progress.value = 0;
    userDragging = false;
    super.dispose();
  }
}
