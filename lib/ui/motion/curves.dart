import 'package:flutter/animation.dart';

/// 全局唯一曲线：快速、简洁、进出对称。
/// 进入与退出使用同一曲线同一时长（200ms），不做不对称节奏。
abstract final class MotionCurve {
  /// 所有过渡统一使用这一条曲线。
  static const standard = Curves.easeOutCubic;

  /// 兼容别名（历史引用统一收敛到 standard）。
  static const entrance = standard;
  static const exit = standard;
  static const sheet = standard;
}

/// 时长体系：全部最快最简洁。
abstract final class MotionDur {
  static const fast = Duration(milliseconds: 100);
  static const normal = Duration(milliseconds: 150);
  static const normalOut = Duration(milliseconds: 150);
  static const slow = Duration(milliseconds: 200);
  static const staggerStep = Duration(milliseconds: 15);
}
