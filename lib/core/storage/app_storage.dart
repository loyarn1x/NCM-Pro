import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 本地持久化（SharedPreferences + JSON）：
/// 设置 / 登录态 / 播放历史 / 搜索历史 / 下载索引 / 本地歌单。
class AppStorage {
  AppStorage(this._prefs);

  final SharedPreferences _prefs;

  static Future<AppStorage> load() async {
    return AppStorage(await SharedPreferences.getInstance());
  }

  // ─── 设置 ───────────────────────────────────────────────

  String get brightness => _prefs.getString('brightness') ?? 'dark';
  Future<void> setBrightness(String v) => _prefs.setString('brightness', v);

  int get quality => _prefs.getInt('quality') ?? 320000;
  Future<void> setQuality(int v) => _prefs.setInt('quality', v);

  // ─── 登录态 ─────────────────────────────────────────────

  Map<String, String> get cookies {
    final json = _prefs.getString('cookies');
    if (json == null) return {};
    try {
      return (jsonDecode(json) as Map).cast<String, String>();
    } catch (_) {
      return {};
    }
  }

  String get cookieString =>
      cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');

  Future<void> saveCookies(Map<String, String> c) =>
      _prefs.setString('cookies', jsonEncode(c));

  int? get uid => _prefs.getInt('uid');
  String? get nickname => _prefs.getString('nickname');
  String? get avatarUrl => _prefs.getString('avatarUrl');

  Future<void> saveUser({required int uid, String? nickname, String? avatarUrl}) async {
    _prefs.setInt('uid', uid);
    if (nickname != null) _prefs.setString('nickname', nickname);
    if (avatarUrl != null) _prefs.setString('avatarUrl', avatarUrl);
  }

  Future<void> clearUser() async {
    _prefs.remove('uid');
    _prefs.remove('nickname');
    _prefs.remove('avatarUrl');
    _prefs.remove('cookies');
  }

  // ─── 播放历史 ───────────────────────────────────────────

  List<Map<String, dynamic>> get history {
    final json = _prefs.getString('history');
    if (json == null) return [];
    try {
      return (jsonDecode(json) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<Map<String, dynamic>> h) =>
      _prefs.setString('history', jsonEncode(h));

  /// 记录一次播放（去重置顶，上限 200）。
  Future<void> pushHistory(Map<String, dynamic> song) async {
    final list = history
        .where((e) => e['id'] != song['id'])
        .toList();
    list.insert(0, song);
    while (list.length > 200) {
      list.removeLast();
    }
    await saveHistory(list);
  }

  Future<void> clearHistory() => _prefs.remove('history');

  // ─── 搜索历史 ───────────────────────────────────────────

  List<String> get searchHistory {
    final json = _prefs.getString('search_history');
    if (json == null) return [];
    try {
      return (jsonDecode(json) as List).cast<String>();
    } catch (_) {
      return [];
    }
  }

  Future<void> pushSearchHistory(String kw) async {
    final list = searchHistory.where((e) => e != kw).toList();
    list.insert(0, kw);
    while (list.length > 20) {
      list.removeLast();
    }
    await _prefs.setString('search_history', jsonEncode(list));
  }

  Future<void> clearSearchHistory() => _prefs.remove('search_history');

  // ─── 下载索引 ───────────────────────────────────────────

  List<Map<String, dynamic>> get downloads {
    final json = _prefs.getString('downloads');
    if (json == null) return [];
    try {
      return (jsonDecode(json) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDownloads(List<Map<String, dynamic>> d) =>
      _prefs.setString('downloads', jsonEncode(d));

  // ─── 本地歌单 ───────────────────────────────────────────

  List<Map<String, dynamic>> get localPlaylists {
    final json = _prefs.getString('local_playlists');
    if (json == null) return [];
    try {
      return (jsonDecode(json) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveLocalPlaylists(List<Map<String, dynamic>> l) =>
      _prefs.setString('local_playlists', jsonEncode(l));

  // ─── 内容缓存（首页 / 歌单详情秒开）──────────────────────

  /// 读内容缓存（键为业务键，内部前缀 cache_）。
  String? cacheJson(String key) => _prefs.getString('cache_$key');

  Future<void> saveCacheJson(String key, String json) =>
      _prefs.setString('cache_$key', json);
}
