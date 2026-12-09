import 'package:flutter/animation.dart';

/// 全局动效曲线体系：
/// - 页面 / Tab / 级联入场走 Material 标准缓动（快出慢入，更自然）；
/// - 强调元素（醒目弹入）走 emphasized 曲线；
/// - 播放页 sheet 展开/收回单独用 easeOutCubic——拖拽松手时的
///   视觉进度反解（1-(1-t)^(1/3)）依赖这条曲线，必须与拖拽层一致。
abstract final class MotionCurve {
  /// 标准缓动：Material Design 标准曲线（cubic-bezier(0.2, 0, 0, 1)）。
  static const standard = Cubic(0.2, 0.0, 0.0, 1.0);

  /// 强调减速：元素快速进入后缓慢落位（cubic-bezier(0.05, 0.7, 0.1, 1)）。
  static const emphasized = Cubic(0.05, 0.7, 0.1, 1.0);

  /// 强调加速：元素快速离场（cubic-bezier(0.3, 0, 0.8, 0.15)）。
  static const emphasizedAccelerate = Cubic(0.3, 0.0, 0.8, 0.15);

  /// 播放页 sheet 展开/收回（拖拽反向换算依赖 easeOutCubic，勿改）。
  static const sheet = Curves.easeOutCubic;

  /// 兼容别名（历史引用统一收敛到 standard）。
  static const entrance = standard;
  static const exit = standard;
}

/// 时长体系：全部最快最简洁。
abstract final class MotionDur {
  static const fast = Duration(milliseconds: 100);
  static const normal = Duration(milliseconds: 160);
  static const normalOut = Duration(milliseconds: 160);
  static const slow = Duration(milliseconds: 220);
  static const staggerStep = Duration(milliseconds: 14);
}
