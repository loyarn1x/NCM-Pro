import 'package:flutter/widgets.dart';

/// 播放页大封面与迷你播放条封面之间的无缝衔接。
///
/// 迷你播放条挂在 Navigator 之外（MaterialApp.builder 层），
/// Hero 动画跨不过路由边界，因此用手写 Rect 衔接：
/// - [capture] / [captureBar]：openPlayerPage push 前捕获 mini 封面/mini 条位置；
/// - [registerTarget]：播放页首帧测量出大封面位置后登记（页面内容坐标系）；
/// - 衔接动画由 AppPlayerRoute 在转场层绘制（窗口裁剪之外）——
///   页面内容自身零重排零重绘（Impeller 上逐帧重绘会产生未初始化显存灰块）。
abstract final class CoverFly {
  /// 播放页页面根节点：测量大封面时以它为参照系，
  /// 得到不受转场窗口偏移影响的内容坐标（t=1 时即屏幕坐标）。
  static final GlobalKey pageRootKey = GlobalKey();

  /// mini 封面的全局 Rect（不消费，打开/收回衔接共用）。
  static Rect? _coverRect;

  /// mini 播放条整体全局 Rect（sheet 展开起点）。
  static Rect? _barRect;

  /// 大封面在页面内容坐标系下的 Rect（首帧测量；t=1 时即屏幕坐标）。
  static Rect? _targetRect;

  /// 捕获起点（mini 封面的绘制位置）。
  static void capture(GlobalKey key) {
    final ctx = key.currentContext;
    final ro = ctx?.findRenderObject();
    if (ctx == null || ro is! RenderBox || !ro.attached) {
      _coverRect = null;
      return;
    }
    _coverRect = ro.localToGlobal(Offset.zero) & ro.size;
  }

  /// 捕获 mini 播放条整体位置（播放页 sheet 展开的起点矩形）。
  static void captureBar(GlobalKey key) {
    final ctx = key.currentContext;
    final ro = ctx?.findRenderObject();
    if (ctx == null || ro is! RenderBox || !ro.attached) {
      _barRect = null;
      return;
    }
    _barRect = ro.localToGlobal(Offset.zero) & ro.size;
  }

  /// 读取 mini 条矩形（不消费；每次 openPlayerPage 会重新捕获覆盖）。
  static Rect? peekBar() => _barRect;

  /// 读取 mini 封面矩形（不消费）。
  static Rect? peekCover() => _coverRect;

  /// 播放页首帧登记大封面位置（页面内容坐标系 = 屏幕坐标 - 窗口顶边偏移）。
  static void registerTarget(Rect contentRect) => _targetRect = contentRect;
  /// 大封面目标位置（页面内容坐标系）。
  static Rect? get target => _targetRect;
}
