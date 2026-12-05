import 'package:flutter/widgets.dart';

import 'core/net/netease_client.dart';
import 'core/state/auth_controller.dart';
import 'core/state/player_controller.dart';
import 'core/state/settings_controller.dart';
import 'core/storage/app_storage.dart';

/// 应用服务容器：启动时装配，通过 InheritedNotifier 链向 UI 提供。
class AppServices {
  AppServices._();

  static final AppServices instance = AppServices._();

  late final AppStorage storage;
  late final NeteaseClient client;
  late final SettingsController settings;
  late final AuthController auth;
  late final PlayerController player;
  bool ready = false;
  Future<void>? _initializing;

  /// 幂等且并发安全：重复调用共享同一次初始化。
  Future<void> init() {
    if (ready) return Future.value();
    return _initializing ??= _doInit();
  }

  Future<void> _doInit() async {
    storage = await AppStorage.load();
    client = NeteaseClient(
      cookieProvider: () => storage.cookieString,
      onCookiesUpdated: (c) => storage.saveCookies(c),
      uidProvider: () => storage.uid ?? -1,
    );
    settings = SettingsController(storage)..load();
    auth = AuthController(storage, client)..load();
    player = PlayerController(
      client: client,
      settings: settings,
      storage: storage,
    )..init();
    ready = true;
  }
}

class _ServiceInherited<T extends Listenable> extends InheritedNotifier<T> {
  const _ServiceInherited({required super.notifier, required super.child});
}

/// UI 取服务：`context.player`、`context.auth`、`context.settings`、
/// `context.client`、`context.storage`。
extension ServiceContext on BuildContext {
  T _svc<T extends Listenable>() {
    final w = dependOnInheritedWidgetOfExactType<_ServiceInherited<T>>();
    assert(w != null, 'ServiceScope 缺失：无法获取 $T');
    return w!.notifier as T;
  }

  PlayerController get player => _svc<PlayerController>();
  AuthController get auth => _svc<AuthController>();
  SettingsController get settings => _svc<SettingsController>();
  NeteaseClient get client => AppServices.instance.client;
  AppStorage get storage => AppServices.instance.storage;
}

/// 服务 InheritedNotifier 包装链。
class ServiceScope extends StatelessWidget {
  const ServiceScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = AppServices.instance;
    return _ServiceInherited<SettingsController>(
      notifier: s.settings,
      child: _ServiceInherited<AuthController>(
        notifier: s.auth,
        child: _ServiceInherited<PlayerController>(
          notifier: s.player,
          child: child,
        ),
      ),
    );
  }
}
