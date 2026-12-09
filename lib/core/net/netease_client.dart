import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../crypto/weapi.dart';
import 'models.dart';

/// 接口异常（含网易返回码与可读信息）。
class NetEaseException implements Exception {
  NetEaseException(this.code, this.message);

  final int code;
  final String message;

  @override
  String toString() => message.isEmpty ? '请求失败($code)' : message;
}

/// 网易云音乐 API 客户端：全应用唯一网络出口。
///
/// - 普通数据用 GET（music.163.com/api/...）
/// - 登录/播放地址/写操作走 weapi 加密 POST（/weapi/...）
/// - Cookie 由 [cookieProvider] 注入，响应 Set-Cookie 回写 [onCookiesUpdated]
class NeteaseClient {
  NeteaseClient({
    required this.cookieProvider,
    required this.onCookiesUpdated,
    this.uidProvider,
    String? Function(String key)? cacheRead,
    Future<void> Function(String key, String json)? cacheWrite,
  }) : _diskRead = cacheRead,
       _diskWrite = cacheWrite {
    _dio = Dio(
      BaseOptions(
        baseUrl: 'https://music.163.com/',
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
          'Referer': 'https://music.163.com/',
        },
      ),
    );
  }

  /// 返回当前 cookie 字符串（name=value; name=value）。
  final String Function() cookieProvider;

  /// Set-Cookie 回写（登录态变更）。
  final void Function(Map<String, String> cookies) onCookiesUpdated;

  /// 当前登录用户 UID（持久化登录态提供；-1 表示未登录）。
  final int Function()? uidProvider;

  late final Dio _dio;

  // ─── 秒开缓存：内存 TTL + 可选磁盘 ───────────────────────

  /// 磁盘缓存读取（AppStorage 提供，key 为业务键）。
  final String? Function(String key)? _diskRead;

  /// 磁盘缓存写入（AppStorage 提供）。
  final Future<void> Function(String key, String json)? _diskWrite;

  final Map<String, dynamic> _mem = {};
  final Map<String, DateTime> _memAt = {};
  static const Duration _cacheTtlHome = Duration(minutes: 10);
  static const Duration _cacheTtlDetail = Duration(minutes: 30);

  dynamic _memHit(String key, Duration ttl) {
    final at = _memAt[key];
    if (at == null) return null;
    if (DateTime.now().difference(at) >= ttl) {
      _mem.remove(key);
      _memAt.remove(key);
      return null;
    }
    return _mem[key];
  }

  void _memSet(String key, dynamic value) {
    _mem[key] = value;
    _memAt[key] = DateTime.now();
  }

  /// 磁盘命中：解析 {"t":毫秒,"d":数据} 信封，TTL 内返回 d。
  dynamic _diskHit(String key, Duration ttl) {
    final read = _diskRead;
    if (read == null) return null;
    final raw = read(key);
    if (raw == null) return null;
    try {
      final env = jsonDecode(raw);
      if (env is! Map) return null;
      final t = (env['t'] as num?)?.toInt() ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - t >= ttl.inMilliseconds) {
        return null;
      }
      return env['d'];
    } catch (_) {
      return null;
    }
  }

  void _diskSet(String key, dynamic value) {
    final write = _diskWrite;
    if (write == null) return;
    unawaited(
      write(
        key,
        jsonEncode({'t': DateTime.now().millisecondsSinceEpoch, 'd': value}),
      ),
    );
  }

  void _invalidate(String key) {
    _mem.remove(key);
    _memAt.remove(key);
  }

  /// 当前登录 uid（-1 表示未登录）。
  int get uid => uidProvider?.call() ?? -1;

  /// 读取登录态（供服务层判断，不发起网络请求）。
  bool get isLoggedIn => cookieProvider().contains('MUSIC_U=');

  // ─── 基础请求 ─────────────────────────────────────────────

  Future<dynamic> _get(String path, {Map<String, dynamic>? query}) async {
    try {
      final resp = await _dio.get(
        path,
        queryParameters: _cleanQuery(query),
        options: Options(headers: {'Cookie': cookieProvider()}),
      );
      _collectCookies(resp);
      return _unwrap(_decode(resp));
    } on DioException catch (e) {
      throw NetEaseException(-1, _netError(e));
    }
  }

  /// 从 Cookie 中取 __csrf；写操作必须同时带 Cookie 和 csrf_token。
  String get _csrfToken {
    for (final part in cookieProvider().split(';')) {
      final i = part.indexOf('=');
      if (i > 0 && part.substring(0, i).trim() == '__csrf') {
        return part.substring(i + 1).trim();
      }
    }
    return '';
  }

  /// weapi 加密 POST：params 与 encSecKey 双字段表单。
  /// [okCodes] 额外视为成功的业务码（如扫码轮询的 800/801）。
  Future<dynamic> _postWeapi(
    String path,
    Map<String, dynamic> params, {
    Set<int> okCodes = const {},
  }) async {
    try {
      final payload = Map<String, dynamic>.from(params);
      final csrf = _csrfToken;
      if (csrf.isNotEmpty) {
        payload.putIfAbsent('csrf_token', () => csrf);
      }
      final enc = Weapi.encodeParams(payload);
      final resp = await _dio.post(
        path,
        data: 'params=${enc.params}&encSecKey=${enc.encSecKey}',
        options: Options(
          headers: {
            'Cookie': cookieProvider(),
            'Content-Type': 'application/x-www-form-urlencoded',
          },
        ),
      );
      _collectCookies(resp);
      return _unwrap(_decode(resp), okCodes);
    } on DioException catch (e) {
      throw NetEaseException(-1, _netError(e));
    }
  }

  /// 部分端点返回 text/plain，需要手动 jsonDecode。
  dynamic _decode(Response resp) {
    var d = resp.data;
    if (d is String && d.trim().isNotEmpty) {
      d = jsonDecode(d);
    }
    return d;
  }

  dynamic _unwrap(dynamic data, [Set<int> okCodes = const {}]) {
    if (data is Map<String, dynamic>) {
      // 老版 GET 接口（search / song/detail 等）没有 code 字段，直接返回数据。
      final rawCode = data['code'];
      if (rawCode is! num) return data;
      final code = rawCode.toInt();
      if (code == 200 || code == 803 || okCodes.contains(code)) return data;
      final msg =
          (data['message'] as String?) ?? (data['msg'] as String?) ?? '';
      if (code == 301) throw NetEaseException(code, '登录已过期，请重新登录');
      if (code == 460) throw NetEaseException(code, '请求过于频繁，请稍后再试');
      if (code == 6400 || code == 660) {
        throw NetEaseException(code, '服务暂不可用，请稍后再试');
      }
      throw NetEaseException(code, msg.isNotEmpty ? msg : '请求失败($code)');
    }
    return data;
  }

  Map<String, String>? _cleanQuery(Map<String, dynamic>? q) =>
      q?.map((k, v) => MapEntry(k, v.toString()));

  String _netError(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return '网络连接超时';
    }
    if (e.type == DioExceptionType.connectionError) return '无法连接服务器';
    return '网络错误：${e.message ?? e.type.name}';
  }

  /// 从响应头收集 Set-Cookie 并持久化。
  void _collectCookies(Response resp) {
    final rawCookies = resp.headers['set-cookie'];
    if (rawCookies == null || rawCookies.isEmpty) return;
    final current = <String, String>{};
    for (final part in cookieProvider().split(';')) {
      final i = part.indexOf('=');
      if (i > 0) {
        current[part.substring(0, i).trim()] = part.substring(i + 1).trim();
      }
    }
    // 多个 Set-Cookie 可能被合并为一个字符串；只在逗号后跟 name= 时拆分，
    // 避免把 Expires=Wed, 09 Jun ... 里的逗号误判为分隔符。
    final splitter = RegExp(r',(?=\s*[A-Za-z0-9_\-]+=)');
    for (final raw in rawCookies.expand((e) => e.split(splitter))) {
      final seg = raw.split(';').first.trim();
      final i = seg.indexOf('=');
      if (i > 0) {
        current[seg.substring(0, i).trim()] = seg.substring(i + 1).trim();
      }
    }
    onCookiesUpdated(current);
  }

  // ─── 搜索 / 发现 ─────────────────────────────────────────

  Future<SearchResult> search(String keyword, {int limit = 30}) async {
    final data = await _get(
      '/api/search/get',
      query: {'s': keyword, 'type': 1, 'limit': limit, 'offset': 0},
    );
    final r = (data['result'] as Map?) ?? {};
    final songs = _songs(r['songs']);
    String? note;

    // 搜索接口不返回封面：经 song/detail 单次补齐（未登录可用）。
    // 单次请求 + 失败重试一次，避免请求串触发限流；失败打日志便于真机排查。
    if (songs.isNotEmpty) {
      final ids = songs.map((s) => s.id).toList();
      List<Song> details = const [];
      String? lastErr;
      for (var attempt = 0; attempt < 2 && details.isEmpty; attempt++) {
        try {
          details = await songDetails(ids);
        } catch (e) {
          lastErr = e.toString();
          // ignore: avoid_print
          print('[cover] 封面补齐失败(第${attempt + 1}次): $e');
          if (attempt == 0) {
            await Future.delayed(const Duration(milliseconds: 500));
          }
        }
      }
      if (details.isNotEmpty) {
        final picById = {
          for (final s in details)
            if (s.picUrl.isNotEmpty) s.id: s.picUrl,
        };
        for (var i = 0; i < songs.length; i++) {
          final pic = picById[songs[i].id];
          if (pic != null) {
            songs[i] = songs[i].copyWith(picUrl: pic);
          }
        }
      }
      // 诊断：仅当封面缺失时生成提示，搜索页展示。
      final missing = songs.where((s) => s.picUrl.isEmpty).length;
      if (missing > 0) {
        note = missing == songs.length
            ? (lastErr != null ? '封面补齐失败：$lastErr' : '接口未返回封面数据')
            : '部分封面缺失 $missing/${songs.length}';
      }
    }
    return SearchResult(
      songs: songs,
      playlists: _playlists(r['playlists']),
      artists: _artists(r['artists']),
      radios: _radios(r['radios']),
      note: note,
    );
  }

  /// 老版 GET 歌曲详情：未登录也返回 album.picUrl。
  Future<List<Song>> songDetails(List<int> ids) async {
    if (ids.isEmpty) return const [];
    final idStr = '[${ids.join(",")}]';
    final data = await _get(
      '/api/song/detail',
      query: {'id': ids.first, 'ids': idStr},
    );
    return _songs(data['songs']);
  }

  /// 歌手头像（img1v1Url），播放页歌手胶囊用；失败返回空串（调用方兜底封面）。
  Future<String> artistPic(int id) async {
    try {
      final data = await _get('/api/artist/$id');
      final artist = (data['artist'] as Map?) ?? {};
      return httpsUrl(
        (artist['img1v1Url'] ?? artist['picUrl'] ?? '') as String? ?? '',
      );
    } catch (_) {
      return '';
    }
  }

  Future<List<Playlist>> personalized({int limit = 30, bool force = false}) async {
    final key = 'home:personalized:$limit';
    if (!force) {
      final hit = _memHit(key, _cacheTtlHome);
      if (hit is List<Playlist>) return hit;
      final disk = _diskHit(key, _cacheTtlHome);
      if (disk is List) {
        final list = _playlists(disk);
        _memSet(key, list);
        return list;
      }
    }
    final data = await _postWeapi('/weapi/personalized/playlist', {
      'limit': '$limit',
      'total': 'true',
      'n': '1000',
    });
    final list = _playlists(data['result'] ?? data['data']);
    _memSet(key, list);
    _diskSet(key, [for (final p in list) p.toJson()]);
    return list;
  }

  Future<List<Playlist>> toplist({bool force = false}) async {
    const key = 'home:toplist';
    if (!force) {
      final hit = _memHit(key, _cacheTtlHome);
      if (hit is List<Playlist>) return hit;
      final disk = _diskHit(key, _cacheTtlHome);
      if (disk is List) {
        final list = _playlists(disk);
        _memSet(key, list);
        return list;
      }
    }
    final data = await _get('/api/toplist');
    final list = _playlists(data['list']);
    _memSet(key, list);
    _diskSet(key, [for (final p in list) p.toJson()]);
    return list;
  }

  Future<PlaylistDetail> playlistDetail(int id, {bool force = false}) async {
    final key = 'playlist:$id';
    if (!force) {
      final hit = _memHit(key, _cacheTtlDetail);
      if (hit is PlaylistDetail) return hit;
      final disk = _diskHit(key, _cacheTtlDetail);
      if (disk is Map) {
        final detail = PlaylistDetail(
          playlist: Playlist.fromJson(
            Map<String, dynamic>.from(disk['playlist'] as Map? ?? const {}),
          ),
          tracks: _songsFromCache(disk['tracks']),
        );
        _memSet(key, detail);
        return detail;
      }
    }
    // v3 weapi：同时兼容普通歌单与榜单（tracks 含 al.picUrl）。
    final data = await _postWeapi('/weapi/v3/playlist/detail', {
      'id': '$id',
      'n': '1000',
      's': '8',
    });
    final pl = (data['playlist'] as Map?) ?? (data['result'] as Map?) ?? {};
    final playlist = Playlist.fromApi(Map<String, dynamic>.from(pl));
    final first = _songs(pl['tracks'] ?? data['tracks']);

    // 超长歌单（>1000 首）接口单次最多返回 n 首完整 tracks，
    // 全量顺序在 trackIds 里；剩余部分分块拉详情补齐。
    final trackIds = ((pl['trackIds'] as List?) ?? const [])
        .map((e) => (e as Map)['id'] as num?)
        .whereType<num>()
        .map((e) => e.toInt())
        .toList();
    if (trackIds.length <= first.length) {
      final detail = PlaylistDetail(playlist: playlist, tracks: first);
      _memSet(key, detail);
      _diskSet(key, _detailToJson(detail));
      return detail;
    }

    final byId = {for (final s in first) s.id: s};
    const chunk = 100;
    for (var i = 0; i < trackIds.length; i += chunk) {
      final end = i + chunk < trackIds.length ? i + chunk : trackIds.length;
      final missing = trackIds.sublist(i, end).where((t) => !byId.containsKey(t)).toList();
      if (missing.isEmpty) continue;
      try {
        for (final s in await songDetails(missing)) {
          byId[s.id] = s;
        }
      } catch (_) {
        // 单块失败不丢弃其他已加载歌曲。
      }
    }
    // 按 trackIds 顺序拼装；已失效歌曲（详情拉不到）跳过。
    final tracks = [
      for (final t in trackIds)
        if (byId[t] != null) byId[t]!,
    ];
    final detail = PlaylistDetail(playlist: playlist, tracks: tracks);
    _memSet(key, detail);
    // 大歌单序列化体积大，只缓存前 300 首到磁盘（内存缓存不受限）。
    _diskSet(key, _detailToJson(detail, capTracks: 300));
    return detail;
  }

  /// PlaylistDetail → 磁盘 JSON（[capTracks] 限制写入的歌曲数，控制体积）。
  Map<String, dynamic> _detailToJson(
    PlaylistDetail d, {
    int? capTracks,
  }) {
    final tracks = capTracks == null || d.tracks.length <= capTracks
        ? d.tracks
        : d.tracks.sublist(0, capTracks);
    return {
      'playlist': d.playlist.toJson(),
      'tracks': [for (final s in tracks) s.toJson()],
    };
  }

  /// 每日推荐（需登录）。
  /// [allowFallback] 为 true 时，未登录/接口异常回退到飙升榜曲目（首页展示用）。
  Future<List<Song>> dailyRecommend({
    bool allowFallback = true,
    bool force = false,
  }) async {
    final key = 'home:daily:$uid';
    if (!force) {
      final hit = _memHit(key, _cacheTtlHome);
      if (hit is List<Song>) return hit;
      final disk = _diskHit(key, _cacheTtlHome);
      if (disk is List) {
        final list = _songsFromCache(disk);
        _memSet(key, list);
        return list;
      }
    }
    try {
      final data = await _get('/api/v3/discovery/recommend/songs');
      final list = (data['data'] as Map?)?['dailySongs'] as List?;
      if (list != null && list.isNotEmpty) {
        final songs = _songs(list);
        _memSet(key, songs);
        _diskSet(key, [for (final s in songs) s.toJson()]);
        return songs;
      }
    } catch (_) {
      // 未登录 / 接口异常时按调用方要求决定是否回退。
    }
    if (!allowFallback) return const [];
    final fb = await playlistDetail(3779629);
    return fb.tracks;
  }

  // ─── 播放 / 歌词 / 评论 ──────────────────────────────────

  /// 返回播放 URL；null 表示无版权 / 需要 VIP。
  /// br 上限 999000（Hi-Res 与无损同一请求档位，由账号权益决定实际返回）。
  Future<String?> songUrl(int id, {int br = 320000}) async {
    final realBr = br > 999000 ? 999000 : br;
    final data = await _postWeapi('/weapi/song/enhance/player/url', {
      'ids': '[$id]',
      'br': '$realBr',
    });
    final list = (data['data'] as List?) ?? [];
    if (list.isEmpty) return null;
    return (list.first as Map)['url'] as String?;
  }

  Future<LyricData> lyric(int id) async {
    // v1 端点：lrc 主歌词 / tlyric 翻译 / yrc 逐词（JSON 行格式）。
    // 某些歌曲该端点只返回制作信息或空数据，回退到旧端点再解析。
    try {
      final data = await _get(
        '/api/song/lyric/v1',
        query: {'id': id, 'lv': -1, 'tv': -1, 'yv': -1, 'rv': -1},
      );
      final lrc = (data['lrc'] as Map?) ?? {};
      final tlyric = (data['tlyric'] as Map?) ?? {};
      final yrc = (data['yrc'] as Map?) ?? {};
      final result = LyricData(
        raw: lrc['lyric'] as String? ?? '',
        trans: tlyric['lyric'] as String? ?? '',
        yrc: yrc['lyric'] as String? ?? '',
      );
      if (result.raw.isNotEmpty ||
          result.trans.isNotEmpty ||
          result.yrc.isNotEmpty) {
        return result;
      }
    } catch (_) {
      // 继续尝试旧端点。
    }
    try {
      final data = await _get(
        '/api/song/lyric',
        query: {'id': id, 'lv': -1, 'kv': -1, 'tv': -1},
      );
      final lrc = (data['lrc'] as Map?) ?? {};
      final tlyric = (data['tlyric'] as Map?) ?? {};
      return LyricData(
        raw: lrc['lyric'] as String? ?? '',
        trans: tlyric['lyric'] as String? ?? '',
        yrc: '',
      );
    } catch (_) {
      return LyricData(raw: '', trans: '', yrc: '');
    }
  }

  Future<List<MusicComment>> comments(int rid) async {
    // weapi 评论端点已下线（404 接口未找到），改用网页端仍可用的 GET 接口。
    // 依次合并热评、置顶和最新评论；任一接口成功即返回，全部失败才报错。
    final endpoints = [
      '/api/v1/resource/comments/R_SO_4_$rid',
      '/api/resource/comments/R_SO_4_$rid',
      '/api/v1/resource/hotcomments/R_SO_4_$rid',
    ];
    Object? lastError;
    final seen = <String>{};
    final out = <MusicComment>[];
    for (final path in endpoints) {
      try {
        final data = await _get(path, query: {'limit': 30, 'offset': 0});
        final lists = <List>[
          (data['hotComments'] as List?) ?? const [],
          (data['topComments'] as List?) ?? const [],
          (data['comments'] as List?) ?? const [],
        ];
        for (final list in lists) {
          for (final e in list) {
            if (e is! Map) continue;
            final c = MusicComment.fromApi(Map<String, dynamic>.from(e));
            if (c.content.isEmpty) continue;
            final key = '${c.time}|${c.nickname}|${c.content}';
            if (seen.add(key)) out.add(c);
          }
        }
        if (out.isNotEmpty) break;
      } catch (e) {
        lastError = e;
      }
    }
    if (out.isEmpty && lastError != null) {
      throw lastError;
    }
    return out;
  }

  // ─── 喜欢 / 歌单（我的）────────────────────────────────

  Future<List<Song>> likedSongs() async {
    try {
      final playlists = await myPlaylists();
      Playlist? liked;
      for (final p in playlists) {
        if (p.specialType == 5) {
          liked = p;
          break;
        }
      }
      if (liked == null) {
        for (final p in playlists) {
          if (p.name == '喜欢的音乐' || p.name == '我喜欢的音乐') {
            liked = p;
            break;
          }
        }
      }
      if (liked != null) {
        // GET /api/playlist/track/all 已下线（404），用 weapi v3 详情端点。
        final detail = await playlistDetail(liked.id);
        if (detail.tracks.isNotEmpty) return detail.tracks;
      }
    } catch (_) {
      // 歌单接口异常时走收藏 ID 兜底。
    }
    // 兜底：收藏 ID + 分块歌曲详情（单次 GET 不宜携带过多 ID）。
    final ids = await likedSongIds(force: true);
    if (ids.isEmpty) return const [];
    final list = ids.toList();
    final out = <Song>[];
    const chunk = 300;
    for (var i = 0; i < list.length; i += chunk) {
      final end = i + chunk < list.length ? i + chunk : list.length;
      try {
        out.addAll(await songDetails(list.sublist(i, end)));
      } catch (_) {
        // 单块失败不丢弃其他已加载歌曲。
      }
    }
    return out;
  }

  /// 收藏 ID 缓存（30 秒），避免每次切换都多请求一次。
  Set<int>? _likedIdsCache;
  DateTime? _likedIdsCacheAt;

  /// 当前账号收藏的歌曲 ID 集合。
  Future<Set<int>> likedSongIds({bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        _likedIdsCache != null &&
        _likedIdsCacheAt != null &&
        now.difference(_likedIdsCacheAt!) < const Duration(seconds: 30)) {
      return _likedIdsCache!;
    }
    final uid = await _resolveUid();
    if (uid <= 0) return <int>{};
    final data = await _get('/api/song/like/get', query: {'uid': uid});
    final ids = ((data['ids'] as List?) ?? [])
        .map((e) => (e as num?)?.toInt() ?? 0)
        .where((e) => e > 0)
        .toSet();
    _likedIdsCache = ids;
    _likedIdsCacheAt = now;
    return ids;
  }

  /// 收藏 / 取消收藏（自动判断当前状态）。
  /// 返回操作后的收藏状态。
  Future<bool> toggleLike(int songId) async {
    final ids = await likedSongIds();
    final liked = !ids.contains(songId);
    // /weapi/radio/like 对普通歌曲会触发风控（-460）；
    // /weapi/song/like 是网页端收藏按钮实际使用的端点。
    await _postWeapi('/weapi/song/like', {
      'trackId': '$songId',
      'like': liked ? 'true' : 'false',
      'time': '3',
    });
    if (liked) {
      ids.add(songId);
    } else {
      ids.remove(songId);
    }
    _likedIdsCache = ids;
    _likedIdsCacheAt = DateTime.now();
    return liked;
  }

  Future<List<Playlist>> myPlaylists() async {
    final uid = await _resolveUid();
    if (uid <= 0) return const [];
    // 必须带 order/total/limit，否则 400「请求参数错误」；数据在 playlist 键下。
    final data = await _get(
      '/api/user/playlist',
      query: {'uid': uid, 'order': 'true', 'total': 'true', 'limit': 1000},
    );
    return _playlists(data['playlist'] ?? data['list']);
  }

  /// 优先取持久化 UID；老登录态没有 UID 时回落到账号信息接口。
  Future<int> _resolveUid() async {
    if (uid > 0) return uid;
    if (!isLoggedIn) return -1;
    try {
      final info = await accountInfo();
      return info.uid;
    } catch (_) {
      return -1;
    }
  }

  Future<int> createPlaylist(String name, {String desc = ''}) async {
    final data = await _postWeapi('/weapi/playlist/create', {
      'name': name,
      'privacy': '0',
      'type': 'NORMAL',
      if (desc.isNotEmpty) 'description': desc,
    });
    final pl = (data['playlist'] as Map?) ?? {};
    return (pl['id'] as num?)?.toInt() ?? (data['id'] as num?)?.toInt() ?? -1;
  }

  Future<void> renamePlaylist(int id, String name) async {
    await _postWeapi('/weapi/playlist/update/name', {
      'id': '$id',
      'name': name,
    });
    _invalidate('playlist:$id');
  }

  /// 编辑歌单简介（我的歌单）。
  Future<void> updatePlaylistDesc(int id, String desc) async {
    await _postWeapi('/weapi/playlist/desc/update', {
      'id': '$id',
      'desc': desc,
    });
    _invalidate('playlist:$id');
  }

  Future<void> deletePlaylist(int id) async {
    // 网页端删除使用 ids 列表参数，传单个 id 会 400。
    await _postWeapi('/weapi/playlist/remove', {'ids': '[$id]'});
    _invalidate('playlist:$id');
  }

  Future<void> addTracks(int playlistId, List<int> trackIds) async {
    final tids = trackIds.map((i) => '{"tid":$i}').join(',');
    await _postWeapi('/weapi/playlist/manipulate/tracks', {
      'op': 'add',
      'pid': '$playlistId',
      'trackIds': '[$tids]',
    });
    _invalidate('playlist:$playlistId');
  }

  Future<void> removeTracks(int playlistId, List<int> trackIds) async {
    final tids = trackIds.map((i) => '{"tid":$i}').join(',');
    await _postWeapi('/weapi/playlist/manipulate/tracks', {
      'op': 'remove',
      'pid': '$playlistId',
      'trackIds': '[$tids]',
    });
    _invalidate('playlist:$playlistId');
  }

  // ─── 电台 / 云盘 ─────────────────────────────────────────

  Future<List<RadioShow>> radioRecommend({int limit = 30}) async {
    final data = await _postWeapi('/weapi/djradio/recommend/v1', {
      'limit': '$limit',
      'offset': '0',
    });
    return _radios(data['djRadios'] ?? data['list'] ?? data['data']);
  }

  Future<List<RadioProgram>> radioPrograms(
    int radioId, {
    int limit = 50,
  }) async {
    final data = await _postWeapi('/weapi/dj/program/byradio', {
      'radioId': '$radioId',
      'limit': '$limit',
      'offset': '0',
    });
    final list =
        (data['programs'] as List?) ??
        (data['programList'] as List?) ??
        (data['datas'] as List?) ??
        (data['list'] as List?) ??
        [];
    return list
        .map((e) => RadioProgram.fromApi(Map<String, dynamic>.from(e as Map)))
        .where((p) => p.id > 0)
        .toList();
  }

  Future<List<CloudFile>> cloudFiles({int limit = 100}) async {
    final data = await _get(
      '/api/v1/cloud/get',
      query: {'limit': limit, 'offset': 0},
    );
    final list =
        (data['data'] as List?) ??
        (data['list'] as List?) ??
        (data['songs'] as List?) ??
        [];
    return list
        .whereType<Map>()
        .map((e) => CloudFile.fromApi(Map<String, dynamic>.from(e)))
        .where((f) => f.id > 0)
        .toList();
  }

  // ─── 账号 ────────────────────────────────────────────────

  /// 当前登录账号信息（MUSIC_U 有效时返回 account/profile）。
  Future<UserInfo> accountInfo() async {
    final data = await _get('/api/nuser/account/get');
    final account = (data['account'] as Map?) ?? {};
    final p = (data['profile'] as Map?) ?? {};
    final uid =
        (account['id'] as num?)?.toInt() ?? (p['userId'] as num?)?.toInt() ?? 0;
    return UserInfo(
      uid: uid,
      nickname: p['nickname'] as String? ?? '',
      avatarUrl: httpsUrl(p['avatarUrl'] as String? ?? ''),
    );
  }

  Future<UserInfo> userDetail(int uid) async {
    final data = await _get('/api/user/detail', query: {'uid': uid});
    final p = (data['profile'] as Map?) ?? {};
    return UserInfo(
      uid: (p['uid'] as num?)?.toInt() ?? uid,
      nickname: p['nickname'] as String? ?? '',
      avatarUrl: httpsUrl(p['avatarUrl'] as String? ?? ''),
    );
  }

  /// 创建扫码登录票据。
  Future<QrTicket> loginQrCreate() async {
    final data = await _postWeapi('/weapi/login/qrcode/unikey', {'type': 3});
    return QrTicket(
      unikey: data['unikey'] as String? ?? '',
      qrUrl: data['qrurl'] as String? ?? '',
    );
  }

  /// 轮询扫码状态（网易约定）：
  /// 800 二维码过期 / 801 等待扫码 / 802 已扫码待确认 / 803 授权成功。
  Future<QrCheckResult> loginQrCheck(String unikey, int n) async {
    final data = await _postWeapi(
      '/weapi/login/qrcode/client/login',
      {'key': unikey, 'type': 3},
      okCodes: {800, 801, 802, 803},
    );
    final profile = (data['profile'] as Map?) ?? {};
    return QrCheckResult(
      code: (data['code'] as num?)?.toInt() ?? 801,
      message: data['message'] as String? ?? '',
      cookie: data['cookie'] as String? ?? '',
      uid:
          (profile['uid'] as num?)?.toInt() ??
          (profile['userId'] as num?)?.toInt() ??
          0,
      nickname: profile['nickname'] as String? ?? '',
      avatarUrl: httpsUrl(profile['avatarUrl'] as String? ?? ''),
    );
  }

  /// 手机号 + 密码登录（weapi）。502 = 账号或密码错误（正常业务响应）。
  Future<LoginResult> loginPhone(String username, String passwordMd5) async {
    final data = await _postWeapi(
      '/weapi/login/cellphone',
      {
        'clientToken': '1',
        'phone': username,
        'countrycode': '86',
        'password': passwordMd5,
        'rememberLogin': 'true',
      },
      okCodes: {502, 520},
    );
    final profile = (data['profile'] as Map?) ?? {};
    return LoginResult(
      code: (data['code'] as num?)?.toInt() ?? -1,
      message: data['message'] as String? ?? '',
      uid:
          (profile['uid'] as num?)?.toInt() ??
          (profile['userId'] as num?)?.toInt() ??
          0,
      nickname: profile['nickname'] as String? ?? '',
      avatarUrl: httpsUrl(profile['avatarUrl'] as String? ?? ''),
    );
  }

  // ─── 解析辅助 ───────────────────────────────────────────

  List<Song> _songs(dynamic list) {
    if (list is! List) return const [];
    return list
        .map((e) => Song.fromApi(Map<String, dynamic>.from(e as Map)))
        .where((s) => s.id > 0)
        .toList();
  }

  /// 从磁盘缓存 JSON 还原歌曲（字段为 Song.toJson 的扁平结构）。
  List<Song> _songsFromCache(dynamic list) {
    if (list is! List) return const [];
    return list
        .map((e) => Song.fromJson(Map<String, dynamic>.from(e as Map)))
        .where((s) => s.id > 0)
        .toList();
  }

  List<Playlist> _playlists(dynamic list) {
    if (list is! List) return const [];
    return list
        .map((e) => Playlist.fromApi(Map<String, dynamic>.from(e as Map)))
        .where((p) => p.id > 0)
        .toList();
  }

  List<RadioShow> _radios(dynamic list) {
    if (list is! List) return const [];
    return list
        .map((e) => RadioShow.fromApi(Map<String, dynamic>.from(e as Map)))
        .where((r) => r.id > 0)
        .toList();
  }

  List<Map<String, dynamic>> _artists(dynamic list) {
    if (list is! List) return const [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }
}

