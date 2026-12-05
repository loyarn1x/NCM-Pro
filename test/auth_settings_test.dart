import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ncm_pro/core/net/netease_client.dart';
import 'package:ncm_pro/core/state/auth_controller.dart';
import 'package:ncm_pro/core/state/settings_controller.dart';
import 'package:ncm_pro/core/storage/app_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppStorage storage;
  late NeteaseClient client;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await AppStorage.load();
    client = NeteaseClient(
      cookieProvider: () => storage.cookieString,
      onCookiesUpdated: (c) {
        storage.saveCookies(c);
      },
      uidProvider: () => storage.uid ?? -1,
    );
  });

  group('AuthController', () {
    test('从持久化恢复登录态', () async {
      await storage.saveCookies({'MUSIC_U': 'token'});
      await storage.saveUser(uid: 1, nickname: '用户', avatarUrl: 'a');
      final auth = AuthController(storage, client);
      await auth.load();
      expect(auth.isLoggedIn, isTrue);
      expect(auth.uid, 1);
      expect(auth.nickname, '用户');
      expect(auth.avatarUrl, 'a');
    });

    test('登出清理内存与持久化状态', () async {
      await storage.saveCookies({'MUSIC_U': 'token'});
      await storage.saveUser(uid: 1, nickname: '用户');
      final auth = AuthController(storage, client);
      await auth.load();
      await auth.logout();
      expect(auth.isLoggedIn, isFalse);
      expect(auth.uid, isNull);
      expect(auth.nickname, isNull);
      expect(storage.uid, isNull);
      expect(storage.cookies, isEmpty);
    });

    test('空 Token 在发起网络请求前被拒绝', () async {
      final auth = AuthController(storage, client);
      await expectLater(
        auth.loginWithToken(''),
        throwsA(isA<NetEaseException>()
            .having((e) => e.message, 'message', '请先粘贴 Token')),
      );
      await expectLater(
        auth.loginWithToken('MUSIC_U='),
        throwsA(isA<NetEaseException>().having(
            (e) => e.message, 'message', contains('未找到 MUSIC_U'))),
      );
      expect(auth.loggingIn, isFalse);
    });

    test('取消扫码轮询不抛出', () async {
      final auth = AuthController(storage, client);
      auth.cancelQrLogin();
      expect(auth.qrStatus, isEmpty);
    });
  });

  group('SettingsController', () {
    test('默认值与持久化', () async {
      final s = SettingsController(storage);
      await s.load();
      expect(s.isDark, isTrue);
      expect(s.quality, 320000);

      await s.setQuality(999000);
      await s.toggleBrightness();
      expect(s.quality, 999000);
      expect(s.isDark, isFalse);

      final s2 = SettingsController(storage);
      await s2.load();
      expect(s2.quality, 999000);
      expect(s2.isDark, isFalse);
    });

    test('变更通知监听者', () async {
      final s = SettingsController(storage);
      var n = 0;
      s.addListener(() => n++);
      await s.load();
      await s.toggleBrightness();
      await s.setQuality(128000);
      expect(n, 3);
    });
  });
}
