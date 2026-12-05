// ignore_for_file: avoid_print
import 'dart:io';

import 'package:ncm_pro/core/net/models.dart';
import 'package:ncm_pro/core/net/netease_client.dart';

Future<void> main() async {
  final cookieFile = File(
      r'C:\Users\xuenna\AppData\Local\Temp\opencode\ncm_cookie.txt');
  final cookie = (await cookieFile.readAsString()).trim();
  print('cookie length=${cookie.length}, hasMUSIC_U=${cookie.contains('MUSIC_U=')}');

  final client = NeteaseClient(
    cookieProvider: () => cookie,
    onCookiesUpdated: (c) => print('[set-cookie] ${c.keys.join(",")}'),
  );

  Future<void> run(String name, Future<dynamic> Function() fn,
      {bool Function(dynamic)? ok, String Function(dynamic)? show}) async {
    try {
      final v = await fn();
      final good = ok?.call(v) ?? true;
      print('${good ? "PASS" : "FAIL"} $name: ${show?.call(v) ?? v}');
    } catch (e, st) {
      print('FAIL $name: $e');
      print('  ${st.toString().split('\n').take(3).join(' | ')}');
    }
  }

  UserInfo? info;
  await run('accountInfo', () => client.accountInfo(), ok: (v) => v.uid > 0,
      show: (v) => 'uid=${v.uid} nick=${v.nickname} avatar=${v.avatarUrl}');
  try {
    info = await client.accountInfo();
  } catch (_) {}

  await run('myPlaylists', () => client.myPlaylists(),
      ok: (v) => v.isNotEmpty,
      show: (v) =>
          '${v.length} 个, first=${v.isEmpty ? "-" : v.first.name} cover=${v.isEmpty ? "-" : v.first.picUrl}');

  await run('likedSongIds', () => client.likedSongIds(force: true),
      ok: (v) => v.isNotEmpty, show: (v) => '${v.length} ids');
  await run('likedSongs', () => client.likedSongs(),
      ok: (v) => v.isNotEmpty,
      show: (v) => '${v.length} 首, first=${v.isEmpty ? "-" : v.first.name} cover=${v.isEmpty ? "-" : v.first.picUrl}');

  await run('dailyRecommend(no fallback)',
      () => client.dailyRecommend(allowFallback: false),
      ok: (v) => v.isNotEmpty,
      show: (v) => '${v.length} 首, first=${v.isEmpty ? "-" : v.first.name} cover=${v.isEmpty ? "-" : v.first.picUrl}');

  await run('personalized', () => client.personalized(limit: 5),
      ok: (v) => v.isNotEmpty,
      show: (v) => '${v.length} 个, first=${v.isEmpty ? "-" : v.first.name} cover=${v.isEmpty ? "-" : v.first.picUrl}');

  await run('toplist', () => client.toplist(), ok: (v) => v.isNotEmpty,
      show: (v) => '${v.length} 个, first=${v.isEmpty ? "-" : v.first.name} cover=${v.isEmpty ? "-" : v.first.picUrl}');

  await run('cloudFiles', () => client.cloudFiles(),
      ok: (v) => v.isNotEmpty,
      show: (v) => '${v.length} 个, first=${v.isEmpty ? "-" : v.first.name}');

  await run('search', () => client.search('晴天'), ok: (v) => v.songs.isNotEmpty,
      show: (v) => '${v.songs.length} 首 note=${v.note} first=${v.songs.isEmpty ? "-" : v.songs.first.name} cover=${v.songs.isEmpty ? "-" : v.songs.first.picUrl}');

  final firstSong = (await client.search('晴天')).songs.firstOrNull;
  if (firstSong != null) {
    await run('songUrl(${firstSong.id})',
        () => client.songUrl(firstSong.id, br: 320000),
        ok: (v) => v != null && v.toString().isNotEmpty,
        show: (v) => v == null ? 'null' : v.toString().substring(0, v.toString().length.clamp(0, 100)));
  }

  await run('lyric(19292984)', () => client.lyric(19292984),
      ok: (v) => v.raw.isNotEmpty,
      show: (v) => 'raw=${v.raw.length} trans=${v.trans.length} yrc=${v.yrc.length}');

  await run('radioRecommend', () => client.radioRecommend(limit: 5),
      ok: (v) => v.isNotEmpty,
      show: (v) => '${v.length} 个, first=${v.isEmpty ? "-" : v.first.name} cover=${v.isEmpty ? "-" : v.first.picUrl}');

  // 图片可访问性（与 App 相同的 https 地址）
  final urls = <String>{
    if (info != null && info.avatarUrl.isNotEmpty) 'avatar:${info.avatarUrl}',
    'cover:https://p1.music.126.net/-NVLOT5vt9I91LRiZV1TCQ==/109951170413587092.jpg',
  };
  for (final entry in urls) {
    final i = entry.indexOf(':');
    final name = entry.substring(0, i);
    final url = entry.substring(i + 1);
    try {
      final http = HttpClient();
      final req = await http.getUrl(Uri.parse(url));
      req.headers.set('User-Agent',
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126 Mobile Safari/537.36');
      req.headers.set('Referer', 'https://music.163.com/');
      final resp = await req.close();
      final bytes = await resp.fold<int>(0, (n, b) => n + b.length);
      print('${resp.statusCode == 200 && bytes > 1000 ? "PASS" : "FAIL"} image-$name: status=${resp.statusCode} bytes=$bytes type=${resp.headers.contentType}');
      http.close(force: true);
    } catch (e) {
      print('FAIL image-$name: $e');
    }
  }
}