/// 搜索结果。
class SearchResult {
  SearchResult({
    required this.songs,
    required this.playlists,
    required this.artists,
    required this.radios,
    this.note,
  });

  final List<Song> songs;
  final List<Playlist> playlists;
  final List<Map<String, dynamic>> artists;
  final List<RadioShow> radios;

  /// 封面诊断信息（仅当存在封面缺失时非 null，搜索页展示）。
  final String? note;
}

class PlaylistDetail {
  PlaylistDetail({required this.playlist, required this.tracks});

  final Playlist playlist;
  final List<Song> tracks;
}

class LyricData {
  LyricData({required this.raw, required this.trans, required this.yrc});

  final String raw;
  final String trans;
  final String yrc;
}

class QrTicket {
  QrTicket({required this.unikey, required this.qrUrl});

  final String unikey;
  final String qrUrl;
}

class QrCheckResult {
  QrCheckResult({
    required this.code,
    required this.message,
    required this.cookie,
    required this.uid,
    required this.nickname,
    required this.avatarUrl,
  });

  final int code;
  final String message;
  final String cookie;
  final int uid;
  final String nickname;
  final String avatarUrl;
}

class LoginResult {
  LoginResult({
    required this.code,
    required this.message,
    required this.uid,
    required this.nickname,
    required this.avatarUrl,
  });

  final int code;
  final String message;
  final int uid;
  final String nickname;
  final String avatarUrl;
}
