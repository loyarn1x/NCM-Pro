import 'package:material_ui/material_ui.dart';

import '../motion/app_page_route.dart';

/// 全局路由栈快照：用于决定迷你播放条的底部位置与显隐。
/// - [isRoot]：当前是否停留在主 Tab 根路由（有底部导航栏）
/// - [modalOpen]：当前顶层是否为对话框/底部弹层（迷你条需让位）
/// - [playerOpen]：播放页路由是否在栈中（播放页需要全屏展示）
class AppRouteObserver extends NavigatorObserver with ChangeNotifier {
  AppRouteObserver._();

  static final AppRouteObserver instance = AppRouteObserver._();

  final List<Route<dynamic>> _stack = [];
  bool _notifyScheduled = false;

  bool get isRoot => _stack.length <= 1;

  bool get modalOpen => _stack.isNotEmpty && _stack.last is PopupRoute;

  bool get playerOpen => _stack.any((r) => r is AppPlayerRoute);

  /// Navigator 在首帧构建期间就会 didPush，此时同步 notify 会触发
  /// “setState during build”。统一延后到当前帧结束再通知。
  void _notifySoon() {
    if (_notifyScheduled) return;
    _notifyScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _notifyScheduled = false;
      notifyListeners();
    });
  }

  void _push(Route<dynamic> route) {
    if (!_stack.contains(route)) _stack.add(route);
    _notifySoon();
  }

  void _remove(Route<dynamic> route) {
    _stack.remove(route);
    _notifySoon();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) {
      // 新 Navigator（含测试重建）的首个路由，重置快照。
      _stack
        ..clear()
        ..add(route);
      _notifySoon();
    } else {
      _push(route);
    }
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _remove(route);
    super.didPop(route, previousRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _remove(route);
    super.didRemove(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : _stack.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) {
      _stack[i] = newRoute;
    }
    _notifySoon();
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}
