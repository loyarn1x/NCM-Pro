// ignore_for_file: avoid_print
import 'dart:io';
import 'dart:math';

import 'package:ncm_pro/core/net/netease_client.dart';

String newCsrf() {
  final rnd = Random.secure();
  return List<int>.generate(16, (_) => rnd.nextInt(256))
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
}

Future<void> main() async {
  final full = (await File(
          r'C:\Users\xuenna\AppData\Local\Temp\opencode\ncm_cookie.txt')
      .readAsString())
      .trim();
  final musicU = RegExp(r'MUSIC_U=([^;]+)').firstMatch(full)?.group(1) ?? '';
  final cases = <String, String>{
    'full-cookie': full,
    'musicu-generated-csrf': 'MUSIC_U=$musicU; __csrf=${newCsrf()}',
  };

  const songId = 347230;
  for (final entry in cases.entries) {
    final client = NeteaseClient(
      cookieProvider: () => entry.value,
      onCookiesUpdated: (_) {},
    );
    print('--- ${entry.key} ---');
    try {
      final info = await client.accountInfo();
      print('account uid=${info.uid} nick=${info.nickname}');
      final ids = await client.likedSongIds(force: true);
      final wasLiked = ids.contains(songId);
      print('song $songId wasLiked=$wasLiked');
      final now = await client.toggleLike(songId);
      print('toggle #1 -> $now (expected ${!wasLiked})');
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final back = await client.toggleLike(songId);
      print('toggle #2 -> $back (restored=${back == wasLiked})');
    } catch (e) {
      print('FAIL: $e');
    }
  }
}
