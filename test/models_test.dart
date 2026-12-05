import 'package:flutter_test/flutter_test.dart';
import 'package:ncm_pro/core/net/models.dart';

void main() {
  group('httpsUrl', () {
    test('仅升级 http 地址', () {
      expect(httpsUrl('http://p1.music.126.net/a.jpg'),
          'https://p1.music.126.net/a.jpg');
      expect(httpsUrl('https://p1.music.126.net/a.jpg'),
          'https://p1.music.126.net/a.jpg');
      expect(httpsUrl(''), '');
      expect(httpsUrl('/local/file.mp3'), '/local/file.mp3');
    });
  });

  group('Song', () {
    test('新接口字段 al/ar', () {
      final s = Song.fromApi({
        'id': 42,
        'name': '晴天',
        'ar': [
          {'name': '周杰伦'},
          {'name': ''},
          {'name': '杨瑞代'},
        ],
        'al': {
          'name': '叶惠美',
          'picUrl': 'http://p1.music.126.net/cover.jpg',
        },
        'dt': 269000,
      });
      expect(s.id, 42);
      expect(s.name, '晴天');
      expect(s.artists, ['周杰伦', '杨瑞代']);
      expect(s.artistText, '周杰伦 / 杨瑞代');
      expect(s.album, '叶惠美');
      expect(s.picUrl, 'https://p1.music.126.net/cover.jpg');
      expect(s.duration, 269000);
      expect(s.playUrl, isNull);
    });

    test('老接口字段 album/artists', () {
      final s = Song.fromApi({
        'id': 7,
        'name': 'Old',
        'artists': [
          {'name': 'A'},
        ],
        'album': {'name': 'AL', 'picStr': 'http://img/x.jpg'},
        'duration': 1000,
      });
      expect(s.artists, ['A']);
      expect(s.album, 'AL');
      expect(s.picUrl, 'https://img/x.jpg');
      expect(s.duration, 1000);
    });

    test('本地持久化字段与直链往返', () {
      final s = Song.fromJson({
        'id': 1,
        'name': '本地歌曲',
        'artists': ['歌手', 123],
        'album': '专辑',
        'picUrl': 'http://img/x.jpg',
        'duration': 3000,
        'playUrl': 'C:/downloads/1.mp3',
      });
      expect(s.artists, ['歌手', '123']);
      expect(s.picUrl, 'https://img/x.jpg');
      expect(s.playUrl, 'C:/downloads/1.mp3');
      expect(s.toJson()['id'], 1);
      expect(s.toJson()['artists'], ['歌手', '123']);
    });

    test('缺失字段使用安全默认值', () {
      final s = Song.fromApi({});
      expect(s.id, 0);
      expect(s.name, '');
      expect(s.artists, isEmpty);
      expect(s.album, '');
      expect(s.picUrl, '');
      expect(s.duration, 0);
    });
  });

  group('Playlist', () {
    test('creator/coverImgUrl', () {
      final p = Playlist.fromApi({
        'id': 10,
        'name': '歌单',
        'coverImgUrl': 'http://img/cover.jpg',
        'creator': {'name': '创建者'},
        'trackCount': 12,
        'description': '简介',
        'specialType': 5,
      });
      expect(p.id, 10);
      expect(p.name, '歌单');
      expect(p.picUrl, 'https://img/cover.jpg');
      expect(p.author, '创建者');
      expect(p.trackCount, 12);
      expect(p.desc, '简介');
      expect(p.specialType, 5);
    });

    test('user/trackNumber 兼容', () {
      final p = Playlist.fromApi({
        'id': 11,
        'name': 'P',
        'picUrl': 'https://img/p.jpg',
        'user': {'nickname': '用户'},
        'trackNumber': 3,
        'copywriter': '文案',
      });
      expect(p.author, '用户');
      expect(p.trackCount, 3);
      expect(p.desc, '文案');
    });
  });

  test('RadioProgram 从 mainSong 解析', () {
    final p = RadioProgram.fromApi({
      'id': 9,
      'mainTitle': '节目标题',
      'mainSong': {
        'id': 33,
        'name': '歌曲名',
        'ar': [
          {'name': '歌手'},
        ],
        'al': {'name': '专辑', 'picUrl': 'http://img/p.jpg'},
      },
      'duration': 180000,
      'publishTime': 1600000000000,
      'playCount': 5,
    });
    expect(p.id, 9);
    expect(p.name, '节目标题');
    expect(p.songId, 33);
    expect(p.artist, '歌手');
    expect(p.picUrl, 'https://img/p.jpg');
    expect(p.duration, 180000);
    expect(p.publishTime, '1600000000000');
    expect(p.playCount, 5);
  });

  test('RadioShow 字段与封面升级', () {
    final s = RadioShow.fromApi({
      'id': 1,
      'name': '电台',
      'coverUrl': 'http://img/r.jpg',
      'brief': '简介',
    });
    expect(s.picUrl, 'https://img/r.jpg');
    expect(s.desc, '简介');
  });

  group('CloudFile', () {
    test('顶层字段', () {
      final f = CloudFile.fromApi({
        'id': 100,
        'fileName': 'song.flac',
        'songId': 200,
        'fileSize': 1024,
        'duration': 5000,
        'url': 'http://cdn/song.flac',
      });
      expect(f.id, 100);
      expect(f.name, 'song.flac');
      expect(f.songId, 200);
      expect(f.size, 1024);
      expect(f.duration, 5000);
      expect(f.url, 'https://cdn/song.flac');
    });

    test('simpleSong 兜底', () {
      final f = CloudFile.fromApi({
        'id': 5,
        'simpleSong': {'id': 55, 'name': '云盘歌曲', 'duration': 9000},
      });
      expect(f.id, 5);
      expect(f.name, '云盘歌曲');
      expect(f.songId, 55);
      expect(f.duration, 9000);
      expect(f.url, '');
    });
  });

  test('MusicComment', () {
    final c = MusicComment.fromApi({
      'content': '好听',
      'likedCount': 8,
      'time': 1700000000,
      'replyCount': 2,
      'user': {
        'nickname': '用户',
        'avatarUrl': 'http://img/a.jpg',
      },
    });
    expect(c.content, '好听');
    expect(c.nickname, '用户');
    expect(c.avatarUrl, 'http://img/a.jpg');
    expect(c.likeCount, 8);
    expect(c.time, 1700000000);
    expect(c.replyCount, 2);
  });
}
