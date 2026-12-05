import 'package:material_ui/material_ui.dart';

/// 断点体系：全局只此一处定义。
/// compact < 600 <= medium < 840 <= expanded < 1200 <= large
abstract final class Breakpoints {
  static const double medium = 600;
  static const double expanded = 840;
  static const double large = 1200;
}

enum WindowSize { compact, medium, expanded, large }

WindowSize windowSizeOf(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  if (w >= Breakpoints.large) return WindowSize.large;
  if (w >= Breakpoints.expanded) return WindowSize.expanded;
  if (w >= Breakpoints.medium) return WindowSize.medium;
  return WindowSize.compact;
}
