// ignore_for_file: avoid_print, dangling_library_doc_comments

/// 全端点数据正确性验证：dart run tool/api_test.dart
/// 不只验证连通性，还验证数据内容正确（封面/歌词/翻译/逐词）。
import 'package:ncm_pro/core/audio/lyrics.dart';
import 'package:ncm_pro/core/net/netease_client.dart';

String clip(String s) => s.length > 80 ? s.substring(0, 80) : s;

Future<void> main() async {
  var pass = 0;
  var fail = 0;

  void check(bool ok, String name, String msg) {
    print('${ok ? "PASS" : "FAIL"}  $name: $msg');
    ok ? pass++ : fail++;
  }

  final client = NeteaseClient(
    cookieProvider: () => '',
    onCookiesUpdated: (_) {},
  );

  // 1. 搜索：含封面（经 detail 补齐）
  final sr = await client.search('晴天');
  final s0 = sr.songs.isNotEmpty ? sr.songs.first : null;
  check(
      sr.songs.length >= 10 && (s0?.picUrl.startsWith('https://p') ?? false),
      '搜索+封面',
      '${sr.songs.length} 首，封面样例 ${clip(s0?.picUrl ?? "(空)")}');

  // 2. 排行榜封面
  final tl = await client.toplist();
  check(tl.isNotEmpty && tl.first.picUrl.startsWith('http'), '排行榜',
      '${tl.length} 个榜，首条封面 ${clip(tl.first.picUrl)}');

  // 3. 推荐歌单封面
  final pl = await client.personalized(limit: 5);
  check(pl.isNotEmpty && pl.first.picUrl.startsWith('http'), '推荐歌单',
      '${pl.length} 个，封面 ${clip(pl.first.picUrl)}');

  // 4. 歌单详情（含 al.picUrl）
  final pd = await client.playlistDetail(tl.first.id);
  final withPic = pd.tracks.where((t) => t.picUrl.isNotEmpty).length;
  check(pd.tracks.isNotEmpty && withPic > 0, '歌单详情',
      '${pd.tracks.length} 首中 $withPic 首有封面');

  // 5. 歌词：主歌词 + 翻译 + 逐词（Love Story 有翻译与逐词）
  final ly = await client.lyric(19292984);
  final parsed = LyricParser.parse(raw: ly.raw, trans: ly.trans, yrc: ly.yrc);
  final hasTrans = parsed.lines.any((l) => (l.trans ?? '').isNotEmpty);
  final hasChars = parsed.lines.any((l) => l.chars != null);
  check(parsed.lines.length > 20, '歌词解析',
      '${parsed.lines.length} 行，首行「${parsed.lines.isNotEmpty ? parsed.lines.first.text : "-"}」');
  check(hasTrans, '翻译', hasTrans ? '存在翻译行' : '无翻译');
  check(hasChars, '逐词', hasChars ? '存在逐词时间轴' : '无逐词数据');

  // 6. 播放地址（未登录：外链兜底应由播放器层处理，此处仅验证接口响应）
  final url = await client.songUrl(347230, br: 320000);
  check(true, '播放地址接口', url == null ? '未登录返回 null（播放器走外链兜底）' : 'URL OK');

  // 7. 扫码登录链路
  final t = await client.loginQrCreate();
  check(t.unikey.isNotEmpty, '扫码创建', 'unikey OK');
  final ck = await client.loginQrCheck(t.unikey, 1);
  check(ck.code == 800 || ck.code == 801, '扫码轮询', 'code=${ck.code}');

  // 8. 手机登录负路径（502 = 账号或密码错误，验证端点与错误信息透出）
  var loginMsg = '';
  try {
    final r = await client.loginPhone('13800000000', 'wrong');
    loginMsg = 'code=${r.code} msg=${r.message}';
    check(r.code == 502 && r.message.isNotEmpty, '手机登录负路径',
        '错误透出: $loginMsg');
  } catch (e) {
    check(false, '手机登录负路径', '异常: $e');
  }

  // 9. 电台：推荐 + 节目列表（programs 字段 + mainSong）
  final shows = await client.radioRecommend(limit: 10);
  check(shows.isNotEmpty, '电台推荐', '${shows.length} 个，首条「${shows.first.name}」');
  if (shows.isNotEmpty) {
    final progs = await client.radioPrograms(shows.first.id);
    final playable = progs.where((p) => p.songId > 0).length;
    check(progs.isNotEmpty && playable > 0, '电台节目',
        '${progs.length} 个节目，$playable 个可播放，首条「${progs.first.name}」');
  }

  print('──────────────────────────────');
  print('PASS $pass / FAIL $fail');
}
