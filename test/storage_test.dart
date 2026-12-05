import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ncm_pro/core/storage/app_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppStorage storage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await AppStorage.load();
  });

  test('默认设置', () {
    expect(storage.brightness, 'dark');
    expect(storage.quality, 320000);
    expect(storage.cookies, isEmpty);
    expect(storage.cookieString, '');
    expect(storage.uid, isNull);
    expect(storage.history, isEmpty);
    expect(storage.searchHistory, isEmpty);
    expect(storage.downloads, isEmpty);
    expect(storage.localPlaylists, isEmpty);
  });

  test('Cookie、用户信息持久化与清理', () async {
    await storage.saveCookies({'MUSIC_U': 'token', '__csrf': 'csrf'});
    expect(storage.cookieString, contains('MUSIC_U=token'));
    expect(storage.cookieString, contains('__csrf=csrf'));

    await storage.saveUser(uid: 123, nickname: '昵称', avatarUrl: 'avatar');
    expect(storage.uid, 123);
    expect(storage.nickname, '昵称');
    expect(storage.avatarUrl, 'avatar');

    // 新实例读到同一份持久化数据。
    final reloaded = await AppStorage.load();
    expect(reloaded.uid, 123);
    expect(reloaded.nickname, '昵称');

    await reloaded.clearUser();
    expect(storage.uid, isNull);
    expect(storage.nickname, isNull);
    expect(storage.avatarUrl, isNull);
    expect(storage.cookies, isEmpty);
  });

  test('播放历史去重、置顶并限制 200 条', () async {
    for (var i = 0; i < 205; i++) {
      await storage.pushHistory({'id': i, 'name': 'song$i'});
    }
    expect(storage.history.length, 200);
    expect(storage.history.first['id'], 204);
    expect(storage.history.last['id'], 5);

    await storage.pushHistory({'id': 100, 'name': 'again'});
    expect(storage.history.length, 200);
    expect(storage.history.first['id'], 100);
    expect(storage.history.where((e) => e['id'] == 100).length, 1);

    await storage.clearHistory();
    expect(storage.history, isEmpty);
  });

  test('搜索历史去重、置顶并限制 20 条', () async {
    for (var i = 0; i < 25; i++) {
      await storage.pushSearchHistory('keyword$i');
    }
    expect(storage.searchHistory.length, 20);
    expect(storage.searchHistory.first, 'keyword24');
    expect(storage.searchHistory.last, 'keyword5');

    await storage.pushSearchHistory('keyword10');
    expect(storage.searchHistory.length, 20);
    expect(storage.searchHistory.first, 'keyword10');
    expect(storage.searchHistory.where((e) => e == 'keyword10').length, 1);

    await storage.clearSearchHistory();
    expect(storage.searchHistory, isEmpty);
  });

  test('下载索引与本地歌单往返', () async {
    await storage.saveDownloads([
      {'id': 1, 'name': 'a', 'path': 'C:/a.mp3'},
    ]);
    expect(storage.downloads.single['path'], 'C:/a.mp3');

    await storage.saveLocalPlaylists([
      {
        'id': 9,
        'name': '本地歌单',
        'tracks': [
          {'id': 1, 'name': 'a'},
        ],
      },
    ]);
    expect(storage.localPlaylists.single['name'], '本地歌单');
    expect((storage.localPlaylists.single['tracks'] as List).length, 1);
  });

  test('损坏的 JSON 回退为空集合', () async {
    SharedPreferences.setMockInitialValues({
      'cookies': 'not json',
      'history': 'not json',
      'search_history': 'not json',
      'downloads': 'not json',
      'local_playlists': 'not json',
    });
    final s = await AppStorage.load();
    expect(s.cookies, isEmpty);
    expect(s.history, isEmpty);
    expect(s.searchHistory, isEmpty);
    expect(s.downloads, isEmpty);
    expect(s.localPlaylists, isEmpty);
  });
}
